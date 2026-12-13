# Llaves SSH públicas del equipo

Cada integrante deja aquí **su llave pública** (`<sede>-<nombre>.pub`, una línea `ssh-ed25519 AAAA...`). Las VMs Linux de las sedes las autorizan al crearse (cloud-init). Así cualquiera puede entrar a los servidores de otra sede por el túnel, y el responsable de Xalapa puede ejecutar `sedes/xal/enlaces.sh`.

- Solo llaves **públicas** (`.pub`). La privada nunca sale de tu equipo; gitleaks bloquea el commit si alguien se equivoca.
- Para crear la tuya: `ssh-keygen -t ed25519` (en Windows, igual en PowerShell). Luego `copy %USERPROFILE%\.ssh\id_ed25519.pub sedes\llaves\cor-<nombre>.pub` o `cp ~/.ssh/id_ed25519.pub sedes/llaves/<sede>-<nombre>.pub`.
- Si agregas una llave después de crear las VMs: `sedes/<sede>/sede.sh borrar <vm>` y `crear`, o agrégala a mano en `~raizadmin/.ssh/authorized_keys`.
