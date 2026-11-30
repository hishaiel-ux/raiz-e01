"""Aprovisiona LDAP y Keycloak (realm litoralcafe) desde usuarios.yml. Es idempotente.

 1. LDAP: árbol ou=personas/<sede>, ou=grupos, ou=servicios, usuarios y grupos.
 2. Keycloak: realm, federación LDAP (solo lectura), clientes OIDC, grupos y MFA de administradores.
Las contraseñas se generan al azar y se escriben en /salida/credenciales.csv (ignorado por Git).
Uso:  python aprovisionar.py            (aprovisiona)
      python aprovisionar.py --expirar  (borra cuentas tmp- cuya fecha 'expira' ya pasó)
"""
import csv
import os
import secrets
import sys
import time
from datetime import date

import requests
import yaml
from ldap3 import HASHED_SALTED_SHA, MODIFY_ADD, Connection, Server
from ldap3.core.exceptions import LDAPException
from ldap3.utils.hashed import hashed

CFG = yaml.safe_load(open(os.path.join(os.path.dirname(__file__), "usuarios.yml"), encoding="utf-8"))
BASE = CFG["base_dn"]
LDAP_URL = os.environ.get("LDAP_URL", "ldap://localhost:1389")
LDAP_ADMIN_DN = f"cn=admin,{BASE}"
LDAP_ADMIN_PW = os.environ["LDAP_ADMIN_PASSWORD"]
BIND_DN = f"cn=svc-keycloak,ou=servicios,{BASE}"
LDAP_CONFIG_PW = os.environ.get("LDAP_CONFIG_PASSWORD", "config")  # osixia: cn=admin,cn=config
BIND_PW = os.environ["LDAP_BIND_PASSWORD"]
KC = os.environ.get("KEYCLOAK_URL", "http://localhost:8081")
KC_ADMIN_PW = os.environ.get("KEYCLOAK_ADMIN_PASSWORD", "")
REALM = "litoralcafe"
PW_FIJA = os.environ.get("USUARIOS_PASSWORD") or None
SALIDA = os.environ.get("SALIDA_DIR", "/salida")


def log(*a):
    print("[aprovisionar]", *a, flush=True)


def reintentar(fn, espera=5, intentos=60, que="servicio"):
    for _ in range(intentos):
        try:
            return fn()
        except (LDAPException, requests.RequestException, OSError) as e:
            log(f"esperando {que}... ({type(e).__name__})")
            time.sleep(espera)
    raise SystemExit(f"{que} no respondió a tiempo")


# ============================================================ LDAP
def ldap_conectar():
    return Connection(Server(LDAP_URL), LDAP_ADMIN_DN, LDAP_ADMIN_PW, auto_bind=True)


def existe(con, dn):
    return con.search(dn, "(objectClass=*)", search_scope="BASE", attributes=["1.1"])


def crear(con, dn, clases, attrs):
    if existe(con, dn):
        return False
    if not con.add(dn, clases, attrs):
        raise SystemExit(f"No se pudo crear {dn}: {con.result}")
    log("creado", dn)
    return True


def nueva_pw():
    return PW_FIJA or secrets.token_urlsafe(12)


def permitir_lectura_a_keycloak():
    """La imagen osixia solo deja leer a cada quien su propia entrada: sin esta regla de acceso
    Keycloak recibe 'No such object' al buscar usuarios. Se inserta antes de la regla final."""
    cfg = Connection(Server(LDAP_URL), "cn=admin,cn=config", LDAP_CONFIG_PW, auto_bind=True)
    cfg.search("cn=config", f"(&(objectClass=olcMdbConfig)(olcSuffix={BASE}))", attributes=["olcAccess"])
    if not cfg.entries:
        raise SystemExit("No encontré la base de datos LDAP en cn=config")
    entrada = cfg.entries[0]
    if any(BIND_DN in str(v) for v in entrada.olcAccess.values):
        log("regla de acceso de svc-keycloak ya existe")
    else:
        regla = f'{{2}}to * by dn.exact="{BIND_DN}" read by * break'
        if not cfg.modify(entrada.entry_dn, {"olcAccess": [(MODIFY_ADD, [regla])]}):
            raise SystemExit(f"No se pudo añadir la regla de acceso: {cfg.result}")
        log("regla de acceso añadida: svc-keycloak puede leer el directorio")
    cfg.unbind()


def aprovisionar_ldap():
    con = reintentar(ldap_conectar, que="LDAP")
    for ou in ("personas", "grupos", "servicios"):
        crear(con, f"ou={ou},{BASE}", ["organizationalUnit"], {"ou": ou})
    for sede in CFG["sedes"]:
        crear(con, f"ou={sede},ou=personas,{BASE}", ["organizationalUnit"], {"ou": sede})

    # cuenta técnica de solo lectura para Keycloak (la contraseña viene del .env, no se genera)
    crear(con, BIND_DN, ["organizationalRole", "simpleSecurityObject"],
          {"cn": "svc-keycloak", "userPassword": hashed(HASHED_SALTED_SHA, BIND_PW)})

    nuevas = []
    grupos = {}
    for u in CFG["usuarios"]:
        dn = f"uid={u['uid']},ou={u['sede']},ou=personas,{BASE}"
        pw = nueva_pw()
        attrs = {
            "uid": u["uid"], "cn": f"{u['nombre']} {u['apellido']}",
            "givenName": u["nombre"], "sn": u["apellido"],
            "mail": f"{u['uid']}@litoralcafe.mx",
            "userPassword": hashed(HASHED_SALTED_SHA, pw),
        }
        if u.get("expira"):
            attrs["description"] = f"expira={u['expira']}"
        if crear(con, dn, ["inetOrgPerson"], attrs):
            nuevas.append((u["uid"], pw))
        for g in u["grupos"]:
            grupos.setdefault(g, []).append(dn)

    for g, miembros in grupos.items():
        gdn = f"cn={g},ou=grupos,{BASE}"
        if not existe(con, gdn):
            crear(con, gdn, ["groupOfNames"], {"cn": g, "member": miembros})
        else:
            con.search(gdn, "(objectClass=*)", search_scope="BASE", attributes=["member"])
            actuales = {m.lower() for m in con.entries[0].member.values}
            faltan = [m for m in miembros if m.lower() not in actuales]
            if faltan:
                con.modify(gdn, {"member": [(MODIFY_ADD, faltan)]})
                log("miembros añadidos a", g, faltan)

    permitir_lectura_a_keycloak()

    if nuevas:
        os.makedirs(SALIDA, exist_ok=True)
        ruta = os.path.join(SALIDA, "credenciales.csv")
        nuevo = not os.path.exists(ruta)
        with open(ruta, "a", newline="", encoding="utf-8") as f:
            w = csv.writer(f, lineterminator="\n")
            if nuevo:
                w.writerow(["uid", "contraseña_inicial"])
            w.writerows(nuevas)
        os.chmod(ruta, 0o600)
        log(f"{len(nuevas)} usuarios nuevos; contraseñas en {ruta}")
    con.unbind()


def expirar():
    con = reintentar(ldap_conectar, que="LDAP")
    con.search(f"ou=temporales,ou=personas,{BASE}", "(description=expira=*)",
               attributes=["description", "uid"])
    for e in list(con.entries):
        fecha = date.fromisoformat(str(e.description).split("=", 1)[1])
        if fecha < date.today():
            con.delete(e.entry_dn)
            log("cuenta temporal expirada y eliminada:", e.uid)


# ============================================================ Keycloak
class KC_API:
    def __init__(self):
        self.s = requests.Session()
        self.refrescar()

    def refrescar(self):
        r = self.s.post(f"{KC}/realms/master/protocol/openid-connect/token", data={
            "grant_type": "password", "client_id": "admin-cli",
            "username": "admin", "password": KC_ADMIN_PW}, timeout=20)
        r.raise_for_status()
        self.s.headers["Authorization"] = "Bearer " + r.json()["access_token"]

    def req(self, metodo, ruta, **kw):
        r = self.s.request(metodo, f"{KC}/admin{ruta}", timeout=60, **kw)
        r.raise_for_status()
        return r

    def get(self, ruta, **kw):
        return self.req("GET", ruta, **kw).json()


CLIENTES = {
    # clientId: (secreto_env, redirectUris por defecto, descripción)
    "portal-trazabilidad": ("OIDC_PORTAL_SECRET", [f"{os.environ.get('PORTAL_URL', 'http://localhost:8000')}/*"],
                            "Portal de trazabilidad"),
    "monitoreo": ("OIDC_GRAFANA_SECRET", [f"{os.environ.get('GRAFANA_URL', 'http://localhost:3000')}/*"],
                  "Monitoreo (Grafana)"),
    "tienda": (None, ["https://tienda.litoralcafe.mx/*"], "Tienda en línea (pendiente de integrar)"),
    "webmail": (None, ["https://mail.litoralcafe.mx/*"], "Webmail (pendiente de integrar)"),
}
MAPPER_GRUPOS = {
    "name": "groups", "protocol": "openid-connect",
    "protocolMapper": "oidc-group-membership-mapper",
    "config": {"full.path": "false", "id.token.claim": "true", "access.token.claim": "true",
               "claim.name": "groups", "userinfo.token.claim": "true"},
}


def aprovisionar_keycloak():
    kc = reintentar(KC_API, que="Keycloak")
    # --- realm
    if not any(r["realm"] == REALM for r in kc.get("/realms")):
        kc.req("POST", "/realms", json={
            "realm": REALM, "enabled": True, "displayName": "Grupo Litoral Café",
            "sslRequired": "none", "registrationAllowed": False,
            "bruteForceProtected": True, "loginWithEmailAllowed": True})
        log("realm creado:", REALM)

    # --- federación LDAP
    comps = kc.get(f"/realms/{REALM}/components", params={"type": "org.keycloak.storage.UserStorageProvider"})
    ldap = next((c for c in comps if c["name"] == "ldap-litoral"), None)
    cfg = {
        "enabled": ["true"], "priority": ["0"], "editMode": ["READ_ONLY"], "vendor": ["other"],
        "usernameLDAPAttribute": ["uid"], "rdnLDAPAttribute": ["uid"], "uuidLDAPAttribute": ["entryUUID"],
        "userObjectClasses": ["inetOrgPerson, organizationalPerson"],
        "connectionUrl": [LDAP_URL], "usersDn": [f"ou=personas,{BASE}"],
        "authType": ["simple"], "bindDn": [BIND_DN], "bindCredential": [BIND_PW],
        "searchScope": ["2"], "importEnabled": ["true"], "syncRegistrations": ["false"],
        "pagination": ["true"], "fullSyncPeriod": ["-1"], "changedSyncPeriod": ["-1"],
        "cachePolicy": ["DEFAULT"], "validatePasswordPolicy": ["false"], "trustEmail": ["false"],
        "useTruststoreSpi": ["ldapsOnly"], "connectionPooling": ["true"], "batchSizeForSync": ["1000"],
    }
    cuerpo = {"name": "ldap-litoral", "providerId": "ldap",
              "providerType": "org.keycloak.storage.UserStorageProvider", "parentId": None, "config": cfg}
    if ldap is None:
        r = kc.req("POST", f"/realms/{REALM}/components", json={**cuerpo, "parentId": kc.get(f"/realms/{REALM}")["id"]})
        ldap_id = r.headers["Location"].rsplit("/", 1)[1]
        log("federación LDAP creada")
    else:
        ldap_id = ldap["id"]
        kc.req("PUT", f"/realms/{REALM}/components/{ldap_id}", json={**cuerpo, "id": ldap_id, "parentId": kc.get(f"/realms/{REALM}")["id"]})
    # el mapper de "nombre" del proveedor 'other' apunta a cn; lo movemos a givenName
    for m in kc.get(f"/realms/{REALM}/components", params={"parent": ldap_id}):
        if m["name"] == "first name":
            m["config"]["ldap.attribute"] = ["givenName"]
            kc.req("PUT", f"/realms/{REALM}/components/{m['id']}", json=m)
    r = kc.req("POST", f"/realms/{REALM}/user-storage/{ldap_id}/sync", params={"action": "triggerFullSync"})
    log("sincronización LDAP:", r.json())

    # --- clientes OIDC
    for cid, (env_secreto, redirs, desc) in CLIENTES.items():
        secreto = os.environ.get(env_secreto) if env_secreto else None
        cuerpo = {"clientId": cid, "name": cid, "description": desc, "protocol": "openid-connect",
                  "enabled": True, "publicClient": False, "standardFlowEnabled": True,
                  "directAccessGrantsEnabled": False, "redirectUris": redirs, "webOrigins": ["+"],
                  "attributes": {"post.logout.redirect.uris": "+"}}
        if secreto:
            cuerpo["secret"] = secreto
        existentes = kc.get(f"/realms/{REALM}/clients", params={"clientId": cid})
        if existentes:
            uid = existentes[0]["id"]
            kc.req("PUT", f"/realms/{REALM}/clients/{uid}", json={**existentes[0], **cuerpo})
        else:
            r = kc.req("POST", f"/realms/{REALM}/clients", json=cuerpo)
            uid = r.headers["Location"].rsplit("/", 1)[1]
            log("cliente creado:", cid)
        maps = kc.get(f"/realms/{REALM}/clients/{uid}/protocol-mappers/models")
        if not any(m["name"] == "groups" for m in maps):
            kc.req("POST", f"/realms/{REALM}/clients/{uid}/protocol-mappers/models", json=MAPPER_GRUPOS)

    # --- grupos y pertenencia (la fuente sigue siendo usuarios.yml)
    existentes = {g["name"]: g["id"] for g in kc.get(f"/realms/{REALM}/groups", params={"max": 200})}
    for u in CFG["usuarios"]:
        encontrados = kc.get(f"/realms/{REALM}/users", params={"username": u["uid"], "exact": "true"})
        if not encontrados:
            log("AVISO: usuario no sincronizado todavía:", u["uid"])
            continue
        kid = encontrados[0]["id"]
        for g in u["grupos"]:
            if g not in existentes:
                r = kc.req("POST", f"/realms/{REALM}/groups", json={"name": g})
                existentes[g] = r.headers["Location"].rsplit("/", 1)[1]
            kc.req("PUT", f"/realms/{REALM}/users/{kid}/groups/{existentes[g]}")
        # MFA obligatorio a administradores: TOTP se exige en el siguiente inicio de sesión
        if set(u["grupos"]) & set(CFG["grupos_admin"]):
            usr = kc.get(f"/realms/{REALM}/users/{kid}")
            if "CONFIGURE_TOTP" not in usr.get("requiredActions", []):
                usr["requiredActions"] = usr.get("requiredActions", []) + ["CONFIGURE_TOTP"]
                kc.req("PUT", f"/realms/{REALM}/users/{kid}", json=usr)
                log("MFA (TOTP) exigido a", u["uid"])
    log("Keycloak listo: realm", REALM)


if __name__ == "__main__":
    if "--expirar" in sys.argv:
        expirar()
    else:
        aprovisionar_ldap()
        aprovisionar_keycloak()
