#!/usr/bin/env bash
# Carga las credenciales temporales del sandbox SOLO en esta terminal.
# No las guarda en ningún archivo: al cerrar la terminal, desaparecen.
#
# Uso (con "source", si no, las variables no quedan en tu terminal):
#   source scripts/credenciales-sandbox.sh            # pide las claves y las carga
#   source scripts/credenciales-sandbox.sh --limpiar  # las borra de esta terminal

# ¿Lo ejecutaron con source? (sirve para bash y zsh)
if [ -n "${ZSH_VERSION:-}" ]; then
  case "${ZSH_EVAL_CONTEXT:-}" in *:file*) ;; *) echo "Úsalo así: source $0"; exit 1 ;; esac
elif [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]}" = "$0" ]; then
  echo "Úsalo así: source $0"; exit 1
fi

if [ "${1:-}" = "--limpiar" ]; then
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_REGION AWS_DEFAULT_REGION
  echo "Listo: borré las credenciales de esta terminal."
  return 0
fi

echo "Pega los datos que te da el sandbox (la clave secreta no se ve al escribir)."
printf "Access key ID: ";            read -r _ak
printf "Secret access key: ";        read -rs _sk; echo
printf "Session token (Enter si no tiene): "; read -rs _st; echo
printf "Región [us-west-2]: ";       read -r _rg

if [ -z "$_ak" ] || [ -z "$_sk" ]; then
  echo "Faltan la access key o la secret key: no cambié nada."
  unset _ak _sk _st _rg
  return 1
fi

# Un perfil activo taparía estas credenciales: lo quitamos solo en esta terminal
unset AWS_PROFILE
export AWS_ACCESS_KEY_ID="$_ak"
export AWS_SECRET_ACCESS_KEY="$_sk"
if [ -n "$_st" ]; then export AWS_SESSION_TOKEN="$_st"; else unset AWS_SESSION_TOKEN; fi
export AWS_REGION="${_rg:-us-west-2}"
export AWS_DEFAULT_REGION="$AWS_REGION"
unset _ak _sk _st _rg

echo "Comprobando con quién estás conectado (solo lee, no cambia nada)..."
if aws sts get-caller-identity --query '[Account, Arn]' --output text; then
  echo "Listo: región $AWS_REGION. Ya puedes usar sam y los scripts en esta terminal."
else
  echo "Las credenciales no funcionan (¿vencieron o se copiaron mal?)."
  echo "Bórralas con: source scripts/credenciales-sandbox.sh --limpiar"
fi
