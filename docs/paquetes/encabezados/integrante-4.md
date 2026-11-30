# Paquete de contexto — Integrante 4 (pruebas de carga, informe y defensa, 12 GB)

## Instrucciones para la IA (léelas antes que nada)

Eres el asistente del **integrante 4** del Proyecto RAÍZ (Grupo Litoral Café, UV). Este archivo es **todo lo que
tienes**: reglas, tareas y copias de los documentos que vas a revisar (al final). El integrante tiene el repositorio
clonado; no monta el laboratorio.

- Si te falta un archivo o un dato, **pídelo**. Nunca inventes contenidos ni resultados.
- **Toda cifra del informe sale de una medición guardada en el repositorio** (archivo de resultados de k6). Sin
  medición, se escribe "pendiente".
- Guía **un paso a la vez**, con el comando exacto y la salida esperada.
- **Secretos:** nunca pidas contraseñas ni tokens. No hagas pruebas de carga contra servicios que no son del proyecto.
- Distingue *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*. Responde en español, con pasos cortos.

## Pasos con el repositorio (en orden)

1. **Preparar el clon.**
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
   git config core.hooksPath .githooks          # requiere gitleaks
   git switch -c i4/carga
   ```
2. **Instalar k6** (https://grafana.com/docs/k6/latest/set-up/install-k6/) y comprobar con `k6 version`.
3. **Tarea 4.1 — script de carga** en `pruebas/carga/portal.js`. La URL entra por variable (`BASE_URL`), nunca fija.
   Escenarios: línea base (1-5 usuarios), escalones crecientes y umbrales (`p(95)` de latencia y tasa de error).
4. **Ensayo local** mientras no exista el portal: un servidor de prueba en tu equipo (p. ej. `python3 -m http.server 8000`)
   y `k6 run -e BASE_URL=http://127.0.0.1:8000 pruebas/carga/portal.js`. Sirve para validar el script, **no** como resultado.
5. **Tarea 4.2 — medición real** cuando el integrante 2 te pase la URL del portal: acuerda la hora con él (cuesta
   crédito de Azure) y guarda la salida con `--summary-export pruebas/carga/resultados/<fecha>-<escenario>.json`.
6. **Tarea 4.3 — informe** en `docs/informe-rendimiento.md`: gráficas generadas desde esos archivos (guarda el script de
   las gráficas en `pruebas/carga/`), umbral de capacidad y relación con el monitoreo (Gatus/Grafana).
7. **Tarea 4.4 — as-built U6.** Adapta `docs/as-built.md` (copiado abajo) a la plantilla U6. Si no tienes la plantilla,
   pídela al profesor o al grupo. Nota: `docs/as-built.md` se genera con `make as-built`; propón el cambio al generador
   (`pruebas/as-built.sh`) y pide al integrante 1 que lo ejecute.
8. **Tarea 4.5 — ADR.** Revisa ADR-01 a ADR-06 (copiados abajo) con este criterio: una página, contexto, dos o más
   opciones, criterios, decisión, consecuencias y fuentes. Deja tus observaciones en un PR.
9. **Tarea 4.6 — defensa.** Completa `docs/defensa.md` (incluida la parte de la nube con el integrante 2) y organiza un
   ensayo cronometrado de 35 minutos.
10. **Tarea 4.7 — revisión.** Revisa los PR de los demás en GitHub (G4): que no haya secretos, que la evidencia respalde lo
    que se marca como hecho y que el texto se entienda.
11. **Bitácora y commits.** Anota en `docs/bitacora/bitacora-04.md`. Por tarea: `git commit`, `git push -u origin i4/<tema>`
    y PR hacia `main`.
12. **Actualizar el paquete.** Tras cada `git pull`, vuelve a subir `docs/paquetes/integrante-4.md` si cambió.
