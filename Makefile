.RECIPEPREFIX := >
SHELL   := /bin/bash
IAC     := aprovisionamiento
SECRETS ?= $(HOME)/.raiz_secrets.env
# Perfil del equipo (bootstrap.sh lo crea): en Intel exporta SIN_KVM=1 y TF_VAR_cpu_type_defecto=x86-64-v2-AES.
-include $(HOME)/.config/raiz/equipo.env
# make no interpreta comillas ni recorta espacios antes de un comentario; el perfil tambien se carga desde bash.
ifdef RAIZ_MODO
export RAIZ_MODO := $(strip $(RAIZ_MODO))
endif
ifdef TF_VAR_deshabilitar
export TF_VAR_deshabilitar := $(strip $(subst ',,$(TF_VAR_deshabilitar)))
endif
# Donde vive el portal de trazabilidad: nube (Azure, por defecto) o lab (copia de contingencia en ctl01).
PORTAL ?= nube
PVE     := root@10.10.15.10
# VMs que OpenTofu crea a la vez. 1 = una por una: en la laptop (Intel, VirtualBox anidado) crear ctl01 y ldap01 a la
# vez congelo hv01 dos veces; arrancadas con 60 s de diferencia corrieron estables. 'make reconstruir' usa 1.
PARALELO ?= 10
BOOT    := aprovisionamiento/bootstrap
.PHONY: doctor init up ha check destroy secrets-scan bootstrap-plan bootstrap reconstruir isos herramientas servicios validar estado as-built contexto \
        portal nube-requisitos nube-plan nube-up nube-estado nube-destroy carga nube-hub sedes-al-dia nube-hub-estado sede

# Capa 0 (VirtualBox): 'bootstrap-plan' solo lee; 'bootstrap' exige CONFIRMO=1.
bootstrap-plan:
> $(BOOT)/bootstrap.sh plan

bootstrap:
> $(BOOT)/bootstrap.sh ejecutar

# Todo de una vez, desde VirtualBox vacio hasta 'make validar' (pregunta solo al inicio). Exige CONFIRMO=1 CONFIRMO_RAID=1.
reconstruir:
> aprovisionamiento/reconstruir.sh

# tofu, gitleaks y proxmox-auto-install-assistant (version y SHA256 fijadas; pide sudo).
herramientas:
> $(BOOT)/herramientas.sh instalar

# ISOs de Debian y Proxmox (fuentes oficiales, SHA256 fijada); bootstrap ya las descarga si faltan.
isos:
> $(BOOT)/isos.sh descargar

doctor:
> @command -v tofu >/dev/null || { echo "FALTA tofu"; exit 1; }
> @command -v gitleaks >/dev/null || { echo "FALTA gitleaks"; exit 1; }
> @test -f $(SECRETS) || { echo "FALTA $(SECRETS) (ver .env.example)"; exit 1; }
> @[ "$$(stat -c %a $(SECRETS))" = "600" ] || { echo "$(SECRETS) debe tener permisos 600"; exit 1; }
> @ssh-add -l >/dev/null 2>&1 || { echo "FALTA llave en ssh-agent (ssh-add)"; exit 1; }
> @ping -c1 -W2 10.10.15.10 >/dev/null || { echo "hv01 no responde"; exit 1; }
> @echo "doctor OK"

init:
> source $(SECRETS) && cd $(IAC) && tofu init -input=false

up: doctor init
> source $(SECRETS) && cd $(IAC) && tofu apply -auto-approve -input=false -parallelism=$(PARALELO)
> $(IAC)/llaves-host.sh
> $(MAKE) ha

# Distribuido: idp01 (102) esta retirada (Keycloak vive en la nube) y hv02 apagado, asi que solo ldap01 va en HA.
# Sin este filtro, 'make up' la devolvia a HA y HA la arrancaba en hv01, dejandolo sin RAM (bitacora §48).
HA_VMS = $(if $(filter distribuido,$(RAIZ_MODO)),101,101 102)
# En modo distribuido Keycloak vive en la nube y idp01 no se crea (TF_VAR_deshabilitar): llamar a
# keycloak.sh aqui fallaba contra una VM inexistente y tumbaba 'servicios' y 'validar' (16-dic-2026).
DISTRIBUIDO = $(filter distribuido,$(RAIZ_MODO))

ha:
> ssh $(PVE) 'for id in $(HA_VMS); do pvesh get /cluster/resources --type vm --output-format json | grep -q "\"vmid\":$$id[,}]" || continue; ha-manager status | grep -q "vm:$$id " || ha-manager add vm:$$id --state started --max_restart 2 --max_relocate 2; done'

check:
> source $(SECRETS) && cd $(IAC) && tofu plan -detailed-exitcode -input=false

destroy: doctor
> -ssh $(PVE) 'ha-manager remove vm:101; ha-manager remove vm:102 2>/dev/null'
> source $(SECRETS) && cd $(IAC) && tofu destroy -auto-approve -input=false

# Servicios (despues de 'make up'): correo, DNS y monitoreo en ctl01; directorio LDAP en ldap01; Keycloak + Grafana en idp01.
# 'servicios' exige CONFIRMO=1; 'validar' solo comprueba (envia un correo de prueba).
servicios:
> configuracion/correo/correo.sh desplegar
> configuracion/directorio/ldap.sh desplegar
> $(if $(DISTRIBUIDO),@echo "identidad: Keycloak vive en la nube; se omite idp01 (modo distribuido)",configuracion/identidad/keycloak.sh desplegar)
> $(if $(filter omitir,$(PORTAL)),@echo "portal: omitido (PORTAL=omitir; la VM de la nube no responde)",SI_EXISTE=1 configuracion/portal/portal.sh desplegar $(PORTAL))
> configuracion/almacenamiento/compartido.sh desplegar
> configuracion/monitoreo/monitoreo.sh desplegar

validar:
> configuracion/correo/correo.sh validar
> configuracion/directorio/ldap.sh validar
> $(if $(DISTRIBUIDO),@echo "identidad: se valida con sedes/nube/identidad.sh (modo distribuido)",configuracion/identidad/keycloak.sh validar)
> $(if $(filter omitir,$(PORTAL)),@echo "portal: omitido (PORTAL=omitir)",configuracion/portal/portal.sh validar $(PORTAL))
> configuracion/monitoreo/monitoreo.sh validar

# PORTAL=omitir salta el portal: vive en la nube y la VM de Azure puede estar desasignada (deallocate),
# en cuyo caso 'servicios' y 'validar' morian con un timeout de SSH ajeno al laboratorio local (16-dic-2026).
# Portal de trazabilidad (U7). Vive en la nube (make nube-up). PORTAL=lab usa la copia de contingencia de ctl01
# (make portal la despliega; 'portal.sh detener lab' la para y libera su RAM).
portal:
> configuracion/portal/portal.sh desplegar lab

# Sede NUBE (Azure): 'nube-up' crea VM, VPN, portal y monitoreo; 'nube-destroy' guarda la evidencia de C3.
nube-requisitos:
> aprovisionamiento/nube/nube.sh requisitos

nube-plan:
> aprovisionamiento/nube/nube.sh plan

nube-up:
> aprovisionamiento/nube/nube.sh crear

nube-estado:
> aprovisionamiento/nube/nube.sh estado

nube-destroy:
> aprovisionamiento/nube/nube.sh destruir

# Arquitectura distribuida (sedes/LEEME.md): una sede por equipo, unidas por el hub de la nube.
# 'nube-hub' agrega al hub las sedes con sedes/<sede>/wg.pub en el repo; 'sede' es el motor de las sedes Linux.
nube-hub:
> sedes/nube/hub.sh

nube-hub-estado:
> sedes/nube/hub.sh estado

# Alta de sedes sin pasos manuales de este lado: trae del repositorio los wg.pub que hayan subido
# los companeros y, solo si alguno cambio, reaplica los pares del hub. Sin cambios no toca la nube.
# La llave privada de cada sede no sale de su maquina: por eso el wg.pub viaja por Git (ver sedes/LEEME.md).
sedes-al-dia:
> @set -e; \
  antes=$$(cat sedes/*/wg.pub 2>/dev/null | sha256sum); \
  git pull --ff-only origin main; \
  despues=$$(cat sedes/*/wg.pub 2>/dev/null | sha256sum); \
  if [ "$$antes" = "$$despues" ]; then \
    echo "OK    ninguna sede publico una llave nueva; el hub queda igual"; \
  else \
    echo "CAMBIO una sede publico una llave nueva: se reaplican los pares del hub"; \
    $(MAKE) nube-hub; \
  fi

# make sede SEDE=coa ACCION=estado   (Cordoba, en Windows: sedes\cor\sede.ps1)
sede:
> sedes/comun/sede.sh $(SEDE) $(or $(ACCION),estado)

# Prueba de carga (U2) desde ctl01; DESTINO=lab o nube (por defecto $(PORTAL)).
carga:
> pruebas/carga.sh $(or $(DESTINO),$(PORTAL))

# Solo lectura: resumen en una pantalla y ficha as-built generada desde el codigo.
estado:
> @pruebas/estado.sh

as-built:
> pruebas/as-built.sh

secrets-scan:
> gitleaks detect --source . --redact

# Paquetes de contexto para la IA de cada integrante (docs/paquetes/integrante-N.md); solo lee archivos de Git.
contexto:
> docs/paquetes/generar.sh
