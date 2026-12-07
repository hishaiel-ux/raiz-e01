#!/usr/bin/env bash
set -euo pipefail
VM=prueba-gw
BASE="$(VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')"
VBoxManage createvm --name "$VM" --ostype Debian13_64 --basefolder "$BASE" --register
VBoxManage modifyvm "$VM" --memory 1024 --cpus 1 --vram 16 --graphicscontroller vmsvga \
  --boot1 disk --boot2 dvd --boot3 none --boot4 none \
  --nic1 nat --natpf1 "ssh,tcp,127.0.0.1,2299,,22"
VBoxManage createmedium disk --filename "$BASE/$VM/$VM.vdi" --size 10240
VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2
VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$BASE/$VM/$VM.vdi"
VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
