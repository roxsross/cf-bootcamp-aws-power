#!/usr/bin/env bash
# Desinstala TODO lo que crearon los despliegues en el sandbox:
#   1. El stack roxs-runner-sandbox (juego, CloudFront, Cognito, tabla, API, función, alarma...).
#   2. El stack sam-app, si quedó de un intento fallido.
#   3. El bucket donde SAM sube el código (stack aws-sam-cli-managed-default).
#   4. Lo que quedó en tu compu: .aws-sam/ y samconfig.toml.
# No se puede deshacer: el ranking y las cuentas de Cognito se pierden.
#
# Antes:  source scripts/credenciales-sandbox.sh
# Uso:    ./scripts/borrar-sandbox.sh
set -euo pipefail

STACK="roxs-runner-sandbox"
VIEJO="sam-app"
SAM_STACK="aws-sam-cli-managed-default"
REGION="${AWS_REGION:-us-west-2}"
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"

existe() { aws cloudformation describe-stacks --stack-name "$1" --region "$REGION" >/dev/null 2>&1; }
salida() {
  aws cloudformation describe-stacks --stack-name "$1" --region "$REGION" \
    --query "Stacks[0].Outputs[?OutputKey=='$2'].OutputValue" --output text 2>/dev/null || true
}
borrar_stack() {
  aws cloudformation delete-stack --stack-name "$1" --region "$REGION"
  echo "   esperando a que se borre $1..."
  aws cloudformation wait stack-delete-complete --stack-name "$1" --region "$REGION"
}
# Vacía un bucket, incluidas las versiones viejas (el de SAM tiene versionado)
vaciar_bucket() {
  local bucket="$1" lote
  while :; do
    lote="$(aws s3api list-object-versions --bucket "$bucket" --region "$REGION" --max-items 500 \
      --query '{Objects: [Versions, DeleteMarkers][][].{Key: Key, VersionId: VersionId}}' --output json)"
    case "$lote" in *'"Key"'*) ;; *) break ;; esac
    aws s3api delete-objects --bucket "$bucket" --region "$REGION" --delete "$lote" >/dev/null
  done
}

if ! aws sts get-caller-identity --query Arn --output text; then
  echo "No hay credenciales válidas. Corre: source scripts/credenciales-sandbox.sh"
  exit 1
fi

echo "Esto se va a borrar en $REGION:"
hay=0
for s in "$STACK" "$VIEJO" "$SAM_STACK"; do
  if existe "$s"; then echo "  - stack $s"; hay=1; fi
done
for f in .aws-sam samconfig.toml; do
  if [ -e "$RAIZ/$f" ]; then echo "  - $f (en tu compu)"; hay=1; fi
done
if [ "$hay" -eq 0 ]; then echo "  nada: ya está todo limpio."; exit 0; fi

printf "Escribe BORRAR para confirmar: "
read -r respuesta
[ "$respuesta" = "BORRAR" ] || { echo "Cancelado: no borré nada."; exit 1; }

if existe "$STACK"; then
  echo "1) Vaciar el bucket del juego (CloudFormation no borra buckets con archivos)"
  BUCKET="$(salida "$STACK" BucketName)"
  if [ -n "$BUCKET" ] && [ "$BUCKET" != "None" ]; then vaciar_bucket "$BUCKET"; fi
  echo "   Borrar el stack $STACK (CloudFront tarda unos minutos en apagarse)"
  borrar_stack "$STACK"
fi

if existe "$VIEJO"; then
  echo "2) Borrar el intento viejo $VIEJO"
  borrar_stack "$VIEJO"
fi

if existe "$SAM_STACK"; then
  echo "3) Vaciar y borrar el bucket donde SAM sube el código"
  SAM_BUCKET="$(salida "$SAM_STACK" SourceBucket)"
  if [ -n "$SAM_BUCKET" ] && [ "$SAM_BUCKET" != "None" ]; then vaciar_bucket "$SAM_BUCKET"; fi
  borrar_stack "$SAM_STACK"
fi

echo "4) Limpiar tu compu"
rm -rf "$RAIZ/.aws-sam" "$RAIZ/samconfig.toml"

echo "Listo: no quedó nada de ROXS RUNNER en $REGION."
