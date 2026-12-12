# ROXS RUNNER con AWS Amplify (Gen 3)

ROXS RUNNER es un juego arcade con login y un ranking global. En esta rama, toda la app vive en **AWS Amplify Gen 3**: el hosting de la web, la base de datos PostgreSQL, el inicio de sesión y la API de datos. No creas servicios uno por uno: describes la app en archivos del repo y Amplify la arma en cada deploy.

> Amplify Gen 3 salió en diciembre de 2026. Se maneja con `aws amplifygen3 ...`, un grupo de comandos de la AWS CLI. Los comandos `npm create amplify` y `npx ampx` son de Amplify Gen 2 y no sirven acá.

## Cómo funciona Amplify Gen 3

| Pieza | Qué es | En este repo |
| --- | --- | --- |
| **App** | Todo el proyecto: la web y su backend. Se llama por el `name` de `amplify.jsonc` | `roxs-runner` |
| **Entornos** | Cada app nace con dos: `preview` (para probar) y `production` (la que usa la gente). `aws amplifygen3 deploy` va a `preview` salvo que pongas `--env production` | `preview` y `production` |
| **Backend** | PostgreSQL 17, login (Better Auth) y una API de datos que Amplify genera sola desde tus tablas. Cada entorno tiene **su propia base y sus propios usuarios** | La tabla `ranking` |
| **Migraciones** | Archivos SQL en `migrations/`. Cada deploy aplica los nuevos, en orden, antes de publicar la web | `20261211180000_crear_ranking.sql` |
| **RLS** (seguridad por fila) | Reglas en PostgreSQL que deciden qué filas puede leer o cambiar cada pedido. Reemplazan al código de permisos | Cada persona ve solo su fila |
| **Clave publicable** | Va dentro del JavaScript del navegador. **No es secreta**: lo que permite lo deciden las reglas RLS | La pasa `vite.config.js` |

Cada pedido a la API corre con un rol:

- **`anon`**: alguien sin sesión. En el juego solo puede pedir el top 10.
- **`authenticated`**: alguien con sesión. El SDK manda su token solo. Puede subir su puntaje.

## Qué hay en el repo

```
amplify.jsonc        la configuración de la app: cómo se arma la web y qué backend lleva
migrations/          el SQL de la base: la tabla ranking, sus reglas RLS y dos funciones
index.html           la página del juego
src/main.js          arranca el juego, el login y el ranking
src/backend.js       crea el cliente de Amplify con la URL y la clave publicable
src/auth.js          el formulario de login: crear cuenta, entrar y salir
src/ranking.js       pide el top 10 y sube tu puntaje
src/game.js          el juego
vite.config.js       pasa AMPLIFY_BACKEND_URL y la clave publicable al navegador
package.json         Vite y el SDK @aws-amplifygen3/backend-client-js
```

### `amplify.jsonc`

```jsonc
{
  "name": "roxs-runner",
  "deploy": { "install": "npm ci", "build": "npm run build", "output_directory": "dist" },
  "backend": {
    "auth": { "appName": "ROXS RUNNER", "emailAndPassword": { "enabled": true } }
  },
  "env": { "production": {}, "preview": {} }
}
```

- `deploy`: Amplify corre estos comandos **en la nube** y publica la carpeta `dist/`. No sube tu `node_modules`.
- `backend`: con este bloque la app lleva base de datos y login. `appName` es el nombre que ven los usuarios en los correos de la cuenta.
- Si escribes un bloque `auth`, reemplaza todos los valores por defecto: por eso lleva `"emailAndPassword": { "enabled": true }`.

### La migración

`migrations/20261211180000_crear_ranking.sql` crea:

- La tabla **`ranking`**: una fila por persona (`id` es el usuario), con `nombre`, `puntaje` y `fecha`.
- Una regla RLS: con sesión, cada persona puede leer **solo su fila**. Nadie puede escribir directo en la tabla.
- **`top_ranking()`**: devuelve el top 10, solo nombre y puntaje. La puede llamar cualquiera.
- **`subir_puntaje(p_puntaje, p_nombre)`**: guarda el puntaje solo si es el primero o supera tu récord. Devuelve tu posición, el total y `record` (true o false). Necesita sesión.

El juego llama a esas funciones con el SDK:

```js
await backend.rpc('top_ranking')
await backend.rpc('subir_puntaje', { p_puntaje: 512, p_nombre: 'Ana' })
```

Por debajo son pedidos a `<backend>/rest/rpc/top_ranking` y `<backend>/rest/rpc/subir_puntaje`.

## Antes de empezar

- **La última AWS CLI v2** (a diciembre de 2026, la 2.43.7), que trae el comando `amplifygen3`. Compruébalo con `aws --version` y `aws amplifygen3 help`. Si responde `Found invalid choice 'amplifygen3'`, [actualiza la AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html). El comando recibe arreglos casi todas las semanas: mantenla al día.
- **Node.js 24 o más nuevo**: `node --version`.
- **Docker** (o Finch) corriendo, para el paso 1.
- **Una sesión de AWS con permisos de Amplify**, para los pasos 2 en adelante: `aws login` y después `aws sts get-caller-identity`. La [política de permisos](https://docs.aws.amazon.com/amplify/latest/userguide/security_iam_id-based-policy-examples.html) incluye `amplifygen3:*` y crear roles de IAM: en un sandbox de laboratorio probablemente no la tengas. Compruébalo sin crear nada con `aws amplifygen3 app list`.
- Una región donde esté Amplify Gen 3, por ejemplo `us-east-1`, `us-east-2` o `us-west-2`.

## Paso 1 · Probar en tu compu

```bash
npm install
aws amplifygen3 local run
```

`local run` levanta en Docker la base PostgreSQL, el login y la API, aplica las migraciones y arranca el juego. **No usa tu cuenta de AWS** ni crea nada en la nube. En la terminal muestra:

- La dirección del juego (`Local: http://localhost:…`).
- La URL del backend y la clave publicable local (`hpk_v1.local`).
- La consola local, para ver tablas y usuarios.
- **Mailpit**, donde llegan los correos de la cuenta mientras pruebas.

Pruébalo:

1. Toca **🔐 INICIAR SESIÓN**, escribe correo, contraseña (8 caracteres o más) y tu nombre, y toca **CREAR CUENTA**.
2. Juega, pierde y toca **📤 SUBIR**: aparece tu puesto en el top 5.
3. Juega otra vez con menos puntos: dice *"Tu récord sigue siendo mejor"*.
4. Cierra sesión, pierde y fíjate que el top 5 se ve igual, pero para subir te pide iniciar sesión.

Cuando termines: `aws amplifygen3 local stop`. Los datos locales quedan guardados para la próxima vez.

## Paso 2 · Desplegar a `preview`

```bash
aws amplifygen3 deploy
```

El primer deploy crea la app y su backend en tu cuenta. En cada deploy, Amplify hace esto en orden:

1. Aplica las migraciones nuevas a la base del entorno.
2. Arma la web en la nube con `npm ci` y `npm run build`, con la URL y la clave del backend de ese entorno.
3. Publica la web.

Al final muestra una línea `Visit:` con la URL de `preview`, por ejemplo `https://preview-xxxx--roxs-runner.amplify.app`.

La cuenta que creaste en tu compu **no existe** en `preview`: cada entorno tiene sus propios usuarios. Crea otra.

## Paso 3 · Publicar en `production`

Cuando `preview` funciona:

```bash
aws amplifygen3 deploy --env production
```

La URL queda como `https://roxs-runner.amplify.app`. Si otra app ya usa ese nombre, Amplify agrega un sufijo: usa la URL que muestra el deploy.

## Paso 4 · Mirar por dentro

```bash
aws amplifygen3 app get --app roxs-runner                      # estado de la app y uso del backend
aws amplifygen3 backend info --env preview                     # URL del backend y clave publicable
aws amplifygen3 migration list --env preview                   # la migración aparece como applied
aws amplifygen3 backend user list --env preview                # las cuentas creadas en ese entorno
aws amplifygen3 db query "select nombre, puntaje from public.ranking order by puntaje desc" --env preview
aws amplifygen3 db lint --env preview --level error            # busca errores en las reglas RLS
```

- `db query` entra como administrador y ve **todas** las filas. El juego solo ve lo que permiten las reglas RLS.
- Los comandos `db` necesitan Docker corriendo (usan `psql` dentro de un contenedor).

También puedes ver todo en la consola: **AWS Amplify** › `roxs-runner` (entornos, deploys, variables, usuarios, métricas y logs).

## Probar la API sin el juego

Con la URL y la clave de `aws amplifygen3 backend info --env preview`:

```bash
API=<BackendUrl>; KEY=<PublishableKey>

# Sin sesión: el top 10 funciona
curl -s -X POST "$API/rest/rpc/top_ranking" -H "apikey: $KEY" -H 'content-type: application/json' -d '{}'

# Sin sesión: subir puntaje falla (no tiene permiso)
curl -s -X POST "$API/rest/rpc/subir_puntaje" -H "apikey: $KEY" -H 'content-type: application/json' \
  -d '{"p_puntaje":512,"p_nombre":"Ana"}'
```

## Cambiar la base de datos

Una migración que ya se aplicó **no se edita**: el siguiente deploy falla con `checksum_mismatch`. Para cualquier cambio, crea una migración nueva:

```bash
aws amplifygen3 local migration create --description "agregar columna nivel"
```

1. Escribe el SQL en el archivo nuevo de `migrations/`. No lo despliegues vacío: un archivo solo con el comentario queda marcado como aplicado.
2. Pruébalo con `aws amplifygen3 local run`.
3. Despliégalo a `preview` y, si anda, a `production`.

Cuidados:

- Un deploy aplica `drop table`, `drop column` o `truncate` **sin preguntar**, también en `production`. Antes de algo así, guarda una copia: `aws amplifygen3 db dump --env production --output-file antes.sql`.
- Volver atrás la web **no** vuelve atrás la base. Para deshacer un cambio de la base, escribe otra migración que lo revierta.

## Volver atrás un deploy

Cada entorno guarda sus últimos 50 deploys exitosos. Volver a uno anterior no reconstruye nada y llega a todos los visitantes en unos 5 a 10 segundos:

```bash
aws amplifygen3 rollback help                 # cómo volver al deploy anterior
aws amplifygen3 deployment promote help       # cómo publicar un deploy que elijas
```

Volver atrás la web **no** vuelve atrás la base de datos: las migraciones que ya se aplicaron quedan.

## Si un deploy falla

```bash
aws amplifygen3 deployment get --id <deployment-id> --env preview           # qué paso falló y por qué
aws amplifygen3 logs get --log-type database --deployment-id <deployment-id> --env preview
```

El `<deployment-id>` lo muestra `aws amplifygen3 deploy`. Si falla una migración, la web sigue mostrando el deploy anterior: arregla el archivo y despliega otra vez.

## Borrar todo

Esto borra la app, los dos entornos, sus bases, sus copias de seguridad y sus usuarios. **No se puede deshacer.**

```bash
aws amplifygen3 app delete --app roxs-runner --yes
aws amplifygen3 local destroy        # borra también la base de tu compu
```

## Costos

Amplify Gen 3 se paga por plan, no por servicio ([precios](https://docs.aws.amazon.com/amplify/latest/userguide/pricing.html)). Tu cuenta empieza en el plan **Basic**, que es gratis y alcanza para esta práctica:

| Basic incluye | Límite |
| --- | --- |
| Apps | Hasta 25 |
| Backends | Hasta 2 |
| Cómputo del backend | 100 horas de capacidad (BCU-hora) al mes por backend |
| Entornos | Solo `preview` y `production` (los entornos extra son de los planes pagos) |
| Deploys a la vez | 1 por cuenta: si lanzas otro, espera en la cola |
| Base de datos | Hasta 1 GB por entorno, 2 GB en total |
| Web | 1 millón de pedidos y 100 GB de transferencia al mes |

- En Basic no hay cobros extra: si te pasas de un límite, Amplify pausa esa parte en lugar de cobrarte.
- El backend se duerme tras 5 minutos sin uso y se despierta solo en segundos.
- En Basic, un backend sin uso por **7 días** se **pausa** y no se despierta solo: `aws amplifygen3 backend resume --app roxs-runner`.
- Los logs en CloudWatch se cobran aparte, con 5 GB gratis al mes.

## Errores comunes

| Síntoma | Causa | Solución |
| --- | --- | --- |
| `Found invalid choice 'amplifygen3'` | Tu AWS CLI es vieja | Actualiza la AWS CLI v2 |
| `container_runtime_not_found` | Docker no está corriendo | Abre Docker y vuelve a correr `local run` |
| `AccessDenied` al desplegar | Tu sesión no tiene permisos de Amplify | Usa una cuenta con la política de Amplify |
| No aparece el botón **INICIAR SESIÓN** | La web se armó sin `AMPLIFY_BACKEND_URL`, por ejemplo con `npm run dev` solo | Usa `aws amplifygen3 local run`, o `aws amplifygen3 deploy` |
| "Ese correo ya tiene cuenta" | Ya te registraste en ese entorno | Toca **ENTRAR** |
| No llega ningún correo de la cuenta | Usaste un correo de prueba como `@example.com` (Amplify no les manda), o se pasó el límite de 100 correos por día de la cuenta | Usa un correo real. Para el juego no hace falta: la cuenta funciona sin verificar el correo |
| "Correo o contraseña incorrectos" en `preview` | Creaste la cuenta en tu compu: cada entorno tiene sus usuarios | Crea la cuenta de nuevo en ese entorno |
| `checksum_mismatch` al desplegar | Editaste una migración ya aplicada | Deshaz el cambio y escríbelo en una migración nueva |
| `out of order` al desplegar | Una migración nueva quedó con fecha anterior a una aplicada | Renómbrala con una fecha posterior (si ningún entorno la aplicó) |
| El ranking dejó de cargar después de una semana | El backend se pausó (plan Basic) | `aws amplifygen3 backend resume --app roxs-runner` |

## Más información

- [Tutorial: app full-stack con Amplify](https://docs.aws.amazon.com/amplify/latest/userguide/getting-started-tutorial-fullstack.html)
- [Configuración de `amplify.jsonc`](https://docs.aws.amazon.com/amplify/latest/userguide/yml-specification-syntax.html)
- [Tablas y migraciones](https://docs.aws.amazon.com/amplify/latest/userguide/backend-data.html)
- [Seguridad por fila (RLS)](https://docs.aws.amazon.com/amplify/latest/userguide/backend-rls.html)
- [Login con correo y contraseña](https://docs.aws.amazon.com/amplify/latest/userguide/backend-auth-password.html)
- [SDK del cliente en GitHub](https://github.com/aws-amplifygen3/amplifygen3/blob/main/packages/client-sdk/js/README.md)

La versión de esta app hecha con AWS SAM (S3, CloudFront, Cognito, DynamoDB y Lambda) está en la rama `cf-class-8`.
