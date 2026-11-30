"""Configura Zabbix 7.0 por API (idempotente):
  - cambia la contraseña de Admin (la de fábrica es 'zabbix')
  - host 'raiz-portal' con un escenario web que consulta /health cada 30 s
  - trigger "Portal de trazabilidad no responde" (severidad Alta)
  - tipo de medio Email apuntando al SMTP (Mailpit en el laboratorio de pruebas)
  - acción: problema/recuperación -> correo a ti@litoralcafe.mx
"""
import os
import sys
import time

import requests

URL = os.environ.get("ZABBIX_URL", "http://localhost:8080").rstrip("/") + "/api_jsonrpc.php"
NUEVA_PW = os.environ["ZBX_ADMIN_PASSWORD"]
HEALTH = os.environ.get("PORTAL_HEALTH_URL", "http://portal:8000/health")
SMTP_HOST = os.environ.get("SMTP_HOST", "mailpit")
SMTP_PORT = os.environ.get("SMTP_PORT", "1025")
CORREO = os.environ.get("ALERTA_CORREO", "ti@litoralcafe.mx")
HOST = "raiz-portal"
ESCENARIO = "Salud portal"

_id = 0
_token = None


def log(*a):
    print("[zabbix]", *a, flush=True)


def api(metodo, params=None, auth=True):
    global _id
    _id += 1
    cab = {"Content-Type": "application/json-rpc"}
    if auth and _token:
        cab["Authorization"] = f"Bearer {_token}"
    r = requests.post(URL, json={"jsonrpc": "2.0", "method": metodo, "params": params or {}, "id": _id},
                      headers=cab, timeout=30)
    r.raise_for_status()
    d = r.json()
    if "error" in d:
        raise RuntimeError(f"{metodo}: {d['error'].get('message')} {d['error'].get('data')}")
    return d["result"]


def esperar_api():
    for _ in range(90):
        try:
            return api("apiinfo.version", auth=False)
        except Exception:
            log("esperando API de Zabbix...")
            time.sleep(5)
    sys.exit("Zabbix no respondió")


def login():
    """Entra con la contraseña nueva; si aún es la de fábrica, la cambia."""
    global _token
    for _ in range(30):                      # la BD tarda en estar lista en el primer arranque
        try:
            _token = api("user.login", {"username": "Admin", "password": NUEVA_PW}, auth=False)
            return
        except RuntimeError:
            break
        except Exception:
            time.sleep(5)
    _token = api("user.login", {"username": "Admin", "password": "zabbix"}, auth=False)
    uid = api("user.get", {"filter": {"username": "Admin"}})[0]["userid"]
    api("user.update", {"userid": uid, "passwd": NUEVA_PW, "current_passwd": "zabbix"})
    log("contraseña de Admin cambiada")
    _token = api("user.login", {"username": "Admin", "password": NUEVA_PW}, auth=False)


def main():
    log("versión", esperar_api())
    login()

    # --- grupo y host
    g = api("hostgroup.get", {"filter": {"name": ["Litoral/Servicios"]}})
    gid = g[0]["groupid"] if g else api("hostgroup.create", {"name": "Litoral/Servicios"})["groupids"][0]
    h = api("host.get", {"filter": {"host": [HOST]}})
    if h:
        hid = h[0]["hostid"]
    else:
        hid = api("host.create", {"host": HOST, "name": "Portal de trazabilidad",
                                  "groups": [{"groupid": gid}]})["hostids"][0]
        log("host creado", HOST)

    # --- escenario web
    if not api("httptest.get", {"hostids": hid, "filter": {"name": [ESCENARIO]}}):
        api("httptest.create", {
            "name": ESCENARIO, "hostid": hid, "delay": "30s", "retries": 1,
            "steps": [{"name": "GET /health", "url": HEALTH, "status_codes": "200", "no": 1, "timeout": "10s"}],
        })
        log("escenario web creado ->", HEALTH)

    # --- trigger
    desc = "Portal de trazabilidad no responde"
    if not api("trigger.get", {"hostids": hid, "filter": {"description": [desc]}}):
        api("trigger.create", {
            "description": desc,
            "expression": f'last(/{HOST}/web.test.fail[{ESCENARIO}])<>0',
            "priority": 4, "manual_close": 1,
            "comments": "El escenario web no obtuvo HTTP 200 de /health (portal o base de datos caídos).",
        })
        log("trigger creado")

    # --- medio de correo
    mt = api("mediatype.get", {"filter": {"name": ["Email"]}})[0]["mediatypeid"]
    api("mediatype.update", {"mediatypeid": mt, "status": 0, "smtp_server": SMTP_HOST, "smtp_port": SMTP_PORT,
                             "smtp_helo": "litoralcafe.mx", "smtp_email": "zabbix@litoralcafe.mx",
                             "smtp_security": 0, "smtp_authentication": 0})
    uid = api("user.get", {"filter": {"username": "Admin"}})[0]["userid"]
    api("user.update", {"userid": uid, "medias": [{"mediatypeid": mt, "sendto": [CORREO], "active": 0,
                                                   "severity": 63, "period": "1-7,00:00-24:00"}]})

    # --- acción: notificar problema y recuperación
    nombre = "Notificar a TI por correo"
    if not api("action.get", {"filter": {"name": [nombre]}}):
        msg = {"default_msg": 1, "mediatypeid": "0"}
        api("action.create", {
            "name": nombre, "eventsource": 0, "status": 0, "esc_period": "1m",
            "filter": {"evaltype": 0, "conditions": []},
            "operations": [{"operationtype": 0, "esc_period": "0", "esc_step_from": 1, "esc_step_to": 1,
                            "opmessage": msg, "opmessage_usr": [{"userid": uid}]}],
            "recovery_operations": [{"operationtype": 0, "opmessage": msg, "opmessage_usr": [{"userid": uid}]}],
        })
        log("acción creada")
    log("listo")


if __name__ == "__main__":
    main()
