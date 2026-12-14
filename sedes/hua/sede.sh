#!/usr/bin/env bash
# Atajo: sedes/hua/sede.sh <accion> [vm] = sedes/comun/sede.sh hua <accion> [vm]  (acciones: ver sedes/comun/sede.sh)
exec "$(cd "$(dirname "$0")" && pwd)/../comun/sede.sh" hua "$@"
