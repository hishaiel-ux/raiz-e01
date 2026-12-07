#!/usr/bin/env python3
"""Genera las graficas SVG y el informe de una prueba de carga (carga.sh). Solo biblioteca estandar.

Uso: informe_carga.py <directorio> <destino> <url>
Lee resultados.jsonl, recursos.csv y gatus.csv; escribe *.svg e informe.md.
Criterio de capacidad (SLO declarado): p95 <= 500 ms y errores < 1 %.
"""
import csv
import datetime
import json
import sys
from pathlib import Path

DIR, DESTINO, URL = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
SLO_P95, SLO_ERR = 500.0, 1.0
AZUL, TEXTO, TEXTO2, REJILLA, FONDO = "#257de0", "#191919", "#666666", "#e6e6e6", "#ffffff"

niveles = [json.loads(l) for l in (DIR / "resultados.jsonl").read_text().splitlines() if l.strip()]


def leer_csv(nombre):
    p = DIR / nombre
    if not p.exists():
        return []
    return [r for r in csv.reader(p.read_text().splitlines(), delimiter=";") if r]


def num(x):
    try:
        return float(x.rstrip("%"))
    except (ValueError, AttributeError):
        return None


def mib(x):   # "110.6MiB / 256MiB" -> 110.6
    v = x.split("/")[0].strip()
    for suf, f in (("GiB", 1024), ("MiB", 1), ("KiB", 1 / 1024), ("B", 1 / 1024 / 1024)):
        if v.endswith(suf):
            return float(v[: -len(suf)]) * f
    return None


def grafica(nombre, titulo, puntos, xl, yl, ref=None, escalones=None):
    """Linea de una sola serie (sin leyenda: la nombra el titulo). <title> en cada punto = tooltip."""
    W, H, ml, mr, mt, mb = 640, 300, 64, 24, 44, 48
    pw, ph = W - ml - mr, H - mt - mb
    if not puntos:
        return None
    xs, ys = [p[0] for p in puntos], [p[1] for p in puntos]
    x0, x1 = min(xs), max(xs)
    y1 = max(ys + ([ref[0]] if ref else [])) * 1.15 or 1
    X = lambda x: ml + (pw * (x - x0) / (x1 - x0) if x1 > x0 else pw / 2)
    Y = lambda y: mt + ph - ph * y / y1
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" font-family="system-ui,sans-serif" font-size="12">',
         f'<rect width="{W}" height="{H}" fill="{FONDO}"/>',
         f'<text x="{ml}" y="22" font-size="14" font-weight="600" fill="{TEXTO}">{titulo}</text>']
    for i in range(5):   # rejilla recesiva
        v = y1 * i / 4
        s.append(f'<line x1="{ml}" x2="{ml + pw}" y1="{Y(v):.1f}" y2="{Y(v):.1f}" stroke="{REJILLA}"/>')
        s.append(f'<text x="{ml - 8}" y="{Y(v) + 4:.1f}" text-anchor="end" fill="{TEXTO2}">{v:.0f}</text>')
    for x0e, x1e, etiqueta in escalones or []:   # bandas de cada nivel de carga (linea de tiempo)
        x0e, x1e = max(x0, x0e), min(x1, x1e)
        if x1e <= x0e:
            continue
        s.append(f'<rect x="{X(x0e):.1f}" y="{mt}" width="{max(1, X(x1e) - X(x0e)):.1f}" height="{ph}" fill="#f2f2f2"/>')
        s.append(f'<text x="{(X(x0e) + X(x1e)) / 2:.1f}" y="{mt + 12}" text-anchor="middle" fill="{TEXTO2}" font-size="10">{etiqueta}</text>')
    if ref:
        s.append(f'<line x1="{ml}" x2="{ml + pw}" y1="{Y(ref[0]):.1f}" y2="{Y(ref[0]):.1f}" stroke="{TEXTO2}" stroke-dasharray="4 4"/>')
        s.append(f'<text x="{ml + pw}" y="{Y(ref[0]) - 6:.1f}" text-anchor="end" fill="{TEXTO2}">{ref[1]}</text>')
    xt = sorted(set(xs)) if len(set(xs)) <= 8 else [x0 + (x1 - x0) * i / 5 for i in range(6)]
    for x in xt:
        etiqueta = f"{x:.0f}" if x1 - x0 < 1000 else f"{(x - x0):.0f}"
        s.append(f'<text x="{X(x):.1f}" y="{mt + ph + 18}" text-anchor="middle" fill="{TEXTO2}">{etiqueta}</text>')
    s.append(f'<text x="{ml + pw / 2}" y="{H - 8}" text-anchor="middle" fill="{TEXTO2}">{xl}</text>')
    s.append(f'<text transform="translate(14 {mt + ph / 2}) rotate(-90)" text-anchor="middle" fill="{TEXTO2}">{yl}</text>')
    s.append(f'<line x1="{ml}" x2="{ml + pw}" y1="{mt + ph}" y2="{mt + ph}" stroke="{TEXTO2}"/>')
    s.append(f'<polyline fill="none" stroke="{AZUL}" stroke-width="2" stroke-linejoin="round" points="'
             + " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y in puntos) + '"/>')
    if len(puntos) <= 12:
        for x, y in puntos:
            s.append(f'<circle cx="{X(x):.1f}" cy="{Y(y):.1f}" r="4" fill="{AZUL}" stroke="{FONDO}" stroke-width="2">'
                     f'<title>{xl}: {x:g} · {yl}: {y:g}</title></circle>')
    s.append("</svg>")
    (DIR / nombre).write_text("\n".join(s))
    return nombre


# ---------- capacidad ----------
ok = [n for n in niveles if n["p95_ms"] is not None and n["p95_ms"] <= SLO_P95 and n["errores_pct"] < SLO_ERR]
base = niveles[0] if niveles else None
umbral = max(ok, key=lambda n: n["rps"]) if ok else None
primero_fuera = next((n for n in niveles if n not in ok), None)

g1 = grafica("rendimiento.svg", "Peticiones por segundo segun usuarios concurrentes",
             [(n["usuarios"], n["rps"]) for n in niveles], "usuarios concurrentes", "peticiones/s")
g2 = grafica("latencia_p95.svg", "Latencia p95 segun usuarios concurrentes",
             [(n["usuarios"], n["p95_ms"]) for n in niveles if n["p95_ms"] is not None],
             "usuarios concurrentes", "p95 (ms)", ref=(SLO_P95, "SLO p95 500 ms"))

# ---------- recursos y monitoreo en el tiempo ----------
rec = leer_csv("recursos.csv")
t_ini = min([n["inicio"] for n in niveles]) if niveles else 0
escalones = [(n["inicio"] - t_ini, n["inicio"] - t_ini + n["segundos"], f'{n["usuarios"]}u') for n in niveles]
cpu_app = [(int(r[0]) - t_ini, num(r[2])) for r in rec if len(r) >= 4 and r[1] == "raiz-portal-app-1" and num(r[2]) is not None]
mem_app = [(int(r[0]) - t_ini, mib(r[3])) for r in rec if len(r) >= 4 and r[1] == "raiz-portal-app-1" and mib(r[3]) is not None]
cpu_db = [(int(r[0]) - t_ini, num(r[2])) for r in rec if len(r) >= 4 and r[1] == "raiz-portal-db-1" and num(r[2]) is not None]
carga = [(int(r[0]) - t_ini, num(r[2])) for r in rec if len(r) >= 3 and r[1] == "carga1m" and num(r[2]) is not None]
gat = []
if (DIR / "gatus.json").exists() and (DIR / "ventana.txt").exists():
    v0, v1 = (int(x) for x in (DIR / "ventana.txt").read_text().split())
    for r in json.loads((DIR / "gatus.json").read_text() or "{}").get("results", []):
        ts = int(datetime.datetime.fromisoformat(r["timestamp"].replace("Z", "+00:00")).timestamp())
        if v0 - 60 <= ts <= v1 + 60:
            gat.append((ts - t_ini, round(r["duration"] / 1e6, 1)))
    gat.sort()
g3 = grafica("cpu_app.svg", "CPU del contenedor del portal (app) durante la prueba", cpu_app,
             "segundos desde el inicio", "CPU %", escalones=escalones)
g4 = grafica("cpu_db.svg", "CPU de PostgreSQL (db) durante la prueba", cpu_db,
             "segundos desde el inicio", "CPU %", escalones=escalones)
g5 = grafica("gatus.svg", "Tiempo de respuesta que midio el monitoreo (Gatus)", gat,
             "segundos desde el inicio", "ms", escalones=escalones)

# ---------- informe ----------
fila = lambda n: (f'| {n["usuarios"]} | {n["peticiones"]} | {n["rps"]} | {n["p50_ms"]} | {n["p95_ms"]} | '
                  f'{n["p99_ms"]} | {n["errores_pct"]} | {"si" if n in ok else "no"} |')
md = [f"# Prueba de carga del portal: {DESTINO}", "",
      f"- Destino: `{URL}` · generador: hq-xal-ctl01 (`pruebas/carga.py`, solo biblioteca estandar).",
      f"- Mezcla: 70 % ficha HTML de lote, 20 % API JSON, 10 % `/salud`; usuarios sin pausa, {niveles[0]['segundos'] if niveles else '?'} s por nivel.",
      f"- SLO declarado: p95 <= {SLO_P95:.0f} ms y errores < {SLO_ERR:.0f} %.", "",
      "## Resultados (tabla de datos de las graficas)", "",
      "| Usuarios | Peticiones | Pet/s | p50 ms | p95 ms | p99 ms | Errores % | Cumple SLO |",
      "|---|---|---|---|---|---|---|---|", *[fila(n) for n in niveles], "",
      "## Linea base y umbral de capacidad", ""]
if base:
    md.append(f"- **Linea base** (1 usuario): {base['rps']} pet/s, p95 {base['p95_ms']} ms.")
if umbral:
    md.append(f"- **Umbral de capacidad**: {umbral['rps']} pet/s con {umbral['usuarios']} usuarios concurrentes "
              f"(p95 {umbral['p95_ms']} ms), el maximo que cumple el SLO.")
if primero_fuera:
    md.append(f"- **Primer nivel fuera del SLO**: {primero_fuera['usuarios']} usuarios "
              f"(p95 {primero_fuera['p95_ms']} ms, errores {primero_fuera['errores_pct']} %).")
else:
    md.append("- Ningun nivel salio del SLO: la capacidad real esta por encima del mayor nivel probado.")
sat = next((b for a, b in zip(niveles, niveles[1:]) if b["rps"] < a["rps"] * 1.10), None)
if sat:
    md.append(f"- **Saturacion**: desde {sat['usuarios']} usuarios las peticiones por segundo crecen menos de 10 % "
              f"(~{max(n['rps'] for n in niveles):.0f} pet/s de techo); a partir de ahi mas usuarios solo alargan "
              f"la espera (la latencia crece casi en proporcion: ley de Little).")
if cpu_app:
    md.append(f"- CPU maxima del contenedor app: {max(v for _, v in cpu_app):.0f} % "
              f"(100 % = un nucleo); PostgreSQL: {max((v for _, v in cpu_db), default=0):.0f} %.")
if mem_app:
    md.append(f"- Memoria maxima del contenedor app: {max(v for _, v in mem_app):.0f} MiB.")
if carga:
    md.append(f"- Carga media (1 min) maxima del servidor: {max(v for _, v in carga):.2f}.")
if gat:
    md.append(f"- Monitoreo: Gatus midio el portal entre {min(v for _, v in gat):.0f} y {max(v for _, v in gat):.0f} ms "
              f"durante la ventana de la prueba ({len(gat)} comprobaciones).")
md += ["", "## Graficas", ""]
for g in (g1, g2, g3, g4, g5):
    if g:
        md.append(f"![{g}]({g})")
md += ["", "Datos crudos: `resultados.jsonl`, `recursos.csv` (docker stats ~cada 3 s), `gatus.json` (API de Gatus).", ""]
(DIR / "informe.md").write_text("\n".join(md))
