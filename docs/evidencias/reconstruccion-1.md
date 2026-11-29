# Ensayo de destruccion y reconstruccion 1 (29-nov-2026)

- Alcance: solo las VMs gestionadas por OpenTofu (ctl01, ldap01, idp01).
- make up desde cero: real 11m12s (apply 11m02s).
- make check tras reconstruir: No changes, codigo 0.
- HA: vm:101 en hv01 (started), vm:102 en hv02 (started).
- No se reconstruyen con codigo: plantilla 9000, vendor-data, cluster, QDevice, NFS, NAS, gw01, VMs de VirtualBox.
- make destroy: real <PEGAR TIEMPO>
