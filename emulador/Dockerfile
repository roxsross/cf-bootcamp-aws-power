# ROXS RUNNER · AWS Emulator en Docker (macOS y Windows lo necesitan: solo corre nativo en Linux)
# Construir:  docker build --pull -t aws-emulator emulador/
# Actualizar: docker build --pull --no-cache -t aws-emulator emulador/
FROM public.ecr.aws/amazonlinux/amazonlinux:2023-minimal

# Docker completa TARGETARCH solo: arm64 en Mac con Apple silicon, amd64 en Intel/AMD
ARG TARGETARCH
RUN case "$TARGETARCH" in arm64) a=aarch64 ;; amd64) a=x86_64 ;; *) exit 1 ;; esac \
    && curl -fsSLo /tmp/aws-emulator.rpm \
       "https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/latest/aws-emulator-$a.rpm" \
    && rpm -i /tmp/aws-emulator.rpm && rm /tmp/aws-emulator.rpm \
    && mkdir -p /home/emulator && chown 1000 /home/emulator

USER 1000
ENV HOME=/home/emulator
# El paquete instala el binario aquí, fuera del PATH por defecto
ENV PATH=/opt/aws-emulator/bin:$PATH

EXPOSE 9297
# 0.0.0.0 solo dentro del contenedor: afuera se publica en 127.0.0.1 (ver README.md)
ENTRYPOINT ["aws-emulator", "-b", "0.0.0.0"]
