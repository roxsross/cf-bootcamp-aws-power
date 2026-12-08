#!/usr/bin/env bash
# ROXS RUNNER · paso 0: revisa que tu computadora tenga lo necesario para el emulador.
# No instala ni cambia nada: solo mira y te dice qué falta y cómo instalarlo según tu sistema.
# Uso (desde la raíz del repo):
#   ./emulador/0-verificar.sh
set -uo pipefail

PUERTO=9297
FALTAN=0; AVISOS=0
ok()    { echo "  ✔ $*"; }
info()  { echo "  · $*"; }
aviso() { echo "  ! $*"; AVISOS=$((AVISOS + 1)); }
falta() { echo "  ✘ $*"; FALTAN=$((FALTAN + 1)); }
paso()  { echo; echo "▶ $*"; }
hay()   { command -v "$1" >/dev/null 2>&1; }
# version_minima 2.13.0 2.40.3 → verdadero si la segunda es igual o mayor
version_minima() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$1" ]; }

# ---------------------------------------------------------------------------
paso "Sistema operativo"
case "$(uname -s)" in
  Darwin) SO=macos; ok "macOS $(sw_vers -productVersion 2>/dev/null) ($(uname -m)): el emulador corre en Docker" ;;
  Linux)
    if grep -qi microsoft /proc/version 2>/dev/null; then
      SO=wsl; ok "Windows con WSL ($(uname -m)): el emulador corre en Docker Desktop con integración WSL"
    else
      SO=linux; ok "Linux ($(uname -m)): el emulador corre en Docker"
    fi ;;
  MINGW*|MSYS*|CYGWIN*)
    SO=windows
    falta "Windows sin WSL (Git Bash). Los scripts necesitan WSL 2: https://learn.microsoft.com/windows/wsl/install" ;;
  *) SO=otro; falta "Sistema no soportado: $(uname -s)" ;;
esac
case "$(uname -m)" in
  arm64|aarch64|x86_64|amd64) ;;
  *) falta "Procesador $(uname -m): el emulador solo existe para x86_64 y arm64" ;;
esac

instalar() { # instalar <macos> <linux/wsl>
  case "$SO" in macos) echo "$1" ;; linux|wsl) echo "$2" ;; *) echo "instálalo en WSL" ;; esac
}

# ---------------------------------------------------------------------------
paso "Docker"
if ! hay docker; then
  falta "Docker no está instalado. $(instalar 'Instala Docker Desktop: https://docs.docker.com/desktop/setup/install/mac-install/' \
    'Instala Docker Engine (https://docs.docker.com/engine/install/) o Docker Desktop con integración WSL')"
elif ! docker info >/dev/null 2>&1; then
  falta "Docker está instalado pero no responde. $(instalar 'Abre Docker Desktop y espera a que diga Running' \
    'Arráncalo (sudo systemctl start docker o abre Docker Desktop) y revisa que tu usuario esté en el grupo docker')"
else
  ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null) responde ($(docker version --format '{{.Server.Os}}/{{.Server.Arch}}' 2>/dev/null))"
  MEM=$(( $(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0) / 1024 / 1024 / 1024 ))
  if [ "$MEM" -ge 4 ]; then ok "Docker tiene ${MEM} GB de memoria"
  else aviso "Docker tiene ${MEM} GB de memoria: el emulador pide 2 GB. Si se cae con código 137, súbela en Docker Desktop › Settings › Resources"; fi
  if docker image inspect aws-emulator >/dev/null 2>&1; then
    ok "imagen aws-emulator ya construida"
  else
    info "imagen aws-emulator todavía no existe: 1-arrancar.sh la construye (unos minutos)"
  fi
fi

# ---------------------------------------------------------------------------
paso "Espacio en disco"
LIBRE=$(( $(df -Pk "$HOME" | awk 'NR==2 {print $4}') / 1024 / 1024 ))
if [ "$LIBRE" -ge 5 ]; then ok "${LIBRE} GB libres"
elif [ "$LIBRE" -ge 3 ]; then aviso "${LIBRE} GB libres: alcanza justo (la imagen ocupa ~2 GB)"
else falta "${LIBRE} GB libres: hacen falta unos 3 GB. Con el disco lleno Docker falla con código 139 o 'read-only file system'"; fi

# ---------------------------------------------------------------------------
paso "AWS CLI"
if ! hay aws; then
  falta "AWS CLI no está instalada. $(instalar 'brew install awscli' \
    'https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html')"
else
  V="$(aws --version 2>&1 | sed -n 's|^aws-cli/\([0-9.]*\).*|\1|p')"
  if [ -z "$V" ]; then aviso "No pude leer la versión de AWS CLI: $(aws --version 2>&1 | head -1)"
  elif ! version_minima 2.0.0 "$V"; then falta "AWS CLI $V es la versión 1: instala la versión 2"
  elif ! version_minima 2.13.0 "$V"; then falta "AWS CLI $V no entiende AWS_ENDPOINT_URL: actualiza a 2.13 o más nueva"
  else ok "AWS CLI $V"; fi
fi
for v in AWS_ACCESS_KEY_ID AWS_PROFILE AWS_SESSION_TOKEN; do
  [ -n "${!v:-}" ] && info "tienes $v en esta terminal: los scripts lo quitan para no mandar tus credenciales reales al emulador"
done

# ---------------------------------------------------------------------------
paso "Herramientas que usan los scripts"
for h in curl jq zip openssl; do
  if hay "$h"; then ok "$h"
  else falta "$h no está instalado. $(instalar "brew install $h" "sudo apt install -y $h  (o dnf install $h)")"; fi
done
case "$SO" in
  macos) hay pbcopy && ok "pbcopy (copiar el token al portapapeles)" ;;
  *) if hay pbcopy || hay xclip || hay wl-copy || hay clip.exe; then ok "portapapeles"
     else info "sin pbcopy: 4-navegador.sh te muestra el token para copiarlo a mano"; fi ;;
esac

# ---------------------------------------------------------------------------
paso "Puerto $PUERTO"
QUIEN=""
if hay docker && docker info >/dev/null 2>&1; then
  QUIEN="$(docker ps --filter "publish=$PUERTO" --format '{{.Names}}' 2>/dev/null | head -1)"
fi
if [ "$QUIEN" = "aws-emulator" ]; then
  ok "lo usa el emulador, que ya está corriendo"
elif [ -n "$QUIEN" ]; then
  falta "lo usa el contenedor '$QUIEN': apágalo (docker stop $QUIEN)"
elif (hay lsof && lsof -nP -iTCP:"$PUERTO" -sTCP:LISTEN >/dev/null 2>&1) \
  || (hay ss && ss -ltn 2>/dev/null | grep -q ":$PUERTO "); then
  falta "otro programa escucha en el $PUERTO. Míralo con: lsof -nP -iTCP:$PUERTO -sTCP:LISTEN"
else
  ok "libre"
fi

# ---------------------------------------------------------------------------
paso "Internet (solo para construir la imagen)"
if hay docker && docker image inspect aws-emulator >/dev/null 2>&1; then
  info "la imagen ya existe: no hace falta descargar nada"
elif hay curl; then
  for url in https://public.ecr.aws https://downloads.aws.com; do
    if curl -s -o /dev/null --max-time 10 "$url"; then ok "llego a $url"
    else falta "no llego a $url: revisa tu conexión o el proxy"; fi
  done
fi

# ---------------------------------------------------------------------------
echo
if [ "$FALTAN" -eq 0 ]; then
  echo "Todo listo ($AVISOS aviso(s)). Ahora: ./emulador/1-arrancar.sh"
else
  echo "Faltan $FALTAN cosa(s) y hay $AVISOS aviso(s). Arregla las marcadas con ✘ y vuelve a correr este paso."
fi
[ "$FALTAN" -eq 0 ]
