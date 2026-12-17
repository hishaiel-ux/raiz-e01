# Arranque del laboratorio

Orquestación del encendido: lleva el laboratorio de "nada" a "servicios validados" con una sola orden, y
puede repetirse las veces que haga falta porque cada capa espera a la anterior en vez de confiar en un
código de salida.

**Estado (17-dic-2026).** `levantar-local.sh` está medido de extremo a extremo: con el laboratorio borrado
por completo lo reconstruyó solo en 82 min (capa 0 en 38 min, `make up` 487 s, correo 13/13, LDAP 13/13,
`make check` sin cambios) y la repetición inmediata tardó 1 min 24 s con `cambios=0`.
`levantar-sedes.sh` se ha ejercitado con `SIMULAR=1` y contra `127.0.0.1` haciendo de sede remota; su
ejecución contra las cuatro sedes reales **no tiene medición**.

## Dos guiones, un solo cuerpo de lógica

| Archivo | Para qué | Alcance |
|---|---|---|
| `levantar-local.sh` | **Un solo equipo**: el proyecto inicial, sin Windows y sin sedes | de cero a validado: crea lo que falte (bootstrap de la capa 0 y `make up`), enciende, despliega servicios y valida |
| `levantar-sedes.sh` | **Varios equipos**: el modo distribuido | nube (hub), Xalapa y las demás sedes por SSH, Córdoba incluida (Windows) |
| `comun.sh` | biblioteca compartida (no se ejecuta sola) | registro con colores, bitácoras, barreras de puerto, encendido idempotente de VMs, red por IP |

Se separaron porque **el transporte y la unidad de trabajo son distintos**: en un equipo el orquestador manda
sobre `VBoxManage` y `qm` directamente, y en varios equipos manda sobre *otro guion* que no controla. Mezclarlos
en uno solo obligaba a un `if` en cada capa. Lo que sí comparten —esperar a que un puerto atienda, registrar por
fases, buscar la red por IP y no por nombre— vive en `comun.sh`.

`levantar-sedes.sh` puede delegar su capa de Xalapa en `levantar-local.sh` con `LOCAL=1`: así el modo
distribuido reutiliza el guion del laboratorio original en vez de repetirlo.

## Las cuatro ideas que sostienen ambos

1. **Idempotencia prestada.** Cualquier fase se puede reintentar porque lo que invoca ya es idempotente
   (`make servicios` y `sede.sh servicios` repetidos dan `cambios=0`). Sin eso, un reintento sería destructivo.
2. **Barreras, no códigos de salida.** `startvm` y `encender` devuelven 0 cuando el hipervisor arrancó la VM,
   no cuando el servicio atiende. Cada capa se cierra esperando a un **puerto real**: 636 para LDAP, 2049 para
   el NFS, 5403 para el QDevice, 8006 para Proxmox. Avanzar antes de tiempo es la causa de casi todos los
   fallos de arranque: la capa siguiente encuentra algo a medio levantar. Donde el anfitrión no enruta la VLAN (la 1 de Xalapa), la comprobación se hace **desde hv01**.
3. **Orden por dependencia, paralelo donde no la hay.** En un equipo: red → almacenamiento (NFS y el tercer voto
   del quórum) → nodo → invitadas → servicios. En varios: hub → Xalapa (LDAP y NAS, de los que dependen las
   demás) → las tres satélites **en paralelo** → `enlaces.sh todo` → validar.
4. **Un fallo no derriba el resto.** Cada capa reporta y se sigue; al final sale el resumen y el código de
   salida 1 avisa. Coincide con la tabla "Si se cae un equipo" de `sedes/LEEME.md`.

Detalles menores que igual importan: en HA no se usa `qm start` sino `ha-manager set --state started` (si no, el
gestor pelea con el arranque manual); una sola conexión TCP por anfitrión (`ControlMaster`); `BatchMode=yes`
(nunca pide contraseña: si falta la llave, falla rápido en vez de colgarse); `-n` en cada `ssh` (si no, se come
la entrada estándar del bucle); y bitácora por fase en `/tmp/raiz-levantar-<hora>/`.

## Decisión de diseño del modo distribuido: SSH al `main` de cada quien

Se evaluaron tres formas:

| Forma | Por qué no / por qué sí |
|---|---|
| **Agente en cada laptop** (demonio que consulta una cola) | Instalar y mantener algo nuevo en cuatro equipos, uno Windows. Demasiado para el tiempo que queda. |
| **Ansible u otra herramienta** | Reimplementaría lo que `sede.sh` ya hace bien y añade dependencias en cada anfitrión. |
| **SSH ejecutando el punto de entrada existente** ✔ | Cero software nuevo: el transporte ya está (OpenSSH en Linux y en Windows) y cada sede ya expone un `main` idempotente. El orquestador solo decide *a quién, en qué orden y cuándo seguir*. |

Es **empuje** desde Xalapa, no jalón: nadie tiene que estar frente a su laptop, basta que esté encendida con `sshd`.

## Cómo se llega a cada anfitrión (`equipos.conf`)

- `lan` — IP directa. Simple, pero el DHCP del hotspot la cambia.
- `mdns` — `coa-laptop.local` por Avahi. **El recomendado en LAN**: sobrevive al cambio de IP y respeta la
  regla 8 (no fijar direcciones ni nombres de interfaz).
- `tunel` — se entra al anfitrión por su `<RED>.254` a través de WireGuard. No necesita LAN: funciona con cada
  quien en su casa, que es como se trabajó en realidad.

Requisito único por laptop: un `ssh-copy-id` una sola vez (en Windows, la llave en
`administrators_authorized_keys`). No hay contraseñas en ningún archivo.

## Prueba de borrado y reconstruccion (16-dic-2026)

A peticion del usuario se **borro el laboratorio entero** (las cuatro VMs base con `unregistervm --delete`,
despues de `make destroy` y de un apagado ordenado con el propio script) y se reconstruyo solo con codigo.
Antes se comprobo lo unico que decidia si era reversible: los VDI ocupaban ~74 GB y el disco estaba al 99 %,
asi que al borrarlos quedaron 78 GB libres, por encima de los ~45 que pide la reconstruccion.

### Defectos que destapo la prueba

1. **El NFS se leia una sola vez.** Recien arrancado hv01, `pvesm status` devolvio `inactive` y segundos
   despues `active`: el script abortaba la capa de Proxmox por un estado transitorio. Corregido con una
   barrera de hasta 180 s, igual que la del quorum.
2. **La red ADMIN se comprobaba demasiado pronto.** La interfaz host-only aparece al encender la primera VM
   y tarda unos segundos en pasar a UP; el script avisaba de que no existia. Ahora reintenta seis veces.
3. **`apagar` ensuciaba la salida.** Con el laboratorio a medio borrar, `qm shutdown 100` y
   `ha-manager set vm:101` fallaban con "no such resource". Ahora solo se toca lo que aparece en `qm list`.
4. **El script no sabia reconstruir.** Solo encendia lo que ya existia; con las VMs borradas no habia nada
   que encender. Ahora detecta lo que falta y llama al bootstrap del repositorio (capa 1a) y a `make up`
   (capa 2a), que es lo que lo vuelve automatico de verdad.
5. **`make up` sin `PARALELO=1`.** `reconstruir.sh` lo fija porque crear dos invitadas a la vez congelo hv01
   dos veces en esta laptop (incidente 29); mi script usaba el valor por omision (10). Corregido.
6. **La cadena no podia correr sin atencion.** `bootstrap.sh` pide por consola una contrasena para
   usuario1/root de gw01 y NAS y root de Proxmox, y esas tres variables no estaban en el archivo de
   secretos. Decision del usuario: el script las **genera aleatorias y las guarda** en `~/.raiz_secrets.env`
   (600, fuera del repositorio, cubierto por `.gitignore`), sin imprimirlas nunca. Desde ahi la
   reconstruccion es 100 % desatendida. Para entrar por consola o a la UI de Proxmox hay que leer ese
   archivo.

### Defectos del REPOSITORIO que destapo la reconstruccion

Los seis de arriba eran de la orquestación. Estos son del codigo del proyecto, y los cuatro primeros
**impedian reconstruir**: la cadena abortaba y el laboratorio se quedaba a medias.

7. **`known_hosts` en una ruta con espacios.** `gw01.sh` y `nas01.sh` lo ponian en la carpeta de la VM,
   que aqui es `~/VirtualBox VMs`. `ssh` separa el valor de `UserKnownHostsFile` por espacios, asi que la
   llave acababa en un archivo suelto `~/VirtualBox` que el borrado de la VM no limpiaba. Al reinstalar
   gw01: *Host key verification failed*. Corregido: ruta sin espacios y limpieza al crear y al borrar.
8. **El bootstrap daba por terminada cualquier VM que existiera.** gw01 se instalo bien pero quedo sin la
   NIC del trunk al cortarse la fase `instalar`; al reintentar, "se omite: ya existe" habria montado el
   clúster sobre un router sin configurar. Corregido: *terminada* = tiene NIC de trunk; si no, se apaga y
   se retoma desde `instalar`.
9. **`validar-router.sh` no conocia `RAIZ_MODO=distribuido`.** Exigia las VLAN 17, 33 y 49, que en modo
   distribuido viven en las otras sedes: 6 fallos falsos sobre una configuracion correcta.
10. **`validar-nas.sh` buscaba `enp0s8.0`.** `configurar-nas.sh` entiende `SEDE_VLAN=0` (IP sin etiqueta en
    el trunk, VLAN 1 de Xalapa) y el validador no: 2 fallos falsos.
11. **La llave de host vieja de los nodos.** Mismo problema que el 7, en `~/.ssh/known_hosts`: hv01 nueva
    trae llave nueva y `hv.sh` esperaba un SSH que nunca iba a llegar (25 min de espera inutil). Se
    desbloqueo quitando las entradas de 10.10.15.10 y .11; falta corregir `hv.sh`.

**Patron comun de 9 y 10: el que configura conoce el modo distribuido y el que valida no.** Vale la pena
revisar el resto de validadores con esa misma pregunta.

**Patron comun de 7 y 11: reconstruir una VM cambia su llave de host**, y ningun guion lo contemplaba.
Es el defecto que mas caro sale, porque solo aparece cuando reconstruyes de verdad: en un equipo nuevo
no existe y en el tuyo lo tapaba el laboratorio que ya estaba montado.

### Lo que si estaba validado antes de la prueba

`plan` y `estado` contra el laboratorio real; el recorrido completo con `SIMULAR=1`; la rama de anfitrion
inalcanzable; y el transporte SSH real de `levantar-sedes.sh` contra `127.0.0.1` haciendo de laptop ajena.

## Uso

    # un solo equipo
    ./levantar-local.sh plan                 # qué haría, sin tocar nada
    SIMULAR=1 ./levantar-local.sh levantar    # recorrido en seco
    ./levantar-local.sh levantar             # de verdad (HV02=1 para incluir hv02 e idp01)
    ./levantar-local.sh estado               # solo lectura
    CONFIRMO=1 ./levantar-local.sh apagar    # regla 2: apagar gw01/NAS/hv01 exige confirmación

    # varios equipos
    cp equipos.conf.ejemplo equipos.conf     # poner usuarios y rutas reales
    ./levantar-sedes.sh plan
    SIMULAR=1 ./levantar-sedes.sh levantar
    LOCAL=1 ./levantar-sedes.sh levantar     # levanta también Xalapa, delegando en levantar-local.sh
    SOLO=coa ./levantar-sedes.sh estado
