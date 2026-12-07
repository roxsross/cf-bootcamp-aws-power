#!/bin/bash
# =============================================================
#  ROXS RUNNER en EC2 · modo CONTENEDOR (Docker)
#  Ubuntu Server · puerto 8080
#
#  Pega este script en: Lanzar instancia › Detalles avanzados ›
#  Datos de usuario. Se ejecuta una sola vez, al encender la máquina.
#
#  La versión clásica con nginx está en ec2/user-data-clasico.sh
# =============================================================
set -e
REPO="https://github.com/roxsross/roxs-runner-fest.git"

apt-get update -y
apt-get install -y docker.io git

# Descarga el juego en la carpeta donde se arma la imagen
git clone --depth 1 "$REPO" /opt/contenedor
rm -rf /opt/contenedor/.git

# Etiqueta para saber desde dónde se sirve el juego
sed -i 's/● LIVE ARCADE/● CONTENEDOR DOCKER/' /opt/contenedor/index.html

# El mismo Dockerfile que contenedor/Dockerfile
cat > /opt/contenedor/Dockerfile <<'DOCKERFILE'
FROM nginx:alpine
COPY . /usr/share/nginx/html/
DOCKERFILE

systemctl enable --now docker
docker build -t roxs-runner /opt/contenedor
# nginx escucha en el 80 dentro del contenedor; lo publicamos en el 8080 de la EC2
docker run -d --name roxs-runner -p 8080:80 --restart always roxs-runner
