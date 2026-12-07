#!/usr/bin/env bash
# ROXS RUNNER · prueba la EC2: clásico con nginx (puerto 80) o contenedor (puerto 8080)
# Uso: ./scripts/probar-web.sh <IP> clasico      (EC2 con ec2/user-data-clasico.sh)
#      ./scripts/probar-web.sh <IP> contenedor   (EC2 con ec2/user-data-contenedor.sh)
#      ./scripts/probar-web.sh localhost contenedor   (el contenedor en tu compu)
#      ./scripts/probar-web.sh <IP>              (prueba los dos puertos)
set -u

HOST="${1:-}"
MODO="${2:-ambos}"
if [ -z "$HOST" ]; then
  echo "Uso: $0 <IP-publica-de-la-EC2> [clasico|contenedor]"
  exit 1
fi
case "$MODO" in
  clasico|contenedor|ambos) ;;
  *) echo "Modo desconocido: $MODO (usa clasico o contenedor)"; exit 1 ;;
esac

fallos=0

probar() {
  local nombre="$1" url="$2" etiqueta="$3"
  local html
  if ! html=$(curl -s --max-time 5 "$url"); then
    echo "❌ $nombre ($url): no responde. ¿Puerto abierto en el grupo de seguridad? ¿Terminó el script?"
    fallos=$((fallos + 1))
    return
  fi
  if echo "$html" | grep -q "ROXS"; then
    if echo "$html" | grep -q "$etiqueta"; then
      echo "✅ $nombre ($url): responde y muestra \"$etiqueta\""
    else
      echo "✅ $nombre ($url): responde (etiqueta: $(echo "$html" | grep -o '● [^<]*' | head -1))"
    fi
  else
    echo "⚠️  $nombre ($url): responde, pero no es el juego (¿página por defecto de nginx?)"
    fallos=$((fallos + 1))
  fi
}

if [ "$MODO" != contenedor ]; then
  probar "Clásico · nginx" "http://$HOST" "● EC2 · NGINX"
fi
if [ "$MODO" != clasico ]; then
  probar "Contenedor Docker" "http://$HOST:8080" "● CONTENEDOR DOCKER"
fi

exit "$fallos"
