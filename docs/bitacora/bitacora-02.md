# Bitácora técnica: Proyecto RAÍZ · Integrante A (Coatepec, BEN-COA)

Integrante: Daniel. Guía seguida: `integrantes/2-coatepec/LEEME.md`. **Sin contraseñas**: se escriben `<SECRETO>`.
Estados: *validado con evidencia*, *hecho sin evidencia*, *propuesto*, *pendiente*.

## Equipo anfitrión
- Manjaro Linux, kernel 7.3, CPU Intel (12 hilos), 15.3 GiB de RAM (~7.2 GB disponibles al empezar), 100 GB libres en `/home`.
- VirtualBox 7.2.22. Llave SSH propia `~/.ssh/id_ed25519.pub`.
- Las VMs corren directamente en este anfitrión, sin VM intermedia: `sede.sh` crea las dos VMs Debian por su cuenta.

## 1. Sede Coatepec: paso 1 (14-dic-2026, 15:55-16:12) [VALIDADO, con evidencia]

Preparación del anfitrión (adaptada a Manjaro; la guía usa `apt`):
```bash
sudo pacman -S --needed xorriso
sudo mkdir -p /etc/vbox && echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf
sudo modprobe -r kvm_intel kvm        # temporal: se repite tras cada reinicio
sedes/coa/sede.sh requisitos          # solo quedan los AVISO de imagen base y hub.conf
```

Creación y router:
```bash
sedes/coa/sede.sh precarga     # Debian 13 genericcloud, "OK SHA512 verificada", disco base en ~/raiz-imagenes/
sedes/coa/sede.sh redes        # vboxnet0 = 10.10.17.254/24, DHCP de VirtualBox quitado
sedes/coa/sede.sh crear        # "VMs de Coatepec listas en 23 s"
sedes/coa/sede.sh configurar   # 1.ª pasada: cambios=6; 2.ª pasada: cambios=0 (idempotente)
```

| VM | IP | RAM / CPU / disco |
|---|---|---|
| `ben-coa-gw01` | 10.10.17.1 | 384 MB / 1 / 8 GB |
| `ben-coa-mail01` | 10.10.17.10 | 1536 MB / 2 / 20 GB |

- El router instala `wireguard-tools`, `nftables` y `dnsmasq-base`, y configura NAT, el cortafuegos y el DNS de la sede.
- WireGuard: llave pública `b39ct3f03MYMdapl74l34k7vrDNkjy83O8yHCD8osnQ=` (en `sedes/coa/wg.pub`). La privada se respalda en `~/.config/raiz/coa-gw01-wg.key` (600, fuera de Git).

## 2. Entrega al responsable: paso 2 (14-dic-2026, 16:11-16:14) [VALIDADO, con evidencia]
```bash
git switch -c sede/coa main
cp ~/.ssh/id_ed25519.pub sedes/llaves/coa-daniel.pub
git add sedes/llaves/coa-daniel.pub sedes/coa/wg.pub && git commit -m "coa: llave y wg.pub"   # 0862c82, gitleaks sin hallazgos
make secrets-scan                 # 102 commits, "no leaks found"
git push -u origin sede/coa       # PR hacia main abierto; pendiente de revisión del responsable
```

## 3. Correo y DNS en mail01: paso 3 sin túnel (14-dic-2026, 16:20-16:33) [VALIDADO, con evidencia]
`servicios` no depende del hub: usa la salida a Internet del router.
```bash
sedes/coa/sede.sh servicios    # 10 min 02 s (la mayor parte, descarga de imágenes Docker); cambios=17; exit 0
sedes/coa/sede.sh validar
```
Resultado de `validar`:
- Correo **13/13, `fallos=0`**: contenedores dns y mail en marcha; MX, SPF, DMARC y DKIM (`raiz2026`) publicados; zona interna; resolución externa; la clave DKIM coincide con el DNS; envío `rsolis -> imendoza` (587) recibido en el buzón con `DKIM-Signature d=lab.litoralcafe.mx s=raiz2026` y firma válida.
- DNS de la sede: resuelve `mail.lab.litoralcafe.mx` desde mail01.
- Memoria: `raiz-correo-mail-1` 99.6 MiB / 450 MiB, `raiz-correo-dns-1` 14.3 MiB / 64 MiB; mail01 con ~1 GB disponible.
- Alcance: `FALLA tunel sin handshake`; no alcanza el hub (10.20.15.1) ni las otras sedes. **Esperado**: aún no existe `sedes/nube/hub.conf`.

## 4. Túnel al hub: cierre del paso 3 (14-dic-2026, 18:54-18:56) [VALIDADO, con evidencia]
El responsable mezcló el PR (`696dc2a`) y publicó `sedes/nube/hub.conf` (`eae47be`, 18:54).
```bash
git switch main && git pull --ff-only
sedes/coa/sede.sh configurar   # cambios=3 (wg0.conf y raiz-wg-endpoint.service/.timer); "tunel:handshake hace 1 s"
sedes/coa/sede.sh configurar   # cambios=0 (idempotente)
sedes/coa/sede.sh validar
```
Resultado de `validar`:
- `OK tunel: handshake hace 22 s`. Alcanza el hub (10.20.15.1), Xalapa (10.10.1.1) y Coatepec (10.10.17.1).
- No alcanza Huatusco (10.10.33.1) ni Córdoba (10.10.49.1). Al cierre, Córdoba aún no había subido `wg.pub`; Huatusco sí, pero su router no respondía. No es un fallo de Coatepec.
- Correo **13/13, `fallos=0`** (se repite con el túnel arriba). DNS de la sede: OK.

## Pendiente
- [ ] Repetir `sedes/coa/sede.sh validar` cuando Huatusco y Córdoba tengan túnel (alcance a las 5 redes).

## Incidentes
| # | Síntoma | Causa | Solución |
|---|---|---|---|
| 1 | `git fetch`: `could not read Username for 'https://github.com'` (también con `!`) | Remoto HTTPS privado; la sesión no es interactiva y no hay credenciales guardadas | Hacer el `fetch`/`push` desde una terminal propia con token (o `credential.helper cache`) |
| 2 | `requisitos`: `FALTA xorriso` | No estaba instalado; la guía da el comando `apt` | `sudo pacman -S --needed xorriso` |
| 3 | `requisitos`: `AVISO modulos kvm cargados` | `kvm_intel` cargado por defecto en Manjaro (riesgo `VERR_VMX_IN_VMX_ROOT_MODE`) | `sudo modprobe -r kvm_intel kvm` antes de encender las VMs (se repite tras reiniciar) |
| 4 | `requisitos`: `FALTA permiso de red host-only` | Faltaba `/etc/vbox/networks.conf` | `echo '* 10.10.0.0/16' \| sudo tee -a /etc/vbox/networks.conf` |
