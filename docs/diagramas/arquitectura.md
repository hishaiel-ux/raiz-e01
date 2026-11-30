# Diagramas de arquitectura: RAÍZ (estado al 29-11-2026)

Líneas continuas = **desplegado y validado**. Líneas discontinuas = **planificado o pendiente**. Las IPs y nombres coinciden con `README.md` §6 y `aprovisionamiento/variables.tf`.

## 1. Red: anfitrión, VirtualBox, Proxmox y VLANs

```mermaid
flowchart TB
  subgraph HOST["Anfitrión Debian 13 + VirtualBox 7.2 (15 GiB RAM)"]
    direction TB
    ADMIN["vboxnet0 · RAIZ-ADMIN<br/>10.10.15.0/24 · anfitrión .1"]
    TRUNK["vboxnet1 · RAIZ-TRUNK<br/>802.1Q: VLAN 1 sin etiqueta, 17, 33, 49"]
    NAT(("NAT de VirtualBox<br/>→ Internet"))

    GW["hq-xal-gw01 · router<br/>10.10.1.1 · .17.1 · .33.1 · .49.1<br/>MASQUERADE hacia NAT"]
    NAS["ben-coa-nas01 · NAS<br/>RAID1 2×120 GB · NFS · SMB · qnetd<br/>10.10.15.12 · 10.10.17.12"]

    subgraph PVE["raiz-cluster · Proxmox VE 9.3 (2 nodos + QDevice)"]
      HV1["hq-xal-hv01 · 10.10.15.10<br/>vmbr0 gestión · vmbr1 trunk"]
      HV2["hq-xal-hv02 · 10.10.15.11<br/>vmbr0 gestión · vmbr1 trunk"]
      CTL["ctl01 (100) · 10.10.1.20<br/>+ 10.10.15.20 · sin HA"]
      LDAP["ldap01 (101) · 10.10.1.10 · HA"]
      IDP["idp01 (102) · 10.10.1.11 · HA"]
      WIN["ben-cor-dc01 (401) · VLAN 49<br/>Windows Server 2025"]
    end
  end

  GW --- TRUNK
  GW --- NAT
  NAS --- ADMIN
  NAS --- TRUNK
  HV1 --- ADMIN
  HV1 --- TRUNK
  HV2 --- ADMIN
  HV2 --- TRUNK
  HV1 --- CTL
  HV1 --- LDAP
  HV2 --- IDP
  HV2 -.-> WIN
  NAS -- "NFS nfs-proxmox-shared<br/>discos de todas las VMs" --> HV1
  NAS -- "NFS" --> HV2
  NAS -- "QDevice (voto 3)" --> PVE
```

| VLAN | Sede | Red | Puerta | En uso |
|---|---|---|---|---|
| 1 (sin etiqueta) | Xalapa (HQ-XAL) | 10.10.1.0/24 | 10.10.1.1 | ctl01, ldap01, idp01 |
| 17 | Coatepec (BEN-COA) | 10.10.17.0/24 | 10.10.17.1 | NAS (10.10.17.12) |
| 33 | Huatusco (BEN-HUA) | 10.10.33.0/24 | 10.10.33.1 | (sin VMs) |
| 49 | Córdoba (BEN-COR) | 10.10.49.0/24 | 10.10.49.1 | Windows (pendiente) |
| — | Gestión | 10.10.15.0/24 | sin puerta | nodos, NAS, ctl01 (2ª NIC) |

## 2. Servicios y flujos: autenticación, correo, monitoreo, respaldos y nube

```mermaid
flowchart LR
  subgraph CTL01["hq-xal-ctl01 · Docker"]
    MAIL["mail · docker-mailserver<br/>SMTP 25 · 587 · IMAP 143<br/>DKIM raiz2026"]
    DNS["dns · CoreDNS<br/>lab. e int.litoralcafe.mx"]
    GATUS["gatus · monitoreo<br/>tablero :8080"]
    RESP["raiz-respaldo<br/>temporizador 02:30"]
  end

  subgraph NAS01["ben-coa-nas01"]
    SEDES["SMB sedes<br/>ACL por planta · calidad solo lectura"]
    RESPS["SMB respaldos<br/>solo cuenta respaldo"]
    NFS["NFS proxmox"]
  end

  USR["Usuarios de planta<br/>imendoza · preyes · turibe · rsolis · calidad"]
  BUZON["Buzón rsolis@lab.litoralcafe.mx"]
  OBJ[("Almacenamiento de objetos<br/>en la nube")]

  subgraph NUBE["Nube pública (Azure, pendiente)"]
    PORTAL["Portal de trazabilidad<br/>contenedor + BD · HTTPS"]
  end

  subgraph ID["Identidad (pendiente)"]
    LDAPC["OpenLDAP en ldap01<br/>dc=litoralcafe,dc=mx"]
    KC["Keycloak en idp01<br/>realm litoralcafe · OIDC"]
  end

  GATUS -- "ping · TCP · DNS cada 30 s<br/>15 comprobaciones" --> MAIL
  GATUS --> DNS
  GATUS -- "alerta SMTP 587" --> MAIL
  MAIL --> BUZON
  MAIL -- "resuelve SPF/DKIM/DMARC" --> DNS
  RESP -- "SMB por gw01 (VLAN 1 → 17)" --> RESPS
  USR -- "SMB3" --> SEDES
  GATUS -.-> PORTAL
  PORTAL -.-> |"VPN sitio-a-nube"| CTL01
  PORTAL -.-> |"respaldo de la BD"| RESPS
  PORTAL -.-> |"respaldo de la BD"| OBJ
  KC -.-> LDAPC
  PORTAL -.-> |"SSO OIDC"| KC
  SEDES -.-> |"usuarios y grupos"| LDAPC
```

| Flujo | Estado | Evidencia |
|---|---|---|
| Monitoreo de 15 comprobaciones con alerta por correo | validado | bitácora §21 (alerta en 43 s) |
| Correo con SPF, DKIM y DMARC | validado | §20 (13/13) |
| SMB por sede con permisos por área | validado | §22 (11/11) |
| Respaldo diario de ctl01 al NAS y restauración | validado | §22 (0 diferencias) |
| Identidad (LDAP, Keycloak, SSO) | pendiente | — |
| Portal en nube, VPN y respaldo a objetos | pendiente (compañero) | — |
| Windows Server 2025 en VLAN 49 | pendiente | — |
