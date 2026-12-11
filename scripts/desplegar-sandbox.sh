#!/usr/bin/env bash
# Despliega TODO ROXS RUNNER en el sandbox con un solo comando:
# juego en S3 + CloudFront, login con Cognito y el backend del ranking.
# Al final sube el juego ya configurado (no tienes que tocar config.js).
#
# Antes:  source scripts/credenciales-sandbox.sh
# Uso:    ./scripts/desplegar-sandbox.sh ana@ejemplo.com
set -euo pipefail

EMAIL="${1:?Pasa tu correo para las alertas, por ejemplo: ./scripts/desplegar-sandbox.sh ana@ejemplo.com}"
STACK="roxs-runner-sandbox"
REGION="${AWS_REGION:-us-west-2}"
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"

for herramienta in aws sam; do
  command -v "$herramienta" >/dev/null || { echo "Falta $herramienta: instálalo y vuelve a intentar."; exit 1; }
done

echo "1) ¿Con quién estás conectado? (región $REGION)"
if ! aws sts get-caller-identity --query Arn --output text; then
  echo "No hay credenciales válidas. Corre: source scripts/credenciales-sandbox.sh"
  exit 1
fi

echo "2) Revisar y empaquetar la receta (en tu compu, todavía no crea nada)"
sam validate --lint -t template-sandbox.yaml --region "$REGION"
sam build -t template-sandbox.yaml

echo "3) Desplegar. SAM te muestra el change set: revísalo y confirma con y"
echo "   (CloudFront tarda entre 5 y 10 minutos: es normal que parezca quieto)"
sam deploy \
  --stack-name "$STACK" --region "$REGION" \
  --resolve-s3 --s3-prefix "$STACK" \
  --parameter-overrides "AlertEmail=$EMAIL" \
  --confirm-changeset --no-fail-on-empty-changeset

salida() {
  aws cloudformation describe-stacks --stack-name "$STACK" --region "$REGION" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text 2>/dev/null
}
WEB="$(salida WebUrl || true)"
if [ -z "$WEB" ] || [ "$WEB" = "None" ]; then
  echo "El stack no quedó creado (¿respondiste n al change set?). No subo el juego."
  exit 1
fi
API="$(salida ApiUrl)"
DOMINIO="$(salida CognitoDominio)"
CLIENTE="$(salida CognitoClientId)"
BUCKET="$(salida BucketName)"
DIST="$(salida DistributionId)"

echo "4) Subir el juego con su config.js (tu carpeta juego/ no se modifica)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp -R juego/. "$TMP/"
cat > "$TMP/config.js" <<EOF
// ROXS RUNNER · configuración generada por scripts/desplegar-sandbox.sh
window.RANKING_API = "$API";
window.COGNITO = {
  dominio: "$DOMINIO",
  clienteId: "$CLIENTE",
};
EOF
aws s3 sync "$TMP/" "s3://$BUCKET/" --delete --exclude ".DS_Store" --region "$REGION"

echo "5) Invalidar la caché de CloudFront para que se vea lo nuevo"
aws cloudfront create-invalidation --distribution-id "$DIST" --paths "/*" \
  --query Invalidation.Id --output text

cat <<EOF

Listo. ROXS RUNNER está en el aire:
  Juego:  $WEB
  API:    $API

Siguientes pasos:
  - Confirma el correo de AWS Notifications (si no, la alarma no te avisa).
  - Abre el juego, toca INICIAR SESIÓN › Registrarse, juega y sube tu puntaje.
  - Prueba la API:   ./scripts/probar-api.sh $API
  - ¿Sobrevive?:     ./scripts/probar-memoria.sh $API
  - Para borrar todo: ./scripts/borrar-sandbox.sh
EOF
