#!/usr/bin/env bash
# Rompe la función a propósito para ver llegar el correo de la alarma.
# Uso: ./provocar-alarma.sh https://abc123.execute-api.us-east-1.amazonaws.com
set -u
API="${1:?Pasa la URL de tu API}"
API="${API%/}"
FN="roxs-runner-ranking-v2"
echo "1) Apuntamos la función a una tabla que NO existe"
aws lambda update-function-configuration --function-name "$FN" \
  --environment "Variables={TABLA=tabla-que-no-existe}" >/dev/null
aws lambda wait function-updated --function-name "$FN"
echo "2) Tres pedidos que van a fallar (esperado: Internal Server Error)"
for _ in 1 2 3; do curl -s "$API/ranking"; echo; done
echo "3) En unos 5 minutos llega el correo de la alarma roxs-runner-errores."
echo "   Mientras tanto, busca en los logs: \"nivel\":\"ERROR\""
echo "4) Lo arreglamos (ojo: 'sam deploy' NO lo arregla solo: el template no cambió,"
echo "   así que CloudFormation no se entera del cambio a mano. Eso se llama drift)."
aws lambda update-function-configuration --function-name "$FN" \
  --environment "Variables={TABLA=roxs-runner-ranking}" >/dev/null
aws lambda wait function-updated --function-name "$FN"
curl -s "$API/ranking"; echo
