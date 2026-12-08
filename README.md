# ROXS RUNNER en AWS Emulator

ROXS RUNNER es un juego arcade con ranking global e inicio de sesión. Este repo lo arma completo en
[AWS Emulator](https://github.com/aws/aws-emulator), el emulador de AWS que corre en tu computadora:
las mismas APIs de AWS en `https://127.0.0.1:9297`, sin cuenta, sin credenciales reales y sin costo.

![El juego servido por CloudFront en el emulador: Ana inició sesión y subió su puntaje al ranking](emulador/img/navegador-4-puntaje-subido.png)

## Qué se arma

| Pieza | Servicio de AWS (emulado) | Qué hace |
| --- | --- | --- |
| La web | **S3 + CloudFront** | El juego (`juego/`) en un bucket privado, servido por CloudFront con Origin Access Control |
| El inicio de sesión | **Cognito** | Grupo de usuarios con correo y `name`; cliente público sin secreto |
| El ranking | **API Gateway (HTTP) + Lambda** | `GET /ranking` público; `POST /ranking` protegido con un **autorizador JWT** de Cognito |
| El navegador ↔ la API | **CORS** | Solo el origen de tu CloudFront, con los encabezados `content-type` y `authorization` |

```mermaid
flowchart LR
  N[Navegador] -->|HTTPS| CF[CloudFront]
  CF -->|OAC| S3[(Bucket S3<br/>juego/)]
  N -->|GET /ranking| API[API Gateway HTTP]
  N -->|POST /ranking + token| API
  API -->|autorizador JWT| COG[Cognito]
  API --> L[Lambda<br/>roxs-runner-ranking]
```

La Lambda (`lambda/index.mjs`) guarda **un puntaje por persona, el mejor**, y toma el nombre del token: nadie puede subir puntajes con otro nombre.
El ranking vive en memoria de la Lambda: se borra cuando Lambda crea un entorno nuevo.

## Inicio rápido

Necesitas Docker Desktop y AWS CLI v2. Desde la raíz del repo:

```bash
./emulador/0-verificar.sh    # revisa que tengas todo lo necesario según tu sistema
./emulador/1-arrancar.sh     # construye la imagen (la primera vez) y prende el emulador
./emulador/2-desplegar.sh    # crea S3, CloudFront, Cognito, Lambda y API Gateway
./emulador/3-probar.sh       # prueba la web, la API, CORS y el POST con token
./emulador/4-navegador.sh    # abre el juego en el navegador con sesión de Ana
./emulador/5-apagar.sh       # apaga todo (se borra lo creado)
```

![Salida de 3-probar.sh: 7 bien, 0 mal](emulador/img/terminal-3-probar.png)

La guía completa, paso a paso y con capturas, está en **[emulador/README.md](emulador/README.md)**.

## Qué hay en el repo

```
juego/      el juego: HTML, CSS, JS e imagen, más config.js, auth.js y ranking.js
lambda/     index.mjs: la API del ranking (Node.js 22), lee el nombre desde el token
emulador/   scripts para armarlo todo en AWS Emulator, su guía y las capturas
scripts/    probar-web.sh y probar-api.sh para probar el despliegue en AWS real
docs/       desplegar-en-aws.md: la guía para armarlo en tu cuenta de AWS desde la consola
```

## Qué cambia respecto de AWS real

El emulador responde las mismas APIs, pero no es AWS. Lo que tienes que saber:

- **Sin página de inicio de sesión.** El Cognito del emulador entrega tokens, pero no sirve la página `/oauth2/authorize`. El token de la usuaria de prueba se saca por la CLI y se pega en el navegador.
- **Puertos internos.** CloudFront y la API responden en puertos que el emulador abre dentro de su contenedor; `4-navegador.sh` levanta un túnel para que el navegador llegue.
- **Las políticas no se ponen a prueba.** El emulador acepta cualquier pedido firmado con sus credenciales: sirve para probar que todo encaja, no para probar permisos.
- **Todo vive en memoria.** Al apagar el emulador se borra todo.

El detalle está en [emulador/README.md › Diferencias con AWS](emulador/README.md#diferencias-con-aws).

## Llevarlo a AWS real

Cuando quieras publicarlo en tu cuenta, sigue [docs/desplegar-en-aws.md](docs/desplegar-en-aws.md): la misma arquitectura, creada desde la consola de AWS.

| | AWS Emulator | AWS real |
| --- | --- | --- |
| Cuenta | No hace falta (`000000000000`) | La tuya |
| Costo | $0 | Centavos (S3, CloudFront, Cognito Essentials y Lambda tienen capa gratuita) |
| Dirección del juego | `https://127.0.0.1:<puerto>` | `https://d123abc.cloudfront.net` |
| Inicio de sesión | Token por la CLI | Página de Cognito en el navegador |
| Lo que creas | Se borra al apagar | Queda hasta que lo borres |
