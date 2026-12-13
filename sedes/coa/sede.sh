#!/usr/bin/env bash
# Atajo: sedes/coa/sede.sh <accion> [vm] = sedes/comun/sede.sh coa <accion> [vm]  (acciones: ver sedes/comun/sede.sh)
exec "$(cd "$(dirname "$0")" && pwd)/../comun/sede.sh" coa "$@"
