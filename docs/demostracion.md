# Guion de la demostración

Para la defensa de 35 minutos (E12). Todo lo que aquí se afirma está medido; donde no, lo dice.
Orden pensado para la rúbrica (P p.7-8): diseño 20 %, automatización 20 %, integración U1-U7 20 %,
rendimiento y simulacro 15 %, documentación 10 %, defensa 15 %.

---

## 1. Antes de empezar

**Una hora antes.** Avisa a los tres compañeros para que enciendan sus equipos; sus VMs tardan en arrancar.
Sin ellos, 9 de las 20 comprobaciones del tablero quedan en rojo y no es culpa del código.

| Sede | Quién | Qué tiene que estar arriba |
|---|---|---|
| Coatepec | Daniel | `sede.sh coa validar` = 13/13 (correo y DNS primario) |
| Huatusco | Jacob | réplica LDAP en 636, Grafana en 3000 |
| Córdoba | Alexander | `sede.ps1 validar` (AD, DNS, los 6 puertos) |

**Quince minutos antes.** Desde el equipo de Xalapa:

```bash
pruebas/demostracion.sh
```

Imprime una pantalla con OK, AVISO y FALLA, y termina en `LISTO`, `LISTO CON AVISOS` o `NO LISTO`.
Los avisos casi siempre son equipos de compañeros apagados. Las fallas son tuyas y hay que resolverlas antes.

**Cierra el navegador.** La RAM es el recurso crítico: con el escritorio cargado, Linux le quita memoria a
VirtualBox y hv01 se congela (incidente de *RCU stall* en la laptop con 1,1 GB libres).

---

## 2. El guion

### Apertura (2 min) — diseño

Abre `docs/diagramas/arquitectura.md` y `README.md`. Una frase: cuatro sedes unidas por WireGuard con una VM de
Azure como concentrador; Xalapa es el laboratorio con hipervisor, las otras tres son sedes de compañeros, y la
nube es el centro de identidad, portal y monitoreo.

### Punto de entrada (4 min) — automatización, C1 y G1

```bash
make            # lista los objetivos con su descripcion
make check      # OpenTofu: debe decir "No changes" y salir con codigo 0
```

Lo que se dice: el repositorio es el punto de entrada único; `make check` demuestra idempotencia (G2), porque
declara que la infraestructura real coincide con el código.

**Lo que no hay que afirmar:** que `make reconstruir` levanta todo desde cero. Está escrito y corrió de extremo a
extremo el 11-dic, pero sobre una máquina donde la capa 0 y las VMs ya existían (29 s y 19 s son saltos, no
creaciones). Construir desde un VirtualBox vacío **no se ha medido**. Si lo preguntan, ésta es la respuesta.

### Las cuatro sedes y la nube (5 min) — integración

```bash
make nube-hub-estado         # handshake de las cuatro sedes con el concentrador
pruebas/demostracion.sh rapido
```

Y el tablero, desde el túnel: `http://10.20.15.1:8081`.

### Identidad y acceso único (6 min) — S5 a S8, X3

```bash
sedes/nube/identidad.sh validar      # 8/8: token de imendoza, MFA de rsolis, Grafana de Huatusco
```

Luego, **en el navegador**, que es lo que convence. Los pasos exactos están en la sección 7.

**Cadena de redirecciones ya comprobada (16-dic, 02:30)**, que es donde se rompen estas cosas:

| Comprobación | Resultado |
|---|---|
| `issuer` del realm | `https://<fqdn>/sso/realms/litoralcafe`: la URL **pública**, no una interna |
| `/entrar` del portal | HTTP 302 al endpoint de autorización, flujo de código con PKCE (S256) |
| Keycloak con esa URI de retorno | HTTP 200 y el formulario `kc-form-login`, no «Invalid redirect URI» |
| Grafana `/login/generic_oauth` | HTTP 302 a Keycloak con `client_id=monitoreo` |
| Keycloak con la URI de Grafana | HTTP 200 y el formulario: también está registrada |

Es decir, los dos fallos clásicos de poner Keycloak detrás de un proxy en el prefijo `/sso` están descartados.
Lo que falta es teclear.

### Correo con firma (3 min) — S9, S13

En el equipo de Daniel: `sede.sh coa validar` → 13/13, con SPF, DKIM y DMARC del dominio `lab.litoralcafe.mx`,
selector `raiz2026`.

La alerta por correo está medida de extremo a extremo: Gatus en Azure detecta la caída, Postfix de Coatepec la
entrega al buzón. TRIGGERED a los 40 s de la caída, correo entregado 89 s después.

### Almacenamiento (4 min) — A1 a A5

```bash
ssh usuario1@10.10.1.12 'cat /proc/mdstat'                       # RAID1 en [UU]
configuracion/almacenamiento/compartido.sh validar               # matriz de permisos SMB: 0 fallos
```

Y la pieza nueva, que es la que más peso tiene en simulacro:

```bash
CONFIRMO=1 VOLCADO=<archivo.sql.gz> configuracion/almacenamiento/compartido.sh portal-restaurar
```

Devuelve un volcado del NAS a la base viva del portal, comprobando su SHA256. Se escribió el 16-dic al descubrir
que el respaldo diario se hacía y se verificaba pero **no tenía vuelta a producción**.

### Simulacro (6 min) — H2, H3, H4, T3

Aquí se enseña evidencia medida, no se improvisa. Dos ensayos, dos sedes, dos tecnologías:

| Ensayo | Qué se destruyó | Resultado |
|---|---|---|
| Coatepec, VirtualBox | mail01 entera | `servicios` 191 s, `validar` 13/13, contraseñas y clave DKIM conservadas |
| Xalapa, OpenTofu | ctl01 entera | `make up` 236 s, Gatus detectó en **48 s** y resolvió a los 13 min 28 s |

Lo que hay que decir, porque es el mejor argumento del proyecto: **los dos ensayos juntos encontraron diez
defectos que ninguna de las validaciones veía**, porque todas comprueban que el servicio responde, no que se
pueda volver a crear. Cuatro de ellos fallaban en silencio, con el servicio aparentemente sano. Detalle en la
bitácora §47 y §48.

Si piden destruir algo en vivo, lo barato y seguro es un contenedor:

```bash
CONFIRMO=1 sedes/xal/enlaces.sh dns-xalapa     # redespliega el DNS secundario de ctl01
```

**No** ofrezcas destruir hv01, el NAS ni gw01 (ver la sección 4).

### Rendimiento (3 min) — T1, T2

`docs/evidencias/carga-nube-20261207-1254/informe.md`: de 1 a 32 usuarios, hasta 141 peticiones/s, p95 ≤ 269 ms,
0 % de errores, ningún nivel fuera del SLO de 500 ms.

### Cierre (2 min) — C3

**Esto no se puede olvidar:** C3 es condición de aprobación y exige destruir los recursos de nube con código y
entregar evidencia. Un *«nube sin destruir»* anula el criterio (P p.8).

```bash
make nube-destroy      # guarda la evidencia en docs/evidencias/nube-destruccion-*.log
```

Hazlo al final de la defensa, no antes: el portal, Keycloak y el tablero viven ahí.

---

## 3. Si algo falla en vivo

| Síntoma | Causa más probable | Qué hacer |
|---|---|---|
| El tablero tiene rojos de una sede | el equipo del compañero está apagado o reiniciando | Dilo en voz alta, no lo escondas: «esa sede es de un compañero». Repite la medición |
| `make check` aborta con `No route to host` | una VM del estado vive en un nodo apagado | Es el incidente 53. `tofu state rm` de la VM retirada |
| Una VM recién creada rechaza la conexión | cloud-init sigue instalando paquetes | `cloud-init status --wait`. Es el incidente 57 |
| hv01 se congela | RAM del anfitrión | Cierra el navegador. Es la causa conocida del *RCU stall* |
| `enlaces.sh` o `make portal` dicen `define CONFIRMO=1` | protección deliberada | Repite con `CONFIRMO=1` delante |
| Gatus marca algo que sí funciona | medición pasajera durante un redespliegue | Vuelve a correr `validar`. Pasó el 16-dic: 7 fallos y, repitiendo, 4 |
| Todo lo de la nube por SSH falla con `Connection timed out`, pero `/salud` da 200 | **cambiaste de red y tu IP pública ya no es la del NSG** | Incidente 61. Ver abajo |

### Si cambiaste de red (hotspot, otra wifi): SSH a la nube

El NSG de Azure solo abre el 22 a `TF_VAR_admin_cidr`, tu IP pública /32. Si cambia, se caen a la vez
`nube-hub-estado`, `nube-estado`, `portal.sh … nube`, `identidad.sh`, `monitoreo.sh`, `rto-portal.sh nube`,
`carga.sh nube` y tres comprobaciones de `pruebas/demostracion.sh`. El portal, Keycloak y los túneles **no**
se ven afectados: van por 443 y 51820, abiertos a Internet. A los compañeros tampoco les afecta: su IP nunca
estuvo en la regla.

```bash
curl -s https://api.ipify.org                      # tu IP de ahora
sed -i "s|^export TF_VAR_admin_cidr=.*|export TF_VAR_admin_cidr=\"<IP>/32\"|" ~/.raiz_secrets.env
cd aprovisionamiento/nube && tofu apply -target=azurerm_network_security_group.nsg
cd - && make nube-plan                             # debe decir 'No changes' (regla 5)
```

No uses `make nube-up`: entra por SSH después del apply, así que se muerde la cola. Unos 30 s en total.
Hay un camino alterno que no depende de tu IP, útil si Azure tarda en aplicar la regla:

```bash
ssh -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.20.15.1   # al hub por el túnel
```

---

## 4. Si borran una VM desde VirtualBox

Todos los discos de las VMs están en `nfs-proxmox-shared`, es decir, **en el NAS**, no en hv01. Eso cambia el
orden de gravedad:

| VM borrada | ¿Se reconstruye? | Qué se pierde |
|---|---|---|
| hv02 | Sí, `make bootstrap` | Nada: solo tenía idp01, retirada |
| gw01 | Sí, creación desatendida probada en VM de prueba | Nada: su configuración está entera en código |
| hv01 | Sí, pero largo: reinstalar Proxmox, reunir el clúster, NFS y plantilla, luego `make up` | Los discos **sobreviven** en el NAS; se pierde la definición del clúster |
| **NAS** | La VM sí, **los datos no** | El RAID1 entero: discos de ctl01 y ldap01, plantilla 9000 y **todos los respaldos** |

**El NAS es el punto único de fallo, y conviene decirlo antes de que lo pregunten:** los respaldos viven en la
única máquina cuya pérdida exigiría tener respaldos. Es una deuda declarada, no un descuido.

**Incógnita honesta:** si se borra hv01, los discos siguen en el NAS pero las definiciones de las VMs no. No se ha
probado qué hace OpenTofu al crear la 100 y la 101 encontrándose con que sus archivos de disco ya existen.

---

## 5. Límites que conviene decir tú primero

Decirlos antes de que los pregunten cuesta poco y da credibilidad. Todos están en las reglas del repositorio y en la bitácora.

1. **Conmutación de LDAP a la réplica: no es transparente.** Con ldap01 caída, 16 de 28 autenticaciones tuvieron
   éxito, un 57 %. Medido, documentado, y decidido no tocar la identidad antes de la entrega (§46, incidente 48).
2. **`make reconstruir` construye el laboratorio de un solo equipo**, no la arquitectura distribuida. Los cuatro
   scripts de servicios no conocen `RAIZ_MODO`; `keycloak.sh` todavía apunta a idp01, retirada.
3. **Construir desde un VirtualBox vacío no está medido.**
4. **La instalación desatendida de Windows en Córdoba se detiene en la selección de disco**, y tras promover el
   controlador el reinicio previsto no se ejecuta. Dos defectos abiertos (§45, incidentes 46 y 47).
5. **`validar` del correo no comprueba los servidores DNS secundarios:** da 13/13 aunque sirvan una clave DKIM
   vieja. Es la comprobación cruzada que habría detectado dos defectos sin necesidad del ensayo (§47).
6. **La protección de la rama principal está creada pero GitHub la marca *Not enforced***: en un repositorio
   privado de cuenta gratuita no se aplica. Límite de la plataforma, declarado (G4).

---

## 6. Preguntas probables

**«¿Esto se reconstruye solo con código?»** Una VM sí, medido dos veces, en dos sedes y dos tecnologías. El
laboratorio entero desde un VirtualBox vacío está escrito pero no medido.

**«¿Por qué Gatus y no Zabbix?»** Por RAM, justificado en ADR-07 con números: ctl01 tiene 1 GB.

**«¿Por qué el correo y el DNS están en ctl01 y no en `mail01` y `mon01` como la ficha?»** Misma razón, mismo ADR.
La ficha (F p.9) permite cambiarlo si se justifica.

**«¿Dónde están las contraseñas?»** Fuera del repositorio, en un archivo con permisos 600, y las del correo y la
clave DKIM se generan en el propio servidor. Gitleaks corre en cada commit y en CI.

**«Enséñame el historial de un fallo y cómo lo arreglaste.»** La tabla de incidentes al final de
`docs/bitacora/bitacora-01.md`: 57 incidentes con causa y solución. Los más instructivos son el 50 (el serial de
la zona que no crecía, RFC 1982) y el 51 (un arreglo mío que rompió el despliegue justo en el caso para el que
servía).

---

## 7. Pasos del navegador (ensáyalos antes)

Hasta el 16-dic el acceso único y el MFA se validaron **por API**, con `grant_type=password`, que es el único flujo
de OIDC que no usa navegador: no hay redirecciones, ni formulario, ni cookies. Eso prueba que la identidad funciona
por debajo, pero no lo que se ve en pantalla. En el laboratorio viejo sí se probó con navegador (§30, §32), pero
entonces Keycloak estaba en `http://10.10.1.11:8080`, no detrás de Caddy en `/sso`.

### A. Entrar al portal — 2 min

1. Abre `https://raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com/entrar`
2. **Esperado:** el formulario «Sign in to Grupo Litoral Cafe».
3. Entra con **`imendoza`**. Di en voz alta que esa cuenta **no existe en Keycloak**: vive en el LDAP de Xalapa, y
   Keycloak la federa por el túnel. Es media rúbrica de integración en una frase.
4. **Esperado:** vuelta a `/callback` y el portal con la sesión iniciada.
5. Registra un evento en un lote, para enseñar que la sesión sirve para escribir, no solo para entrar.

### B. Segundo factor — 2 min

Cierra la sesión y entra con **`rsolis`**, del grupo `ti`.

**Esperado:** tras la contraseña, la pantalla que pide el código de seis dígitos. Ten el teléfono a mano.

### C. El acceso único de verdad: segunda aplicación sin volver a entrar — 3 min

Esto es lo que pide S7, y lo que distingue «inicio de sesión centralizado» de «acceso único».

**Opción 1, sin montar nada** (recomendada en vivo). Con la sesión del portal abierta, ve a:

```
https://raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com/sso/realms/litoralcafe/account/
```

**Esperado:** entras directo, **sin que te pida la contraseña otra vez**. Ésa es la demostración.

**Opción 2, Grafana de Huatusco** (más convincente, pero hay que montarlo). Grafana **no es alcanzable desde tu
navegador**: la ruta a `10.10.33.10` sale por tu router, no por el túnel, y su URI de retorno registrada es
exactamente `http://10.10.33.10:3000/login/generic_oauth`, así que no vale reenviar a otro puerto. Hay que hacer
que esa dirección sea local:

```bash
sudo ip addr add 10.10.33.10/32 dev lo
ssh -p 2201 -N -f -L 10.10.33.10:3000:10.10.33.10:3000 usuario1@127.0.0.1
curl -s http://10.10.33.10:3000/api/health      # debe responder con la version de Grafana
```

Luego abre `http://10.10.33.10:3000`, pulsa «Sign in with Keycloak» y **esperado:** entras sin contraseña.

Al terminar, deshazlo:

```bash
pkill -f 'L 10.10.33.10:3000'
sudo ip addr del 10.10.33.10/32 dev lo
```

*Comprobado el 16-dic:* el reenvío por gw01 llega a Grafana (responde 13.3.2, HTTP 200). Lo único sin probar es el
alias en `lo`, porque requiere `sudo` con contraseña. **Pruébalo antes de la defensa, no en vivo.**

### D. Cierre de sesión — 1 min

Cierra sesión en el portal y recarga la consola de cuenta: debe volver a pedir credenciales. Demuestra que la
sesión es única y que al cerrarla se cierra en todas partes.

### Si falla en vivo

| Síntoma | Qué decir y qué hacer |
|---|---|
| «Invalid redirect URI» | La URI registrada no coincide con la URL por la que entraste. Usa exactamente la URL de arriba, sin `www` ni puerto |
| Bucle de redirecciones | Cookies viejas. Ventana de incógnito |
| El formulario no carga | Mira si Caddy y Keycloak están arriba: `pruebas/demostracion.sh rapido` |
| Grafana no abre | Pasa a la Opción 1. No pelees con el túnel delante del profesor |
