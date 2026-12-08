#!/usr/bin/env bash
# ROXS RUNNER · paso 4: abre el juego del emulador en tu navegador.
# CloudFront y la API viven en puertos que el emulador abre DENTRO del contenedor;
# este script levanta un túnel (contenedor roxs-tunel) que los publica en 127.0.0.1
# y copia al portapapeles la línea que inicia sesión como Ana.
# Uso (desde la raíz del repo, después del paso 2):
#   ./emulador/4-navegador.sh          túnel + token de Ana (vuelve a correrlo cuando venza)
#   ./emulador/4-navegador.sh apagar   baja solo el túnel
set -euo pipefail
# shellcheck source=emulador/_comun.sh
. "$(dirname "$0")/_comun.sh"

if [ "${1:-}" = "apagar" ]; then
  if docker stop "$TUNEL" >/dev/null 2>&1; then ok "túnel apagado"; else info "no había túnel"; fi
  exit 0
fi

exigir_emulador
exigir_despliegue

puerto() { local x="${1#https://}"; x="${x%%/*}"; echo "${x##*:}"; }
P_WEB="$(puerto "$WEB")"
P_API="$(puerto "$API")"

paso "Túnel 127.0.0.1:$P_WEB (CloudFront) y 127.0.0.1:$P_API (API)"
docker network create "$RED" >/dev/null 2>&1 || true
docker network connect "$RED" "$EMULADOR" >/dev/null 2>&1 || true
docker stop "$TUNEL" >/dev/null 2>&1 || true
# Solo copia bytes: el TLS sigue siendo el del emulador, con su certificado
docker run -d --rm --name "$TUNEL" --network "$RED" \
  --cap-drop ALL --security-opt no-new-privileges --read-only \
  -p "127.0.0.1:$P_WEB:$P_WEB" -p "127.0.0.1:$P_API:$P_API" \
  --entrypoint sh alpine/socat -c \
  "socat TCP-LISTEN:$P_WEB,fork,reuseaddr TCP:$EMULADOR:$P_WEB &
   exec socat TCP-LISTEN:$P_API,fork,reuseaddr TCP:$EMULADOR:$P_API" >/dev/null
sleep 2
w="$(curl -s --max-time 5 --cacert "$CA" -o /dev/null -w '%{http_code}' "$WEB/" || true)"
a="$(curl -s --max-time 5 --cacert "$CA" -o /dev/null -w '%{http_code}' "$API/ranking" || true)"
info "desde tu Mac: web $w, API $a (esperado 200 y 200)"
[ "$w" = 200 ] && [ "$a" = 200 ] || falla "El túnel no llega. Mira: docker logs $TUNEL"
ok "túnel listo"

paso "Token de Ana (vale 1 hora)"
LINEA="sessionStorage.setItem('rr_id_token', '$(token_ana)'); location.reload();"
if command -v pbcopy >/dev/null 2>&1 && printf %s "$LINEA" | pbcopy; then
  ok "copiado al portapapeles"
else
  info "no pude copiarlo: selecciona la línea de abajo a mano"
  echo; echo "$LINEA"
fi

cat <<EOF

Ahora en el navegador (detalle en emulador/README.md, paso 4):

  1. Abre el juego:  $WEB/
     Chrome: "La conexión no es privada" › Configuración avanzada › Acceder a 127.0.0.1
     Haz lo mismo una vez con la API:  $API/ranking
  2. F12 › Consola. La primera vez escribe con el teclado:  permitir pegado  y Enter
  3. Pega con Cmd+V y Enter. Arriba aparece 👤 ANA · SALIR.

Para bajar el túnel: ./emulador/4-navegador.sh apagar
EOF
