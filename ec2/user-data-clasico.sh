#!/bin/bash
# =============================================================
#  ROXS RUNNER en EC2 · modo CLÁSICO (nginx instalado a mano)
#  Ubuntu Server · puerto 80
#
#  Pega este script en: Lanzar instancia › Detalles avanzados ›
#  Datos de usuario. Se ejecuta una sola vez, al encender la máquina.
#
#  La versión con contenedor está en ec2/user-data-contenedor.sh
# =============================================================
set -e
REPO="https://github.com/roxsross/roxs-runner-fest.git"

apt-get update -y
apt-get install -y nginx git

# Descarga el juego y lo copia a la carpeta que sirve nginx
git clone --depth 1 "$REPO" /opt/roxs-runner
cp -r /opt/roxs-runner/* /var/www/html/

# Etiqueta para saber desde dónde se sirve el juego
sed -i 's/● LIVE ARCADE/● EC2 · NGINX/' /var/www/html/index.html

systemctl enable --now nginx
