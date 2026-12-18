# Xalapa (HQ-XAL): responsable del laboratorio y de la nube

**Tu equipo:** Linux (laptop Intel, `SIN_KVM=1`). **VMs:** `hq-xal-gw01`, `ben-coa-nas01` (nombre histórico; ahora en la VLAN 1, 10.10.1.12), `hq-xal-hv01` (ctl01, ldap01). **hv02 queda apagado.**
Además de tu sede administras la nube (hub, Keycloak, portal, Gatus) y los enlaces que necesitan a ldap01 y al NAS.

## Tu turno en el equipo
1. Da acceso al repositorio a los tres (GitHub → Settings → Collaborators).
2. `sedes/xal/migrar.sh` y `make nube-up` (abajo).
3. Revisa y aprueba los Pull Request con los `wg.pub`, `git pull`, `make nube-hub`, sube `hub.conf` y avisa «hub listo».
4. Cuando Huatusco tenga sus servicios: enlaces (abajo).

## Pasar a la arquitectura distribuida (una vez)
```bash
sedes/xal/migrar.sh plan                     # solo lectura: qué cambia y estado actual
CONFIRMO=1 sedes/xal/migrar.sh todo          # perfil, idp01 fuera de HA y detenida, NAS a 10.10.1.12, gw01 sin VLAN de otras sedes,
                                             # ctl01 sin correo ni Gatus y como DNS secundario (sin hueco de DNS)
CONFIRMO=1 CONFIRMO_HV02=1 sedes/xal/migrar.sh hv02    # apaga hv02 (cuando idp01 ya esté detenida)
make check                                   # con TF_VAR_deshabilitar el plan quiere destruir 102: revísalo y decide (regla 5)
```
Cada paso cambia la red o los servicios de gw01, del NAS o de ctl01 (regla 2 de las reglas del repositorio). Por eso pide `CONFIRMO=1`. Nada borra discos.

## Nube (hub)
```bash
make nube-up            # con RAIZ_MODO=distribuido: VM B2als_v2, hub, Keycloak en /sso, portal y Gatus
git add sedes/nube/hub.conf && git commit -m "nube: hub" && git push
make nube-hub           # cada vez que un integrante sube su sedes/<sede>/wg.pub
make nube-hub-estado    # handshake de cada sede
```
La llave del hub se respalda en `~/.config/raiz/nube-wg.key`. Si destruyes y recreas la nube, `hub.conf` no cambia.

## Enlaces entre sedes (cuando las otras sedes tengan túnel)
```bash
CONFIRMO=1 sedes/xal/enlaces.sh todo         # réplica LDAP -> srv01, copia de respaldos NAS -> srv01, DNS de ctl01, Gatus en la nube
sedes/nube/identidad.sh validar              # 8 pruebas de Keycloak (en la nube) y Grafana (en Huatusco)
sedes/nube/monitoreo.sh validar              # todas las comprobaciones de Gatus en verde
```

Los enlaces entran a srv01 y mail01 con tu llave (`sedes/llaves/xal-responsable.pub`). Los compañeros tienen que hacer `git pull` **antes** de `crear`, para que sus VMs la autoricen; si no, agrégala a mano en `~raizadmin/.ssh/authorized_keys` de esa VM.

## Día de la demo
Enciende como siempre: gw01, NAS y hv01 (sin hv02). Después: `make nube-hub-estado` y `sedes/nube/monitoreo.sh validar`.
