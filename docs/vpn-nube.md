# VPN sitio-a-nube (S11): WireGuard entre gw01 y la VM de Azure

**Por qué WireGuard y por qué así:** el laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. Por eso **gw01 inicia el túnel** hacia la IP pública de la VM de Azure y lo mantiene abierto con `PersistentKeepalive = 25`. Azure solo necesita abrir UDP 51820.

| Extremo | Dirección en el túnel | Redes que alcanza | Configurado por |
|---|---|---|---|
| gw01 (laboratorio) | 10.20.15.2/24 | `10.20.0.0/16` (nube) | `aprovisionamiento/bootstrap/gw01/configurar-vpn.sh` |
| VM de Azure | 10.20.15.1/24 | `10.10.0.0/16` (laboratorio) | `aprovisionamiento/nube/cloud-init.yaml.tftpl` |

**Reglas mínimas (P p.4).** En gw01, todo lo que entra por `wg-nube` pasa por la cadena `RAIZ-NUBE`, que solo permite:
- Keycloak `10.10.1.11:8080`, para el SSO del portal;
- SMB de respaldos del NAS `10.10.17.12:445`, para el respaldo de la base de trazabilidad (A5);
- correo `10.10.1.20:587`;
- ICMP.

El resto se descarta, incluido el acceso a gw01 por SSH desde la nube. Del laboratorio hacia la nube no hay restricción.

## Pasos

**Automatizado:** `CONFIRMO=1 make nube-up` hace los pasos 1 a 4 (`aprovisionamiento/nube/nube.sh crear`): OpenTofu crea la VM con el `wg-lab.conf` de abajo, `nube.sh vpn` lee la llave pública de la nube y ejecuta `gw01.sh vpn`, y la comprobación final pide `http://10.10.1.11:8080` desde la nube. `nube.sh vpn` se puede repetir sin efectos. A continuación, los pasos a mano por si hay que depurar.


1. **Laboratorio.** Prepara la llave y muestra la llave pública de gw01 (la privada no sale de `/etc/wireguard`, permisos 600):
   ```bash
   VM=hq-xal-gw01 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh vpn
   ```
2. **Nube** (en el cloud-init o el OpenTofu del compañero), en la VM de Azure:
   ```ini
   # /etc/wireguard/wg-lab.conf   (la llave privada se genera en la VM y no va a Git)
   [Interface]
   Address = 10.20.15.1/24
   ListenPort = 51820
   PostUp = wg set %i private-key /etc/wireguard/nube.key

   [Peer]
   PublicKey = <llave_publica_gw01 del paso 1>
   AllowedIPs = 10.20.15.2/32, 10.10.0.0/16
   ```
   Además: grupo de seguridad de red con **UDP 51820 de entrada**, `net.ipv4.ip_forward=1` si el portal corre en contenedores, y `systemctl enable --now wg-quick@wg-lab`.
3. **Laboratorio, de nuevo,** con los datos de la nube:
   ```bash
   VM=hq-xal-gw01 SSH_PORT=2201 NUBE_ENDPOINT=<ip_publica>:51820 NUBE_PUBKEY=<llave_publica_nube> \
     aprovisionamiento/bootstrap/gw01/gw01.sh vpn
   ```
4. **Comprobar:** `wg show` en ambos extremos (handshake reciente); desde la VM de Azure, `curl http://10.10.1.11:8080/realms/litoralcafe` debe responder, y `ssh 10.10.1.1` **no**.

**Estado:** lado del laboratorio **desplegado** en gw01 (llave y reglas; bitácora §29). Llave pública de gw01: `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=`. **El extremo de Azure ya está en código** (cloud-init y NSG con UDP 51820); falta desplegarlo con `make nube-up` (requiere `az login`). Cuando la VM de Azure se destruya (condición C3), el túnel queda sin handshake, y no pasa nada más.
