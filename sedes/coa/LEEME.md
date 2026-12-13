# Coatepec (BEN-COA): correo y DNS principal

**Tu equipo:** Linux, VirtualBox. **Tus VMs:** `ben-coa-gw01` (router, 384 MB) y `ben-coa-mail01` (correo + DNS, 1536 MB). **Red:** 10.10.17.0/24; el anfitrión es .254.
Arquitectura general y orden de arranque: `sedes/LEEME.md`.

## Una vez (en casa, con buen Internet)
```bash
git pull
cp ~/.ssh/id_ed25519.pub sedes/llaves/coa-<tu-nombre>.pub    # antes de crear las VMs
echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf     # si 'requisitos' lo pide
sudo apt install -y xorriso                                     # disco semilla de cloud-init
sedes/coa/sede.sh requisitos
sedes/coa/sede.sh precarga       # imagen Debian 13 (~310 MB, SHA512 verificada)
sedes/coa/sede.sh redes
sedes/coa/sede.sh crear          # 2 VMs en 1-3 min
sedes/coa/sede.sh configurar     # router; escribe sedes/coa/wg.pub
git add sedes/llaves sedes/coa/wg.pub && git commit -m "coa: llave y wg.pub" && git push
```
Cuando el responsable publique `sedes/nube/hub.conf`:
```bash
git pull && sedes/coa/sede.sh configurar    # el túnel sube
sedes/coa/sede.sh servicios                 # correo + DNS (~6 min la primera vez: baja Docker y docker-mailserver)
sedes/coa/sede.sh validar                   # alcance a las otras sedes + 13 pruebas de correo
```
O todo de una vez: `sedes/coa/sede.sh todo`.

## Día de la demo
`sedes/coa/sede.sh encender` y `sedes/coa/sede.sh estado`. Para apagar: `sedes/coa/sede.sh apagar`.

## Útil
- Entrar: `sedes/coa/sede.sh ssh mail01`. Ver el arranque: `sedes/coa/sede.sh consola mail01`.
- Ver otras sedes desde tu anfitrión (navegador, SMB): `sedes/coa/sede.sh ruta` (pide sudo; se pierde al reiniciar).
  Carpeta compartida del NAS sin instalar nada: en Archivos, «Otras ubicaciones» → `smb://10.10.1.12/sedes`.
- La llave WireGuard del router se respalda en `~/.config/raiz/coa-gw01-wg.key`. Si recreas el router, el hub te sigue reconociendo.

## Supuestos (si fallan, corrígelos tú y avisa)
- La imagen `debian-13-generic` arranca con virtio y AHCI. Si no arranca, revisa `consola` y prueba `--nictype1 82540EM` en `sedes/comun/sede.sh`.
- `configuracion/correo/remoto.sh` y `validar-remoto.sh` son los mismos que corrían en ctl01, ahora con `RAIZ_IP=10.10.17.10`.
- Los módulos KVM deben estar descargados (`sudo modprobe -r kvm_intel kvm_amd kvm`) si VirtualBox se queja.
