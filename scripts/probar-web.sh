#!/usr/bin/env bash
# Prueba la web publicada en CloudFront.
# Uso: ./probar-web.sh https://d123abc.cloudfront.net
set -u
WEB="${1:?Pasa la URL de CloudFront, por ejemplo https://d123abc.cloudfront.net}"
WEB="${WEB%/}"
echo "1) La página responde por HTTPS"
curl -s -o /dev/null -w "   código: %{http_code} (esperado 200)\n" "$WEB/"
echo "2) ¿Viene del kiosco (caché) o de la fábrica (S3)?"
curl -sI "$WEB/" | grep -i "x-cache" | sed 's/^/   /'
echo "   (la segunda vez debería decir Hit from cloudfront)"
echo "3) El bucket NO se puede leer directo (debe estar privado)"
echo "   Abre la URL del objeto en S3: tiene que dar AccessDenied."
