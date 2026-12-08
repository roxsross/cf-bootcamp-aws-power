#!/usr/bin/env bash
# ROXS RUNNER · paso 5: apaga el túnel y el emulador. Todo lo creado se borra (vive en memoria).
# Uso (desde la raíz del repo):
#   ./emulador/5-apagar.sh
set -uo pipefail
# shellcheck source=emulador/_comun.sh
. "$(dirname "$0")/_comun.sh"

paso "Túnel del navegador"
if docker stop "$TUNEL" >/dev/null 2>&1; then ok "apagado"; else info "no estaba prendido"; fi

paso "Emulador"
if docker stop "$EMULADOR" >/dev/null 2>&1; then ok "apagado: se borró todo lo que creaste"; else info "no estaba prendido"; fi

rm -f "$SALIDA"
echo
echo "Para volver: ./emulador/1-arrancar.sh y ./emulador/2-desplegar.sh"
