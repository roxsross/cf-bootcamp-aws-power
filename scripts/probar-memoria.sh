#!/usr/bin/env bash
# ¿El ranking sobrevive? Fuerza a Lambda a crear entornos nuevos y vuelve a leer.
# Uso: ./probar-memoria.sh https://abc123.execute-api.us-east-1.amazonaws.com
set -u
API="${1:?Pasa la URL de tu API (salida ApiUrl del template)}"
API="${API%/}"
FN="roxs-runner-ranking-v2"
echo "1) Ranking antes:"
curl -s "$API/ranking"; echo
echo "2) Cambiamos la memoria de la función: Lambda tira los entornos viejos"
aws lambda update-function-configuration --function-name "$FN" --memory-size 320 >/dev/null
aws lambda wait function-updated --function-name "$FN"
echo "3) Ranking después (en la Clase 4 acá quedaba vacío):"
curl -s "$API/ranking"; echo
echo "4) Volvemos la memoria a 256 (o haz sam deploy de nuevo)"
aws lambda update-function-configuration --function-name "$FN" --memory-size 256 >/dev/null
