# Bitácora técnica: Proyecto RAÍZ · Integrante 1 (Proxmox)

Guardar como `docs/bitacora/bitacora-01.md`. **Sin contraseñas**: se escriben `<SECRETO>`.
Los comandos se reconstruyeron de lo ejecutado durante la sesión. Donde no se pegó la salida se marca como *sin salida pegada*.

---

## 0. Entorno

| Dato | Valor |
|---|---|
| Fechas | 27 y 28 de noviembre de 2026 |
| Anfitrión | Debian 13 trixie, kernel 6.12.107 al inicio y 6.12.118 tras actualizar |
| CPU / RAM | AMD, 12 hilos (`svm` presente) / 15 GiB (12 GiB disponibles) |
| Disco | `/dev/sdb8` montado en `/home`, 360 GB (341 GB libres al inicio) |
| Secure Boot | disabled |
| Hipervisor | VirtualBox 7.2.22r175245 (repositorio de Oracle) |
| Proxmox | PVE 9.3 (`proxmox-ve_9.3-1.iso`, trixie) |
| Usuario en las VMs Debian | `usuario1` (contraseñas: `<SECRETO>`) |

**Decisión de diseño:** la RAM del anfitrión (15 GB) no alcanza para los ~30.5 GB del diseño original. Se adopta el **diseño reducido**, que debe quedar en ADR-01 y avisarse al profesor. Estimaciones de RAM, aún por medir:

| VM | RAM |
|---|---|
| gw01 | 512 MB |
| NAS | 1536 MB |
| hv01 | 4608 MB |
| hv02 | 4608 MB (aún sin crear) |

---

## 1. Verificación del anfitrión [MANUAL]

```
. /etc/os-release; echo "$PRETTY_NAME"; uname -r
nproc
lscpu | grep -E 'Model name|Virtualization'
grep -cE 'vmx|svm' /proc/cpuinfo
free -h
df -h /home
lsmod | grep -E 'kvm|vbox'
mokutil --sb-state
for c in git ssh make curl wget vboxmanage tofu; do printf "%-10s" $c; command -v $c || echo "NO"; done
```

**Resultado:** todo OK salvo RAM insuficiente (15 GB). Faltaban `git`, `vboxmanage` y `tofu`. `kvm_amd` estaba cargado.

## 2. Git y VirtualBox [MANUAL]

```
sudo apt update && sudo apt install -y git
sudo apt install -y curl gnupg ca-certificates dkms linux-headers-amd64
curl -fsSL https://www.virtualbox.org/download/oracle_vbox_2016.asc | sudo gpg --dearmor -o /usr/share/keyrings/oracle-virtualbox-2016.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/oracle-virtualbox-2016.gpg] https://download.virtualbox.org/virtualbox/debian trixie contrib" | sudo tee /etc/apt/sources.list.d/virtualbox.list
sudo apt update
sudo apt install -y virtualbox-7.2
sudo usermod -aG vboxusers $USER
```

**Resultado:** Git 2.47.3 y VirtualBox 7.2.22. Debian 13 ya no incluye VirtualBox en sus repositorios, por eso se usa el de Oracle.

**Incidente 1: `vboxdrv` no cargado.** `VBoxManage --version` avisó que el módulo no estaba cargado y reportaba "nested HW virtualization: no".
- **Causa:** los módulos del kernel no estaban compilados para el kernel en uso.
- **Solución:** reiniciar, instalar las cabeceras exactas y recompilar:

```
sudo apt install -y linux-headers-$(uname -r)
sudo /sbin/vboxconfig
lsmod | grep vbox
VBoxManage list hostinfo | grep -iE 'nested|virtualization'
```

- **Resultado:** `vboxdrv`, `vboxnetflt` y `vboxnetadp` cargados, y "nested HW virtualization: yes".

*Nota:* `sudo apt autoremove` quitaría el `linux-image-6.12.94` sobrante. No afecta al proyecto.

## 3. Redes host-only [MANUAL]

```
sudo mkdir -p /etc/vbox
echo '* 10.10.0.0/16' | sudo tee /etc/vbox/networks.conf
VBoxManage hostonlyif create
VBoxManage hostonlyif create
VBoxManage hostonlyif ipconfig vboxnet0 --ip 10.10.15.1 --netmask 255.255.255.0
sudo ip link set vboxnet1 up
VBoxManage list dhcpservers
```

| Red | Interfaz | IP del host |
|---|---|---|
| RAIZ-ADMIN | vboxnet0 | 10.10.15.1/24 |
| RAIZ-TRUNK | vboxnet1 | ninguna |

**Resultado:** vboxnet0 con `10.10.15.1/24`, vboxnet1 sin IPv4 en el kernel, DHCP desactivado en ambas. VirtualBox guarda `192.168.57.1` como dato de configuración para vboxnet1, pero el kernel no lo aplica. Ambas aparecen `DOWN` hasta que arranca una VM, y es normal.

**Pendiente:** comprobar que ambas interfaces y la IP sobreviven a un reinicio del anfitrión.

## 4. ISOs [MANUAL]

Guardadas en `~/isos` (fuera del repo).

```
mkdir -p ~/isos && cd ~/isos
B=https://cdimage.debian.org/debian-cd/current/amd64/iso-cd
curl -fsSL $B/SHA256SUMS -o SHA256SUMS
ISO=$(grep netinst SHA256SUMS | awk '{print $2}' | head -1); echo "$ISO"
wget -c $B/$ISO
grep " $ISO" SHA256SUMS | sha256sum -c -
```

| Archivo | Uso |
|---|---|
| `debian-13.8.0-amd64-netinst.iso` (SHA256: coincide) | gw01 y NAS |
| `proxmox-ve_9.3-1.iso` | hv01 y hv02 |
| `26100.32230...SERVER_EVAL_x64FRE_es-es.iso` | plantilla Windows 9001 |
| `virtio-win-0.1.302.iso` | drivers de Windows |

La imagen genericcloud de Debian 13 (`.qcow2`) se descargará más adelante, dentro de hv01.

## 5. hq-xal-gw01: creación [MANUAL]

```
VM=hq-xal-gw01
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory 1024 --cpus 1 --graphicscontroller vmsvga --vram 16 \
  --nic1 hostonly --hostonlyadapter1 vboxnet1 --nictype1 82540EM --nicpromisc1 allow-all \
  --nic2 nat --nictype2 82540EM
VBoxManage createmedium disk --filename "$HOME/VirtualBox VMs/$VM/$VM.vdi" --size 10240 --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$HOME/VirtualBox VMs/$VM/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$HOME/isos/debian-13.8.0-amd64-netinst.iso"
VBoxManage startvm $VM
```

**Incidente 2: `VERR_SVM_IN_USE`.** `startvm` falló: "AMD-V is being used by another hypervisor".
- **Causa:** el módulo `kvm_amd` del anfitrión tenía el control de AMD-V.
- **Solución** (*sin salida pegada*, pero la VM arrancó después):

```
sudo modprobe -r kvm_amd kvm
printf 'install kvm_amd /bin/false\ninstall kvm /bin/false\n' | sudo tee /etc/modprobe.d/raiz-no-kvm.conf
sudo update-initramfs -u
VBoxManage startvm hq-xal-gw01
```

- **Consecuencia:** mientras dure el proyecto el anfitrión no puede usar KVM, QEMU ni libvirt. Para revertirlo: borrar ese archivo y ejecutar `update-initramfs -u`.

**Instalación de Debian:** hostname `hq-xal-gw01`, dominio `int.litoralcafe.mx`, red por la interfaz NAT, solo servidor SSH y utilidades estándar.

**Después de instalar:**

```
VBoxManage modifyvm hq-xal-gw01 --memory 512
VBoxManage storageattach hq-xal-gw01 --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage controlvm hq-xal-gw01 natpf2 "ssh,tcp,127.0.0.1,2201,,22"
ssh -p 2201 usuario1@127.0.0.1
```

**Nombres de NIC:** `enp0s3` es TRUNK y `enp0s8` es NAT. RAM total 464 MB.

*Nota:* no hay `sudo` en la VM, se usa `su -`.

## 6. hq-xal-gw01: router inter-VLAN con NAT [MANUAL]

```
su -
apt update
DEBIAN_FRONTEND=noninteractive apt install -y vlan iptables-persistent
modprobe 8021q && echo 8021q > /etc/modules-load.d/8021q.conf

cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto enp0s8
iface enp0s8 inet dhcp

auto enp0s3
iface enp0s3 inet static
    address 10.10.1.1/24

auto enp0s3.17
iface enp0s3.17 inet static
    address 10.10.17.1/24

auto enp0s3.33
iface enp0s3.33 inet static
    address 10.10.33.1/24

auto enp0s3.49
iface enp0s3.49 inet static
    address 10.10.49.1/24
EOF
ifup enp0s3 enp0s3.17 enp0s3.33 enp0s3.49

echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-router.conf && sysctl --system | grep ip_forward
iptables -t nat -C POSTROUTING -s 10.10.0.0/16 -o enp0s8 -j MASQUERADE 2>/dev/null \
  || iptables -t nat -A POSTROUTING -s 10.10.0.0/16 -o enp0s8 -j MASQUERADE
netfilter-persistent save
```

**Validación:**
- `ip -br a` muestra `10.10.1.1/24` en `enp0s3` y `10.10.17.1`, `10.10.33.1` y `10.10.49.1` en las subinterfaces;
- `ping 1.1.1.1` sin pérdida (por la NAT);
- regla MASQUERADE presente;
- `net.ipv4.ip_forward = 1`.

**Idempotencia:** los archivos se sobrescriben con `>` y la regla de iptables usa `-C ||`, así que repetir el bloque no duplica nada. La IP de la VLAN 1 va en la interfaz base porque esa VLAN sale sin etiqueta.

**Pendiente:** confirmar el snapshot `gw01-listo` (`VBoxManage snapshot hq-xal-gw01 take gw01-listo`).

## 7. ben-coa-nas01: creación [MANUAL]

```
VM=ben-coa-nas01
RAID_DISK_GB=120
D="$HOME/VirtualBox VMs/$VM"
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory 2048 --cpus 2 --graphicscontroller vmsvga --vram 16 \
  --nic1 hostonly --hostonlyadapter1 vboxnet0 --nictype1 82540EM \
  --nic2 hostonly --hostonlyadapter2 vboxnet1 --nictype2 82540EM --nicpromisc2 allow-all \
  --nic3 nat --nictype3 82540EM
VBoxManage createmedium disk --filename "$D/$VM.vdi" --size 20480 --variant Standard
VBoxManage createmedium disk --filename "$D/raid1.vdi" --size $((RAID_DISK_GB*1024)) --variant Standard
VBoxManage createmedium disk --filename "$D/raid2.vdi" --size $((RAID_DISK_GB*1024)) --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$D/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type hdd --medium "$D/raid1.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 2 --device 0 --type hdd --medium "$D/raid2.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 3 --device 0 --type dvddrive --medium "$HOME/isos/debian-13.8.0-amd64-netinst.iso"
VBoxManage modifyvm $VM --natpf3 "ssh,tcp,127.0.0.1,2202,,22"
VBoxManage startvm $VM
```

**Instalación de Debian:** hostname `ben-coa-nas01`, red por la tercera interfaz (NAT), particionado solo en el disco de 20 GB (los dos de 120 GB sin tocar), solo servidor SSH y utilidades estándar.

**Nombres de NIC:**

| NIC | Rol | Nombre |
|---|---|---|
| NIC1 | ADMIN | `enp0s3` |
| NIC2 | TRUNK | `enp0s8` |
| NIC3 | NAT | `enp0s9` |

**Incidente 3: orden de discos distinto al de la guía.** El disco del sistema (20 G) resultó ser `sdb`, y el RAID quedaba en `sda` y `sdc`. Copiar `wipefs -a /dev/sdb /dev/sdc` de la guía habría borrado el sistema. Se identificaron por tamaño y número de serie (`lsblk -o NAME,SIZE,TYPE,SERIAL`).

## 8. NAS: paquetes [MANUAL]

Se instalan todos con la NAT activa, porque después el NAS pierde Internet.

```
su -
apt update
DEBIAN_FRONTEND=noninteractive apt install -y mdadm nfs-kernel-server corosync-qnetd vlan
modprobe 8021q && echo 8021q > /etc/modules-load.d/8021q.conf
```

**Resultado:** mdadm 4.4, nfs-kernel-server 2.8.3, corosync-qnetd 3.0.3 y vlan 2.0.5 instalados.

## 9. NAS: RAID1, sistema de archivos y carpetas [MANUAL]

```
hostnamectl set-hostname ben-coa-nas01.int.litoralcafe.mx
ls -l /dev/disk/by-id/ | grep -E 'VBa03387b7|VBa9d56f01' | grep -v part

wipefs -a /dev/sda /dev/sdc
mdadm --create /dev/md0 --level=1 --raid-devices=2 --metadata=1.2 --assume-clean /dev/sda /dev/sdc
cat /proc/mdstat

mdadm --detail --scan > /etc/mdadm/mdadm.conf
update-initramfs -u
mkfs.ext4 -L RAID_RAIZ /dev/md0
mkdir -p /srv/storage
grep -q RAID_RAIZ /etc/fstab || echo 'LABEL=RAID_RAIZ /srv/storage ext4 defaults,noatime,nofail 0 2' >> /etc/fstab
systemctl daemon-reload
mount -a

mkdir -p /srv/storage/proxmox /srv/storage/sedes
install -d -m 700 /srv/storage/iac-backups
mkdir -p /etc/systemd/system/nfs-server.service.d
printf '[Unit]\nRequiresMountsFor=/srv/storage\n' > /etc/systemd/system/nfs-server.service.d/override.conf
systemctl daemon-reload
```

**Validación:** `[2/2] [UU]`, `raid1`, `clean`, `/srv/storage` montado desde `md0`, `iac-backups` con permisos 700, hostname con dominio completo.

**Decisiones:**
- `--assume-clean` evita que la sincronización inicial escriba los 120 GB completos en el VDI. Es válido solo con discos nuevos y vacíos.
- El montaje por `LABEL` y el override de systemd impiden que NFS exporte una carpeta vacía si el RAID no ha montado.

**Pendiente:** snapshot `raid-listo`.

## 10. NAS: NFS y QDevice [MANUAL]

```
cat > /etc/exports <<'EOF'
/srv/storage/proxmox 10.10.15.10(rw,sync,no_subtree_check,no_root_squash) 10.10.15.11(rw,sync,no_subtree_check,no_root_squash)
EOF
exportfs -ra
systemctl enable --now nfs-kernel-server corosync-qnetd
```

**Validación:** el export aparece solo para `10.10.15.10` y `10.10.15.11`, ambos servicios `active`, puertos 2049 y 5403 escuchando.

**Decisión de ADR:** `no_root_squash` permite que root de Proxmox cree discos de VM. Es un riesgo aceptado de laboratorio.

## 11. NAS: red definitiva [MANUAL]

```
cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto enp0s3
iface enp0s3 inet static
    address 10.10.15.12/24

auto enp0s8
iface enp0s8 inet manual

auto enp0s8.17
iface enp0s8.17 inet static
    address 10.10.17.12/24
    gateway 10.10.17.1
EOF
echo 'nameserver 1.1.1.1' > /etc/resolv.conf
poweroff
```

En el anfitrión, con la VM apagada:

```
VBoxManage modifyvm ben-coa-nas01 --nic3 none --memory 1536
VBoxManage storageattach ben-coa-nas01 --storagectl SATA --port 3 --device 0 --type dvddrive --medium emptydrive
VBoxManage snapshot ben-coa-nas01 take red-definitiva
VBoxManage startvm ben-coa-nas01
```

**Validación:**
- `10.10.15.12/24` en `enp0s3` y `10.10.17.12/24` en `enp0s8.17`;
- una sola ruta default, por `10.10.17.1`;
- ping a gw01 y a 1.1.1.1 correctos;
- RAID `[2/2] [UU]`;
- SSH desde el anfitrión por `10.10.15.12`.

**Incidente 4: renumeración de discos.** Tras reiniciar, el disco del sistema pasó a `sda` y el RAID a `sdb` y `sdc`. El RAID siguió bien porque mdadm ensambla por UUID y fstab monta por etiqueta.
- **Consecuencia para el script:** identificar discos por `/dev/disk/by-id/`, nunca por letra.

**Incidente 5: `exportfs: orden no encontrada` y `ss` sin procesos.** No era un fallo del servicio: `usuario1` no tiene `/usr/sbin` en el PATH ni permiso para ver procesos. Se repitió como root.

**Pendiente:** confirmar el snapshot `red-definitiva`.

## 12. hq-xal-hv01: creación e instalación [MANUAL]

```
VM=hq-xal-hv01
HV_RAM=4608
D="$HOME/VirtualBox VMs/$VM"
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory $HV_RAM --cpus 4 --graphicscontroller vmsvga --vram 16 --nested-hw-virt on \
  --nic1 hostonly --hostonlyadapter1 vboxnet0 --nictype1 82540EM \
  --nic2 hostonly --hostonlyadapter2 vboxnet1 --nictype2 82540EM --nicpromisc2 allow-all \
  --nic3 nat --nictype3 82540EM
VBoxManage createmedium disk --filename "$D/$VM.vdi" --size 32768 --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$D/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$HOME/isos/proxmox-ve_9.3-1.iso"
VBoxManage startvm $VM
```

**Datos del instalador de Proxmox:**

| Campo | Valor |
|---|---|
| Disco | el de 32 GB, ext4 |
| Zona | `America/Mexico_City` |
| Contraseña root | `<SECRETO>` |
| Interfaz de gestión | la de MAC `08:00:27:A2:F0:86` (`macaddress1`) |
| FQDN | `hq-xal-hv01.int.litoralcafe.mx` |
| IP / gateway / DNS | `10.10.15.10/24` / `10.10.15.1` / `1.1.1.1` |

**Incidente 6: ping y web fallaban tras crear la VM.** `ping 10.10.15.10` daba `Destination Host Unreachable` y la página 8006 no cargaba.
- **Causa:** la VM seguía en el menú del instalador, donde la IP aún no existe.

**Incidente 7: el ISO quedó insertado tras instalar.** La VM volvió al instalador al reiniciar.
- **Solución:** apagar la VM, expulsar el ISO y arrancar desde el disco:

```
VBoxManage controlvm hq-xal-hv01 poweroff
VBoxManage storageattach hq-xal-hv01 --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage startvm hq-xal-hv01
```

- **Verificación:** `VBoxManage showvminfo hq-xal-hv01 --machinereadable | grep -E '"SATA-1-0"'` devuelve `emptydrive`.

**Prueba de anidación (el mayor riesgo del proyecto):**

```
hostname -f
grep -c svm /proc/cpuinfo
ls -l /dev/kvm
lsmod | grep kvm
free -m
qm create 9999 --name prueba-kvm --memory 128 --kvm 1
qm start 9999
qm status 9999
qm stop 9999 && qm destroy 9999
```

**Resultado:** `svm` = 4, `/dev/kvm` presente, `kvm_amd` cargado, `qm status` dio `running`. **La virtualización anidada funciona en el AMD del laboratorio.** RAM de hv01: 4411 MB totales, ~1.5 GB usados en reposo y ~2.8 GB disponibles.

**Pendiente:** confirmar con `qm list` que la VM 9999 se borró (*sin salida pegada del `qm destroy`*).

## 13. hv01: red de Proxmox [MANUAL]

Verificación de MAC: `nic0` corresponde a `macaddress1`, la red admin.

```
cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

iface nic0 inet manual

auto vmbr0
iface vmbr0 inet static
    address 10.10.15.10/24
    bridge-ports nic0
    bridge-stp off
    bridge-fd 0

iface nic1 inet manual

auto vmbr1
iface vmbr1 inet manual
    bridge-ports nic1
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094

# TEMPORAL, quitar al final de la fase:
auto nic2
iface nic2 inet dhcp

source /etc/network/interfaces.d/*
EOF
ifreload -a
```

**Validación:**
- `vmbr0` con `10.10.15.10/24` y `vmbr1` sin IPv4;
- `nic2` con IP de la NAT (`10.0.4.15`);
- una sola ruta default, por `10.0.4.2` (NAT);
- ping a `10.10.15.12` (NAS) y a 1.1.1.1 correctos;
- `bridge vlan show dev nic1` muestra VLAN 1 `PVID Egress Untagged` y las VLAN 2 en adelante.

**Incidente 8: se cortó el SSH.** `ifreload -a` recrea los puentes y rompe la sesión TCP abierta. Es esperado: se reconectó con `ssh root@10.10.15.10` y la red estaba bien. Se retiró el `gateway` que dejó el instalador en `vmbr0`.

**Pendiente:** snapshot `red-lista` (no se confirmó).

## 14. hv01: hosts, repositorios y paquetes [MANUAL]

```
. /etc/os-release; echo "$VERSION_CODENAME"
ls /etc/apt/sources.list.d/
ls /usr/share/keyrings/proxmox-archive-keyring.gpg
cat /etc/hosts

grep -q ben-coa-nas01 /etc/hosts || cat >> /etc/hosts <<'EOF'
10.10.15.11 hq-xal-hv02.int.litoralcafe.mx hq-xal-hv02
10.10.15.12 ben-coa-nas01.int.litoralcafe.mx ben-coa-nas01
EOF

rm -f /etc/apt/sources.list.d/pve-enterprise.sources /etc/apt/sources.list.d/ceph.sources
cat > /etc/apt/sources.list.d/pve-no-subscription.sources <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF

apt update
apt install -y corosync-qdevice libguestfs-tools
```

**Validación:** `apt update` sin errores, `corosync-qdevice` 3.0.3 y `libguestfs-tools` 1.54.1 instalados, `hq-xal-hv02` y `ben-coa-nas01` resuelven a `.11` y `.12`. Espacio en `/`: 14 GB totales, 8.3 GB libres. Hay 7 paquetes actualizables y no se tocaron.

## 15. Cierre de sesión

```
VBoxManage controlvm hq-xal-hv01 acpipowerbutton
VBoxManage controlvm ben-coa-nas01 acpipowerbutton
VBoxManage controlvm hq-xal-gw01 acpipowerbutton
sleep 30
VBoxManage list runningvms
VBoxManage snapshot hq-xal-hv01 take repos-paquetes-listos
```

**Para retomar:**

```
VBoxManage startvm hq-xal-gw01 --type headless
VBoxManage startvm ben-coa-nas01 --type headless
VBoxManage startvm hq-xal-hv01 --type headless
lsmod | grep kvm || echo "kvm descargado"
ip -br a | grep vboxnet
```

Orden de arranque: gw01, NAS, hv01. `kvm` debe seguir descargado y `vboxnet0` con `10.10.15.1`.

---

## 16. Prueba de Debian desatendido, VM desechable `prueba-gw` [SCRIPT] (29-nov-2026)

Scripts en `aprovisionamiento/bootstrap/prueba-unattended/`. La contraseña llega por la variable `PRUEBA_GW_PASS` y se pasa por stdin.

```
bash 01-crear.sh              # createvm, 1 CPU, 1024 MB, disco 10 GB, NAT con 127.0.0.1:2299 -> 22
bash 02-desatendido.sh        # VBoxManage unattended install (oculta la contraseña en la salida)
bash 03-arrancar-vigilar.sh   # arranca, corta si la RAM disponible baja de 800 MB, espera SSH
```

**Validación (por SSH y capturas de pantalla):**
- `hostname -f` = `prueba-gw.int.litoralcafe.mx`; `enp0s3` con `10.0.2.15/24`;
- 302 paquetes con `--package-selection-adjustment=minimal`; `ssh` activo;
- `--post-install-command="chroot /target touch /etc/raiz-postinstall-ok"` creó el archivo;
- `sudo` instalado y `usuario1` en el grupo `sudo`;
- unos 30 min desde el arranque hasta SSH; sin diálogos en las capturas con 1024 MB.

**No probado:** cambio de red a trunk (NIC1) + NAT (NIC2).

**Incidente 10: contraseña impresa en claro.** `VBoxManage unattended install` muestra `password` y `user-password` aunque se pasen por stdin.
- **Solución:** se cambió la contraseña desechable y se filtra la salida con `sed`.

**Incidente 11: instalador interactivo con 768 MB.** Se detuvo en "Low memory mode".
- **Solución:** instalar con 1024 MB (reducir después si el equipo lo permite).

**Incidente 12: restos tras borrar la VM.** `unregistervm --delete` dejó los archivos `Unattended-*` (incluye el preseed con el hash de la contraseña).
- **Solución:** borrar esos archivos y la carpeta de la VM a mano.

## 17. Router desatendido, VM de prueba `gw01-test` [SCRIPT] (29-nov-2026)

Script `aprovisionamiento/bootstrap/gw01/gw01.sh`. Trunk en la red interna aislada `raiz-test-trunk`, SSH por NAT en `127.0.0.1:2299`. El gw01 real no se tocó.

```
./gw01.sh crear        # pide la contraseña; post-instalación con llave raiz-iac y sudo sin contraseña
./gw01.sh instalar     # instala con 1024 MB, borra Unattended-*, conecta el trunk y baja a 512 MB
./gw01.sh configurar   # VLANs, reenvío y MASQUERADE; interfaces detectadas por MAC
./gw01.sh validar      # 8 comprobaciones de solo lectura
```

**Validación:**
- instalación sin intervención en unos 17 min (14:55 → 15:12); segundo arranque con SSH en menos de 1 min;
- primera configuración `cambios=5`; segunda `cambios=0` (idempotente);
- `validar`: 8/8 OK (IPs .1/.17/.33/.49, reenvío, MASQUERADE persistida, ping 1.1.1.1);
- tras reiniciar la VM (SSH de vuelta en 37 s): 8/8 OK;
- nombres detectados: trunk `enp0s3`, NAT `enp0s8`; backend `iptables-nft`.

**No probado:** clientes reales detrás del router y el modo `TRUNK=hostonly:<interfaz>` para el gw01 real.

## 18. NAS desatendido, VM de prueba `nas01-test` [SCRIPT] (29-nov-2026)

Script `aprovisionamiento/bootstrap/nas01/nas01.sh`. ADMIN en `raiz-test-admin`, TRUNK en `raiz-test-trunk` (la misma red que `gw01-test`), SSH por NAT en `127.0.0.1:2298`, RAID de 2×2 GB. El NAS real no se tocó.

```
./nas01.sh crear                          # pide la contraseña
RAM_FINAL=1024 ./nas01.sh instalar        # instala; después crea los discos del RAID con serie fija
./nas01.sh configurar                     # sin CONFIRMO_RAID: muestra los discos y para (código 3)
CONFIRMO_RAID=1 ./nas01.sh configurar     # RAID, ext4, NFS, qnetd, red; reinicia y repite
./nas01.sh validar                        # 19 comprobaciones
```

**Validación:**
- instalación sin intervención: SSH a las 15:56 (unos 29 min con las dos VMs de prueba encendidas);
- los discos del RAID se conectan después de instalar: el preseed de VirtualBox particiona `/dev/sda`;
- serie fijada con `setextradata ... ahci/0/Config/PortN/SerialNumber`: Debian ve `ata-VBOX_HARDDISK_RAIZRAID1/2` (funciona en VirtualBox 7.2.22);
- sin `CONFIRMO_RAID=1` no se modificó ningún disco;
- primera pasada `cambios=9`, segunda `cambios=1` (ver incidente 13), tercera `cambios=0`;
- `validar`: 19/19 OK, incluidos RAID `[UU]`, montaje por etiqueta, export solo para `.10` y `.11`, puertos 2049 y 5403, una sola ruta por `10.10.17.1`, ping a `gw01-test` y salida a Internet **a través del router de prueba**.

**Incidente 13: `/etc/resolv.conf` reescrito al reiniciar.** La segunda pasada volvió a escribir `nameserver 1.1.1.1`.
- **Causa probable, no confirmada:** `dhcpcd` restauró el archivo al apagarse, porque la NIC NAT aún usaba DHCP antes del reinicio. Después ya no corre DHCP y la tercera pasada dio `cambios=0`.
- **Comprobación:** tras otro reinicio (SSH en 47 s), `resolv.conf` no cambió (mismo md5), el RAID se ensambló solo `[UU]`, `configurar` dio `cambios=0` y `validar` 19/19. Es coherente con la causa probable, pero no la demuestra.

**Incidente 14: falso negativo de la ruta por defecto en `validar`.** `ip route` termina la línea con un espacio.
- **Solución:** comparar con `grep` y contar las rutas.

**No probado:** discos de 120 GB, red host-only real, retirar la NAT del NAS y unir el QDevice al clúster.

## 19. Configuración de Proxmox como código [SCRIPT, solo comprobado] (29-nov-2026)

Script `aprovisionamiento/bootstrap/pve/pve.sh`. Pasos `nodo`, `cluster`, `qdevice`, `almacenamiento`, `plantilla` y `api`; cada uno acepta `--simular` y, sin él, exige `CONFIRMO=1`. Las NIC se detectan por la MAC que informa VirtualBox.

```
./pve.sh comprobar                    # solo lectura: compara el estado deseado con el real
./pve.sh nodo hq-xal-hv01 --simular   # muestra el diff de interfaces, hosts y repos sin cambiar nada
```

**Validación contra el laboratorio actual (solo lectura):** `comprobar` = 31 OK, `faltan=0`. Los dos nodos sin diferencias en red, `/etc/hosts`, repos y `corosync-qdevice`; clúster con 2 nodos, quórum y QDevice; NFS activo en ambos; snippet idéntico; plantilla 9000 con los 10 valores esperados; token y permiso de la API. Las simulaciones de `cluster`, `qdevice`, `almacenamiento` y `plantilla` informan que todo existe.

**Protecciones probadas:** sin `CONFIRMO=1` no hace nada; `api` se niega a ejecutarse sin terminal (el token no debe pasar por un asistente).

**No probado:** aplicar los pasos sobre un Proxmox recién instalado. Sin evidencia: `pvecm add --use_ssh`, `pvecm qdevice setup` desde el script e `import-from` de la imagen fijada `20261123-2671` (que Debian puede retirar).

**Hallazgo (sección 19):** hv01 y hv02 conservan la NAT temporal `nic2` (`nic3` en VirtualBox). `RETIRAR_NAT=1 ./pve.sh nodo <vm>` la quitaría del archivo de red; falta retirarla también en VirtualBox con la VM apagada.

## 20. Correo y DNS en contenedores sobre `hq-xal-ctl01` [SCRIPT] (29-nov-2026)

Código en `contenedores/correo/` (compose, configuración y zona interna) y `configuracion/correo/correo.sh`. Acceso a ctl01 por `raizadmin@10.10.15.20` saltando por hv01.

```
configuracion/correo/correo.sh comprobar             # solo lectura
CONFIRMO=1 configuracion/correo/correo.sh desplegar  # Docker + contenedores dns y mail
configuracion/correo/correo.sh validar               # 13 comprobaciones
```

| Contenedor | Imagen | Función | Memoria medida |
|---|---|---|---|
| `dns` | `coredns/coredns:1.12.1` | zonas `lab.litoralcafe.mx` (MX, SPF, DKIM `raiz2026`, DMARC) e `int.litoralcafe.mx`; reenvío a 1.1.1.1 | 16 MB |
| `mail` | `docker-mailserver:15` (v15.1.0) | Postfix, Dovecot, OpenDKIM, OpenDMARC; buzones `rsolis` e `imendoza`; sin antivirus ni antispam | 60 MB |

Contraseñas, clave privada DKIM y certificado autofirmado se generan en ctl01 (`/opt/raiz/correo`, permisos 600). No están en Git y no se mostraron.

**Validación:** `validar` 13/13 OK, con envío autenticado `rsolis` → `imendoza` por 587 (STARTTLS), cabecera `DKIM-Signature d=lab.litoralcafe.mx s=raiz2026` y firma verificada con `opendkim-testmsg` contra el DNS del laboratorio. Despliegue repetido: `cambios=0`, sin recrear contenedores. RAM disponible en ctl01 con todo en marcha: unos 550 MB de 967.

**Incidente 15: paquetes recomendados que faltaban.** Con `--no-install-recommends` no se instalaron `docker-cli` (comando `docker`) ni el soporte TLS de `swaks`. Además, `dnsutils` es un nombre de transición en Debian 13 y rompía la idempotencia.
- **Solución:** declarar `docker-cli`, `libnet-ssleay-perl`, `libio-socket-ssl-perl` y `bind9-dnsutils`.

**Incidente 16: falsos negativos en `validar`.** `swaks` no acepta `--tls-verify=0`, y la búsqueda del mensaje encontraba el archivo en `tmp/` antes de que Dovecot lo moviera a `new/`.
- **Solución:** quitar la opción y buscar solo en `new/` y `cur/`.

**Límites (sección 20):** el dominio de laboratorio solo resuelve en el DNS de ctl01, sin delegación pública. Tras `make destroy` + `make up` hay que repetir `desplegar`, y se generan una clave DKIM y unas contraseñas nuevas. No hay alertas del monitoreo por este correo (U1).

## 21. Monitoreo ligero con Gatus sobre `hq-xal-ctl01` [SCRIPT] (29-nov-2026)

**Decisión:** Gatus `v5.38.0` en lugar de Zabbix. Motivo: ctl01 tiene 1 GB y ya aloja correo y DNS, y Zabbix necesita servidor, web y base de datos. El profesor acepta herramientas alternativas justificadas; esto debe quedar en el ADR de monitoreo.

Código: `contenedores/monitoreo/compose.yaml`, `configuracion/monitoreo/inventario.tsv` y `configuracion/monitoreo/monitoreo.sh`. La configuración se genera desde el inventario más las VMs con `enabled = true` en `variables.tf` (registro automático). La cuenta `monitoreo@lab.litoralcafe.mx` la crea `correo.sh desplegar`; su contraseña solo existe en ctl01.

```
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh desplegar
configuracion/monitoreo/monitoreo.sh validar
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh probar-alerta
configuracion/monitoreo/monitoreo.sh tablero         # túnel SSH a http://127.0.0.1:8080
```

**Validación:**
- `validar`: 15/15 en verde (3 VMs desde `variables.tf`, gw01, hv01/hv02 con API, NAS con NFS y qnetd, correo 25/587/143, DNS);
- `probar-alerta`: se detuvo `raiz-correo-dns-1` a las 17:25:13; correo "servicios/dns-lab: Alert triggered" en `rsolis` a los **43 s**. DNS arrancado de nuevo a las 17:26:23; "Alert resolved" a las 17:27:29 (**66 s** después de volver);
- al terminar, 15/15 en verde; despliegues repetidos de correo y monitoreo con `cambios=0`; correo 13/13;
- memoria: Gatus 7–11 MB. ctl01 disponible: unos 516 MB de 967.

**Límites (sección 21):** el monitoreo está en el mismo ctl01 que el correo, así que si ctl01 cae nadie avisa. Las comprobaciones son de disponibilidad (ping o puerto), sin métricas de CPU ni RAM. Windows y nube están pendientes: se añaden solos al habilitar la VM en `variables.tf` o al definir `NUBE_URL`.

## 22. Recurso compartido SMB por sede y respaldo automático [SCRIPT, NAS real] (29-nov-2026)

**Acceso previo (lo hizo el responsable):** `ssh-copy-id usuario1@10.10.15.12` y `/etc/sudoers.d/90-raiz` con `NOPASSWD`, igual que deja `nas01.sh` en un NAS reconstruido.

Código: `aprovisionamiento/bootstrap/nas01/configurar-samba.sh` (en el NAS) y `configuracion/almacenamiento/{compartido.sh,raiz-respaldo.sh}`.

```
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # Samba en el NAS; smbclient y temporizador en ctl01
configuracion/almacenamiento/compartido.sh validar                # 11 pruebas de permisos desde ctl01
configuracion/almacenamiento/compartido.sh respaldo               # respalda y restaura en carpeta temporal
```

- **Recurso `sedes`** (SMB2/3, sin anónimo, solo en `10.10.15.12` y `10.10.17.12`): `xalapa/` solo para `ti`; `coatepec/`, `huatusco/` y `cordoba/` para su `planta-<sede>` y `ti`. `calidad-exportacion` solo atraviesa hasta `evidencias/`, donde tiene solo lectura (ACL POSIX con herencia).
- **Usuarios locales** hasta que exista el LDAP: `rsolis`, `imendoza`, `preyes`, `turibe` y las cuentas técnicas `calidad` y `respaldo`. Contraseñas generadas en el NAS (`/root/raiz-samba.env`, 600) y copiadas a ctl01 (`/root/raiz-smb/*.cred`, 600) sin mostrarse.
- **Recurso `respaldos`:** solo la cuenta `respaldo`. `raiz-respaldo` en ctl01 empaqueta `/opt/raiz` con su SHA256 y conserva 7; se ejecuta con un temporizador diario a las 02:30 (`Persistent=true`).

**Validación:**
- `validar` 11/11: escrituras permitidas y denegadas por sede, calidad lee pero no escribe en evidencias ni lista otras carpetas, TI escribe en todas, `respaldos` cerrado a otros usuarios, anónimo rechazado. El cliente Linux (ctl01, VLAN 1) llega al NAS por `10.10.17.12` **a través de gw01** (enrutamiento entre VLAN 1 y 17).
- `respaldo`: archivo de 16 KB en el NAS (`respaldo:respaldo 600`), SHA256 correcta, 51 archivos restaurados y 0 diferencias de configuración. 14,7 s en total.
- Despliegue repetido: NAS `cambios=0`; ctl01 sin cambios en la segunda repetición.

**Incidente 17: la comparación de ACL abortaba el script.** `grep` devuelve 1 si una carpeta nueva no tiene ACL de grupo, y `set -e` lo trataba como error.
- **Solución:** `|| true` en esa comparación; se repitió el despliegue y retomó donde quedó.

**Incidente 18: E/S muy lenta en las VMs con disco en NFS.** `dpkg` en ctl01 estuvo más de 10 min en estado `D` y el NAS mostró 83 % de espera de E/S, sin errores. NFS, RAID `[UU]` y VMs seguían bien.
- **Causa probable:** la cadena NFS `sync` → ext4 → RAID1 → VDI en `/home`, que está en un **HDD de portátil** (`sdb`, Toshiba MQ04, rotacional). Las operaciones con muchos `fsync` se vuelven muy lentas.
- **Impacto:** despliegues lentos y un RTO del simulacro más alto.
- **Opciones, pendientes de decisión:** caché de E/S del anfitrión en el controlador del NAS (exige apagarlo) o mover los VDI a SSD (exige reparticionar una NTFS).

**Límites:** no hay cliente Windows (A2) mientras no exista la VM Windows. El respaldo incluye secretos de ctl01 (necesarios para restaurar), protegidos por la cuenta `respaldo`. No se respalda todavía la base de datos de trazabilidad (está en la nube).

## 23. Runbook y RTO del contenedor de correo [MEDIDO] (29-nov-2026)

`docs/runbook.md`: detección, reconstrucción y RTO por componente (medido, estimado o sin medir) y deudas que hay que declarar en el simulacro.

**Simulacro del contenedor de correo:**

| Hora | Evento |
|---|---|
| 18:51:17 | `docker rm -f raiz-correo-mail-1` |
| 18:51:27 | Gatus marca `correo-imap`, `correo-smtp` y `correo-submission` en FALLA (**10 s**) |
| 18:51:27 | `CONFIRMO=1 make servicios` |
| 18:52:02 | contenedor recreado; correo y monitoreo `cambios=0` (**35 s**) |
| 18:53:04 | `make validar`: `fallos=0` en correo (13) y monitoreo (15) (**62 s**) |

**RTO medido: 107 s**, sin intervención manual. Datos, claves y contraseñas se conservaron (están fuera del contenedor).

**Hallazgo:** Gatus intentó enviar las alertas a las 00:52:21 UTC y falló con `dial tcp 10.10.1.20:587: connect: connection refused`, porque el canal de alerta es el servicio caído. Para el contenedor de correo la detección es el tablero o la API. Posible mejora: una segunda vía de alerta fuera de ctl01.

**Ruido:** docker-mailserver envió "Mailserver update available! [15.1.0 → 17.0.0]" a `postmaster` (redirigido a rsolis). Se puede desactivar con `ENABLE_UPDATE_CHECK=0`.

## 24. Directorio OpenLDAP en `hq-xal-ldap01` [SCRIPT] (29-nov-2026)

**Decisión:** `slapd` instalado directamente en la VM (la ficha permite contenedor o VM, F p.9). Ya hay tres servicios en contenedores y así se ahorra la RAM de Docker en ldap01. Acceso: `ssh -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10`.

```
CONFIRMO=1 configuracion/directorio/ldap.sh desplegar   # también dentro de make servicios
configuracion/directorio/ldap.sh validar                # 11 pruebas desde ctl01 por red
```

- **Árbol (F p.7):** `ou=personas` con `xalapa` (rsolis), `coatepec` (imendoza), `huatusco` (preyes), `cordoba` (turibe), `itinerantes` (calidad) y `temporales` (`tmp-cosecha01`, `shadowExpire` = 28-02-2027); `ou=grupos` con `ti`, `calidad-exportacion` y `planta-*`; `ou=servicios` con `keycloak` y `nas` de solo lectura. 23 entradas.
- **Seguridad:** sin `olcRootPW` (administración solo como root por `ldapi:///`); sin lectura anónima; las cuentas de servicio y los usuarios autenticados leen; `userPassword` solo sirve para autenticar. Contraseñas generadas en ldap01 (`/root/raiz-ldap.env`, 600); a ctl01 solo se copian `svc-keycloak` e `imendoza` para las pruebas.

**Validación:** 11/11. Anónimo sin acceso, servicio lee 6 personas y 6 OU pero no contraseñas, `imendoza` se autentica, contraseña incorrecta rechazada, un usuario no modifica a otro (`ldapmodify` código 50), grupos correctos, temporal con expiración. Despliegue repetido: `entradas=23 cambios=0`. Gatus 16/16 con `tcp://10.10.1.10:389`. `slapd` usa unos 25 MB; ldap01 con 730 MB disponibles.

**Incidente 19: falso negativo en `validar`.** La prueba "no modifica a otro usuario" usaba `a | ! b`, que es un error de sintaxis en bash. La modificación real sí estaba denegada (código 50, `sn` intacto).
- **Solución:** `! (a | b)`.

**Límites (sección 24):** LDAP sin TLS dentro de la VLAN 1 (resuelto en §27). Samba del NAS aún usa cuentas locales, no el LDAP. La contraseña de `keycloak` debe pasarse al responsable de Keycloak por un canal privado, nunca por Git ni por chat.

## 25. Caché de E/S del anfitrión en el NAS [MEDIDO] (29-nov-2026)

**Motivo:** incidente 18. Antes del cambio, una prueba de 300 escrituras de 4 KB con `oflag=dsync` daba **38,5 kB/s en el NAS** (~9 escrituras/s) y **17,1 kB/s en ctl01**, cuyo disco va por NFS.

**Procedimiento (ventana de 20:34 a 20:38):**
```
ha-manager set vm:101 --state stopped; ha-manager set vm:102 --state stopped; qm shutdown 100   # 57 s
ssh usuario1@10.10.15.12 'sudo systemctl poweroff'                                              # quórum siguió: 2 de 3 votos
VBoxManage storagectl ben-coa-nas01 --name SATA --hostiocache on
VBoxManage startvm ben-coa-nas01 --type headless                                                # SSH en 48 s; RAID [UU]; NFS activo en ambos nodos
ha-manager set vm:101 --state started; ha-manager set vm:102 --state started; qm start 100       # ctl01 por SSH en 51 s
```

| Prueba (`dd bs=4k count=300 oflag=dsync`) | Antes | Después |
|---|---|---|
| NAS, en `/srv/storage` (RAID1) | 38,5 kB/s | **8,3 MB/s** (~215×) |
| ctl01 (qcow2 sobre NFS `sync`) | 17,1 kB/s | **128 kB/s** (~7,5×) |

**Validación después:** `make validar` (correo, LDAP y monitoreo) y `compartido.sh validar`, todos `fallos=0`. El quórum volvió a 3 votos.

**Riesgo aceptado:** con la caché del anfitrión, un corte de luz o un cuelgue del anfitrión puede perder escrituras recientes del NAS, aunque el NAS haya confirmado el `fsync`. Es aceptable en un laboratorio; los respaldos siguen dentro del mismo NAS (deuda).

**Pendiente:** ctl01 sigue lento (128 kB/s) por la cadena qcow2 → NFS `sync`. Las opciones (export `async` o caché `writeback` en los discos de Proxmox) cambian la durabilidad y no se aplicaron. El NAS conserva una cadena de 5 instantáneas (discos diferenciales); no se tocó.

**Además:** el despliegue de Keycloak (§26, pendiente) se detuvo porque la conexión a Internet del anfitrión bajó a 7-14 kB/s. El `apt-get` quedó huérfano en idp01 y se terminó a mano; `dpkg --audit` sin problemas.

## 26. Restauración automática y RTO de DNS y Gatus [MEDIDO] (29-nov-2026)

**Cambios en el código:**
- `raiz-respaldo restaurar [nombre]` y `compartido.sh restaurar` (`CONFIRMO=1`): verifica el SHA256, detiene las pilas, guarda la versión actual en `/opt/raiz.antes-<fecha>`, extrae y arranca. Elimina el único paso manual del runbook (§3.6).
- Los despliegues ya no ejecutan `docker compose pull`: `up -d` descarga solo lo que falta. Con la red lenta del día (7-14 kB/s en el anfitrión), consultar el registro inflaba la recuperación.

| Prueba | Falla simulada | Recuperación | RTO hasta `make validar` = 0 |
|---|---|---|---|
| A | restaurar `/opt/raiz` desde `ctl01-raiz-20261130-025043.tar.gz` | `compartido.sh restaurar` (26 s) | **88 s** |
| B | `docker rm -f raiz-correo-dns-1` | `make servicios` (15 s) | **23 s** |
| C | `docker rm -f raiz-monitoreo-gatus-1` | `make servicios` (12 s) | **20 s** |

Las tres sin intervención manual. Al terminar: correo 13/13, LDAP 11/11 y monitoreo 16/16. ctl01 con ~555 MB disponibles. La copia `/opt/raiz.antes-20261130-025108` queda en ctl01 (contiene secretos, solo root).

## 27. LDAP con TLS obligatorio [SCRIPT] (29-nov-2026)

`configuracion/directorio/remoto.sh` (sección 2b) crea una **CA del laboratorio** en ldap01 (`/etc/ldap/tls`, clave 600) y un certificado para `hq-xal-ldap01` con SAN `IP:10.10.1.10`. Activa `ldaps:///` (636) y StartTLS con TLS ≥ 1.2, y pone **`olcSecurity: ssf=56`** en la base: rechaza binds y búsquedas en claro, pero sigue admitiendo la administración local por `ldapi` (ssf 71). `ldap.sh desplegar` instala el certificado público de la CA en ctl01 (`update-ca-certificates`).

**Validación:** `ldap.sh validar` 13/13, ahora con `-ZZ` (StartTLS obligatorio) y dos pruebas nuevas:
- bind en claro rechazado: `ldap_bind: Confidentiality required (13)`;
- LDAPS 636: `Protocol: TLSv1.3`, `Verify return code: 0 (ok)`.

Despliegue repetido `cambios=0`. Gatus 17/17 (comprobación nueva `hq-xal-ldap01-ldaps`). `make validar` sin fallos.

**RTO del servicio LDAP:** `systemctl stop slapd` a las 20:57:12; Gatus lo marcó en FALLA a los 31 s; `ldap.sh desplegar` lo levantó (`cambios=0`) y `ldap.sh validar` dio 13/13 a los **37 s** del corte (recuperación de 6 s).

**Keycloak (sin desplegar):** su código pasa a `ldaps://10.10.1.10:636`, con la CA montada en `conf/truststores` y `useTruststoreSpi=always`.

**Incidente 20: un heredoc anidado.** Al editar con Python, el heredoc `EOF` se cerró en un `EOF` del texto insertado, y bash intentó ejecutar dos líneas sueltas (`cambio`, `fi`), que fallaron sin efecto. `git status` confirmó que no hubo cambios.
- **Solución:** delimitador distinto (`PYEOF`).

## 28. Idempotencia de la cadena, *as-built*, estado y declaración de IA (29-nov-2026)

**Idempotencia de la cadena completa (G2):** `make check` dio `No changes` (código 0, 6 s); `make servicios` dos veces seguidas dio `cambios=0` en correo, LDAP y monitoreo (13 s y 12 s); `compartido.sh desplegar` `cambios=0`; `pve.sh comprobar` `faltan=0`; `make validar` sin fallos.

**Nuevos objetivos de solo lectura:**
- `make as-built` (`pruebas/as-built.sh`) genera `docs/as-built.md` desde `variables.tf`, los compose y el estado real (VirtualBox, Proxmox, servicios), sin `cipassword` ni llaves. Corregido un fallo: `ssh` dentro de `while read` consumía la entrada del bucle y solo salía la primera VM (`ssh -n`).
- `make estado` (`pruebas/estado.sh`) resume el laboratorio en una pantalla en ~6 s: RAM, VMs, quórum, NFS, HA, RAID y las comprobaciones de Gatus.

**Declaración de IA (E9):** borrador en `docs/declaracion-ia.md`, con lo generado, cómo se verificó, errores de la IA y fuentes. Pendiente de revisión y firma.

## 29. CI, guía de defensa, VLAN de usuarios con DHCP y VPN (código, sin desplegar) (29-nov-2026)

- **Integración continua (reto avanzado, P p.9):** `.github/workflows/validar.yml` ejecuta Gitleaks en todo el historial, `shellcheck -x` en todos los scripts y `tofu fmt -check` + `tofu validate` sin backend, en cada push a `main` y en cada PR. En local, el repositorio ya pasa las tres comprobaciones. Además: plantilla de PR y `CODEOWNERS` para la revisión entre integrantes (G4).
- **Guía de defensa:** `docs/defensa.md` (guion de 5 + 5 + 15 + 10 min, tabla del simulacro con RTO y preguntas probables con respuesta). Las de la nube quedan para el compañero.
- **VLAN de usuarios (R3) y DHCP (R5):** `configurar-router.sh` añade las VLAN 2, 18, 34 y 50 (`10.10.<v>.1/24`) y `dnsmasq` solo en ellas, con rango `.100-.250`, puerta `.1`, DNS `10.10.1.20` y dominio `int.litoralcafe.mx`. Ya no baja interfaces: solo levanta las nuevas (sin cortes). `validar-router.sh` comprueba las IPs y el DHCP.
- **VPN sitio-a-nube (S11), lado del laboratorio:** `gw01.sh vpn` + `configurar-vpn.sh`. WireGuard iniciado desde gw01, llave privada solo en `/etc/wireguard` (600) y cadena `RAIZ-NUBE` con reglas mínimas. Probado en un *namespace* de red aislado del anfitrión: primera pasada con cambios, segunda `cambios=0`. Guía del otro extremo: `docs/vpn-nube.md`.

**Acceso a gw01 (lo hizo el responsable):** `ssh-copy-id -p 2201` e instalación de `sudo` con `/etc/sudoers.d/90-raiz` (`NOPASSWD`, 440). La comprobación con `visudo` falló dentro de `su -c` porque su PATH no incluye `/usr/sbin`; se repitió como `sudo /usr/sbin/visudo -cf`: `parsed OK`.

**Despliegue en el gw01 real (R3 confirmado por el responsable):** `VM=hq-xal-gw01 SSH_PORT=2201 gw01.sh configurar` → `cambios=3` (dnsmasq, `/etc/network/interfaces` con copia en `.orig`, `/etc/dnsmasq.d/raiz.conf`), sin bajar interfaces. `gw01.sh validar` **14/14**: VLAN 1/17/33/49 y de usuarios 2/18/34/50, dnsmasq activo en UDP 67, reenvío, MASQUERADE persistida y salida a Internet. Segunda pasada `cambios=0`. `make validar` y Gatus 17/17 sin cambios en el resto del laboratorio.

**VPN en el gw01 real:** `gw01.sh vpn` instaló `wireguard-tools`, generó la llave (pública `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=`) y cargó la cadena `RAIZ-NUBE`; segunda pasada `cambios=0`. El túnel no se levanta hasta tener el extremo de Azure.

**Sin probar:** que un cliente real obtenga IP por DHCP en una VLAN de usuarios (no hay VM cliente por RAM).

---

## 30. Keycloak + Grafana desplegados en idp01 (29-nov-2026)

- **CPU de idp01:** Keycloak 26.8 (UBI 9) exige x86-64-v2; con `kvm64` no arranca. Excepción aprobada: solo idp01 usa `cpu_type = "x86-64-v2-AES"` (`variables.tf`, `main.tf`, regla 4 de las reglas del repositorio, ADR-01). `tofu plan` completo: `No changes`. Sin *Guru Meditation* en hv02 hasta ahora.
- **Despliegue:** `CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar`. Keycloak listo en ~2 min; realm `litoralcafe`, federación LDAP (6 usuarios sincronizados), 5 clientes OIDC con claim `groups`, MFA obligatorio para TI y Grafana con OAuth contra Keycloak.
- **Idempotencia:** segunda pasada `cambios=0` (solo reescribe la credencial de prueba de rsolis en ctl01).
- **Validación:** `keycloak.sh validar` → **8/8** (token de imendoza, grupo `planta-coatepec`, contraseña errónea rechazada, rsolis bloqueado hasta MFA, Grafana redirige a Keycloak).
- **Memoria medida en idp01:** Keycloak 650/768 MiB, Grafana 273/320 MiB, PostgreSQL 78/192 MiB; `available` 706 MB.

**Sin probar:** inicio de sesión interactivo en Grafana con navegador ni el alta de TOTP de rsolis (probados en §32).

---

## 31. Identidad dentro de la cadena, monitoreo y RTO [MEDIDO] (29-nov-2026)

- **Un solo punto de entrada (C1):** `make servicios` ahora despliega también Keycloak + Grafana (`keycloak.sh desplegar`) y
  `make validar` corre sus 8 pruebas. Pasada completa sobre lo ya desplegado: **85 s**, código 0, solo cambió la
  configuración de Gatus. `make validar`: **54 OK** (correo 13 + LDAP 13 + identidad 8 + monitoreo 20) en 13 s.
- **Monitoreo (S12):** Gatus acepta destinos `http://` (condición HTTP 200) y vigila `idp01-keycloak` (`:9000/health/ready`),
  `idp01-keycloak-oidc` (descubrimiento OIDC del realm) e `idp01-grafana` (`:3000/api/health`). 20/20 en verde.
- **Reintentos (incidente 26):** las lecturas de `kcadm` en `remoto.sh` pasan por `kget` (6 intentos con espera creciente).
- **RTO medido** con `pruebas/rto-identidad.sh` (`docker rm -f` de Keycloak y Grafana; PostgreSQL intacto):
  detección en Gatus **22 s**, `keycloak.sh desplegar` **139 s**, hasta `validar` 8/8 **38 s**: **RTO 199 s**.
  Gatus envió 6 correos (alerta y recuperación de las 3 comprobaciones). Evidencia: `docs/evidencias/rto-identidad-1.log`.
- **Después:** `make validar` = 0, `make check` = 0; `make as-built` ya lista las imágenes de idp01.
- Memoria antes de empezar: ctl01 568 MB, idp01 666 MB, hv02 631 MB disponibles.

## 32. SSO y MFA probados con navegador; congelamiento del anfitrión (30-nov-2026)

- **Acceso:** proxy SOCKS por ctl01 (`ssh -N -D 1080 -J root@10.10.15.10 raizadmin@10.10.15.20`) y Firefox con SOCKS v5.
- **S7 [VALIDADO]:** imendoza (LDAP) entró a Grafana con «Sign in with Keycloak»; Keycloak registró 3 sesiones.
- **X3 [VALIDADO]:** rsolis (grupo `ti`) escaneó el QR y Keycloak guardó la credencial `otp` sin acciones pendientes.
  En un login nuevo, Keycloak pidió el código de 6 dígitos y dejó entrar a Grafana (`uname=rsolis` en el registro).
  Solo con contraseña, la API devuelve `invalid_grant` sin token.
- **Prueba ajustada:** `validar` esperaba `not fully set up`, que deja de salir en cuanto rsolis registra TOTP.
  Ahora comprueba que la contraseña sola no da token, así que pasa antes y después del alta. Resultado: 8/8.
- **Eventos del realm:** `remoto.sh` activa `eventsEnabled` con caducidad de 7 días. El primer despliegue hizo 1 cambio
  y el segundo 0 (idempotente).
- **Grafana:** `mem_limit` 448m y `GOMEMLIMIT=300MiB`, porque con 320m sufrió OOM en el primer login OAuth (incidente 27).
- **Congelamiento (incidente 28):** a las 06:46, con el TOTP ya registrado, el anfitrión dejó de responder. Ya había
  1,26 GB en swap, y Firefox y Brave estaban abiertos junto con las 4 VMs; GNOME Shell llegó a 3,7 GB. El cierre de
  sesión tardó unos 4 min y las VMs se cortaron de golpe. Al encender: RAID `[UU]` con resincronización, fsck del
  journal de `RAID_RAIZ`, NFS de Proxmox inactivo durante unos segundos y quórum con QDevice. HA arrancó 101 y 102;
  ctl01 se arrancó con `qm start 100`. `make validar` = 0 cuando el correo terminó de arrancar.
  El diario del sistema (OOM o tareas colgadas) no se revisó porque hace falta sudo en el anfitrión.
- **Lección:** con el laboratorio encendido, usar un solo navegador y cerrarlo al terminar.
  El SOCKS se cae al reiniciar y Firefox responde «proxy rechazando conexiones»: hay que abrirlo de nuevo.

---

## 33. Portal de trazabilidad, nube en código, respaldo del portal y prueba de carga (07-dic-2026, noche)

Trabajo autónomo nocturno (con asistencia de IA, autorizado por el responsable).
- **Portal [VALIDADO en el laboratorio]:** `contenedores/portal` (Flask + gunicorn, PostgreSQL 17 `nube-db01`, Caddy con HTTPS).
  La consulta pública por lote no pide sesión; el alta de lotes y eventos exige SSO (cliente `portal-trazabilidad`) y un grupo
  `ti`, `calidad-exportacion` o `planta-*`. Usa código + PKCE + nonce, valida el `id_token` con JWKS y tiene CSRF.
  `make portal` lo despliega en ctl01 (`https://10.10.1.20:8443`, CA interna) como **copia de contingencia**.
  `portal.sh validar lab` = **10/10**: imendoza entra por Keycloak y registra un evento; CSRF falso → 400; tras salir → 401.
  Idempotente (segundo despliegue: `cambios=0`). En ctl01 usa 1 proceso de gunicorn y deja ~420 MB disponibles.
- **Secreto OIDC:** `keycloak-cliente.sh` registra la URL del portal y escribe solo el secreto en stdout. Viaja por tubería
  de idp01 al servidor, sin mostrarse (mismo patrón que Grafana).
- **Nube [EN CÓDIGO, sin desplegar]:** `aprovisionamiento/nube` (azurerm 4.x): VM B1s Debian 13, NSG con 80/443,
  UDP 51820 y SSH solo desde `admin_cidr`, IP con DNS `raiz-e01-trazabilidad.<región>.cloudapp.azure.com`, Blob
  `respaldos` con identidad administrada (sin llaves) y retención de 30 días, y etiquetas de la ficha. `tofu validate` OK.
  `nube.sh crear` encadena OpenTofu, cloud-init, VPN (`gw01.sh vpn`), portal y monitoreo; `nube.sh destruir` guarda la
  evidencia de C3. **Bloqueado:** no hay CLI de Azure ni sesión iniciada en el anfitrión.
- **Respaldo del portal [VALIDADO]:** `raiz-respaldo portal` hace `pg_dump` del portal local y, por la VPN, del de la nube
  (usuario `respaldo` con la llave de root de ctl01 limitada a `command="portal-volcado"`). Lo sube a
  `//10.10.17.12/respaldos/portal`. `portal-prueba` lo restauró en una base temporal: 3 lotes y 8 eventos.
  **Corrección:** el tar de `/opt/raiz` ya no incluye el directorio vivo de PostgreSQL (copia inconsistente);
  `restaurar-prueba` sigue en 0 diferencias.
- **Monitoreo:** `portal-lab` (nuevo tipo `https-interna://`: Caddy emite certificados internos de 12 h y la regla
  `> 48h` fallaría) → 21/21. El portal de la nube se añade solo desde `tofu output url_portal`.
- **Prueba de carga [MEDIDO, laboratorio]:** `make carga` (1 → 32 usuarios, 20 s por escalón). Línea base: 92 pet/s y
  p95 17 ms. Techo de ~117 pet/s desde 4 usuarios; con 32, p95 331 ms (SLO 500 ms) y 0 errores. CPU de la app 87 %
  (1 proceso, límite de un núcleo) y PostgreSQL 23 %. Gatus midió 3 → 254 ms durante el escalón de 32.
  Límite declarado: el generador y el portal comparten ctl01. Informe: `docs/evidencias/carga-lab-20261207-0125/`.
- **Proxmox desatendido [PROPUESTO, sin probar]:** `hv.sh iso <vm>` genera el `answer.toml` (NIC por MAC, solo el hash
  SHA-512 de la contraseña, llave SSH) y prepara la ISO. Falta `proxmox-auto-install-assistant`: el asistente pidió
  instalarlo en el anfitrión o en hv01 y la política de permisos lo bloqueó; queda para el responsable.

## 34. Ensayo de reconstrucción 2 con servicios e incidente 29 (07-dic-2026, 01:33-02:15)

Detalle en `docs/evidencias/reconstruccion-2.md`. `make destroy` 36 s, `make up` 4 min 55 s, `make servicios` 19 min 54 s
(tercer intento), `make validar` **65/65** y `make check` 0.
- **Incidente 29 [OBSERVADO, causa probable]:** durante el primer `make servicios` (descarga de imágenes en ctl01), hv02
  se reinició a las 01:42:18 y hv01 a las 01:43:25 (`VBox.log`: RESET iniciado por el invitado). En hv02 hay 38 s de
  retraso del reloj virtual al reiniciarse, `lvs`/`vgs` agotan el tiempo (22 s) y el enlace de corosync con hv01 cae
  desde las 01:40:19. El diario de hv01 se corta a las 01:40:48 con `firewall update time (27.925 seconds)`.
  Ambos nodos tenían recursos HA (`pve-ha-lrm: watchdog active`). Si pierden el quórum, el watchdog los reinicia.
  El anfitrión guarda todos los VDI en `/home` (`sda8`, **HDD TOSHIBA MQ04 rotacional**). El NVMe y el SSD
  del equipo no están montados. Explica también, con probabilidad, el reinicio simultáneo anterior sin causa.
  **No confirmado:** el mensaje del watchdog no llega al diario (el reinicio es abrupto).
  Mitigaciones propuestas, sin aplicar: VDI en disco sólido; `token` de corosync de 10 s; quitar HA durante despliegues pesados.
- **Archivos de 0 bytes tras el corte:** clave DKIM, certificado y zonas en ctl01. `correo/remoto.sh` ya regenera
  claves vacías o inválidas (`openssl pkey/rsa -check`), y `cuentas.env` se sanea de bytes NUL.
- **Falso OK en `correo.sh validar`:** `swaks` leía el resto del script (llega por stdin a `bash -s`) y el validador
  terminaba con 0 tras la primera FALLA. Corregido con `</dev/null` en `probar`.
- `make servicios` ahora incluye `compartido.sh desplegar` (respaldo diario de ctl01) y el portal.

## 35. ISO desatendida de Proxmox con el asistente en hv01 e incidente 33 (07-dic-2026, 09:25-09:50)

- El usuario instaló `proxmox-auto-install-assistant` y `xorriso` en hv01 (no en el anfitrión). `hv.sh iso` admite ahora `ASISTENTE=root@<nodo>`: sube ISO y `answer.toml` a `/var/tmp`, prepara la ISO allí y la baja; la limpieza va en `trap EXIT`.
- `redes.sh crear` registró las redes existentes (`~/.config/raiz/redes.env` faltaba; laboratorio ya montado, sin crear interfaces).
- Prueba 1 (contraseña aleatoria de prueba, no guardada): `validate-answer` OK y `prepare-iso` OK en hv01 (*Final ISO is available*), 254 s. Falló al bajarla: `/tmp` del anfitrión tiene 1,4 GB.
- Prueba 2 (destino `~/isos`): a los ~7 min **hv01 se reinició** (arranque 09:39:49). En su diario previo: `pvestatd status update time (10.2 s)`, `firewall update time (7.6 s)`; hv02 registró `token timed out (3000ms)` y salida de hv01. HA mantuvo el quórum con el QDevice; ldap01 volvió en hv01; ctl01 (sin HA) se arrancó a mano. `make validar`: 0 fallos en los 5 validadores.
- **Estado:** el asistente funciona (validado en hv01); la instalación desatendida sigue **sin probar de punta a punta** (falta RAM para una VM de prueba y no se puede reinstalar un nodo en uso). Restos borrados en hv01 y en `~/isos`.
- **Lección:** mover GB por la E/S de un nodo dispara el incidente 29. No repetir `ASISTENTE=` hasta aplicar `pve.sh corosync` o mover los VDI a disco sólido; mejor instalar el asistente en el anfitrión.
- **TOTP de rsolis re-registrado (X3, VALIDADO)** tras la reconstrucción de idp01: alta del QR a las 09:55 (`UPDATE_TOTP`, credencial `otp`, sin acciones pendientes). El segundo login no pidió código porque reutilizó la sesión SSO de Keycloak (salir de Grafana no la cierra). Tras cerrar la sesión con `kcadm create users/<id>/logout`, el login de las 10:00:39 pidió contraseña y código de 6 dígitos. `keycloak.sh validar`: 0 fallos.

## 36. VDI del laboratorio movidos al SSD NVMe (07-dic-2026, 10:50-11:25)

- El usuario redujo la NTFS del NVMe (ADATA LEGEND 700) y creó `nvme0n1p3` (118 GB, ext4, etiqueta y PARTLABEL `raiz-vms`), montada en `/srv/raiz-vms` por `LABEL` en `/etc/fstab` (`noatime,nofail`).
- Con todas las VMs apagadas: `VBoxManage movevm <vm> --type basic --folder /srv/raiz-vms` (mueve los snapshots y conserva el registro). NAS 696 s (50 GB), hv01 367 s, hv02 238 s, gw01 82 s. Los 35 discos quedaron en `/srv/raiz-vms` (87 GB, 26 GB libres). `VBoxManage setproperty machinefolder /srv/raiz-vms`.
- `prueba-unattended/01-crear.sh` y `02-desatendido.sh` leen ahora la carpeta por defecto de VirtualBox en vez de fijar `~/VirtualBox VMs` (regla 8).
- Escrituras 4k con `dsync`: SSD 708/s frente a HDD 40/s (**~18×**).
- Arranque ordenado: NAS con NFS y `[UU]` en ~40 s; quórum de 3 votos 53 s después de encender hv01+hv02; HA arrancó 101/102 (estaban en `stopped`); `qm start 100`.
- `make validar` a las 11:20:57: **0 fallos en los 5 validadores** (el intento de las 11:20:15 dio 7 fallos de Keycloak/Grafana porque idp01 aún arrancaba).
- Atenúa los incidentes 18, 29 y 33 (E/S del HDD); falta comprobar en uso que ya no se congelen los nodos. `pve.sh corosync` sigue sin aplicarse.

## 37. Token de corosync de 10 s y limpieza de snapshots (07-dic-2026, 11:40-12:20)

- `pve.sh corosync --simular` mostró el diff esperado (`token: 10000`, `config_version` 3 → 4). `CONFIRMO=1 pve.sh corosync` lo aplicó con quórum; ambos nodos leen `runtime.config.totem.token = 10000` y `config_version = 4`, quórum de 3 votos sin cortes y HA intacta. Segunda ejecución: `OK token de corosync = 10000 ms` (idempotente). `pve.sh comprobar`: `faltan=0`. **Incidentes 29 y 33: mitigación aplicada** (VDI en SSD §36 + token de 10 s); a cambio, HA detecta una caída real unos 7 s más tarde.
- Snapshots (con confirmación del usuario): apagado ordenado (HA 101/102 a `stopped`, `qm shutdown 100`, ACPI de hv01+hv02, NAS y gw01, en 1 min) y `VBoxManage snapshot <vm> delete` de los 15 más antiguos. Quedan `gw01-listo` y `plantilla-debian` (NAS, hv01, hv02). SSD: 87 → 74 GB usados (38 GB libres). Encendido en orden: NAS listo 12:15:11, quórum y NFS 12:16:12; `make validar` a las 12:18:30: **0 fallos en los 5 validadores**.
- Retirar la NAT temporal (`nic3`) **sigue pendiente a propósito**: con `RETIRAR_NAT=1`, `nodo-remoto.sh` deja `vmbr0` sin gateway, y hoy la ruta por defecto de los nodos es la NAT (`10.0.4.2`). Hace falta antes una ruta por gw01.

## 38. Sede NUBE desplegada en Azure (07-dic-2026, 12:33-12:43)

- `az login` y variables en `~/.raiz_secrets.env` (usuario). `nube.sh requisitos`: todo OK. Etiqueta `responsable` = matrícula sin `z` (la `z` es solo del correo institucional).
- **Incidente 34:** `tofu apply` en `southcentralus` dio `403 RequestDisallowedByAzure`. La política *Allowed resource deployment regions* de Azure for Students solo permite `northcentralus`, `belgiumcentral`, `swedencentral`, `brazilsouth` y `norwayeast` (`az policy assignment list`). Además `Standard_B1s` no se ofrece en `northcentralus`. **Solución:** `ubicacion = northcentralus`, `tamano_vm = Standard_B2ats_v2` (2 vCPU AMD, 1 GiB). El plan reemplazó el grupo de recursos vacío (confirmado por el usuario).
- `apply`: 13 recursos creados, 1 destruido (RG vacío). IP `172.183.19.197`, `https://raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com`.
- **Incidente 35:** `nube.sh vpn` fallaba con `Permission denied` en `/etc/wireguard/nube.key`, porque en `sudo wg pubkey < archivo` la redirección la abre el usuario sin privilegios. **Solución:** `sudo sh -c 'wg pubkey < …'`. Después: `OK tunel y reglas RAIZ-NUBE`.
- **Incidente 36:** `portal.sh desplegar nube` daba `Unsupported state file format` porque `tofu output` no tenía `TF_ENCRYPTION`; `monitoreo.sh` omitía la nube sin avisar por la misma causa. **Solución:** ambos cargan `~/.raiz_secrets.env` en un subshell antes de `tofu output`. Portal y monitoreo desplegados en 65 s.
- **Validación:** `/salud` → `{"base_de_datos":"ok","estado":"ok","lotes":3,"sso":true}`; túnel con handshake reciente; `portal.sh validar nube` 10/10 en 4 de 5 ejecuciones (una tuvo 4 FALLA en salud y redirección a Keycloak, sin causa identificada); `make validar` 0 fallos con `OK nube-portal` en Gatus. Respaldo a objetos programado (timer diario 03:30 UTC). La VM usa ~430 de 898 MiB.
- **Estado:** desplegado y validado; falta medir costo y destruir con evidencia (`make nube-destroy`, E8/C3). `nube.sh crear` completo de punta a punta, tras las correcciones, aún sin repetir.

## 39. Copia del portal en ctl01 detenida y respaldos de la nube validados (07-dic-2026, 12:45-12:52)

- Decisión del usuario: la nube queda encendida y el portal vive allí; la copia de ctl01 sobraba (~116 MiB). `portal.sh detener lab` hace `compose down` y renombra `compose.yaml` → `compose.yaml.detenido`, para que `raiz-respaldo restaurar` no la vuelva a arrancar (datos intactos; `desplegar lab` la recrea). ctl01: 427 → **566 MB disponibles**.
- `Makefile`: `PORTAL ?= nube`. `make validar` valida el portal de `$(PORTAL)`; `make servicios` despliega la copia local solo con `PORTAL=lab`. Gatus: `portal-lab` comentado en `inventario.tsv`.
- **Incidente 37:** con la base local detenida, `portal-volcado` subía un volcado `portal-lab` vacío de 4 KB: en `sh` sin `pipefail`, `pg_dump | gzip` sale con el código de `gzip`. **Solución:** `portal-volcado` comprueba que la base corre, y `raiz-respaldo portal` omite `lab` si está detenida.
- **Incidente 38:** `raiz-respaldo portal-prueba` usaba el contenedor de la base de ctl01 y fallaba con `No such container`. **Solución:** restaura en un `postgres:17-alpine` temporal (`--network none`, 128 MiB, se borra al salir), esperando a que responda por TCP (el servidor de inicialización solo usa socket).
- **A5 validado:** volcado de la nube al NAS por la VPN (SHA256 correcta), restauración temporal `lotes=3 eventos=12`; `portal-respaldo-objetos.service` en la nube subió `trazabilidad-20261207-185025.sql.gz` a Blob (`Result=success`).
- `make validar` 0 fallos (portal de la nube incluido), `portal.sh validar nube` 0 fallos tras redesplegar `portal-volcado`, `make check` = 0.

## 40. Carga y RTO del portal en la nube; diagrama, README y ADR-07 (07-dic-2026, 12:53-12:58)

- `pruebas/carga.sh` y `pruebas/rto-portal.sh` cargan `TF_ENCRYPTION` para leer `tofu output` (mismo fallo que el incidente 36). `rto-portal.sh` acepta `lab|nube` (por defecto `nube`), y `make carga` usa `$(PORTAL)`.
- **Carga (T2)**, desde ctl01 hacia la URL pública: 1-32 usuarios, 20 s por nivel, hasta **141 pet/s con p95 269 ms y 0 % de errores**. Ningún nivel salió del SLO (p95 ≤ 500 ms). CPU del contenedor app hasta 91 % de un núcleo, PostgreSQL 9 %, app 103 MiB; Gatus midió el portal entre 64 y 72 ms durante la prueba. La latencia base de ~205 ms es constante desde 1 usuario: probablemente es el establecimiento de conexión TLS por petición hasta Azure, no saturación (sin verificar). Informe: `docs/evidencias/carga-nube-20261207-1254/`.
- **RTO (H3)** con `docker rm -f` de app y caddy en la nube: Gatus lo detecta en **19 s**, redesplegado en 38 s, validado 10/10 y Gatus en verde a los **52 s** (`docs/evidencias/rto-portal-nube-1.log`).
- Documentos: diagrama (`docs/diagramas/arquitectura.md`) con la nube como desplegada y la copia de ctl01 como detenida; README con SSD recomendado, Azure CLI, regiones permitidas y tiempos de la nube; runbook con el RTO medido; **ADR-07** (ubicación de servicios frente a la referencia, exposición a Internet y código de función `gw`), pendiente de firma.

## 41. Reproducción en otra máquina: laptop Intel (10/11-dic-2026) [PARCIAL, con evidencia]

Equipo: Debian 13, i5-1235U (Intel 12ª gen, VT-x), 15 GB RAM, NVMe; VirtualBox 7.2.22. Primera prueba en Intel.

**Validado en la laptop:**
- Capa 0 completa con `make bootstrap`: ISOs con SHA256 verificada, redes detectadas por IP/MAC (quedaron `vboxnet2/3` porque ya existían `vboxnet0/1`: la regla 8 funcionó), gw01 configurado, NAS 18/18 (RAID1 `[UU]`, NFS, QDevice).
- **Proxmox desatendido de punta a punta** (`hv.sh iso`, después `hv.sh instalar`): hv01 y hv02 instalados solos (~5 min cada uno), NIC de gestión elegida por MAC y llave SSH de root desde `answer.toml`. Ya no es "sin probar".
- `pve.sh`: nodos (`cambios=0` al repetir), clúster de 2 nodos, QDevice, NFS, plantilla 9000, token de corosync y token de la API guardado sin mostrarse: `pve.sh comprobar` **faltan=0**.
- `make reconstruir` retoma lo que ya existe, sin pedir contraseña.

**Corregido en el código a raíz del ensayo** (cada uno es un commit): descarga de ISOs con reintentos y mirrors cercanos (cdimage redirige a Suecia y cortaba); aviso de versión de VirtualBox (con 7.2.6 la post-instalación de gw01 falló); validación de Internet por ICMP o TCP 443; `make herramientas`; limpieza del `answer.toml` temporal; espera a quórum tras `pvecm create`; `accept-new` y `llaves-host.sh` (sustituye el `ssh-keygen -R` manual del ensayo 2); `secretos.sh` detecta una llave pública ajena (el archivo venía de otro equipo); mínimo de RAM libre; `PARALELO` en `make up`.

**No logrado:** `make up` no termina estable en la laptop. hv01 se colgó tres veces al crear o arrancar ctl01/ldap01; hv02 nunca falló con idp01.

- **Incidente 39 (causa raíz vista):** consola de hv01: `RIP: vmx_vmexit+0x6 [kvm_intel]` y `CPU 1/KVM exited with irqs disabled` a los 388 s de arrancar. El KVM de Proxmox **anidado sobre VirtualBox en Intel** falla en el `vmexit` de una VM; ese CPU queda bloqueado y después vienen `rcu stall`, la pérdida de SSH (el ping sigue respondiendo) y la caída de la API. Descartados con medición: RAM del anfitrión (1,7-1,8 GB libres, sin swap), RAM de hv01 (2 GB de VMs en 4,6), NFS/NAS (carga 0, RAID sin resync, sin errores) y *split lock* (sin trampas en `dmesg`). Es la misma familia que los *Guru Meditation* en AMD (regla 4). **Sin resolver.** Correlación sin probar: las VMs de hv01 usan CPU `kvm64` y la de hv02 (estable) `x86-64-v2-AES`. El log de VirtualBox muestra además un `SUSPENDED` de hv01 a las 02:26 (¿suspensión de la laptop?).
- Hubo un primer congelamiento con 1,1 GB libres en el anfitrión (navegador abierto): `make reconstruir` ahora se detiene con menos de 1500 MB.

- **Experimento de CPU (02:09-02:50):** con `TF_VAR_cpu_type_defecto=x86-64-v2-AES` (y `PARALELO=1`), `make up` terminó (9 min), `make check` sin cambios y `make servicios` llegó a descargar imágenes de Docker en ctl01. hv01 volvió a fallar dos veces con **el mismo oops** (`vmx_vmexit+0x6`, ahora a los 751 s): el modelo de CPU lo **retrasa, no lo evita**. La instrucción que falla (`8f 00`, `pop (%rax)`) es la primera escritura de KVM tras la salida de la VM anidada, con un puntero basura leído de su pila: VirtualBox devuelve un estado de CPU corrupto a hv01 al salir de la VM anidada. Es un fallo de la emulación de VT-x anidado de VirtualBox 7.2.22 en Intel, no del código.
- **HA validado de paso:** al caer hv01, `vm:101` (ldap01) se reubicó sola en hv02 (`service vm:101 (hq-xal-hv02, started)`), con quórum gracias al QDevice.

**Conclusión para C1:** el código reproduce la Capa 0 y Proxmox en otra máquina y en otra arquitectura (Intel) sin pasos manuales (`make reconstruir`, una sola pregunta al inicio). La capa de VMs depende de la virtualización anidada de VirtualBox, que en Intel falla en `kvm_intel` dentro de hv01; reproducible solo en AMD por ahora. Opción para quien reproduzca en Intel: Proxmox en metal o en otro hipervisor con VT-x anidado (sin probar).

## 42. Laboratorio completo en la laptop Intel sin KVM (11-dic-2026, 02:40-05:50) [VALIDADO, con evidencia]

Solución del incidente 39: las VMs de Proxmox corren **sin KVM** (`kvm: 0`, emulación TCG de QEMU). hv01 ya no ejecuta VMX anidado, así que el `vmexit` corrupto de VirtualBox no puede ocurrir. Prueba a mano: con `qm set --kvm 0` ctl01 respondió por SSH en 2 min. Pasado al código (`9aa7768`): `bootstrap.sh` crea `~/.config/raiz/equipo.env` según el fabricante de la CPU (en Intel `SIN_KVM=1` y `TF_VAR_cpu_type_defecto=x86-64-v2-AES`; en AMD nada cambia), `pve.sh` pone `kvm: 0` en la plantilla 9000 (los clones lo heredan) y lo comprueba, y el `Makefile` incluye el perfil.

**Resultado (`make reconstruir`, 05:21-05:49):** `make validar` **64/64** (correo 13, LDAP 13, identidad 8, portal 10, monitoreo 20), `make check` sin cambios. Evidencia: `docs/evidencias/reconstruccion-20261211-0521.txt` (en la laptop). Desde las 02:40, hv01 no volvió a fallar.

Esa última pasada encontró las VMs ya creadas y retomó (servicios 1600 s, casi todo Keycloak sin JIT). La cadena desde vacío se completó **en varias pasadas**, corrigiendo un fallo en cada una. **Falta medir una pasada única desde vacío en modo TCG.**

Fallos encontrados en el camino:
- Docker de ctl01: `unable to find user nonroot` en CoreDNS. El almacén de imágenes quedó corrupto porque ctl01 murió dos veces a mitad de una descarga (incidente 39). Solución: `docker system prune -a` (ctl01 sin datos aún) y repetir.
- **Incidente 40:** el primer arranque de Keycloak pasó de los 10 min fijos (288 s solo el bootstrap; más la compilación). `ESPERA_KEYCLOAK_MIN` (45 sin KVM; `c3db7d1`).
- **Incidente 41:** `kcadm.sh` (cliente Java) murió con `SIGSEGV` (código 134) en código compilado por C1 (`LinkedHashMap.get`). El JIT no tolera la emulación TCG; el servidor Keycloak sí arrancó. Con `KC_OPTS=-Xint` y con `-XX:TieredStopAtLevel=1` funcionó (rc=0); se usa `-Xint` solo cuando `SIN_KVM=1` (`2fe4b2b`).
- **Incidente 42:** Gatus no llegaba a hv02 ni al NAS (5 fallos de monitoreo). ctl01 sale a la red de gestión por el puente de hv01 con su propia MAC, y VirtualBox descarta esas tramas si la NIC 1 no está en modo promiscuo. En el equipo original se había puesto a mano. `hv.sh` lo pone al crear y lo corrige en caliente en `instalar` (`3737907`).

**Conclusión para C1:** el laboratorio se reproduce completo en otra máquina y en otra arquitectura (Intel) solo con código, con un costo: más lentitud sin KVM, sobre todo Keycloak.

## 43. Xalapa pasa al modo distribuido (14-dic-2026) [PARCIAL]

- Fusionadas `sede/coa` y `sede/hua` (llaves públicas y `wg.pub`); `main` subido (`3b31512`).
- `CONFIRMO=1 sedes/xal/migrar.sh todo`: idp01 fuera de HA y detenida, NAS en 10.10.1.12, gw01 sin las VLAN de otras sedes, correo y Gatus detenidos en ctl01.
- Comprobado desde ctl01: DNS externo resuelve, LDAPS (10.10.1.10:636) y SMB (10.10.1.12:445) abiertos, portal `healthy`.
- El DNS secundario aún no tiene `lab.` (falta el túnel con Coatepec).
- `make check`: 0 add, 0 change, 1 destroy (idp01). **No aplicado.**
- Respaldo del portal de la nube en el NAS (`portal-nube-20261214-234932.sql.gz`); `portal-prueba`: 3 lotes, 8 eventos.
- ldap01 migrada en caliente a hv01 (`ha-manager migrate`); LDAPS verifica. hv01 queda con 399 MB disponibles, sin usar swap.
- `make nube-up` reemplazaría la VM de Azure (`custom_data`): revisar antes de aplicar.
- Pendiente: apagar hv02, nube como hub, `enlaces.sh`.

Incidentes:
- `migrar.sh idp01` fallaba con *Host key verification failed* (`ssh` de hv01 a hv02 por nombre). Ahora consulta el estado con `pvesh`.
- `make check` fallaba con *Invalid character* en `deshabilitar`: `-include` de make conserva las comillas del perfil. El `Makefile` las quita.

## 44. La nube pasa a ser el hub de las sedes (14-dic-2026) [PARCIAL]

- `make nube-up` reemplazó la VM de Azure. Hub WireGuard activo; handshake de gw01 (Xalapa). Keycloak y portal desplegados; `/salud` 200.
- Portal nuevo: 3 lotes y 7 eventos (datos semilla); el volcado previo tiene 3 y 8. Restaurado el mismo día con ese volcado (`psql --single-transaction`): 3 lotes, 8 eventos, `/salud` 200.
- Pendiente: handshake de Coatepec y Huatusco, `monitoreo.sh desplegar` (necesita el correo de Coatepec), `identidad.sh validar`, `enlaces.sh`.

Incidentes:
- La VM recreada conserva la IP con otra llave de host: SSH daba `rc=255`. `nube.sh` borra la entrada antigua.
- `hub.sh` perdía la llave privada de `wg-lab` con `wg syncconf` (sin handshake); ahora la vuelve a cargar.

Actualización: Coatepec con túnel (handshake, SMTP 587 y zona `lab.` en ctl01). Gatus desplegado en la nube: 12 OK y 8 en falla, todas de Huatusco y Córdoba, aún sin túnel. Hubo que borrar de `known_hosts_raiz_sedes` la llave de la VM de prueba de Coatepec (13-dic).

Actualización: Huatusco con túnel. `CONFIRMO=1 sedes/xal/enlaces.sh todo` sin errores: réplica LDAP en srv01, copia de respaldos NAS a srv01 (diaria 04:15) y zona `lab.` en ctl01. Gatus: solo fallan las 4 comprobaciones de Córdoba. Falta que Huatusco repita `validar`.

## 45. Córdoba: Active Directory en Windows Server 2025 Core (15-dic-2026) [VALIDADO, verificado desde la nube]

Cuarta sede, en el equipo Windows del compañero (Alexander), con `sedes\cor\sede.ps1` y `dc01.ps1`, que hasta hoy
nunca se habían ejecutado. Secuencia: `requisitos`, `precarga`, `redes`, `crear-gw`, `configurar`, `crear-dc`,
`configurar-dc`. El router Debian (`ben-cor-gw01`) y el DC (`ben-cor-dc01`, Server Core, 3072 MB) quedaron arriba.

- `configurar` del router: `cambios=9` la primera vez y `cambios=0` al repetir (idempotente). Llave pública
  `x7X7SjuL…` publicada en `sedes/cor/wg.pub` (rama `sede/cor`, fusionada en `main`).
- `make nube-hub` dio de alta el par: `10.20.15.5` con `10.10.48.0/20`. Las cuatro sedes tienen par en el hub.
- `configurar-dc`: `base` (IP 10.10.49.10/24 y regla ICMP), `bosque` (`ad.litoralcafe.mx` / `LITORAL`, DSRM dentro
  de la VM) y `post` con `cambios=28`: 7 OU (Sedes con las cuatro plantas, Itinerantes, Temporales, Grupos),
  5 grupos y 6 cuentas (`rsolis`, `imendoza`, `preyes`, `turibe`, `calidad`, `tmp-cosecha01`); `rsolis` administra
  el dominio. Las contraseñas quedan solo en `C:\raiz\cuentas.txt`, restringido a Administradores.

Verificado desde la VM de Azure, por el túnel (no por la salida del script en el equipo de Alexander):

- Puertos abiertos en 10.10.49.10: 53 (DNS), 88 (Kerberos), 389 (LDAP), 445 (SMB), 636 (LDAPS), 3268 (catálogo global).
- DNS de AD: `_ldap._tcp.ad.litoralcafe.mx` devuelve el SRV y `ben-cor-dc01.ad.litoralcafe.mx` resuelve a 10.10.49.10.
- Consulta LDAP al rootDSE (socket crudo desde la nube): `defaultNamingContext=DC=ad,DC=litoralcafe,DC=mx`,
  `dnsHostName=ben-cor-dc01.ad.litoralcafe.mx`, `domainFunctionality=10` (Windows Server 2025).

**No verificado:** las 6 cuentas y los grupos; el script los reporta, pero haría falta una consulta LDAP autenticada.
Falta `sede.ps1 validar` del lado de Alexander.

Incidentes (los tres primeros, corregidos y empujados):

- `$RED` (la red de la sede) pisaba al hash `$Red` de `red.conf`: PowerShell no distingue mayúsculas en los nombres
  de variable y con `Set-StrictMode` fallaba `$Red.DEBIAN_IMG` en `requisitos`. El hash pasa a `$RedConf` (`6f02180`).
- `precarga` moría con «SHA512SUMS no lista la imagen» tras bajar 3 GB: Debian sirve ese archivo sin `Content-Type`
  e `Invoke-WebRequest` devolvía `byte[]`. Ahora se decodifica a texto (`56c635b`).
- El paso `post` fallaba con `InitializeDefaultDrives`: `Import-Module ActiveDirectory` crea la unidad `AD:` y eso ya
  necesita ADWS. La espera prevista estaba *después* del import. Ahora se omite la unidad
  (`ADPS_LoadDefaultDrive=0`) y se espera a que ADWS esté `Running` (`864cbc2`).
- **Sin corregir:** la instalación desatendida de Windows se detiene en «Select location to install Windows Server»
  y luego da «error selecting this partition». Hubo que borrar la partición a mano y pulsar Next; después siguió sola.
  Se perdió así casi todo el `Esperar-Invitado 90` de `crear-dc`.
- **Sin corregir:** tras promover, `guestcontrol` pierde la sesión («Error starting guest session») y el reinicio que
  el script tiene previsto no llega a ejecutarse. `NTDS`, `kdc` y `Netlogon` quedaron detenidos hasta que Alexander
  hizo `Restart-Computer -Force` dentro de la VM. Con eso arrancaron los cuatro servicios y abrieron los puertos.
- El equipo de Alexander no tenía llave SSH propia, así que el router nació sin ella y `configurar` daba
  `Permission denied (publickey)`. Se generó con `ssh-keygen` y se recreó el router (cloud-init solo inyecta las
  llaves en el primer arranque).
- Hyper-V quedó activo (`HypervisorPresent=True`) toda la sesión: VirtualBox funciona, pero la instalación fue lenta.

## 46. Pruebas con las cuatro sedes encendidas (15/16-dic-2026) [VALIDADO, con evidencia]

Primera ventana con Xalapa, Coatepec, Huatusco, Córdoba y la nube arriba a la vez, con handshake fresco en los
cuatro pares del hub. Evidencia: `docs/evidencias/rto-ldap-replica-20261216.log`.

**`sedes/nube/identidad.sh validar`: 8/8.** Keycloak listo; el *realm* `litoralcafe` publica su configuración OIDC;
`imendoza` (cuenta del OpenLDAP de Xalapa) obtiene token del Keycloak de Azure y el token trae su grupo
`planta-coatepec`; contraseña incorrecta rechazada; `rsolis` (TI) **no** obtiene token solo con contraseña, porque
el MFA se lo exige; Grafana (Huatusco) responde y redirige el inicio de sesión a Keycloak. Tres sedes y la nube
encadenadas en una sola prueba.

**`sedes/nube/monitoreo.sh validar`: 20/20.** Las cuatro comprobaciones de Córdoba (`ben-cor-dc01`, su DNS, su LDAP
y el router) pasan por primera vez. Hasta hoy fallaban por falta de túnel.

**Alerta por correo desde Gatus: validada de extremo a extremo.** Se disparó sola al detener ldap01 para la prueba
siguiente, y se siguió el mensaje completo: Gatus en Azure (10.20.15.1) → Postfix de Coatepec → Dovecot LMTP →
buzón de `rsolis@lab.litoralcafe.mx`, `status=sent`. Igual el correo de resolución.

| Momento (UTC) | Hecho |
|---|---|
| 05:05:24 | ldap01 detenida |
| 05:06:04 | Gatus dispara la alerta (+40 s) |
| 05:07:33 | Postfix entrega el aviso (`status=sent`) |
| 05:09:03 | ldap01 rearrancada |
| 05:10:11 | autenticación estable otra vez (+68 s) |
| 05:11:03 | Postfix entrega la resolución |

**Conmutación de LDAP a la réplica de Huatusco: PARCIAL. No es transparente.** Keycloak tiene las dos URL
(`identidad.sh` línea 20: `ldaps://10.10.1.10:636 ldaps://10.10.33.10:636`), pero con la primaria caída solo
**16 de 28** peticiones de token tuvieron éxito (57 %); antes de la prueba, 4 de 4. Primer fallo a los 24 s de
detenerla. El directorio no se pierde (la réplica responde y Gatus la ve verde), pero el servicio queda degradado
en lugar de conmutar sin que se note.

- Corte con `ha-manager set vm:101 --state stopped`, no `qm stop`: con HA, `qm stop` la reiniciaría sola.
- La sonda cortaba a los 8 s (`curl --max-time 8`): un «fallo» puede ser un rechazo o una espera larga. Para quien
  inicia sesión es lo mismo, pero el número no distingue entre ambos.
- **Sin confirmar:** que Keycloak alterne entre las dos URL en vez de descartar la que no responde. No se revisó
  el grupo de conexiones LDAP. **Decisión:** se documenta como limitación conocida y no se toca antes de la
  entrega; cambiar la identidad a estas alturas tiene más riesgo que beneficio.
- **Sin explicar:** dos fallos sueltos a +159 s y +168 s del rearranque, con ldap01 ya arriba. No se reprodujeron:
  una medición posterior dio 8 de 8 tokens en 1.1-1.9 s.

Al terminar: ldap01 arriba y en HA, Gatus 20/20 sin fallas, sonda y archivos temporales borrados de ctl01.

**Sigue pendiente:** SSO y MFA por navegador (hasta ahora probados por API), las 6 cuentas de Córdoba (necesitan
un *bind* autenticado), apagado y encendido completo de las sedes, y recreación de la nube en frío.

## 47. Ensayo de reconstruccion de mail01 en Coatepec (16-dic-2026) [VALIDADO; destapo 5 defectos]

Primer ensayo real de «destruir un componente y reconstruirlo solo con codigo» (H2), hecho por Daniel en su
equipo con `sedes/comun/sede.sh coa borrar mail01` y luego `crear`, `servicios` y `validar`. Salio de la pregunta
«si el profesor pide tirar una maquina, que hacemos»: al escribir el procedimiento aparecio que recrear mail01
regeneraba las contrasenas del correo, y que Gatus guarda esa credencial **copiada** en Azure. Habria dejado las
alertas rotas en silencio.

Resultado final del ensayo, con el codigo ya corregido:

| Comprobacion | Resultado |
|---|---|
| `servicios` en la VM recreada | exit=0 en 191 s; `cuentas.env` y `raiz2026.private` restaurados |
| Hash de `cuentas.env` | igual al respaldo (`b66be394…`) |
| Hash de la clave DKIM | igual al respaldo (`3b147c9c…`); el primario publica la misma DKIM que antes de borrar |
| Serial del primario | hora Unix (`1797404144`, luego `1797404494`) |
| `validar` | 13/13 |
| `servicios` repetido | `cambios=0` y el mismo serial (idempotente) |

Cambios que salieron de aqui (todos en `main`): respaldo y restauracion de `cuentas.env` y de la clave DKIM en
`sedes/coa/servicios.sh` (mismo patron que la llave de WireGuard), y en `configuracion/correo/remoto.sh` el serial
de la zona y los tiempos del SOA.

**Los cinco defectos, en el orden en que aparecieron.** Los tres primeros los introdujo el propio arreglo: se
escribieron el mismo dia y solo el ensayo los saco.

1. *Serial de la zona fijo en `1`* (preexistente). Una clave DKIM nueva no hacia que los secundarios copiaran la
   zona: seguian sirviendo la vieja y el correo firmado fallaba DKIM para quien los usara.
2. *Serial por hash del contenido* (primer intento de arreglo, mio). **Lo encontro Daniel:** los secundarios solo
   copian si el serial CRECE (RFC 1982, aritmetica modular) y un hash solo crece la mitad de las veces. Podia
   quedarse atras para siempre. Sustituido por: se conserva el serial si la zona no cambia (el despliegue repetido
   sigue dando `cambios=0`) y pasa a la hora Unix cuando cambia; si el reloj va atrasado, anterior+1.
3. *`servicios` abortaba en una VM recien creada* (mio, el peor). En `remoto.sh` el `sed` que lee el serial anterior
   salia con 2 cuando la zona no existia y, con `set -euo pipefail`, mataba el despliegue **justo en el caso para el
   que servia el cambio**: exit=2 a los 57 s, 12 fallos en `validar` y el correo de Coatepec caido. Lo encontro y lo
   reprodujo Daniel. Corregido con un guardia `if [ -f "$zf" ]` (y no `|| true`, que taparia tambien un fallo real
   de `sed` sobre una zona ilegible).
4. *`borrar` se cuelga sin terminal:* `read` espera una respuesta que nunca llega. Ahora se confirma con
   `CONFIRMO_BORRAR=<nombre>`.
5. *El contenedor DNS usaba 58 de 64 MiB (91 %).* Mismo patron que tumbo a Grafana dos veces (incidentes 24 y 27).
   Limite subido a 96m en `contenedores/dns/compose.yaml` y `contenedores/correo/compose.yaml`.

**Los secundarios: el AXFR nunca estuvo bloqueado.** Durante el ensayo, Xalapa y Huatusco siguieron horas con
serial 1 y la DKIM vieja, y parecia un bloqueo de la transferencia o del tunel. Medido desde ctl01 (16-dic, 07:05):

- `dig +tcp @10.10.17.10 lab.litoralcafe.mx AXFR` devuelve la zona entera: la transferencia funciona.
- TCP 53 entre sedes funciona (probado tambien contra el DNS de Huatusco).
- En el registro de CoreDNS de ctl01 hay **18 h de reintentos** desde el 15-dic 12:54: `Failed refresh check
  dial tcp 10.10.17.10:53: i/o timeout`. Es decir, el secundario si lo intentaba.

La causa eran dos cosas juntas: el refresco del SOA de 7200 s y que Coatepec estuvo apagada casi todo ese tiempo.
Al reiniciar el CoreDNS de ctl01 con el primario arriba, `[INFO] plugin/file: Transferred: lab.litoralcafe.mx.` y
ctl01 paso a servir el mismo serial y la misma DKIM que el primario. En un laboratorio donde las sedes se encienden
y apagan a diario, 2 h es demasiado: el SOA pasa a refresco 300 s y reintento 60 s.

**Sin resolver:** `validar` da 13/13 aunque los secundarios sirvan una clave vieja, porque solo consulta el
primario. Esa comprobacion cruzada es la que habria detectado los defectos 1 y 2 sin necesidad del ensayo.
Huatusco no se pudo comprobar al cierre: su equipo estaba apagado.

**Para la defensa:** el ensayo encontro cinco defectos que las 13 validaciones del correo no detectaban, y cuatro
de ellos fallaban en silencio (el servicio se veia sano). Es el argumento de por que H2 pide reconstruir de verdad
y no solo tener el runbook escrito.

## 48. Ensayo de reconstruccion de ctl01 en Xalapa (16-dic-2026) [VALIDADO; destapo 5 defectos]

Segundo ensayo de H2, esta vez en la sede propia y sobre OpenTofu, no sobre VirtualBox. Salio de «podemos hacer
pruebas?»: al preparar la prueba, `make check` ni siquiera llegaba a planificar.

**Defecto 0: la infraestructura como codigo llevaba dos dias bloqueada.** `make check` abortaba con
`error retrieving VM 102: received an HTTP 595 response - Reason: No route to host`. OpenTofu seguia con idp01 en su
estado y esa VM vive en hv02, apagado desde el 14-dic para liberar 4.6 GB: al refrescar, el proveedor no tenia ruta
y el plan moria. No es que propusiera algo peligroso, es que `make up`, `make check` y `make destroy` no funcionaban.
Resuelto con `tofu state rm 'proxmox_virtual_environment_vm.vm["hq-xal-idp01"]'`, que no destruye nada: deja de
seguirle la pista a una VM ya retirada y su disco sigue en hv02, como dice `migrar.sh idp01`. Ademas resuelve mejor
que la opcion aplazada: el `tofu apply` pendiente si habria borrado ese disco. `make check` pasa a **No changes**,
codigo 0.

**Linea de tiempo de la reconstruccion.**

| Hora (UTC) | Paso | Medida |
|---|---|---|
| 07:18:16 | `tofu destroy -target` de ctl01 | `Resources: 1 destroyed`; hv01 pasa de 315 a 1709 MB disponibles |
| 07:19:04 | Gatus marca `hq-xal-ctl01-dns` y manda correo | **48 s** de deteccion |
| | `make up` recrea la VM 100 | **236 s**; `llaves-host.sh` registra las llaves de host nuevas solo |
| | `enlaces.sh dns-xalapa` (CONFIRMO=1) | `cambios=4`; `OK lab.litoralcafe.mx copiada de 10.10.17.10` |
| 07:32:32 | Gatus resuelve la alerta | 13 min 28 s de ventana total |
| | `make portal` (CONFIRMO=1) | `cambios=10`; `/salud` = `{"base_de_datos":"ok","estado":"ok","lotes":3,"sso":true}` |
| | `compartido.sh desplegar` | smbclient, `raiz-respaldo`, servicio y temporizador; proxima corrida 02:36 UTC |

Validacion final: `make check` **No changes** (codigo 0), matriz SMB **fallos=0**, `monitoreo.sh validar` **16/20**
(los 4 fallos son los de Cordoba, con el equipo del compañero apagado), portal sano con `sso:true`, y el DNS
secundario sirviendo `serial=1797404494` y `dkim=63fb845b`, identicos al primario de Coatepec.

**Los defectos que destapo.**

1. *`portal.sh desplegar lab` no podia funcionar en modo distribuido* (el mas serio). Las lineas 14-15 definen
   `KC_URL` y `en_idp` apuntando a idp01 (`10.10.1.11`), y **solo** el destino `nube` las redefinia. El destino
   `lab` se quedaba colgado en un SSH a una VM retirada. Es decir: **el portal de contingencia no se podia
   reconstruir por codigo desde la migracion del 14-dic**, y nada lo delataba porque llevaba 32 h encendido desde
   antes. Corregido: en modo distribuido el destino `lab` registra su cliente OIDC en el Keycloak de la nube, igual
   que ya hacia `nube`; la consulta del estado de OpenTofu sale a la funcion `salida_nube()`, que estaba duplicada.
2. *El respaldo manual usaba la IP del NAS de antes de la migracion.* `compartido.sh respaldo` y `restaurar`
   llamaban a `/usr/local/sbin/raiz-respaldo` sin pasarle `NAS`, y el valor por defecto del script sigue siendo
   `10.10.17.12`. El temporizador si funcionaba, porque systemd se lo pone en `Environment=`; era solo la ruta
   manual, justo la que se usa en una emergencia. Corregido pasando `env NAS=$NAS_IP` en las dos acciones.
3. *Reconstruir ctl01 NO restaura los datos del portal, y no habia forma de restaurarlos.* `portal.sh desplegar
   lab` siembra una base nueva. Medido con los dos volcados del NAS: antes de borrar **3 lotes y 9 eventos**,
   despues **3 lotes y 7 eventos**. Al ir a recuperarlos aparecio lo de fondo: `raiz-respaldo restaurar` devuelve
   `/opt/raiz` pero **conserva la base viva a proposito** (los datos de PostgreSQL no van en el tar), y
   `portal-prueba` solo carga el volcado en un contenedor desechable para contar filas. Es decir, el volcado diario
   se hacia y se verificaba, pero **ninguna accion lo devolvia a la base de produccion**. Resuelto anadiendo
   `raiz-respaldo portal-restaurar [nombre.sql.gz]` y `compartido.sh portal-restaurar` (CONFIRMO=1, VOLCADO=...):
   baja el volcado, comprueba su SHA256, detiene la aplicacion para que no escriba, lo carga sobre la base (el
   volcado se genera con `pg_dump --clean --if-exists`) y vuelve a arrancarla. Probado restaurando el volcado previo
   al borrado: `lotes=3 eventos=9`, el estado exacto de antes, y `/salud` sano. Queda en pie la leccion para el
   runbook: «reconstruir la VM» y «recuperar los datos» son dos pasos.
4. *El respaldo del portal de la nube hacia el NAS no se esta haciendo:*
   `nube: sin acceso a respaldo@10.20.15.1 (VPN caida o nube destruida): se omite`. **Sin resolver**; falta ver si
   ctl01 no tiene ruta al hub o si falta la llave.
5. *Carrera con cloud-init.* Desplegar servicios justo despues de `make up` choca con el `apt` que cloud-init
   todavia corre: `Could not get lock /var/lib/dpkg/lock-frontend. It is held by process 773 (apt-get)`. Ningun
   script espera. Mitigado a mano con `cloud-init status --wait`; conviene meterlo en los scripts de servicios.
   **Sin corregir.**

**Un efecto lateral que conviene enseñar:** el `/opt/raiz` reconstruido tiene solo `dns` y `portal`. La VM vieja
arrastraba ademas `correo` y `monitoreo`, restos de cuando ctl01 hacia de servidor de correo y de Gatus, antes de
que eso pasara a Coatepec y a Azure. El respaldo de configuracion bajo de 31.7 KB a 8.4 KB. Es el argumento de que
el codigo es la fuente de verdad: la maquina vieja cargaba configuracion muerta que ya nadie desplegaba.

**Para la defensa:** dos ensayos, dos sedes, dos tecnologias distintas (VirtualBox en Coatepec, OpenTofu y Proxmox
en Xalapa), diez defectos entre los dos. El de Xalapa encontro que la IaC llevaba dos dias sin poder planificar y
que un servicio no se podia reconstruir desde la migracion. Ninguna de las validaciones los veia, porque todas
comprueban que el servicio responde, no que se pueda volver a crear.

## 49. Ensayo de baja y alta del DNS secundario de Xalapa (16-dic-2026) [VALIDADO, con evidencia]

Objetivo: tener a la mano el servicio **mas barato de dar de baja y volver a levantar** si el jurado lo pide en la
defensa (E12, simulacro H2/H3). Se eligio el CoreDNS secundario de ctl01 porque no guarda datos (la zona `lab.`
llega por AXFR del primario de Coatepec y `int.` sale del repositorio), porque Gatus en Azure ya lo vigila como
`hq-xal-ctl01-dns`, y porque al ser secundario no deja a nadie sin resolucion mientras esta caido.

```bash
# baja
ssh -J root@10.10.15.10 raizadmin@10.10.15.20 'sudo docker rm -f raiz-dns-dns-1'
# alta (requiere CONFIRMO=1)
CONFIRMO=1 sedes/xal/enlaces.sh dns-xalapa
```

Resultado: `cambios=0` (idempotente: no reescribio Corefile ni compose), `OK lab.litoralcafe.mx copiada de
10.10.17.10`, **29,5 s** de reloj en el anfitrion. Comprobacion: `dig @10.10.1.20 mail.lab.litoralcafe.mx` =
10.10.17.10 y `hq-xal-ctl01.int.litoralcafe.mx` = 10.10.1.20.

Deteccion, leida de la API de Gatus (`/api/v1/endpoints/xalapa_hq-xal-ctl01-dns/statuses`):

| Sondeo | Resultado |
|---|---|
| 14:40:32 | verde, 128 ms |
| 14:41:03 | **rojo** (1.er fallo) |
| 14:41:32 | rojo (2.º fallo: aqui dispara la alerta, umbral 2) |
| 14:42:02 | rojo |
| 14:42:32 | verde, 265 ms |

**RTO 30 s** desde el comando de alta; con la deteccion incluida, caida visible de 1 min 29 s entre el primer rojo
y el primer verde. El sondeo es cada 30 s, asi que la deteccion tarda entre 30 y 60 s por diseno.

Defectos destapados (documentacion, no codigo):

1. `docs/defensa.md` y `docs/runbook.md` seguian mandando `CONFIRMO=1 make servicios` para recuperar correo, DNS y
   Gatus. **En modo distribuido eso falla**: `make servicios` corre `correo.sh` (el correo vive en mail01 de
   Coatepec) y `keycloak.sh` contra idp01, que esta detenida y fuera de HA. Corregidos los dos con la tabla de
   comandos por pieza.
2. La zona `int.litoralcafe.mx` conserva `ben-coa-nas01 IN A 10.10.15.12`, la IP vieja del NAS, ademas de la
   entrada buena `hq-xal-nas01 IN A 10.10.1.12`. No rompe nada (nadie resuelve por ese nombre) pero sobra.

## Resumen de incidentes (para la defensa)

| # | Incidente | Causa | Solución |
|---|---|---|---|
| 1 | `vboxdrv` no cargaba | Módulos sin compilar para el kernel | Cabeceras exactas y `vboxconfig` |
| 2 | `VERR_SVM_IN_USE` | `kvm_amd` ocupaba AMD-V | Descargar KVM y bloquearlo en `modprobe.d` |
| 3 | Disco del sistema no era `sda` | El kernel enumera los discos distinto | Identificar por tamaño y número de serie |
| 4 | Discos renumerados tras reiniciar | Letras `sdX` inestables | Montaje por `LABEL`, RAID por UUID |
| 5 | `exportfs` no encontrado | Usuario sin `/usr/sbin` en el PATH | Repetir como root |
| 6 | Ping y web fallaban | VM aún en el menú del instalador | Instalar primero |
| 7 | Volvió al instalador | ISO sin expulsar | Apagar, expulsar y arrancar |
| 8 | SSH cortado | `ifreload` recrea los puentes | Reconectar |
| 9 | RAM insuficiente | 15 GB frente a ~30.5 GB | Diseño reducido (ADR) |
| 10 | Contraseña impresa en claro | `unattended install` la muestra | Cambiarla y filtrar la salida |
| 11 | Instalador pedía interacción | 768 MB activa "Low memory mode" | Instalar con 1024 MB |
| 12 | Restos tras borrar la VM | `--delete` no quita `Unattended-*` | Borrarlos a mano |
| 13 | `resolv.conf` reescrito al reiniciar | `dhcpcd` al apagar (probable) | Repetir configuración; estable tras otro reinicio |
| 14 | Falso negativo de la ruta por defecto | espacio final en `ip route` | Comparar con `grep` |
| 15 | Faltaban `docker`, TLS de `swaks` | `--no-install-recommends` | Declarar los paquetes |
| 16 | Falsos negativos al validar el correo | opción inválida; archivo en `tmp/` | Corregir la validación |
| 17 | Script de Samba abortaba | `grep` sin coincidencias con `set -e` | `\|\| true` |
| 18 | E/S muy lenta en las VMs | NFS `sync` sobre VDI en HDD | Caché de E/S en el NAS: 215× en el NAS, 7,5× en ctl01 (§25) |
| 19 | Falso negativo al validar LDAP | `a \| ! b` no es válido en bash | `! (a \| b)` |
| 20 | Heredoc cerrado antes de tiempo | `EOF` dentro del texto | Delimitador único |
| 21 | Keycloak no arrancaba | `kvm64` no ofrece x86-64-v2 (UBI 9) | `x86-64-v2-AES` solo en idp01 (excepción a la regla 4) |
| 22 | `kcadm` con `unknown_error` (NPE) | Política OTP pasada a medias en 26.8 | Dejar la política TOTP por defecto |
| 23 | `invalid_grant` para rsolis | Salto de línea final en su credencial | `tr -d "\n"` al escribirla |
| 24 | Grafana reiniciándose | OOM del cgroup con `mem_limit: 192m` | 320m (usa ~273 MiB) |
| 25 | Redespliegue fallaba con "mapper exists" | `kcadm \| grep -q` + `pipefail` → SIGPIPE | Guardar la salida en variable y luego `grep` |
| 26 | `JSONDecodeError` en un redespliegue (1 vez) | Probable respuesta vacía de `kcadm` al reiniciar Keycloak | `kget`: lectura con 6 reintentos (§31) |
| 27 | Grafana caía en el primer login OAuth | OOM del cgroup con `mem_limit: 320m` | 448m + `GOMEMLIMIT=300MiB` |
| 28 | Anfitrión congelado; VMs cortadas | Falta de memoria: 4 VMs + 2 navegadores, swap 1,26 GB | Un solo navegador; arranque ordenado (§32) |
| 29 | hv01 y hv02 se reinician casi a la vez (01:42 y 01:43) durante `make servicios` | **Probable:** E/S saturada en el HDD rotacional del anfitrión, que congela los nodos; corosync pierde el enlace y el watchdog de HA reinicia los nodos con recursos HA (§34) | HA recuperó 101/102 solo; ctl01 con `qm start 100`. **Aplicado:** VDI en SSD (§36) y token de 10 s (§37) |
| 30 | `correo.sh desplegar` abortaba tras el corte | Clave DKIM, certificado y zonas de 0 bytes (asignación diferida de ext4) y `cuentas.env` con NUL | Regenerar si la clave no es válida; sanear `cuentas.env` (§34) |
| 31 | `make validar` daba 0 con el envío de correo roto | `swaks` leía el script que llega por stdin a `bash -s` | `</dev/null` en `probar` (§34) |
| 32 | `kcadm` no hacía nada en `keycloak-cliente.sh` | `docker exec -i` se comía el script por stdin | `-i` solo en `update -f -` (§33) |
| 33 | hv01 reiniciado por HA al preparar la ISO desatendida en él | E/S de ~5 GB (subir, copiar, reempaquetar ISO) congeló el nodo; token de corosync de 3 s | No mover GB por un nodo. **Aplicado:** VDI en SSD (§36) y token de 10 s (§37) |
| 34 | `tofu apply` rechazado con 403 en la nube | Azure for Students solo permite 5 regiones; B1s no existe en northcentralus | `northcentralus` + `Standard_B2ats_v2` (§38) |
| 35 | `nube.sh vpn`: `Permission denied` en la llave WireGuard | `sudo cmd < archivo`: la redirección la hace el usuario | `sudo sh -c '...'` (§38) |
| 36 | `portal.sh` no leía `tofu output`; Gatus omitía la nube | Estado cifrado sin `TF_ENCRYPTION` en esos scripts | Cargar `~/.raiz_secrets.env` en un subshell (§38) |
| 37 | Volcado `portal-lab` vacío subido al NAS | `pg_dump \| gzip` en `sh` sin `pipefail` sale con 0 | Comprobar que la base corre antes del volcado (§39) |
| 38 | `portal-prueba` fallaba sin el portal de ctl01 | Restauraba dentro del contenedor del portal local | PostgreSQL temporal sin red (§39) |
| 39 | hv01 se cuelga al crear/arrancar VMs en la laptop Intel | Oops de `kvm_intel` en `vmx_vmexit`: VirtualBox devuelve estado de CPU corrupto al salir de la VM anidada (Intel) | `x86-64-v2-AES` solo lo retrasa (388 → 751 s). Resuelto: en Intel las VMs de Proxmox corren sin KVM (`SIN_KVM=1`, TCG) (§41, §42) |
| 40 | Keycloak no quedó listo en 10 min | Sin KVM el primer arranque es más lento | `ESPERA_KEYCLOAK_MIN` (45 sin KVM) (§42) |
| 41 | `kcadm` sale con 134 (SIGSEGV de la JVM) | El JIT C1 falla bajo emulación TCG | `KC_OPTS=-Xint` cuando `SIN_KVM=1` (§42) |
| 42 | Gatus no alcanza hv02 ni el NAS en la laptop | NIC 1 de hv01/hv02 sin modo promiscuo (en el equipo original estaba a mano) | `hv.sh` la pone en `allow-all` (§42) |
| 43 | `sede.ps1 requisitos` moría en `$Red.DEBIAN_IMG` (Córdoba) | `$RED` (red de la sede) y `$Red` (hash de `red.conf`): PowerShell no distingue mayúsculas | El hash pasa a `$RedConf` (§45) |
| 44 | `precarga` abortaba con «SHA512SUMS no lista la imagen» tras bajar 3 GB | Debian sirve ese archivo sin `Content-Type`; `Invoke-WebRequest` devolvía `byte[]` | Decodificar a texto antes del `-split` (§45) |
| 45 | Paso `post` con `InitializeDefaultDrives` | `Import-Module ActiveDirectory` crea la unidad `AD:` y eso ya necesita ADWS; la espera estaba después del import | `ADPS_LoadDefaultDrive=0` y esperar a ADWS `Running` (§45) |
| 46 | Windows desatendido se detuvo en la selección de disco y rechazó la partición | **Sin confirmar:** el archivo de respuestas de VirtualBox crea la partición a medias | A mano: borrar la partición y pulsar Next. **Sin corregir** (§45) |
| 47 | AD detenido tras promover: `NTDS`, `kdc` y `Netlogon` en Stopped | `guestcontrol` pierde la sesión al promover, y el reinicio previsto en `sede.ps1` no llega a ejecutarse | `Restart-Computer -Force` dentro de la VM. **Sin corregir** (§45) |
| 48 | Con ldap01 caída, ~43 % de los inicios de sesión fallan pese a haber réplica | **Sin confirmar:** Keycloak alterna entre las dos URL LDAP en vez de descartar la que no responde | Documentado como limitación conocida; no se toca antes de la entrega (§46) |
| 49 | Recrear mail01 rompía en silencio las alertas por correo | `cuentas.env` vivía solo dentro de la VM: las contraseñas se regeneraban y la que Gatus guarda en Azure quedaba vieja | Respaldo y restauración en el anfitrión, como la llave de WireGuard (§47) |
| 50 | Los secundarios servían una clave DKIM vieja tras recrear mail01 | Serial del SOA fijo en `1`: sin crecer, no transfieren (RFC 1982) | Serial estable si la zona no cambia y hora Unix cuando cambia (§47) |
| 51 | `servicios` abortaba (exit=2) en una VM recién creada y dejaba el correo caído | El `sed` que lee el serial anterior salía con 2 sin zona previa, y `set -e` mataba el despliegue | Guardia `if [ -f "$zf" ]` antes de leerla (§47) |
| 52 | Los secundarios tardaban horas en copiar la zona; parecía AXFR bloqueado | Refresco del SOA de 7200 s sumado a que la sede primaria estaba apagada; el AXFR funcionaba (probado) | Refresco 300 s y reintento 60 s (§47) |
| 53 | `make check` abortaba: `HTTP 595 - No route to host` al leer la VM 102 | idp01 seguia en el estado de OpenTofu y su nodo hv02 esta apagado desde el 14-dic | `tofu state rm` de idp01; no destruye nada y el plan queda en `No changes` (§48) |
| 54 | `portal.sh desplegar lab` se colgaba en modo distribuido | `KC_URL` y `en_idp` apuntan a idp01, retirada; solo el destino `nube` los redefinia | El destino `lab` registra su cliente OIDC en el Keycloak de la nube (§48) |
| 55 | El respaldo manual de ctl01 no encontraba el NAS | `compartido.sh` llamaba a `raiz-respaldo` sin `NAS`; su valor por defecto es la IP de antes de la migracion | `env NAS=$NAS_IP` en `respaldo` y `restaurar` (§48) |
| 56 | Reconstruir ctl01 dejo el portal con 7 eventos en vez de 9, y no habia como devolverlos | `portal.sh desplegar lab` siembra una base nueva; `restaurar` conserva la base viva y `portal-prueba` solo usa un contenedor desechable: el volcado diario no tenia vuelta | Nueva accion `portal-restaurar`; probada con el volcado previo al borrado (`lotes=3 eventos=9`) (§48) |
| 57 | Desplegar servicios tras `make up` chocaba con el `apt` de cloud-init | Los scripts no esperan a que cloud-init termine | `cloud-init status --wait` a mano. **Sin corregir** (§48) |
| 58 | `make up` devolvia idp01 a HA y HA la arrancaba: hv01 quedo con 196 MB | El objetivo `ha` recorria `101 102` fijos, sin mirar `RAIZ_MODO` | `HA_VMS` filtra 102 en modo distribuido; idp01 detenida y fuera de HA (§48) |
| 59 | La red ADMIN no es `vboxnet0` sino `vboxnet2` | VirtualBox renumera las `vboxnetN`; las reglas del repositorio y un script las fijaban por nombre (regla 8) | `pruebas/demostracion.sh` la busca por su IP `10.10.15.1/24` (§48) |
| 60 | Grafana no se puede abrir desde el navegador del anfitrion | Su URI de retorno es `http://10.10.33.10:3000/...` y la ruta a esa red sale por el router de casa, no por el tunel (gw01 no tiene IP en la red de gestion) | Reenvio por gw01 con alias en `lo`, o usar la consola de cuenta de Keycloak como segunda aplicacion (`docs/demostracion.md` §7) |
| 61 | El dia de la defensa, con hotspot, todo lo que entra a la nube por SSH daba `Connection timed out`, pero `/salud` seguia en 200 | El NSG de Azure solo abre el 22 a `TF_VAR_admin_cidr` (una IP /32): al cambiar de red, la regla apuntaba a la direccion anterior. Afecta a 8 scripts y a 3 comprobaciones de `demostracion.sh`; **no** al portal, a Keycloak, a los tuneles ni a los companeros (443 y 51820 abiertos) | `TF_VAR_admin_cidr` actualizada y `tofu apply -target` del NSG (1 to change, 0 to destroy; plan completo `No changes`). Camino alterno sin depender de la IP: SSH al hub `10.20.15.1` saltando por hv01 y ctl01. Procedimiento en `docs/demostracion.md` §3. **Reaparecio el 16-dic por la tarde** (la IP del ISP cambio sola, sin cambiar de red): mismo cuadro (SSH agotado, `/salud` 200, 443 abierto) y el procedimiento lo resolvio en ~2 min (`1 changed`, plan completo `No changes`, `monitoreo.sh validar` 20/20, `fallos=0`). Conviene comprobar la IP antes de la defensa |

## 50. Cierre ordenado del laboratorio tras la defensa (16-dic-2026) [VALIDADO, con evidencia]

Pasada la prueba, se bajo todo Xalapa y se desasigno la nube. Orden: invitadas -> nodo -> NAS -> router -> Azure.

| Paso | Comando | Resultado |
|---|---|---|
| 1 | `ha-manager set vm:101 --state stopped` | ldap01 fuera de HA (`request_stop`), para que el gestor no la rearranque |
| 2 | `qm shutdown 100 --timeout 150` y espera de 101 | `qm list`: 100, 101, 102 y 9000 en `stopped` |
| 3 | `shutdown -h now` en hv01 | `VMState=poweroff` a los 55 s |
| 4 | `sudo sync && sudo systemctl poweroff --no-block` en el NAS | `poweroff` a los 10 s, con el RAID1 sincronizado (`[2/2] [UU]`) antes de bajar |
| 5 | `VBoxManage controlvm hq-xal-gw01 acpipowerbutton` | `poweroff` a los 10 s (gw01 no tiene sudo; el boton ACPI da apagado limpio) |
| 6 | `az vm deallocate -g RAIZ-E01-NUBE-RG -n raiz-e01-nube-app01` | `VM deallocated`: deja de cobrarse el computo |

`VBoxManage list runningvms` vacio y el anfitrion paso de 4,1 GB a 11,0 GB disponibles.

Notas del cierre:

- La IP publica `40.116.88.170` es **Static** (SKU Standard), asi que el FQDN
  `raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com` sobrevive a la desasignacion; sigue facturandose solo la IP
  reservada. Al desasignar se corta el hub de WireGuard: las otras tres sedes se quedan sin tunel, por eso se hace al final.
- No se tomo volcado del portal al cerrar (decision del usuario: la prueba ya habia pasado). Los datos siguen en el disco
  de la VM desasignada, no en una copia fuera: el defecto abierto del §48 (el respaldo del portal de la nube no se ejecuta)
  sigue igual.
- El NAS aparece como `ben-coa-nas01` en VirtualBox y sirve las dos IPs (`10.10.15.12` de gestion y `10.10.1.12` de la
  VLAN 1 tras la migracion). Desde el anfitrion solo responde por `10.10.15.12`: no hay ruta a la VLAN 1.

### Reapertura

1. `az vm start -g RAIZ-E01-NUBE-RG -n raiz-e01-nube-app01` (~1 min; comprobar `/salud` y, si el ISP cambio de IP,
   aplicar el procedimiento del NSG del incidente 61).
2. Encender en VirtualBox gw01 -> NAS -> hv01, esperando a cada una; comprobar que la red ADMIN quedo `UP`
   (`ip -br a | grep vboxnet`, y `sudo ip link set <red> up` si aparece `DOWN`).
3. En hv01: `pvecm status` y `pvesm status` antes de arrancar invitadas; luego `qm start 100`,
   `ha-manager set vm:101 --state started`.
4. Validar con `make validar` y `sedes/xal/enlaces.sh todo`.

## Pendientes a confirmar antes de entregar

1. Snapshots: `gw01-listo`, `raid-listo`, `red-definitiva`, `red-lista` (solo `repos-paquetes-listos` quedó indicado en el cierre).
2. `qm list` vacío (VM 9999 eliminada).
3. Persistencia de `vboxnet0`/`vboxnet1` tras reiniciar el anfitrión.
4. ADR-01 con el diseño reducido y aviso al profesor.
5. Registrar el código de función `gw` en la Ficha 6.2.
6. Medir la RAM real con `free -m` al encender los tres nodos.
7. Decidir si hv02 se clona o se reinstala (PVE 9 fija los nombres de NIC por MAC; un clon con MACs nuevas puede romper la red).

## 51. Reconstruccion del laboratorio entero desde cero, desatendida (16-dic-2026) [VALIDADO, con evidencia]

Hasta hoy `make bootstrap` completo desde vacio figuraba como *hecho sin evidencia*. Se borro el
laboratorio de verdad (`VBoxManage unregistervm --delete` de gw01, NAS, hv01 y hv02; 78 GB libres,
0 VMs) y se reconstruyo con una sola orden, sin intervencion.

**Resultado: 82 min 6 s** (21:52 -> 23:14), de VirtualBox vacio a servicios validados.

| Etapa | Medido |
|---|---|
| Capa 0 (gw01, NAS, Proxmox desatendido en ambos nodos, clúster, QDevice, NFS, plantilla) | 38 min |
| `pve.sh comprobar` | `faltan=0` |
| `make up` (ctl01 + ldap01, `PARALELO=1`) | 487 s |
| `make servicios` | 860 s |
| Correo / LDAP | 13/13 y 13/13, `fallos=0` |
| `make check` | sin cambios pendientes (codigo 0) |

Segunda pasada (idempotencia): **1 min 24 s**, `cambios=0` en los cuatro despliegues, "las invitadas
ya existen en Proxmox: no se llama a OpenTofu", `make check` codigo 0. Tercera pasada: identica,
codigo de salida 0.

Proxmox **si** se puede instalar desatendido: `proxmox-auto-install-assistant` con `answer.toml`.
Queda sin efecto la nota de las reglas del repositorio que decia que seguia siendo manual.

### Defectos que solo aparecen si se borra de verdad

Seis en el repositorio (commit `1de32a6`): ruta con espacios en `UserKnownHostsFile` (la llave
acababa en `~/VirtualBox` y sobrevivia al borrado), `hv.sh` sin olvidar la llave del nodo recreado
(`pve.sh qdevice` se estrellaba), `bootstrap.sh` dando por terminada cualquier VM existente (gw01
quedo sin NIC de trunk), `validar-router.sh` y `validar-nas.sh` ciegos al modo distribuido (8 fallos
falsos, ahora 0), y el Makefile llamando a Keycloak y al portal cuando no existen.

**Tres patrones, no 23 casos sueltos:**
1. *El que configura conoce `RAIZ_MODO=distribuido` y el que valida no.*
2. *Reconstruir una VM le cambia la llave de host, y `accept-new` NO cubre ese caso: solo acepta
   hosts desconocidos.* Aparecio **seis veces**, en seis guiones distintos.
3. *Una barrera vale solo si espera lo correcto;* esperar algo que aun no existe es peor que no
   esperar (se esperaban los puertos de servicio antes de instalarlos, y el 53 en la IP de gestion,
   donde CoreDNS no escucha).

### Pendiente

- La corrida fue sin `HV02=1`: idp01 no existia y el portal estaba omitido (VM de Azure
  desasignada), asi que `monitoreo.sh validar` dio `fallos=5` por componentes ausentes a proposito.
  Falta una pasada con `HV02=1` para medir los 17/17.

## 52. Los servicios esperan a cloud-init antes de instalar (17-dic-2026) [VALIDADO, con evidencia]

Reconstruyendo el laboratorio desde cero, `make servicios` entró en ctl01 cuando cloud-init aún estaba
instalando paquetes y murió contra el candado de apt:

```
E: Could not get lock /var/lib/dpkg/lock-frontend. It is held by process 772 (apt-get)
make: *** [Makefile:80: servicios] Error 100
```

Era el defecto que §48 dejó anotado como abierto. La causa es la de siempre: **la barrera esperaba lo que
no era.** Una invitada recién creada abre SSH mucho antes de estar lista, porque `sshd` arranca al principio
y la instalación de paquetes sigue después; "SSH abierto" nunca significó "la invitada está lista".

Arreglo en dos sitios:

1. `configuracion/esperar-cloudinit.sh`, ayudante nuevo que cargan `correo.sh`, `ldap.sh`, `compartido.sh`
   y `monitoreo.sh`. Ejecuta `cloud-init status --wait` dentro de la invitada y **mira el texto, no el
   código de salida**, porque cloud-init devuelve 2 cuando termina con avisos recuperables. El NAS queda
   fuera: se instala por preseed y no lleva cloud-init.
2. `orquestacion/levantar-local.sh`, capa 2d: pregunta al agente invitado desde hv01
   (`qm guest exec <id> -- cloud-init status`), que no necesita llaves dentro de la invitada ni enrutar la
   VLAN 1, la que hv01 no enruta.

`nube.sh` ya lo hacía bien desde antes (`sudo cloud-init status --wait`): el lado de la nube lo tenía
resuelto y el del laboratorio nunca lo copió, igual que pasó con `RAIZ_MODO` en los validadores.

**Medido:** con la barrera puesta, `make servicios` 817 s desde cero y `cambios=0` al repetirlo; correo
13/13 y LDAP 13/13; `make check` sin cambios. El ayudante tarda 12 s contra una invitada ya lista.
