"""Portal de trazabilidad de lotes - Grupo Litoral Café (proyecto RAÍZ).

Configuración solo por variables de entorno (ver .env.example).
Rutas:
  GET  /health              salud (200 si la BD responde, 503 si no) -> monitoreo
  GET  /                    lista de lotes + formulario de captura
  POST /lotes               captura desde el formulario
  POST /api/lotes           captura JSON
  GET  /api/lotes           lista JSON (?limit=50)
  GET  /api/lotes/<codigo>  consulta de un lote
  /login /callback /logout  SSO OIDC (solo si OIDC_ENABLED=true)
"""
import os
import time
from datetime import date

import psycopg
from flask import (Flask, abort, flash, jsonify, redirect, render_template,
                   request, session, url_for)
from psycopg.rows import dict_row

PLANTAS = ["xalapa", "coatepec", "huatusco", "cordoba"]
FECHAS = ["fecha_recepcion", "fecha_beneficio", "fecha_secado", "fecha_trilla"]

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "cambiame-en-.env")

DB_DSN = (
    f"host={os.environ.get('DB_HOST', 'db')} "
    f"port={os.environ.get('DB_PORT', '5432')} "
    f"dbname={os.environ.get('DB_NAME', 'trazabilidad')} "
    f"user={os.environ.get('DB_USER', 'portal')} "
    f"password={os.environ.get('DB_PASSWORD', '')} "
    "connect_timeout=3"
)

OIDC_ENABLED = os.environ.get("OIDC_ENABLED", "false").lower() == "true"

SCHEMA = """
CREATE SEQUENCE IF NOT EXISTS lote_seq;
CREATE TABLE IF NOT EXISTS lotes (
    id               SERIAL PRIMARY KEY,
    codigo           TEXT UNIQUE NOT NULL,
    planta_origen    TEXT NOT NULL CHECK (planta_origen IN ('xalapa','coatepec','huatusco','cordoba')),
    fecha_recepcion  DATE NOT NULL,
    fecha_beneficio  DATE,
    fecha_secado     DATE,
    fecha_trilla     DATE,
    puntaje_cata     NUMERIC(4,1) CHECK (puntaje_cata BETWEEN 0 AND 100),
    notas_cata       TEXT,
    humedad_pct      NUMERIC(4,1) NOT NULL CHECK (humedad_pct BETWEEN 0 AND 100),
    responsable      TEXT NOT NULL,
    creado_en        TIMESTAMPTZ NOT NULL DEFAULT now()
);
"""


def conectar():
    return psycopg.connect(DB_DSN, row_factory=dict_row)


def iniciar_bd(intentos=30):
    """Crea el esquema; reintenta mientras Postgres arranca."""
    for i in range(intentos):
        try:
            with conectar() as con:
                # candado: evita que dos workers creen el esquema a la vez
                con.execute("SELECT pg_advisory_xact_lock(748201)")
                con.execute(SCHEMA)
            return
        except psycopg.OperationalError:
            time.sleep(2)
    raise RuntimeError("No se pudo conectar a la base de datos")


# ---------------------------------------------------------------- OIDC
oauth = None
if OIDC_ENABLED:
    from authlib.integrations.flask_client import OAuth

    oauth = OAuth(app)
    oauth.register(
        name="keycloak",
        client_id=os.environ["OIDC_CLIENT_ID"],
        client_secret=os.environ["OIDC_CLIENT_SECRET"],
        server_metadata_url=os.environ["OIDC_DISCOVERY_URL"],
        client_kwargs={"scope": "openid profile email"},
    )


def usuario_actual():
    return session.get("usuario")


def requiere_login(f):
    from functools import wraps

    @wraps(f)
    def interior(*a, **kw):
        if OIDC_ENABLED and not usuario_actual():
            if request.path.startswith("/api/"):
                return jsonify(error="autenticación requerida"), 401
            return redirect(url_for("login"))
        return f(*a, **kw)

    return interior


@app.get("/login")
def login():
    if not OIDC_ENABLED:
        return redirect(url_for("index"))
    redirect_uri = os.environ.get("OIDC_REDIRECT_URI") or url_for("callback", _external=True)
    return oauth.keycloak.authorize_redirect(redirect_uri)


@app.get("/callback")
def callback():
    if not OIDC_ENABLED:
        abort(404)
    token = oauth.keycloak.authorize_access_token()
    info = token.get("userinfo") or {}
    session["usuario"] = info.get("preferred_username") or info.get("sub")
    session["grupos"] = info.get("groups", [])
    return redirect(url_for("index"))


@app.get("/logout")
def logout():
    session.clear()
    return redirect(url_for("index"))


# ---------------------------------------------------------- validación
def validar(d):
    """Devuelve (datos_limpios, errores)."""
    errores, out = [], {}
    planta = (d.get("planta_origen") or "").strip().lower()
    if planta not in PLANTAS:
        errores.append(f"planta_origen debe ser una de {PLANTAS}")
    out["planta_origen"] = planta

    for campo in FECHAS:
        v = (d.get(campo) or "").strip() or None
        if v:
            try:
                date.fromisoformat(v)
            except ValueError:
                errores.append(f"{campo} debe tener formato AAAA-MM-DD")
        elif campo == "fecha_recepcion":
            errores.append("fecha_recepcion es obligatoria")
        out[campo] = v

    def numero(campo, obligatorio):
        v = d.get(campo)
        if v in (None, ""):
            if obligatorio:
                errores.append(f"{campo} es obligatorio")
            return None
        try:
            n = float(v)
        except (TypeError, ValueError):
            errores.append(f"{campo} debe ser numérico")
            return None
        if not 0 <= n <= 100:
            errores.append(f"{campo} debe estar entre 0 y 100")
        return n

    out["humedad_pct"] = numero("humedad_pct", True)
    out["puntaje_cata"] = numero("puntaje_cata", False)
    out["notas_cata"] = (d.get("notas_cata") or "").strip() or None

    resp = (d.get("responsable") or "").strip() or usuario_actual() or ""
    if not resp:
        errores.append("responsable es obligatorio")
    out["responsable"] = resp
    return out, errores


def insertar(datos):
    with conectar() as con:
        n = con.execute("SELECT nextval('lote_seq') AS n").fetchone()["n"]
        datos["codigo"] = f"LOT-{date.today().year}-{n:05d}"
        con.execute(
            """INSERT INTO lotes (codigo, planta_origen, fecha_recepcion, fecha_beneficio,
                   fecha_secado, fecha_trilla, puntaje_cata, notas_cata, humedad_pct, responsable)
               VALUES (%(codigo)s, %(planta_origen)s, %(fecha_recepcion)s, %(fecha_beneficio)s,
                   %(fecha_secado)s, %(fecha_trilla)s, %(puntaje_cata)s, %(notas_cata)s,
                   %(humedad_pct)s, %(responsable)s)""",
            datos,
        )
    return datos["codigo"]


def serializar(fila):
    return {k: (v.isoformat() if hasattr(v, "isoformat") else
                (float(v) if k in ("humedad_pct", "puntaje_cata") and v is not None else v))
            for k, v in fila.items()}


# --------------------------------------------------------------- rutas
@app.get("/health")
def health():
    try:
        with conectar() as con:
            con.execute("SELECT 1")
        return jsonify(status="ok", db="ok")
    except Exception:
        return jsonify(status="error", db="down"), 503


@app.get("/")
def index():
    with conectar() as con:
        lotes = con.execute("SELECT * FROM lotes ORDER BY id DESC LIMIT 50").fetchall()
    return render_template("index.html", lotes=lotes, plantas=PLANTAS,
                           usuario=usuario_actual(), oidc=OIDC_ENABLED,
                           hoy=date.today().isoformat())


@app.post("/lotes")
@requiere_login
def crear_form():
    datos, errores = validar(request.form)
    if errores:
        for e in errores:
            flash(e)
        return redirect(url_for("index"))
    flash(f"Lote registrado: {insertar(datos)}")
    return redirect(url_for("index"))


@app.post("/api/lotes")
@requiere_login
def crear_api():
    datos, errores = validar(request.get_json(silent=True) or {})
    if errores:
        return jsonify(errores=errores), 400
    return jsonify(codigo=insertar(datos)), 201


@app.get("/api/lotes")
def listar_api():
    limite = min(max(request.args.get("limit", 50, type=int), 1), 500)
    with conectar() as con:
        filas = con.execute("SELECT * FROM lotes ORDER BY id DESC LIMIT %s", (limite,)).fetchall()
    return jsonify([serializar(f) for f in filas])


@app.get("/api/lotes/<codigo>")
def consultar_api(codigo):
    with conectar() as con:
        fila = con.execute("SELECT * FROM lotes WHERE codigo = %s", (codigo,)).fetchone()
    if not fila:
        return jsonify(error="lote no encontrado"), 404
    return jsonify(serializar(fila))


iniciar_bd() if os.environ.get("SKIP_DB_INIT") != "1" else None
