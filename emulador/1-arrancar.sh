#!/usr/bin/env bash
# ROXS RUNNER · paso 1: construye la imagen (si falta) y arranca AWS Emulator en segundo plano.
# Uso (desde la raíz del repo):
#   ./emulador/1-arrancar.sh               arranca
#   ./emulador/1-arrancar.sh --actualizar  baja la última versión del emulador y arranca
# Memoria del contenedor: EMULADOR_MEMORIA=4g ./emulador/1-arrancar.sh  (por defecto 2g)
set -euo pipefail
# shellcheck source=emulador/_comun.sh
. "$(dirname "$0")/_comun.sh"

MEMORIA="${EMULADOR_MEMORIA:-2g}"

paso "Docker"
docker info >/dev/null 2>&1 || falla "Docker no responde: abre Docker Desktop y vuelve a intentar"
ok "Docker Desktop responde"

if emulador_corriendo; then
  if [ "${1:-}" != "--actualizar" ]; then
    ok "El emulador ya está corriendo. Para empezar de cero: ./emulador/5-apagar.sh y vuelve a arrancar"
    exit 0
  fi
  falla "Para actualizar, primero apágalo: ./emulador/5-apagar.sh"
fi

paso "Imagen $EMULADOR"
if [ "${1:-}" = "--actualizar" ]; then
  docker build --pull --no-cache -t "$EMULADOR" emulador/
elif ! docker image inspect "$EMULADOR" >/dev/null 2>&1; then
  info "no existe: la construyo (la primera vez tarda unos minutos y ocupa ~2 GB)"
  docker build --pull -t "$EMULADOR" emulador/
fi
ok "$(docker run --rm "$EMULADOR" -v | head -1)"

paso "Arrancar el emulador"
# La carpeta va antes: si no, Docker la crea como root y la CLI no puede leerla
mkdir -p "$CARPETA"
# Lo que quedó de una corrida anterior ya no existe en el emulador nuevo
rm -f "$SALIDA"
docker network create "$RED" >/dev/null 2>&1 || true
# En Linux los archivos del emulador quedarían de otro usuario: corre con el tuyo
USUARIO=()
if [ "$(uname -s)" = "Linux" ] && ! grep -qi microsoft /proc/version 2>/dev/null; then
  USUARIO=(--user "$(id -u):$(id -g)")
fi
# ${X[@]+...}: el bash 3.2 de macOS trata una lista vacía como variable sin definir
docker run -d --rm --name "$EMULADOR" --network "$RED" ${USUARIO[@]+"${USUARIO[@]}"} \
  --memory="$MEMORIA" --memory-swap="$MEMORIA" \
  --cap-drop ALL --security-opt no-new-privileges --read-only \
  -e EMULATOR_TELEMETRY=off \
  -p "127.0.0.1:$PUERTO:$PUERTO" \
  -v "$CARPETA:/home/emulator/.aws/emulator/$PUERTO" \
  "$EMULADOR" >/dev/null
info "esperando a que responda..."
for _ in $(seq 60); do
  emulador_corriendo || falla "El contenedor se cerró. Mira el motivo: docker logs $EMULADOR (o la tabla de errores del README)"
  if [ "$(aws sts get-caller-identity --query Account --output text 2>/dev/null)" = "000000000000" ]; then
    ok "emulador en https://127.0.0.1:$PUERTO, cuenta 000000000000"
    info "telemetría apagada; memoria $MEMORIA; logs: docker logs -f $EMULADOR"
    echo
    echo "Ahora: ./emulador/2-desplegar.sh"
    exit 0
  fi
  sleep 1
done
falla "No respondió en 60 segundos. Mira: docker logs $EMULADOR"
