#!/usr/bin/env python3
"""Prueba de carga escalonada contra el portal de trazabilidad (U2). Solo biblioteca estandar.

Uso: carga.py <url_portal> [--inseguro] [--niveles 1,2,4,8,16,32] [--segundos 20]
Mezcla de peticiones (lo que hace el importador): 70 % ficha HTML de un lote, 20 % API JSON, 10 % /salud.
Cada nivel mantiene N usuarios concurrentes sin pausa durante S segundos.
Salida: una linea JSON por nivel en stdout (la grafica e informe los genera carga.sh).
"""
import json
import random
import ssl
import statistics
import sys
import threading
import time
import urllib.request

args = sys.argv[1:]
url = args[0].rstrip("/")
niveles = [1, 2, 4, 8, 16, 32]
segundos = 20
if "--niveles" in args:
    niveles = [int(x) for x in args[args.index("--niveles") + 1].split(",")]
if "--segundos" in args:
    segundos = int(args[args.index("--segundos") + 1])
ctx = ssl.create_default_context()
if "--inseguro" in args:
    ctx.check_hostname, ctx.verify_mode = False, ssl.CERT_NONE
LOTES = ["COA-2026-001", "HUA-2026-014", "COR-2026-007"]


def ruta():
    r = random.random()
    lote = random.choice(LOTES)
    if r < 0.7:
        return f"/lote/{lote}"
    if r < 0.9:
        return f"/api/lotes/{lote}"
    return "/salud"


def usuario(fin, tiempos, errores, candado):
    while time.monotonic() < fin:
        t0 = time.monotonic()
        ok = False
        try:
            with urllib.request.urlopen(url + ruta(), timeout=10, context=ctx) as r:
                r.read()
                ok = r.status == 200
        except Exception:
            ok = False
        dt = (time.monotonic() - t0) * 1000
        with candado:
            (tiempos if ok else errores).append(dt)


def percentil(datos, p):
    if not datos:
        return None
    datos = sorted(datos)
    return round(datos[min(len(datos) - 1, int(round(p / 100 * (len(datos) - 1))))], 1)


for n in niveles:
    tiempos, errores, candado = [], [], threading.Lock()
    inicio = time.time()
    fin = time.monotonic() + segundos
    hilos = [threading.Thread(target=usuario, args=(fin, tiempos, errores, candado)) for _ in range(n)]
    for h in hilos:
        h.start()
    for h in hilos:
        h.join()
    total = len(tiempos) + len(errores)
    print(json.dumps({
        "usuarios": n, "inicio": round(inicio), "segundos": segundos, "peticiones": total,
        "rps": round(total / segundos, 1), "errores_pct": round(100 * len(errores) / total, 2) if total else 100.0,
        "p50_ms": percentil(tiempos, 50), "p95_ms": percentil(tiempos, 95), "p99_ms": percentil(tiempos, 99),
        "media_ms": round(statistics.mean(tiempos), 1) if tiempos else None,
    }), flush=True)
    time.sleep(3)   # respiro entre niveles: separa los escalones en el monitoreo
