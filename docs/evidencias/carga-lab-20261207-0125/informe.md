# Prueba de carga del portal: lab

- Destino: `https://10.10.1.20:8443` · generador: hq-xal-ctl01 (`pruebas/carga.py`, solo biblioteca estandar).
- Mezcla: 70 % ficha HTML de lote, 20 % API JSON, 10 % `/salud`; usuarios sin pausa, 20 s por nivel.
- SLO declarado: p95 <= 500 ms y errores < 1 %.

## Resultados (tabla de datos de las graficas)

| Usuarios | Peticiones | Pet/s | p50 ms | p95 ms | p99 ms | Errores % | Cumple SLO |
|---|---|---|---|---|---|---|---|
| 1 | 1837 | 91.8 | 11.7 | 16.9 | 23.7 | 0.0 | si |
| 2 | 2149 | 107.5 | 18.7 | 30.3 | 39.5 | 0.0 | si |
| 4 | 2259 | 113.0 | 34.3 | 57.2 | 70.1 | 0.0 | si |
| 8 | 2176 | 108.8 | 71.7 | 107.9 | 142.3 | 0.0 | si |
| 16 | 2328 | 116.4 | 136.1 | 180.7 | 208.0 | 0.0 | si |
| 32 | 2333 | 116.7 | 272.6 | 330.6 | 365.0 | 0.0 | si |

## Linea base y umbral de capacidad

- **Linea base** (1 usuario): 91.8 pet/s, p95 16.9 ms.
- **Umbral de capacidad**: 116.7 pet/s con 32 usuarios concurrentes (p95 330.6 ms), el maximo que cumple el SLO.
- Ningun nivel salio del SLO: la capacidad real esta por encima del mayor nivel probado.
- **Saturacion**: desde 4 usuarios las peticiones por segundo crecen menos de 10 % (~117 pet/s de techo); a partir de ahi mas usuarios solo alargan la espera (la latencia crece casi en proporcion: ley de Little).
- CPU maxima del contenedor app: 87 % (100 % = un nucleo); PostgreSQL: 23 %.
- Memoria maxima del contenedor app: 77 MiB.
- Carga media (1 min) maxima del servidor: 4.33.
- Monitoreo: Gatus midio el portal entre 3 y 254 ms durante la ventana de la prueba (8 comprobaciones).

## Graficas

![rendimiento.svg](rendimiento.svg)
![latencia_p95.svg](latencia_p95.svg)
![cpu_app.svg](cpu_app.svg)
![cpu_db.svg](cpu_db.svg)
![gatus.svg](gatus.svg)

Datos crudos: `resultados.jsonl`, `recursos.csv` (docker stats ~cada 3 s), `gatus.json` (API de Gatus).
