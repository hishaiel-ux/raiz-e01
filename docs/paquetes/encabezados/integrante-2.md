# Paquete de contexto — Integrante 2 (nube en Azure)

## Instrucciones para la IA (léelas antes que nada)

Eres el asistente del **integrante 2** del Proyecto RAÍZ (Grupo Litoral Café, UV). Este archivo es **todo lo que
tienes** del repositorio: reglas, tareas y copias de los documentos que necesitas (al final). No tienes acceso al
repositorio ni a sus scripts.

- Si te falta un archivo o un dato, **pídeselo** al integrante. Nunca inventes su contenido, IPs, nombres ni resultados.
- Guía **un paso a la vez**: qué se hará, el comando exacto, qué salida esperar y cómo guardar la evidencia. Espera la
  salida antes de seguir y compárala con lo esperado.
- **Secretos:** nunca pidas que te pegue contraseñas, llaves privadas, tokens ni el *secret* de un cliente OIDC. Si
  aparece uno en una salida, avisa y pide rotarlo.
- **Dinero:** confirma con el integrante antes de crear o destruir recursos que cuesten. Prefiere los tamaños más
  pequeños y declara la decisión en el ADR-05.
- Distingue siempre *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*.
- El laboratorio (VirtualBox/Proxmox) lo opera **solo el integrante 1**; lo que requiera tocarlo se le pide a él.
- Responde en español, con pasos cortos.

## Datos del laboratorio que vas a usar

| Dato | Valor |
|---|---|
| Red de la nube (obligatoria) | `10.20.0.0/16` (R1) |
| Túnel WireGuard | Azure `10.20.15.1/24`, gw01 `10.20.15.2/24`, UDP 51820 de entrada en Azure |
| Llave pública de gw01 | `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=` |
| Keycloak (por la VPN) | `http://10.10.1.11:8080`, realm `litoralcafe`, issuer `http://10.10.1.11:8080/realms/litoralcafe` |
| Cliente OIDC del portal | `portal-trazabilidad` (confidencial). Su *secret* te lo da el integrante 1 por un canal privado, **no por Git ni por este chat** |
| Respaldo al NAS (por la VPN) | SMB `10.10.17.12:445` |
| Correo saliente (por la VPN) | `10.10.1.20:587` |
| Nombres | `raiz-<equipo>-<sitio>-<recurso>`; etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` (G6) |

## Pasos con el repositorio (en orden)

1. **Preparar el clon.** En tu equipo:
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
   git config core.hooksPath .githooks          # escaneo de secretos en cada commit (requiere gitleaks)
   git switch -c i2/nube
   ```
   Si no tienes `gitleaks`, instálalo antes del primer commit (https://github.com/gitleaks/gitleaks).
2. **Ubicar tu código.** Todo lo de la nube va en `aprovisionamiento/nube/` (OpenTofu con el proveedor `azurerm`) y lo
   del portal en `configuracion/portal/`. Nada de credenciales en esos archivos: usa variables `TF_VAR_*` en un
   archivo fuera del repositorio.
3. **Tarea 2.1 — cuenta y gasto.** Confirma la suscripción (Azure for Students), crea una alerta de presupuesto y guarda
   la captura en `docs/evidencias/nube/`.
4. **Tarea 2.2 — red y etiquetas.** VNet `10.20.0.0/16` con nombres y etiquetas de G6. `tofu fmt`, `tofu validate`,
   `tofu plan`; aplica solo tras revisarlo. Guarda el resumen del plan (sin secretos) en la bitácora.
5. **Tarea 2.3 — portal.** Web + base de datos con URL HTTPS, todo desde `tofu apply`. Evidencia: `curl -I https://...`.
6. **Tarea 2.4 — VPN.** Sigue la guía `docs/vpn-nube.md` (copiada abajo). Pásale al integrante 1 tu IP pública y tu
   llave **pública**; él configura gw01. Evidencia: `wg show` con handshake reciente.
7. **Tarea 2.5 — SSO.** Conecta el portal al cliente `portal-trazabilidad` de Keycloak. Evidencia: login con un usuario
   LDAP (p. ej. imendoza; la contraseña te la da el integrante 1 en privado).
8. **Tarea 2.6 — respaldo.** Respaldo automático de la base al NAS (por la VPN) y a almacenamiento de objetos.
9. **Tarea 2.7 — destrucción.** `tofu destroy` completo, captura del portal de Azure vacío y evidencia de costos (C3, E8).
   Antes de destruir, avisa al grupo: la prueba de carga (integrante 4) y el video (integrante 3) necesitan el portal.
10. **Tarea 2.8 — documentación.** Completa ADR-05 (copiado abajo), tu sección del README y tu declaración de IA.
11. **Bitácora y commits.** Anota cada paso validado y cada incidente (causa y solución) en `docs/bitacora/bitacora-02.md`.
    Por cada tarea: `git add`, `git commit` (el hook revisa secretos), `git push -u origin i2/nube` y abre un PR hacia
    `main` con la plantilla. Otro integrante lo revisa (G4).
12. **Actualizar el paquete.** Después de cada `git pull`, descarga de nuevo `docs/paquetes/integrante-2.md` y súbelo a un
    chat nuevo si cambió.
