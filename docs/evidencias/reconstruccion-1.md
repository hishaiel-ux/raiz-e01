# Ensayo de destruccion y reconstruccion 1 (29-nov-2026)

- Alcance: solo las VMs gestionadas por OpenTofu (ctl01, ldap01, idp01).
- make up desde cero: real 11m12s (apply 11m02s).
- make check tras reconstruir: No changes, codigo 0.
- HA: vm:101 en hv01 (started), vm:102 en hv02 (started).
- No se reconstruyen con codigo: plantilla 9000, vendor-data, cluster, QDevice, NFS, NAS, gw01, VMs de VirtualBox.
- make destroy: real 0m10.122s (salida medida por el responsable del laboratorio; registrada aquí el 29-nov-2026)
- Nota posterior: gw01, NAS, clúster, QDevice, NFS y plantilla ya tienen código en `aprovisionamiento/bootstrap/` (bitácora §17-§19), pero este ensayo no los incluyó.
