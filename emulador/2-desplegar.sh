#!/usr/bin/env bash
# ROXS RUNNER · paso 2: arma el proyecto completo en AWS Emulator (no toca tu cuenta real).
# Hace por la CLI las partes A, B, C y D de docs/desplegar-en-aws.md, en el mismo orden.
# Uso (desde la raíz del repo, con el emulador corriendo):
#   ./emulador/2-desplegar.sh
# Deja los datos en emulador/.salida.env para los pasos 3 y 4.
set -euo pipefail
# shellcheck source=emulador/_comun.sh
. "$(dirname "$0")/_comun.sh"

PASO="inicio"
trap 'echo; echo "✘ Falló en: $PASO (línea $LINENO). Revisa el mensaje de arriba."' ERR
# Recuerda el paso actual para el mensaje de error
paso() { PASO="$1"; echo; echo "▶ $1"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
SUF="$(date +%s)"   # sufijo único: puedes correr el script varias veces sin chocar nombres
ETIQUETA="proyecto=roxs-runner"

# ---------------------------------------------------------------------------
paso "0. Comprobar que hablamos con el emulador"
exigir_emulador
CUENTA="000000000000"
ok "cuenta $CUENTA (emulador)"

# ---------------------------------------------------------------------------
paso "A1. Bucket privado con el juego"
BUCKET="roxs-runner-local-$SUF"
aws s3api create-bucket --bucket "$BUCKET" >/dev/null
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-tagging --bucket "$BUCKET" --tagging "TagSet=[{Key=proyecto,Value=roxs-runner}]"
aws s3 sync juego/ "s3://$BUCKET/" --exclude config.js --only-show-errors
ok "bucket $BUCKET con el contenido de juego/"

# ---------------------------------------------------------------------------
paso "A2. CloudFront con Origin Access Control"
OAC_ID="$(aws cloudfront create-origin-access-control --origin-access-control-config \
  "Name=roxs-runner-oac-$SUF,SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3" \
  --query OriginAccessControl.Id --output text)"
cat > "$TMP/distribucion.json" <<EOF
{
  "CallerReference": "roxs-runner-$SUF",
  "Comment": "roxs-runner",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "Origins": {"Quantity": 1, "Items": [{
    "Id": "s3-juego",
    "DomainName": "$BUCKET.s3.$AWS_REGION.amazonaws.com",
    "S3OriginConfig": {"OriginAccessIdentity": ""},
    "OriginAccessControlId": "$OAC_ID"
  }]},
  "DefaultCacheBehavior": {
    "TargetOriginId": "s3-juego",
    "ViewerProtocolPolicy": "redirect-to-https",
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6"
  }
}
EOF
read -r DIST_ID DIST_ARN CF_DOMINIO < <(aws cloudfront create-distribution \
  --distribution-config "file://$TMP/distribucion.json" \
  --query '[Distribution.Id, Distribution.ARN, Distribution.DomainName]' --output text)
aws cloudfront tag-resource --resource "$DIST_ARN" --tags "Items=[{Key=proyecto,Value=roxs-runner}]"
WEB="https://$CF_DOMINIO"

# Política del bucket: solo esta distribución puede leer (lo que en la consola hace "actualizar la política")
cat > "$TMP/politica.json" <<EOF
{"Version": "2012-10-17", "Statement": [{
  "Sid": "AllowCloudFrontOAC", "Effect": "Allow",
  "Principal": {"Service": "cloudfront.amazonaws.com"},
  "Action": "s3:GetObject", "Resource": "arn:aws:s3:::$BUCKET/*",
  "Condition": {"StringEquals": {"AWS:SourceArn": "$DIST_ARN"}}
}]}
EOF
aws s3api put-bucket-policy --bucket "$BUCKET" --policy "file://$TMP/politica.json"
ok "distribución $DIST_ID → $WEB"

# ---------------------------------------------------------------------------
paso "B1. Grupo de usuarios de Cognito (correo, autorregistro, name obligatorio)"
POOL_ID="$(aws cognito-idp create-user-pool --pool-name roxs-runner \
  --username-attributes email --auto-verified-attributes email \
  --schema Name=email,AttributeDataType=String,Required=true,Mutable=true \
           Name=name,AttributeDataType=String,Required=true,Mutable=true \
  --user-pool-tags "$ETIQUETA" \
  --query UserPool.Id --output text)"
COGNITO_PREFIJO="roxs-runner-$SUF"
aws cognito-idp create-user-pool-domain --domain "$COGNITO_PREFIJO" --user-pool-id "$POOL_ID" >/dev/null
COGNITO_DOMINIO="https://$COGNITO_PREFIJO.auth.$AWS_REGION.amazoncognito.com"
ok "grupo $POOL_ID, dominio $COGNITO_DOMINIO"

paso "B3. Cliente de aplicación público (sin secreto, código + PKCE)"
# ALLOW_ADMIN_USER_PASSWORD_AUTH no está en la guía de AWS real: solo sirve para sacar un token
# desde la terminal en los pasos 3 y 4, porque aquí no hay navegador que pase por el login.
CLIENTE_ID="$(aws cognito-idp create-user-pool-client --user-pool-id "$POOL_ID" \
  --client-name roxs-runner --no-generate-secret \
  --allowed-o-auth-flows-user-pool-client --allowed-o-auth-flows code \
  --allowed-o-auth-scopes openid email profile \
  --supported-identity-providers COGNITO \
  --callback-urls "$WEB" "$WEB/" --logout-urls "$WEB/" \
  --explicit-auth-flows ALLOW_ADMIN_USER_PASSWORD_AUTH ALLOW_REFRESH_TOKEN_AUTH \
  --query UserPoolClient.ClientId --output text)"
ok "cliente $CLIENTE_ID"

paso "B4. Usuaria de prueba (en AWS real te registras desde el navegador)"
PRUEBA_CORREO="ana@example.com"
PRUEBA_CLAVE="Roxs-$(openssl rand -hex 6)-A1!"
aws cognito-idp admin-create-user --user-pool-id "$POOL_ID" --username "$PRUEBA_CORREO" \
  --user-attributes Name=email,Value="$PRUEBA_CORREO" Name=email_verified,Value=true Name=name,Value=Ana \
  --message-action SUPPRESS >/dev/null
aws cognito-idp admin-set-user-password --user-pool-id "$POOL_ID" --username "$PRUEBA_CORREO" \
  --password "$PRUEBA_CLAVE" --permanent
TOKEN="$(token_ana)"
# El emisor (iss) del token es lo que el autorizador JWT tiene que esperar
carga() { local p; p="$(printf %s "$1" | cut -d. -f2 | tr '_-' '/+')"
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done; printf %s "$p" | base64 --decode; }
EMISOR="$(carga "$TOKEN" | jq -r .iss)"
ok "usuaria $PRUEBA_CORREO (name=Ana), emisor del token: $EMISOR"

# ---------------------------------------------------------------------------
paso "C1. Lambda roxs-runner-ranking con lambda/index.mjs"
cat > "$TMP/confianza.json" <<'EOF'
{"Version": "2012-10-17", "Statement": [{"Effect": "Allow",
  "Principal": {"Service": "lambda.amazonaws.com"}, "Action": "sts:AssumeRole"}]}
EOF
ROL_ARN="$(aws iam create-role --role-name "roxs-runner-ranking-$SUF" \
  --assume-role-policy-document "file://$TMP/confianza.json" \
  --tags Key=proyecto,Value=roxs-runner --query Role.Arn --output text)"
aws iam attach-role-policy --role-name "roxs-runner-ranking-$SUF" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
zip -qj "$TMP/funcion.zip" lambda/index.mjs
FUNCION="roxs-runner-ranking"
if aws lambda get-function --function-name "$FUNCION" >/dev/null 2>&1; then
  aws lambda update-function-code --function-name "$FUNCION" --zip-file "fileb://$TMP/funcion.zip" >/dev/null
else
  aws lambda create-function --function-name "$FUNCION" --runtime nodejs22.x \
    --handler index.handler --role "$ROL_ARN" --zip-file "fileb://$TMP/funcion.zip" \
    --tags proyecto=roxs-runner >/dev/null
fi
aws lambda wait function-updated-v2 --function-name "$FUNCION"
FUNCION_ARN="$(aws lambda get-function --function-name "$FUNCION" --query Configuration.FunctionArn --output text)"
ok "función $FUNCION_ARN"

paso "C1b. API HTTP con CORS para tu CloudFront (C3)"
read -r API_ID API < <(aws apigatewayv2 create-api --name roxs-runner-ranking --protocol-type HTTP \
  --cors-configuration "AllowOrigins=$WEB,AllowMethods=GET,POST,AllowHeaders=content-type,authorization,MaxAge=300" \
  --tags "$ETIQUETA" --query '[ApiId, ApiEndpoint]' --output text)
INTEGRACION="$(aws apigatewayv2 create-integration --api-id "$API_ID" --integration-type AWS_PROXY \
  --integration-uri "$FUNCION_ARN" --payload-format-version 2.0 \
  --query IntegrationId --output text)"
aws lambda add-permission --function-name "$FUNCION" --statement-id "apigw-$SUF" \
  --action lambda:InvokeFunction --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:$AWS_REGION:$CUENTA:$API_ID/*/*/ranking" >/dev/null
ok "API $API_ID → $API"

paso "C2. Autorizador JWT de Cognito solo en POST /ranking"
# shellcheck disable=SC2016 # $request y $default son literales de API Gateway
AUTORIZADOR="$(aws apigatewayv2 create-authorizer --api-id "$API_ID" --name cognito \
  --authorizer-type JWT --identity-source '$request.header.Authorization' \
  --jwt-configuration "Audience=$CLIENTE_ID,Issuer=$EMISOR" \
  --query AuthorizerId --output text)"
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "GET /ranking" \
  --target "integrations/$INTEGRACION" >/dev/null
aws apigatewayv2 create-route --api-id "$API_ID" --route-key "POST /ranking" \
  --target "integrations/$INTEGRACION" \
  --authorization-type JWT --authorizer-id "$AUTORIZADOR" >/dev/null
# shellcheck disable=SC2016
aws apigatewayv2 create-stage --api-id "$API_ID" --stage-name '$default' --auto-deploy >/dev/null
ok "GET /ranking pública, POST /ranking con autorizador $AUTORIZADOR"

# ---------------------------------------------------------------------------
paso "D. config.js con tus tres datos, subido al bucket + invalidación"
# No tocamos juego/config.js del repo: generamos uno aparte y lo subimos.
cat > "$TMP/config.js" <<EOF
// Generado por emulador/2-desplegar.sh para AWS Emulator
window.RANKING_API = "$API";
window.COGNITO = {
  dominio: "$COGNITO_DOMINIO",
  clienteId: "$CLIENTE_ID",
};
EOF
aws s3 cp "$TMP/config.js" "s3://$BUCKET/config.js" --content-type application/javascript --only-show-errors
aws cloudfront create-invalidation --distribution-id "$DIST_ID" --paths /config.js >/dev/null
ok "config.js subido e invalidado"

# ---------------------------------------------------------------------------
cat > "$SALIDA" <<EOF
# Generado por emulador/2-desplegar.sh · vale mientras el emulador siga encendido
BUCKET='$BUCKET'
DIST_ID='$DIST_ID'
WEB='$WEB'
POOL_ID='$POOL_ID'
CLIENTE_ID='$CLIENTE_ID'
COGNITO_DOMINIO='$COGNITO_DOMINIO'
EMISOR='$EMISOR'
API_ID='$API_ID'
API='$API'
PRUEBA_CORREO='$PRUEBA_CORREO'
PRUEBA_CLAVE='$PRUEBA_CLAVE'
EOF

echo
echo "Listo. Tus datos:"
echo "  Web (CloudFront):   $WEB"
echo "  API del ranking:    $API"
echo "  Dominio Cognito:    $COGNITO_DOMINIO"
echo "  ID de cliente:      $CLIENTE_ID"
echo "  Grupo de usuarios:  $POOL_ID"
echo
echo "Ahora: ./emulador/3-probar.sh"
