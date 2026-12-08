#!/usr/bin/env bash
# ROXS RUNNER · paso 3: prueba en el emulador lo mismo que scripts/probar-web.sh y
# scripts/probar-api.sh, más el POST con token que en AWS real haces desde el juego.
# Uso (desde la raíz del repo, después del paso 2):
#   ./emulador/3-probar.sh
set -uo pipefail
# shellcheck source=emulador/_comun.sh
. "$(dirname "$0")/_comun.sh"
exigir_emulador
exigir_despliegue

# CloudFront y la API viven en puertos que el emulador abre DENTRO del contenedor
# (solo el 9297 está publicado), así que pedimos desde ahí.
pedir() {
  docker exec "$EMULADOR" curl -s --max-time 10 \
    --cacert "/home/emulator/.aws/emulator/$PUERTO/ca.pem" "$@"
}

BIEN=0; MAL=0
revisar() { # revisar "<qué>" "<obtenido>" "<esperado>"
  if [ "$2" = "$3" ]; then ok "$1: $2"; BIEN=$((BIEN + 1))
  else echo "  ✘ $1: $2 (esperado $3)"; MAL=$((MAL + 1)); fi
}

paso "Web en CloudFront ($WEB)"
revisar "GET /" "$(pedir -o /dev/null -w '%{http_code}' "$WEB/")" 200
revisar "GET /config.js trae tu API" "$(pedir "$WEB/config.js" | grep -c "$API_ID")" 1
pedir -o /dev/null "$WEB/"
info "caché: $(pedir -I "$WEB/" | grep -i '^x-cache' | tr -d '\r' || echo 'sin encabezado x-cache')"

paso "API del ranking ($API)"
revisar "GET /ranking es pública" "$(pedir -o /dev/null -w '%{http_code}' "$API/ranking")" 200
revisar "POST /ranking SIN token" "$(pedir -o /dev/null -w '%{http_code}' -X POST "$API/ranking" \
  -H 'content-type: application/json' -d '{"puntaje":512}')" 401

paso "CORS (lo que el navegador pregunta antes del POST)"
CORS="$(pedir -i -X OPTIONS "$API/ranking" -H "Origin: $WEB" \
  -H 'Access-Control-Request-Method: POST' \
  -H 'Access-Control-Request-Headers: authorization,content-type' | tr -d '\r' | grep -i '^access-control')"
while IFS= read -r linea; do info "$linea"; done <<< "${CORS:-(sin encabezados access-control)}"
revisar "allow-origin es tu CloudFront" \
  "$(echo "$CORS" | grep -i '^access-control-allow-origin' | cut -d' ' -f2)" "$WEB"

paso "POST /ranking CON token de $PRUEBA_CORREO"
TOKEN="$(token_ana)"
RESPUESTA="$(pedir -w '\n%{http_code}' -X POST "$API/ranking" \
  -H "Authorization: Bearer $TOKEN" -H 'content-type: application/json' -d '{"puntaje":66}')"
revisar "POST con token" "$(echo "$RESPUESTA" | tail -1)" 201
info "respuesta: $(echo "$RESPUESTA" | sed '$d')"
# El ranking guarda el mejor puntaje: si ya jugaste en el navegador puede ser más de 66
revisar "Ana aparece en el ranking con 66 o más" \
  "$(pedir "$API/ranking" | jq -r 'any(.[]; .nombre == "Ana" and .puntaje >= 66)')" true

echo
echo "Resultado: $BIEN bien, $MAL mal."
[ "$MAL" -eq 0 ] && echo "Ahora: ./emulador/4-navegador.sh"
[ "$MAL" -eq 0 ]
