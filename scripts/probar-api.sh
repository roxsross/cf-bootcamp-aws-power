#!/usr/bin/env bash
# Prueba la API del ranking protegida con Cognito.
# Uso: ./probar-api.sh https://abc123.execute-api.us-east-1.amazonaws.com
set -u
API="${1:?Pasa la URL de tu API, por ejemplo https://abc123.execute-api.us-east-1.amazonaws.com}"
API="${API%/}"
echo "1) GET /ranking es pública"
curl -s -w "\n   código: %{http_code} (esperado 200)\n" "$API/ranking"
echo "2) POST /ranking SIN token: la puerta está cerrada"
curl -s -X POST "$API/ranking" -H "content-type: application/json" -d '{"puntaje":512}' \
  -w "\n   código: %{http_code} (esperado 401)\n"
echo "3) POST /ranking CON token: hazlo desde el juego (inicia sesión y toca 📤 SUBIR)"
