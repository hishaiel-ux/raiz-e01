# Prueba de carga del portal: nube

- Destino: `https://raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com` · generador: hq-xal-ctl01 (`pruebas/carga.py`, solo biblioteca estandar).
- Mezcla: 70 % ficha HTML de lote, 20 % API JSON, 10 % `/salud`; usuarios sin pausa, 20 s por nivel.
- SLO declarado: p95 <= 500 ms y errores < 1 %.

## Resultados (tabla de datos de las graficas)

| Usuarios | Peticiones | Pet/s | p50 ms | p95 ms | p99 ms | Errores % | Cumple SLO |
|---|---|---|---|---|---|---|---|
| 1 | 98 | 4.9 | 205.4 | 210.3 | 212.3 | 0.0 | si |
| 2 | 194 | 9.7 | 205.9 | 214.0 | 283.4 | 0.0 | si |
| 4 | 383 | 19.1 | 205.2 | 214.6 | 264.9 | 0.0 | si |
| 8 | 778 | 38.9 | 204.2 | 213.7 | 291.3 | 0.0 | si |
| 16 | 1458 | 72.9 | 207.2 | 247.9 | 618.6 | 0.0 | si |
| 32 | 2819 | 140.9 | 220.1 | 268.8 | 325.8 | 0.0 | si |

## Linea base y umbral de capacidad

- **Linea base** (1 usuario): 4.9 pet/s, p95 210.3 ms.
- **Umbral de capacidad**: 140.9 pet/s con 32 usuarios concurrentes (p95 268.8 ms), el maximo que cumple el SLO.
- Ningun nivel salio del SLO: la capacidad real esta por encima del mayor nivel probado.
- CPU maxima del contenedor app: 91 % (100 % = un nucleo); PostgreSQL: 9 %.
- Memoria maxima del contenedor app: 103 MiB.
- Carga media (1 min) maxima del servidor: 0.75.
- Monitoreo: Gatus midio el portal entre 64 y 72 ms durante la ventana de la prueba (7 comprobaciones).

## Graficas

![rendimiento.svg](rendimiento.svg)
![latencia_p95.svg](latencia_p95.svg)
![cpu_app.svg](cpu_app.svg)
![cpu_db.svg](cpu_db.svg)
![gatus.svg](gatus.svg)

Datos crudos: `resultados.jsonl`, `recursos.csv` (docker stats ~cada 3 s), `gatus.json` (API de Gatus).
