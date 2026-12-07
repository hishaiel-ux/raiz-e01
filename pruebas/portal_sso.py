#!/usr/bin/env python3
"""Prueba de extremo a extremo del portal (solo biblioteca estandar; corre en ctl01).

Recorre como un navegador: consulta publica -> /entrar -> formulario de Keycloak -> /callback ->
/panel -> registra un evento en un lote -> lo ve en la API -> /salir.
Uso: portal_sso.py <url_portal> <usuario> <archivo_contrasena> [--inseguro]
--inseguro acepta el certificado de la CA interna de Caddy (prueba en el laboratorio).
Salida: una linea OK/FALLA por paso; codigo 0 si todo pasa. La contrasena nunca se imprime.
"""
import html
import http.cookiejar
import json
import re
import ssl
import sys
import time
import urllib.parse
import urllib.request

url, usuario, archivo = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3]
ctx = ssl.create_default_context()
if "--inseguro" in sys.argv:
    ctx.check_hostname, ctx.verify_mode = False, ssl.CERT_NONE
jar = http.cookiejar.CookieJar()
web = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar), urllib.request.HTTPSHandler(context=ctx))
fallos = 0


def paso(nombre, ok, extra=""):
    global fallos
    print(("OK    " if ok else "FALLA ") + nombre + (f" ({extra})" if extra else ""))
    fallos += 0 if ok else 1
    return ok


def pedir(u, datos=None):
    cuerpo = urllib.parse.urlencode(datos).encode() if datos is not None else None
    try:
        with web.open(u, cuerpo, timeout=20) as r:
            return r.status, r.geturl(), r.read().decode(errors="replace")
    except urllib.error.HTTPError as e:
        return e.code, e.geturl(), e.read().decode(errors="replace")


s, _, cuerpo = pedir(f"{url}/salud")
paso("salud del portal y de la base", s == 200 and '"base_de_datos":"ok"' in cuerpo.replace(" ", ""))
s, _, cuerpo = pedir(f"{url}/lote/COA-2026-001")
paso("consulta publica del lote COA-2026-001 sin sesion", s == 200 and "Finca La Joya" in cuerpo)
s, _, _ = pedir(f"{url}/panel")
s, final, cuerpo = pedir(f"{url}/entrar")
paso("el portal redirige a Keycloak", "/realms/litoralcafe/" in final and "kc-form-login" in cuerpo, urllib.parse.urlsplit(final).netloc)
m = re.search(r'<form[^>]*id="kc-form-login"[^>]*action="([^"]+)"', cuerpo)
if not m:
    paso("formulario de inicio de sesion de Keycloak", False)
    sys.exit(1)
with open(archivo) as f:
    clave = f.read().strip()
s, final, cuerpo = pedir(html.unescape(m.group(1)), {"username": usuario, "password": clave, "credentialId": ""})
del clave
paso(f"{usuario} entra por SSO y vuelve al panel", s == 200 and final.startswith(url) and usuario in cuerpo, urllib.parse.urlsplit(final).path)
paso("el panel muestra grupos del directorio", "planta-" in cuerpo or "ti" in cuerpo)
csrf = re.search(r'name="csrf" value="([^"]+)"', cuerpo)
marca = f"prueba automatica {time.strftime('%Y%m%d-%H%M%S')}"
if paso("el usuario tiene permiso de escritura", csrf is not None):
    s, final, cuerpo = pedir(f"{url}/lotes/COA-2026-001/eventos",
                             {"csrf": csrf.group(1), "etapa": "catacion", "detalle": marca})
    paso("registra un evento en COA-2026-001", s == 200 and marca in cuerpo)
    s, _, cuerpo = pedir(f"{url}/api/lotes/COA-2026-001")
    d = json.loads(cuerpo)
    paso("la API publica muestra el evento y su responsable",
         any(e["detalle"] == marca and e["responsable"] == usuario for e in d["eventos"]))
s, _, _ = pedir(f"{url}/lotes/COA-2026-001/eventos", {"csrf": "falso", "etapa": "catacion", "detalle": "x"})
paso("rechaza un formulario con CSRF falso", s == 400, str(s))
s, final, _ = pedir(f"{url}/salir")
s, _, _ = pedir(f"{url}/lotes", {"csrf": "", "codigo": "COA-2026-999"})
paso("tras /salir ya no puede escribir", s == 401, str(s))
print(f"fallos={fallos}")
sys.exit(1 if fallos else 0)
