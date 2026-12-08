# shellcheck shell=bash disable=SC2034  # las variables las usan los scripts que lo cargan
# ROXS RUNNER · lo que comparten los scripts del emulador. No se corre solo:
# cada script lo carga con  . "$(dirname "$0")/_comun.sh"

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ" || exit 1

# La CLI y los SDK de estos scripts hablan con el emulador, nunca con tu cuenta real
# shellcheck source=/dev/null
. "$RAIZ/emulador/conectar.env"

EMULADOR="aws-emulator"     # nombre del contenedor y de la imagen
TUNEL="roxs-tunel"          # contenedor que publica CloudFront y la API para el navegador
RED="aws-emulator"          # red de Docker que comparten los dos
PUERTO=9297
CARPETA="$HOME/.aws/emulator/$PUERTO"
CA="$CARPETA/ca.pem"
SALIDA="$RAIZ/emulador/.salida.env"

paso()  { echo; echo "▶ $*"; }
ok()    { echo "  ✔ $*"; }
info()  { echo "  · $*"; }
falla() { echo "  ✘ $*"; exit 1; }

emulador_corriendo() { [ -n "$(docker ps -q --filter "name=^${EMULADOR}\$")" ]; }

# Corta si el emulador está apagado o si la CLI no apunta a él
exigir_emulador() {
  emulador_corriendo || falla "El emulador está apagado: corre ./emulador/1-arrancar.sh"
  local cuenta
  cuenta="$(aws sts get-caller-identity --query Account --output text 2>/dev/null || true)"
  [ "$cuenta" = "000000000000" ] || falla "La cuenta es '${cuenta:-ninguna}': esto NO es el emulador. No sigo."
}

# Carga los datos que dejó 2-desplegar.sh
exigir_despliegue() {
  [ -f "$SALIDA" ] || falla "Falta el ejercicio: corre ./emulador/2-desplegar.sh"
  # shellcheck source=/dev/null
  . "$SALIDA"
}

# Token de identidad de la usuaria de prueba (lo que en AWS real da la página de login de Cognito)
token_ana() {
  aws cognito-idp admin-initiate-auth --user-pool-id "$POOL_ID" --client-id "$CLIENTE_ID" \
    --auth-flow ADMIN_USER_PASSWORD_AUTH \
    --auth-parameters USERNAME="$PRUEBA_CORREO",PASSWORD="$PRUEBA_CLAVE" \
    --query AuthenticationResult.IdToken --output text
}
