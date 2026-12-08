# ROXS RUNNER en AWS Emulator · guía paso a paso

AWS Emulator responde las APIs de AWS en tu computadora (`https://127.0.0.1:9297`), sin cuenta y sin costo.
Con estos scripts armas ROXS RUNNER completo (S3, CloudFront, Cognito, Lambda y API Gateway) sin tocar tu cuenta real. La vista general del proyecto está en el [README principal](../README.md).
Todo vive en memoria: cuando lo apagas, se borra.

## Resumen

Desde la **raíz del repo**, en orden:

```bash
./emulador/0-verificar.sh    # revisa Docker, AWS CLI, herramientas, disco y puerto según tu sistema
./emulador/1-arrancar.sh     # construye la imagen (la primera vez) y prende el emulador
./emulador/2-desplegar.sh    # crea S3, CloudFront, Cognito, Lambda y API Gateway
./emulador/3-probar.sh       # prueba la web, la API, CORS y el POST con token
./emulador/4-navegador.sh    # abre el juego en el navegador con sesión de Ana
./emulador/5-apagar.sh       # apaga todo (se borra lo creado)
```

## Qué hay en esta carpeta

```
emulador/
├── 0-verificar.sh   revisa que tengas lo necesario (no instala nada)
├── 1-arrancar.sh    prende el emulador en Docker y espera a que responda
├── 2-desplegar.sh   crea todo por la CLI
├── 3-probar.sh      prueba lo que armaste
├── 4-navegador.sh   túnel para el navegador + token de Ana en el portapapeles
├── 5-apagar.sh      apaga el túnel y el emulador
├── _comun.sh        lo que comparten los scripts (no se corre solo)
├── conectar.env     variables para que la AWS CLI hable con el emulador y no con AWS real
├── img/             capturas de una corrida completa (las de este README)
├── Dockerfile       imagen con el emulador (en macOS y Windows solo corre en Docker)
└── .gitignore       deja fuera .salida.env (datos y clave de prueba de cada corrida)
```

---

## Paso 0 · Verificar tu computadora

```bash
./emulador/0-verificar.sh
```

Solo mira, no instala ni cambia nada. Para cada cosa que falta te dice cómo instalarla en tu sistema.

| Revisa | Qué necesitas |
| --- | --- |
| Sistema operativo | macOS, Linux o Windows con **WSL 2** (en Git Bash los scripts no corren) |
| Procesador | x86_64 o arm64 (Apple silicon) |
| Docker | Instalado y respondiendo: Docker Desktop abierto en macOS y Windows |
| Memoria de Docker | 4 GB o más (el emulador usa 2 GB) |
| Disco | Unos 3 GB libres: la imagen pesa cerca de 2 GB |
| AWS CLI | Versión 2.13 o más nueva (las anteriores no entienden `AWS_ENDPOINT_URL`) |
| Herramientas | `curl`, `jq`, `zip` y `openssl`; `pbcopy` en macOS para copiar el token |
| Puerto 9297 | Libre, o usado por el emulador |
| Internet | Llegar a `public.ecr.aws` y `downloads.aws.com` (solo si falta la imagen) |

Termina con `Todo listo` o con la lista de lo que falta (marcado con ✘).

![Salida de 0-verificar.sh: todo listo en macOS](img/terminal-0-verificar.png)

| Sistema | Cómo correr los scripts |
| --- | --- |
| macOS | Terminal, con Docker Desktop abierto |
| Windows | Dentro de WSL 2 (Ubuntu), con Docker Desktop y **Settings › Resources › WSL integration** activado |
| Linux | Terminal, con Docker Engine o Docker Desktop. `1-arrancar.sh` corre el contenedor con tu usuario para que puedas leer sus archivos |

---

## Paso 1 · Arrancar el emulador

```bash
./emulador/1-arrancar.sh
```

- La primera vez construye la imagen `aws-emulator` (unos minutos).
- Prende el emulador **en segundo plano**: no ocupa la terminal.
- Espera hasta que `aws sts get-caller-identity` responda con la cuenta `000000000000`.

![Salida de 1-arrancar.sh: emulador en https://127.0.0.1:9297, cuenta 000000000000](img/terminal-1-arrancar.png)

| Opciones | Para qué |
| --- | --- |
| `./emulador/1-arrancar.sh --actualizar` | Baja la última versión del emulador (apágalo antes con el paso 5) |
| `EMULADOR_MEMORIA=4g ./emulador/1-arrancar.sh` | Más memoria si el contenedor muere con código 137 (por defecto `2g`) |
| `docker logs -f aws-emulator` | Ver el log del emulador |

El contenedor corre con permisos mínimos, telemetría apagada y el puerto publicado solo en `127.0.0.1`.

## Paso 2 · Armar el ejercicio

```bash
./emulador/2-desplegar.sh
```

Hace por la CLI lo mismo que [la guía de AWS real](../docs/desplegar-en-aws.md) hace en la consola, con las mismas partes (A, B, C y D) y en el mismo orden:

| Parte de la guía de AWS | Qué crea el script |
| --- | --- |
| A1 · Bucket privado | Bucket `roxs-runner-local-<números>` con bloqueo de acceso público y el contenido de `juego/` |
| A2 · CloudFront | Origin Access Control, distribución con objeto raíz `index.html` y la política del bucket para esa distribución |
| B1 · Grupo de usuarios | Inicio de sesión por correo, autorregistro, `name` obligatorio, dominio de managed login |
| B3 · Cliente de aplicación | Sin secreto, código de autorización, ámbitos `openid email profile`, URL de retorno y cierre con y sin barra |
| B4 · Crear tu cuenta | Usuaria de prueba `ana@example.com` con `name=Ana` (en AWS real te registras desde el navegador) |
| C1 · Lambda | `roxs-runner-ranking` (Node.js 22) con `lambda/index.mjs` y la API HTTP con su integración |
| C2 · Autorizador JWT | Autorizador `cognito` solo en `POST /ranking`; `GET /ranking` queda pública |
| C3 · CORS | Origen tu CloudFront, métodos `GET` y `POST`, encabezados `content-type` y `authorization` |
| D · Conectar todo | Un `config.js` con tus tres datos, subido al bucket, y la invalidación de `/config.js` |

- No modifica `juego/config.js` del repo: genera uno aparte y lo sube al bucket.
- Al final muestra tus datos y los guarda en `emulador/.salida.env`.
- Si falla, te dice en qué paso. Puedes volver a correrlo: cada vez usa nombres nuevos.

![Salida de 2-desplegar.sh: cada parte con su recurso creado y, al final, tus datos](img/terminal-2-desplegar.png)

Los números (puertos, IDs) cambian en cada corrida.

## Paso 3 · Probar

```bash
./emulador/3-probar.sh
```

Hace lo de `scripts/probar-web.sh` y `scripts/probar-api.sh`, y además el POST con token que en AWS real haces desde el juego:

| Prueba | Esperado |
| --- | --- |
| `GET /` en CloudFront | 200 |
| `config.js` en CloudFront trae tu API | sí |
| `GET /ranking` | 200 |
| `POST /ranking` sin token | 401 |
| CORS antes del POST | `access-control-allow-origin` es tu CloudFront |
| `POST /ranking` con el token de Ana | 201 |
| Ana aparece en el ranking | 66 puntos o más |

Termina con `Resultado: 7 bien, 0 mal.`

![Salida de 3-probar.sh: 7 bien, 0 mal](img/terminal-3-probar.png)

## Paso 4 · Jugar en el navegador

```bash
./emulador/4-navegador.sh
```

El script:

1. Levanta un contenedor `roxs-tunel` que publica en `127.0.0.1` los puertos de CloudFront y de la API (por ejemplo `41373` y `35455`). Docker solo publica el `9297`, y esos puertos viven dentro del contenedor del emulador.
2. Comprueba que la web y la API respondan desde tu Mac.
3. Copia al portapapeles una línea que inicia sesión como Ana.

![Salida de 4-navegador.sh: túnel listo y token copiado](img/terminal-4-navegador.png)

Después, en el navegador:

**1. Abrir el juego.** Entra a la dirección `Web` que muestra el script (por ejemplo `https://127.0.0.1:41373/`).
El emulador usa su propio certificado, así que el navegador avisa:

- **Chrome:** “La conexión no es privada” › **Configuración avanzada** › **Acceder a 127.0.0.1**. Haz lo mismo una vez con la dirección de la API (`…/ranking`): Chrome lo pide por cada puerto. Hazlo solo con direcciones `127.0.0.1` del emulador, nunca con otro sitio.
- **Firefox (alternativa):** en un perfil aparte (`about:profiles` › Crear un nuevo perfil), importa `~/.aws/emulator/9297/ca.pem` en **Certificados › Autoridades** y marca **Confiar en esta CA para identificar sitios web**. No lo agregues al llavero de macOS.

El certificado cambia cada vez que arranca el emulador: repite este paso.

![El juego servido por CloudFront del emulador, sin sesión: arriba dice 🔐 INICIAR SESIÓN](img/navegador-1-sin-sesion.png)

**2. Iniciar sesión como Ana.** El emulador no tiene la página de inicio de sesión de Cognito, así que el botón **🔐 INICIAR SESIÓN** no funciona. En su lugar:

1. Abre la consola: `F12` › **Consola**.
2. La primera vez Chrome bloquea el pegado. Escribe `permitir pegado` **con el teclado** (si lo pegas, también lo bloquea) y Enter. Chrome responde `Uncaught SyntaxError: Unexpected identifier 'pegado'`: es normal, el pegado ya quedó habilitado.
3. Pega con `Cmd+V` y Enter. La página se recarga y arriba aparece **👤 ANA · SALIR**.

![Con sesión de Ana: arriba dice 👤 ANA · SALIR](img/navegador-2-con-sesion.png)

**3. Jugar.** Pierde y el panel muestra **Juegas como Ana** con el botón **📤 SUBIR** y el TOP 5.

![Fin de partida: Juegas como Ana, SUBIR y TOP 5 vacío](img/navegador-3-fin-de-partida.png)

En esta captura el TOP 5 está vacío aunque `3-probar.sh` había subido 66 puntos: Lambda creó un entorno nuevo y el ranking en memoria se borró, igual que en AWS real.

Toca **📤 SUBIR**: la API valida el token con el autorizador JWT, la Lambda toma el nombre del token y tu puntaje aparece en el ranking.

![Puntaje subido: ¡Listo! Quedaste en el puesto 1, Ana con 66](img/navegador-4-puntaje-subido.png)

El token vence en 1 hora: vuelve a correr `./emulador/4-navegador.sh` para sacar otro.

## Paso 5 · Apagar

```bash
./emulador/5-apagar.sh
```

Apaga el túnel y el emulador y borra `emulador/.salida.env`. Todo lo que creaste se borra.

![Salida de 5-apagar.sh](img/terminal-5-apagar.png)

La próxima vez: paso 1 (la imagen ya está) y paso 2.

---

## Usar la AWS CLI a mano

Para explorar lo que armaste (`aws s3 ls`, `aws lambda list-functions`…), conecta esa terminal al emulador:

```bash
source emulador/conectar.env
aws sts get-caller-identity      # tiene que decir "Account": "000000000000"
```

**Si ves otro número de cuenta, estás hablando con AWS real: no sigas.**
Esa terminal queda apuntando al emulador. Para volver a tu cuenta de AWS, abre una terminal nueva.
Los scripts cargan `conectar.env` solos: no hace falta este paso para usarlos.

## Diferencias con AWS

- **Puertos dentro del contenedor.** CloudFront y la API responden en puertos internos del emulador. `3-probar.sh` pide desde dentro del contenedor y `4-navegador.sh` levanta un túnel.
- **Sin página de inicio de sesión.** El emulador no sirve `/oauth2/authorize` (responde `UnknownService`), así que el token se saca por la CLI y se pega en el navegador. Para eso el cliente tiene además el flujo `ALLOW_ADMIN_USER_PASSWORD_AUTH`, que la guía de AWS real no usa.
- **Dominio de Cognito.** `config.js` lleva el dominio `…auth.us-east-1.amazoncognito.com`, que en el emulador no existe. El emisor de los tokens es `https://127.0.0.1:9297/<id del grupo>`.
- **Las políticas no se ponen a prueba.** El emulador acepta cualquier pedido firmado con sus credenciales: la política del bucket y el bloqueo de acceso público se crean igual que en AWS, pero no demuestran que el bucket sea privado.
- **Una sola región.** Todo va a `us-east-1`.
- **Nada se guarda.** Al apagar el emulador se borra todo, también el ranking.

## Errores comunes

| Síntoma | Causa | Solución |
| --- | --- | --- |
| Algo marcado con ✘ en el paso 0 | Falta una herramienta o Docker no está listo | Sigue la indicación de esa línea y vuelve a correr el paso 0 |
| `Docker no responde` | Docker Desktop cerrado | Ábrelo y repite el paso 1 |
| `El contenedor se cerró` con código 137 | Le falta memoria | `EMULADOR_MEMORIA=4g ./emulador/1-arrancar.sh` |
| Código 139 o `read-only file system` | Disco de Docker lleno o dañado | Libera espacio, reinicia Docker Desktop y `./emulador/1-arrancar.sh --actualizar` |
| `port is already allocated` | Hay otro emulador u otro programa en el 9297 | `./emulador/5-apagar.sh` o `docker ps` para ver quién lo usa |
| `Permission denied` al leer `~/.aws/emulator/9297` | Docker creó la carpeta como root | Bórrala, créala con `mkdir -p ~/.aws/emulator/9297` y repite el paso 1 |
| `El emulador está apagado` | No corriste el paso 1, o se apagó | Paso 1 y paso 2 (al apagarse se borró todo) |
| `La cuenta es '...': esto NO es el emulador` | La CLI no encontró las credenciales del emulador | Repite el paso 1 |
| `Falta el ejercicio` | No hay `emulador/.salida.env` | Paso 2 |
| `NotImplemented` o código 501 | Esa operación todavía no existe en el emulador | No es un error tuyo: anota el paso y la operación |
| `El túnel no llega` | El túnel no alcanza los puertos del emulador | `docker logs roxs-tunel` |
| “No se pudo cargar el ranking” en el juego | El navegador no aceptó el certificado de la API | Abre la dirección de la API (`…/ranking`) en otra pestaña, acepta y recarga el juego |
| Chrome no deja pegar en la consola | Protección contra pegado | Escribe `permitir pegado` con el teclado y Enter |
| `Uncaught SyntaxError: Unexpected identifier 'pegado'` | Chrome intenta ejecutar `permitir pegado` como código | Es normal: ya puedes pegar el token con `Cmd+V` |
| El botón 🔐 INICIAR SESIÓN abre una página que no existe | El emulador no tiene página de login | Paso 4, punto 2: pega el token en la consola |
| `docker: invalid reference format` | Copiaste un comando con `...` o con un salto de línea roto | Usa los scripts en vez de copiar comandos |
| `UnknownService` en `/__admin/health` | En esta versión esa ruta no responde `ok` | Usa `aws sts get-caller-identity` |

## Qué no subir al repo

- `emulador/.salida.env`: datos de una corrida, con la clave de la usuaria de prueba. Ya está en `.gitignore`.
- `config`, `emulator_credentials` y `ca.pem` viven en `~/.aws/emulator/9297/`, fuera del proyecto, y cambian en cada arranque.
