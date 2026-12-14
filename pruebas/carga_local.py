"""Prueba de carga escalonada contra el portal. Un comando: genera CSV, gráficas y el umbral de capacidad.

  python carga_local.py --url http://localhost:8000 --pasos 5,10,20,40,80 --duracion 20

Por cada paso (usuarios virtuales concurrentes) mezcla 80 % lecturas (GET /api/lotes/<codigo> y lista) y
20 % escrituras (POST /api/lotes). El primer paso (el más bajo) es la línea base.
Umbral de capacidad = mayor número de usuarios con p95 <= --p95-max ms y errores <= --err-max %.
Salida en --salida (por defecto docs/evidencias/carga/<fecha>/): pasos.csv, latencia.png, rendimiento.png, resumen.json
"""
import argparse
import asyncio
import csv
import json
import random
import statistics
import time
from datetime import datetime
from pathlib import Path

import httpx

PLANTAS = ["xalapa", "coatepec", "huatusco", "cordoba"]


def lote():
    return {"planta_origen": random.choice(PLANTAS), "fecha_recepcion": "2026-11-20",
            "humedad_pct": round(random.uniform(9.5, 12.5), 1),
            "puntaje_cata": round(random.uniform(78, 90), 1), "responsable": "prueba-carga"}


async def usuario(cli, base, codigos, fin, lat, errs):
    while time.perf_counter() < fin:
        r = random.random()
        t0 = time.perf_counter()
        try:
            if r < 0.2:
                resp = await cli.post(f"{base}/api/lotes", json=lote())
                if resp.status_code == 201:
                    codigos.append(resp.json()["codigo"])
            elif r < 0.6 and codigos:
                resp = await cli.get(f"{base}/api/lotes/{random.choice(codigos)}")
            else:
                resp = await cli.get(f"{base}/api/lotes?limit=20")
            ok = resp.status_code < 400
        except httpx.HTTPError:
            ok = False
        lat.append((time.perf_counter() - t0) * 1000)
        if not ok:
            errs.append(1)
        await asyncio.sleep(random.uniform(0.05, 0.25))   # tiempo de lectura del usuario


async def paso(base, n, duracion):
    lat, errs, codigos = [], [], []
    limites = httpx.Limits(max_connections=n + 5)
    async with httpx.AsyncClient(timeout=15, limits=limites) as cli:
        # semilla: unos lotes para poder consultar
        for _ in range(3):
            resp = await cli.post(f"{base}/api/lotes", json=lote())
            codigos.append(resp.json()["codigo"])
        fin = time.perf_counter() + duracion
        await asyncio.gather(*(usuario(cli, base, codigos, fin, lat, errs) for _ in range(n)))
    lat.sort()
    p = lambda q: lat[min(len(lat) - 1, int(len(lat) * q))]
    return {"usuarios": n, "peticiones": len(lat), "rps": round(len(lat) / duracion, 1),
            "p50_ms": round(statistics.median(lat), 1), "p95_ms": round(p(0.95), 1),
            "p99_ms": round(p(0.99), 1), "errores_pct": round(100 * len(errs) / max(len(lat), 1), 2)}


def graficar(filas, p95_max, salida):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    x = [f["usuarios"] for f in filas]
    fig, ax = plt.subplots(figsize=(7, 4))
    ax.plot(x, [f["p50_ms"] for f in filas], "o-", label="p50")
    ax.plot(x, [f["p95_ms"] for f in filas], "o-", label="p95")
    ax.plot(x, [f["p99_ms"] for f in filas], "o-", label="p99")
    ax.axhline(p95_max, ls="--", color="gray", label=f"umbral p95 = {p95_max} ms")
    ax.set_xlabel("usuarios concurrentes"); ax.set_ylabel("latencia (ms)")
    ax.set_title("Latencia vs. carga"); ax.legend(); ax.grid(alpha=.3)
    fig.tight_layout(); fig.savefig(salida / "latencia.png", dpi=130); plt.close(fig)

    fig, ax = plt.subplots(figsize=(7, 4))
    ax.plot(x, [f["rps"] for f in filas], "o-", color="tab:green", label="peticiones/s")
    ax.set_xlabel("usuarios concurrentes"); ax.set_ylabel("peticiones por segundo")
    ax2 = ax.twinx()
    ax2.bar(x, [f["errores_pct"] for f in filas], alpha=.3, color="tab:red", width=max(x) / 30)
    ax2.set_ylabel("errores (%)")
    ax.set_title("Rendimiento y errores vs. carga"); ax.grid(alpha=.3)
    fig.tight_layout(); fig.savefig(salida / "rendimiento.png", dpi=130); plt.close(fig)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default="http://localhost:8000")
    ap.add_argument("--pasos", default="5,10,20,40,80")
    ap.add_argument("--duracion", type=int, default=20, help="segundos por paso")
    ap.add_argument("--p95-max", type=float, default=500.0)
    ap.add_argument("--err-max", type=float, default=1.0)
    ap.add_argument("--salida", default=None)
    a = ap.parse_args()

    salida = Path(a.salida or Path(__file__).parent.parent / "docs" / "evidencias" / "carga" / datetime.now().strftime("%Y%m%d-%H%M%S"))
    salida.mkdir(parents=True, exist_ok=True)
    filas = []
    for n in [int(x) for x in a.pasos.split(",")]:
        print(f"-> {n} usuarios durante {a.duracion}s ...", flush=True)
        f = asyncio.run(paso(a.url.rstrip("/"), n, a.duracion))
        print("  ", f, flush=True)
        filas.append(f)

    with open(salida / "pasos.csv", "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=list(filas[0])); w.writeheader(); w.writerows(filas)
    buenos = [f for f in filas if f["p95_ms"] <= a.p95_max and f["errores_pct"] <= a.err_max]
    umbral = max((f["usuarios"] for f in buenos), default=0)
    resumen = {"fecha": datetime.now().isoformat(timespec="seconds"), "url": a.url,
               "criterio": f"p95 <= {a.p95_max} ms y errores <= {a.err_max} %",
               "linea_base": filas[0], "umbral_usuarios_concurrentes": umbral,
               "saturacion_en": next((f["usuarios"] for f in filas if f not in buenos), None)}
    (salida / "resumen.json").write_text(json.dumps(resumen, indent=2, ensure_ascii=False))
    graficar(filas, a.p95_max, salida)
    print(f"\nUmbral de capacidad: {umbral} usuarios concurrentes ({resumen['criterio']})")
    print(f"Resultados en {salida}")


if __name__ == "__main__":
    main()
