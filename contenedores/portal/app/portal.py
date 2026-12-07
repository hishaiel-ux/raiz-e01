"""Portal de trazabilidad de lotes (U7) de Grupo Litoral Cafe.

- Consulta publica por codigo de lote (lo usa el importador; sin inicio de sesion).
- Alta de lotes y eventos solo con inicio de sesion unico (Keycloak, realm litoralcafe, cliente
  portal-trazabilidad) y pertenencia a un grupo con permiso de escritura.
- Keycloak no se publica en Internet: el navegador del personal llega por la red del laboratorio
  o la VPN, y el portal valida el id_token con las llaves del realm a traves del tunel WireGuard.
Configuracion por variables de entorno (ver compose.yaml); los secretos nunca van en Git.
"""
import hashlib
import base64
import os
import secrets
import time
from contextlib import contextmanager

import jwt
import psycopg
import requests
from flask import Flask, abort, jsonify, redirect, render_template_string, request, session, url_for
from psycopg_pool import ConnectionPool

DB_URL = os.environ["DATABASE_URL"]
KC_URL = os.environ.get("KC_URL", "http://10.10.1.11:8080").rstrip("/")
REALM = os.environ.get("KC_REALM", "litoralcafe")
CLIENT_ID = os.environ.get("OIDC_CLIENT_ID", "portal-trazabilidad")
CLIENT_SECRET = os.environ.get("OIDC_CLIENT_SECRET", "")
PORTAL_URL = os.environ.get("PORTAL_URL", "").rstrip("/")
GRUPOS_ESCRITURA = {"ti", "calidad-exportacion", "planta-coatepec", "planta-huatusco", "planta-cordoba"}
ETAPAS = ["cosecha", "beneficio", "secado", "catacion", "tostado", "empaque", "embarque"]
ISSUER = f"{KC_URL}/realms/{REALM}"
OIDC = f"{ISSUER}/protocol/openid-connect"

app = Flask(__name__)
app.secret_key = os.environ["SECRET_KEY"]
app.config.update(SESSION_COOKIE_HTTPONLY=True, SESSION_COOKIE_SAMESITE="Lax",
                  SESSION_COOKIE_SECURE=PORTAL_URL.startswith("https://"))
pool = ConnectionPool(DB_URL, min_size=1, max_size=int(os.environ.get("DB_POOL", "8")), open=False)
_jwks = None


@contextmanager
def db():
    with pool.connection() as c, c.cursor(row_factory=psycopg.rows.dict_row) as cur:
        yield cur


ESQUEMA = """
CREATE TABLE IF NOT EXISTS lotes (
  codigo      text PRIMARY KEY CHECK (codigo ~ '^[A-Z]{3}-[0-9]{4}-[0-9]{3}$'),
  finca       text NOT NULL,
  sede        text NOT NULL,
  variedad    text NOT NULL,
  proceso     text NOT NULL,
  peso_kg     numeric(10,1) NOT NULL CHECK (peso_kg > 0),
  creado_por  text NOT NULL,
  creado      timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS eventos (
  id          bigserial PRIMARY KEY,
  lote        text NOT NULL REFERENCES lotes(codigo) ON DELETE CASCADE,
  etapa       text NOT NULL,
  detalle     text NOT NULL DEFAULT '',
  responsable text NOT NULL,
  fecha       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS eventos_lote ON eventos (lote, fecha);
"""
SEMILLA = [
    ("COA-2026-001", "Finca La Joya, Coatepec", "coatepec", "Typica", "lavado", 1200.0,
     [("cosecha", "Cereza madura, 21 grados Brix"), ("beneficio", "Despulpado y fermentacion 36 h"),
      ("secado", "Patio, 12 dias, 11 % de humedad"), ("catacion", "SCA 85.5 (calidad-exportacion)")]),
    ("HUA-2026-014", "Cooperativa Totutla, Huatusco", "huatusco", "Bourbon", "honey", 860.0,
     [("cosecha", "Seleccion manual"), ("beneficio", "Honey amarillo")]),
    ("COR-2026-007", "Finca El Mirador, Cordoba", "cordoba", "Garnica", "natural", 640.0,
     [("cosecha", "Cereza en camas africanas")]),
]


def iniciar_bd():
    for intento in range(30):          # la base puede tardar en aceptar conexiones al arrancar
        try:
            pool.open(wait=True, timeout=5)
            break
        except Exception:
            time.sleep(2)
    with db() as cur:
        cur.execute("SELECT pg_advisory_lock(4242)")   # varios workers de gunicorn arrancan a la vez
        cur.execute(ESQUEMA)
        cur.execute("SELECT count(*) AS n FROM lotes")
        if cur.fetchone()["n"] == 0:
            for cod, finca, sede, var, proc, peso, evs in SEMILLA:
                cur.execute("INSERT INTO lotes (codigo, finca, sede, variedad, proceso, peso_kg, creado_por) "
                            "VALUES (%s,%s,%s,%s,%s,%s,'semilla')", (cod, finca, sede, var, proc, peso))
                for etapa, det in evs:
                    cur.execute("INSERT INTO eventos (lote, etapa, detalle, responsable) VALUES (%s,%s,%s,'semilla')",
                                (cod, etapa, det))
        cur.execute("SELECT pg_advisory_unlock(4242)")


# ------------------------------------------------------------------ vistas
BASE = """<!doctype html><html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Trazabilidad · Litoral Cafe</title>
<style>
body{font-family:system-ui,sans-serif;max-width:56rem;margin:0 auto;padding:1rem 1.25rem;color:#2b2118;background:#fbf8f4}
header{display:flex;justify-content:space-between;align-items:center;border-bottom:2px solid #6f4e37;margin-bottom:1rem}
h1{font-size:1.3rem;color:#6f4e37}a{color:#6f4e37}table{border-collapse:collapse;width:100%}
td,th{border-bottom:1px solid #e4d9cc;padding:.4rem;text-align:left}input,select{padding:.35rem;margin:.15rem 0}
.aviso{background:#fff3cd;padding:.5rem;border-radius:4px}.ok{background:#e3f4e1;padding:.5rem;border-radius:4px}
ol.linea{border-left:3px solid #6f4e37;padding-left:1.2rem}ol.linea li{margin:.5rem 0}small{color:#7a6a5a}
</style></head><body><header><h1><a href="/" style="text-decoration:none">Trazabilidad de lotes · Grupo Litoral Cafe</a></h1>
<nav>{% if usuario %}{{ usuario }} · <a href="/panel">Panel</a> · <a href="/salir">Salir</a>
{% else %}<a href="/entrar">Personal: iniciar sesion</a>{% endif %}</nav></header>
{% with m = get_flashed_messages() %}{% for x in m %}<p class="ok">{{ x }}</p>{% endfor %}{% endwith %}
{{ cuerpo|safe }}<hr><small>Servido por {{ host }} · datos en PostgreSQL</small></body></html>"""

INICIO = """<p>Consulte el historial de un lote con el codigo impreso en el saco o en el certificado de embarque.</p>
<form action="/buscar"><input name="codigo" placeholder="COA-2026-001" pattern="[A-Za-z]{3}-[0-9]{4}-[0-9]{3}" required>
<button>Consultar</button></form>{% if error %}<p class="aviso">{{ error }}</p>{% endif %}"""

LOTE = """<h2>Lote {{ l.codigo }}</h2><table>
<tr><th>Finca</th><td>{{ l.finca }}</td></tr><tr><th>Sede</th><td>{{ l.sede }}</td></tr>
<tr><th>Variedad</th><td>{{ l.variedad }}</td></tr><tr><th>Proceso</th><td>{{ l.proceso }}</td></tr>
<tr><th>Peso</th><td>{{ l.peso_kg }} kg</td></tr></table><h3>Historial</h3><ol class="linea">
{% for e in eventos %}<li><b>{{ e.etapa }}</b> · {{ e.fecha.strftime('%Y-%m-%d %H:%M') }} UTC<br>{{ e.detalle }} <small>({{ e.responsable }})</small></li>
{% else %}<li>Sin eventos</li>{% endfor %}</ol>
{% if puede %}<form method="post" action="/lotes/{{ l.codigo }}/eventos"><input type="hidden" name="csrf" value="{{ csrf }}">
<select name="etapa">{% for x in etapas %}<option>{{ x }}</option>{% endfor %}</select>
<input name="detalle" placeholder="Detalle" maxlength="300" size="40"><button>Registrar evento</button></form>{% endif %}
<p><a href="/api/lotes/{{ l.codigo }}">JSON</a></p>"""

PANEL = """<h2>Panel</h2><p>Grupos: {{ grupos|join(', ') or 'ninguno' }}.
{% if not puede %}<span class="aviso">Solo lectura: tu cuenta no esta en un grupo con permiso de escritura.</span>{% endif %}</p>
<table><tr><th>Codigo</th><th>Sede</th><th>Variedad</th><th>Eventos</th><th>Ultima etapa</th></tr>
{% for l in lotes %}<tr><td><a href="/lote/{{ l.codigo }}">{{ l.codigo }}</a></td><td>{{ l.sede }}</td><td>{{ l.variedad }}</td>
<td>{{ l.n }}</td><td>{{ l.ultima or '' }}</td></tr>{% endfor %}</table>
{% if puede %}<h3>Nuevo lote</h3><form method="post" action="/lotes"><input type="hidden" name="csrf" value="{{ csrf }}">
<input name="codigo" placeholder="COA-2026-002" pattern="[A-Z]{3}-[0-9]{4}-[0-9]{3}" required>
<input name="finca" placeholder="Finca" required><select name="sede"><option>coatepec</option><option>huatusco</option><option>cordoba</option></select>
<input name="variedad" placeholder="Variedad" required><select name="proceso"><option>lavado</option><option>honey</option><option>natural</option></select>
<input name="peso_kg" type="number" step="0.1" min="0.1" placeholder="kg" required><button>Crear</button></form>{% endif %}"""


def pagina(cuerpo, **ctx):
    ctx.setdefault("csrf", session.get("csrf", ""))
    return render_template_string(BASE, cuerpo=render_template_string(cuerpo, **ctx),
                                  usuario=session.get("usuario"), host=os.uname().nodename)


def puede_escribir():
    return bool(GRUPOS_ESCRITURA & set(session.get("grupos", [])))


def exigir_escritura():
    if "usuario" not in session:
        abort(401)
    if not puede_escribir():
        abort(403)
    if request.form.get("csrf") != session.get("csrf"):
        abort(400)


def lote_y_eventos(codigo):
    with db() as cur:
        cur.execute("SELECT * FROM lotes WHERE codigo=%s", (codigo,))
        lote = cur.fetchone()
        if not lote:
            return None, []
        cur.execute("SELECT etapa, detalle, responsable, fecha FROM eventos WHERE lote=%s ORDER BY fecha, id", (codigo,))
        return lote, cur.fetchall()


@app.get("/")
def inicio():
    return pagina(INICIO, error=request.args.get("error"))


@app.get("/buscar")
def buscar():
    return redirect(url_for("ver_lote", codigo=request.args.get("codigo", "").strip().upper()))


@app.get("/lote/<codigo>")
def ver_lote(codigo):
    lote, eventos = lote_y_eventos(codigo.upper())
    if not lote:
        return redirect(url_for("inicio", error=f"No existe el lote {codigo}"))
    return pagina(LOTE, l=lote, eventos=eventos, puede=puede_escribir(), etapas=ETAPAS)


@app.get("/api/lotes/<codigo>")
def api_lote(codigo):
    lote, eventos = lote_y_eventos(codigo.upper())
    if not lote:
        return jsonify(error="no existe"), 404
    lote["peso_kg"] = float(lote["peso_kg"])
    return jsonify(lote=lote, eventos=eventos)


@app.get("/salud")
def salud():
    try:
        with db() as cur:
            cur.execute("SELECT count(*) AS n FROM lotes")
            n = cur.fetchone()["n"]
        return jsonify(estado="ok", base_de_datos="ok", lotes=n, sso=bool(CLIENT_SECRET))
    except Exception as e:  # el monitoreo (Gatus) solo mira el codigo HTTP
        return jsonify(estado="error", detalle=type(e).__name__), 503


@app.get("/panel")
def panel():
    if "usuario" not in session:
        return redirect(url_for("entrar"))
    with db() as cur:
        cur.execute("""SELECT l.codigo, l.sede, l.variedad, count(e.id) AS n,
                       (SELECT etapa FROM eventos WHERE lote=l.codigo ORDER BY fecha DESC, id DESC LIMIT 1) AS ultima
                       FROM lotes l LEFT JOIN eventos e ON e.lote=l.codigo GROUP BY l.codigo ORDER BY l.creado DESC""")
        lotes = cur.fetchall()
    return pagina(PANEL, lotes=lotes, grupos=session.get("grupos", []), puede=puede_escribir())


@app.post("/lotes")
def crear_lote():
    exigir_escritura()
    f = request.form
    try:
        with db() as cur:
            cur.execute("INSERT INTO lotes (codigo, finca, sede, variedad, proceso, peso_kg, creado_por) "
                        "VALUES (%s,%s,%s,%s,%s,%s,%s)",
                        (f["codigo"].upper(), f["finca"][:120], f["sede"], f["variedad"][:60], f["proceso"],
                         float(f["peso_kg"]), session["usuario"]))
    except (psycopg.errors.UniqueViolation, psycopg.errors.CheckViolation, ValueError):
        abort(400)
    return redirect(url_for("ver_lote", codigo=f["codigo"].upper()))


@app.post("/lotes/<codigo>/eventos")
def crear_evento(codigo):
    exigir_escritura()
    etapa = request.form.get("etapa", "")
    if etapa not in ETAPAS:
        abort(400)
    try:
        with db() as cur:
            cur.execute("INSERT INTO eventos (lote, etapa, detalle, responsable) VALUES (%s,%s,%s,%s)",
                        (codigo.upper(), etapa, request.form.get("detalle", "")[:300], session["usuario"]))
    except psycopg.errors.ForeignKeyViolation:
        abort(404)
    return redirect(url_for("ver_lote", codigo=codigo.upper()))


# ------------------------------------------------------------------ OIDC (codigo + PKCE + nonce)
def callback_url():
    return f"{PORTAL_URL}/callback" if PORTAL_URL else url_for("callback", _external=True)


@app.get("/entrar")
def entrar():
    if not CLIENT_SECRET:
        return pagina("<p class='aviso'>Inicio de sesion no configurado todavia (falta el secreto OIDC).</p>"), 503
    verificador = secrets.token_urlsafe(48)
    session.update(state=secrets.token_urlsafe(16), nonce=secrets.token_urlsafe(16), pkce=verificador)
    reto = base64.urlsafe_b64encode(hashlib.sha256(verificador.encode()).digest()).rstrip(b"=").decode()
    return redirect(requests.Request("GET", f"{OIDC}/auth", params={
        "client_id": CLIENT_ID, "response_type": "code", "scope": "openid profile email",
        "redirect_uri": callback_url(), "state": session["state"], "nonce": session["nonce"],
        "code_challenge": reto, "code_challenge_method": "S256"}).prepare().url)


def llaves():
    global _jwks
    if _jwks is None:
        _jwks = jwt.PyJWKClient(f"{OIDC}/certs", cache_keys=True, timeout=10)
    return _jwks


@app.get("/callback")
def callback():
    if request.args.get("state") != session.pop("state", None) or "code" not in request.args:
        abort(400)
    r = requests.post(f"{OIDC}/token", timeout=15, data={
        "grant_type": "authorization_code", "code": request.args["code"], "redirect_uri": callback_url(),
        "client_id": CLIENT_ID, "client_secret": CLIENT_SECRET, "code_verifier": session.pop("pkce", "")})
    if r.status_code != 200:
        abort(502)
    idt = r.json()["id_token"]
    datos = jwt.decode(idt, llaves().get_signing_key_from_jwt(idt).key, algorithms=["RS256"],
                       audience=CLIENT_ID, issuer=ISSUER)
    if datos.get("nonce") != session.pop("nonce", None):
        abort(400)
    session.clear()
    session.update(usuario=datos.get("preferred_username", datos["sub"]), grupos=datos.get("groups", []),
                   id_token=idt, csrf=secrets.token_urlsafe(24))
    return redirect(url_for("panel"))


@app.get("/salir")
def salir():
    idt = session.get("id_token")
    session.clear()
    if not idt:
        return redirect(url_for("inicio"))
    return redirect(requests.Request("GET", f"{OIDC}/logout", params={
        "id_token_hint": idt, "post_logout_redirect_uri": f"{PORTAL_URL or request.host_url.rstrip('/')}/"}).prepare().url)


with app.app_context():
    iniciar_bd()
