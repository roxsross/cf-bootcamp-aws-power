# ROXS RUNNER en AWS real: frontend, autenticación y redes

> Esta es la guía para armar el proyecto **en tu cuenta de AWS** desde la consola.
> Para hacerlo en tu computadora, sin cuenta y sin costo, usa [AWS Emulator](../README.md).
 
En su versión anterior, ROXS RUNNER corría en una EC2 (`http://<IP>`) y su ranking en Lambda. Cualquiera podía subir un puntaje con cualquier nombre.
 
Esta guía lo lleva a producción de verdad:
 
| Versión anterior (EC2) | Esta versión |
| --- | --- |
| EC2 encendida 24/7 | **S3 + CloudFront**: archivos en un bucket privado, servidos desde el kiosco más cercano |
| `http://` (postal abierta) | `https://` con certificado incluido (sobre cerrado) |
| Nombre inventado | **Cognito**: solo quien inicia sesión sube puntaje, con su nombre real |
| API abierta | **Autorizador JWT** en API Gateway: `POST /ranking` pide token |
 
El ranking sigue en memoria (se borra cuando Lambda recicla el entorno). Ahora guarda **un puntaje por persona: el mejor**.
 
## Qué hay en el zip
 
```
juego/        el juego (HTML, CSS, JS e imagen) + config.js, auth.js y ranking.js
lambda/       index.mjs: la API del ranking que lee el nombre desde el token
scripts/      probar-web.sh y probar-api.sh
```
 
Archivos nuevos o cambiados respecto de la versión anterior:
 
- `juego/auth.js`: inicio de sesión con Cognito (flujo con código + PKCE). No guarda secretos.
- `juego/ranking.js`: si no iniciaste sesión, el botón te lleva al login y, al volver, sube el puntaje pendiente.
- `juego/config.js`: ahora tiene tres datos: la URL de la API, el dominio de Cognito y el ID de cliente.
- `lambda/index.mjs`: el nombre sale del token; sin token responde 401.
 
## Antes de empezar
 
- Región: usa la misma en todo (por ejemplo `us-east-1`).
- Etiqueta todo con `proyecto=roxs-runner`.
- Si ya tienes la API del ranking de la versión anterior, puedes reutilizarla. Si no la tienes, la creas en la Parte C.
 
---
 
## Parte A · El juego en S3 + CloudFront (20 min)
 
### A1. Bucket privado
 
1. **S3 › Crear bucket**. Nombre único: `roxs-runner-<tu-nombre>-<4 números>`.
2. Deja marcado **Bloquear todo el acceso público** (viene así). No lo cambies.
3. Crear. Entra al bucket › **Cargar** › arrastra **el contenido** de `juego/` (los archivos, no la carpeta).
 
### A2. Distribución de CloudFront
 
1. **CloudFront › Crear distribución**.
2. Si te ofrece un plan de tarifa plana, elige **pago por uso**: las cuentas en el plan gratuito no pueden usar los planes de tarifa plana, y el pago por uso tiene 1 TB al mes siempre gratis.
3. **Origen:** elige tu bucket de S3.
4. **Acceso al origen:** *Origin access control* (recomendado). Deja que CloudFront **actualice la política del bucket** por ti.
5. **Objeto raíz predeterminado:** `index.html`.
6. **WAF:** no lo actives (tiene costo).
7. Crear. Espera unos 5 minutos a que el estado diga *Implementada*.
8. Copia el **nombre de dominio**: `https://d123abc.cloudfront.net`. Ábrelo: ya puedes jugar, con candado.
 
```bash
./scripts/probar-web.sh https://d123abc.cloudfront.net
```
 
---
 
## Parte B · Inicio de sesión con Cognito (15 min)
 
> Necesitas tener lista la Parte A: Cognito te pide la dirección de tu juego en CloudFront.
> En los ejemplos usamos `https://d123abc.cloudfront.net`: cámbiala por la tuya.
 
### B1. Crear el grupo de usuarios
 
1. Abre **Amazon Cognito** en la consola y toca **Crear grupo de usuarios** (o *Comenzar gratis en menos de cinco minutos*).
2. **Tipo de aplicación:** **Aplicación de una sola página (SPA)**. Así el cliente queda **sin secreto**, que es lo que necesita un juego que corre en el navegador.
3. **Nombre de la aplicación:** `roxs-runner`.
4. **Opciones de inicio de sesión:** **Correo electrónico**.
5. **Autorregistro:** activado (cada persona se registra sola).
6. **Atributos obligatorios para registrarse:** `email` y **`name`** (así el ranking muestra “Ana” y no el correo).
   > Estas opciones **no se pueden cambiar después**. Si te olvidas de `name`, funciona igual: el ranking muestra la parte del correo antes de la @.
7. **URL de devolución:** `https://d123abc.cloudfront.net/` (con barra final).
8. Toca **Crear la aplicación**.
9. En la página *Configure los recursos para su aplicación* aparece una **Guía de configuración rápida** con `npm install oidc-client-ts` y botones de ejemplo. **No la sigas:** el juego ya trae todo eso hecho en `juego/auth.js`. Cierra esa página.
 
### B2. Anotar tus tres datos
 
| Dato | Dónde lo encuentras | Ejemplo |
| --- | --- | --- |
| **Dominio** de Cognito | Grupo de usuarios › **Dominio**, o en el link *Ver página de inicio de sesión* (lo que va antes de `/login`) | `https://us-west-2abcd123.auth.us-west-2.amazoncognito.com` |
| **ID de cliente** | **Clientes de aplicación** › `roxs-runner` | `6u17u3ao82k1uhhf18febeomgc` |
| **ID del grupo de usuarios** | Arriba, en la vista general del grupo | `us-west-2_AbCdEf123` |
 
Fíjate también en la **región** (en el ejemplo, `us-west-2`): la vas a necesitar para el autorizador de la Parte C.
 
### B3. Ajustar el cliente de aplicación (¡no te lo saltes!)
 
El asistente crea el cliente con valores por defecto que **no alcanzan para el juego**: la URL queda sin barra final, no hay URL de cierre de sesión y puede faltar el ámbito `profile`.
 
1. **Clientes de aplicación** › `roxs-runner` › pestaña **Páginas de inicio de sesión**.
2. En *Configuración de páginas de inicio de sesión administradas*, toca **Editar**.
3. **URL de devolución de llamada permitidas:** deja la que está y toca **Agregar otra URL** para sumar la misma **con barra final**:
   - `https://d123abc.cloudfront.net`
   - `https://d123abc.cloudfront.net/`
4. **URL de cierre de sesión permitidas:** `https://d123abc.cloudfront.net/`
5. **Tipos de concesión de OAuth:** **Concesión de código de autorización**.
6. **Ámbitos de OpenID Connect:** `openid`, `email` y **`profile`** (`phone` puede quedar).
7. Toca **Guardar cambios** al final de la página.
 
Así tiene que quedar la pestaña:
 
| Campo | Valor |
| --- | --- |
| URL de devolución de llamada permitidas | `https://d123abc.cloudfront.net` y `https://d123abc.cloudfront.net/` |
| URL de cierre de sesión permitidas | `https://d123abc.cloudfront.net/` |
| Tipos de concesión de OAuth | Concesión de código de autorización |
| Ámbitos de OpenID Connect | email, openid, profile (y phone, opcional) |
 
### B4. Probar el login y crear tu cuenta
 
Arma este link con tus datos y ábrelo en el navegador. Es **exactamente** lo que pide el juego:
 
```
https://<tu-dominio-cognito>/login?client_id=<id-de-cliente>&response_type=code&scope=openid+email+profile&redirect_uri=https://d123abc.cloudfront.net/
```
 
1. Toca **Registrarse** (*Sign up*): correo, nombre y contraseña.
2. Cognito te manda un **código de verificación** por correo: ingrésalo.
3. Te devuelve a tu CloudFront con `?code=…` en la barra de direcciones. **Cognito está listo.**
 
Esa cuenta queda en tu grupo de usuarios: es la misma que usarás en el juego.
 
| Si ves… | Significa | Arreglo |
| --- | --- | --- |
| **Invalid request** | El link pide algo que el cliente no tiene: casi siempre la URL **con barra** o el ámbito **profile** | Repite el paso B3 y guarda |
| `redirect_mismatch` | La URL de devolución no coincide letra por letra | Revisa la barra final |
| `invalid_scope` | Falta `profile` en los ámbitos | Paso B3, punto 6 |
 
> Truco para encontrar el problema: prueba el mismo link sin `+profile`. Si así abre, falta el ámbito **profile**; si tampoco abre, falta la URL **con barra**.
 
> El grupo de usuarios nuevo usa el plan **Essentials**: las primeras 10.000 personas activas al mes no tienen costo.
 
---
 
## Parte C · Proteger la API (15 min)
 
### C1. Código nuevo de la Lambda
 
Lambda › `roxs-runner-ranking` › Código › en `index.mjs`, **selecciona todo y bórralo** (Ctrl+A), pega `lambda/index.mjs` una sola vez › **Deploy**. Si lo pegas debajo del código anterior, la función falla con `Identifier 'handler' has already been declared`.
 
*¿No tienes la API de la versión anterior?* Lambda › Crear función › Node.js 22 › `roxs-runner-ranking` › pega el código › Deploy. Luego API Gateway › Crear API › API HTTP › integración con la función › rutas `GET /ranking` y `POST /ranking` › etapa `$default` con despliegue automático.
 
### C2. Autorizador JWT
 
1. API Gateway › tu API › **Autorización** › pestaña *Administrar autorizadores* › **Crear** › tipo **JWT**.
2. Nombre: `cognito`. Fuente de identidad: `$request.header.Authorization`.
3. **Emisor:** `https://cognito-idp.<region>.amazonaws.com/<ID del grupo de usuarios>` (la región es la de Cognito, por ejemplo `https://cognito-idp.us-west-2.amazonaws.com/us-west-2_AbCdEf123`).
4. **Audiencia:** tu ID de cliente.
5. Pestaña *Adjuntar autorizadores a rutas*: elige **solo `POST /ranking`** › adjuntar `cognito`. `GET /ranking` queda pública.
 
### C3. CORS: dejar que tu juego hable con la API
 
**Por qué hace falta:** el juego vive en `https://d123abc.cloudfront.net` y la API en `https://abc123.execute-api…`. Son **dos orígenes distintos**, y el navegador bloquea los pedidos entre orígenes salvo que la API diga “a ese lo dejo pasar”. Eso es CORS. Lo aplica el **navegador**, no la API: por eso `curl` funciona sin CORS y el juego no.
 
1. API Gateway › tu API › menú izquierdo **CORS** › **Configurar**.
2. Completa los campos así:
 
| Campo | Valor | Por qué |
| --- | --- | --- |
| **Access-Control-Allow-Origin** | `https://d123abc.cloudfront.net` | Solo tu juego. **Sin barra final** (un origen nunca lleva `/`) |
| **Access-Control-Allow-Methods** | `GET`, `POST` | Ver el ranking y subir un puntaje |
| **Access-Control-Allow-Headers** | `content-type`, `authorization` | `authorization` lleva el token de Cognito: **sin él, el navegador frena el POST** |
| Access-Control-Expose-Headers | (vacío) | No hace falta |
| Access-Control-Max-Age | (vacío o `300`) | Opcional: cuántos segundos el navegador recuerda la respuesta |
| Access-Control-Allow-Credentials | **No** | El token va en un encabezado, no en cookies |
 
3. Toca **Guardar**.
 
**Qué cambia respecto de la versión anterior:**
 
| | Versión anterior | Esta versión |
| --- | --- | --- |
| Origen | `*` (cualquiera) | `https://d123abc.cloudfront.net` |
| Encabezados | `content-type` | `content-type`, **`authorization`** |
 
> En una API HTTP, **API Gateway responde CORS solo**: no hay que tocar la Lambda ni agregar una ruta `OPTIONS`.
 
**Comprobar CORS desde la terminal** (simula lo que hace el navegador antes del POST):
 
```bash
curl -s -i -X OPTIONS "$API/ranking" \
  -H "Origin: https://d123abc.cloudfront.net" \
  -H "Access-Control-Request-Method: POST" \
  -H "Access-Control-Request-Headers: authorization,content-type" | grep -i "access-control"
# Esperado:
# access-control-allow-origin: https://d123abc.cloudfront.net
# access-control-allow-methods: GET,POST
# access-control-allow-headers: authorization,content-type
```
 
Si no aparecen esas líneas, revisa que el origen coincida **letra por letra** con tu dominio de CloudFront.
 
### C4. Probar la API
 
```bash
./scripts/probar-api.sh https://abc123.execute-api.us-east-1.amazonaws.com
# GET  → 200 y la lista
# POST sin token → 401 {"message":"Unauthorized"}
```
 
---
 
## Parte D · Conectar todo (10 min)
 
1. Edita `juego/config.js` con tus tres datos:
 
```js
window.RANKING_API = "https://abc123.execute-api.us-east-1.amazonaws.com";
window.COGNITO = {
  dominio: "https://us-east-1abcd.auth.us-east-1.amazoncognito.com",
  clienteId: "1h2j3k4l5m6n7o8p9q0r",
};
```
 
2. Sube **solo** `config.js` al bucket (reemplaza el anterior).
3. CloudFront › tu distribución › **Invalidaciones** › Crear › `/config.js`. Sin esto, el kiosco sigue entregando la versión vieja.
4. Abre tu URL de CloudFront:
   - Arriba aparece **🔐 INICIAR SESIÓN**.
   - Juega y pierde: el panel dice **🔐 INICIA SESIÓN PARA SUBIR**.
   - Regístrate con tu correo (Cognito te manda un código), inicia sesión.
   - Al volver: *¡Hola, Ana! Subimos tus 66 puntos: quedaste en el puesto 3.*
   - Arriba ahora dice **👤 ANA · SALIR**. La próxima partida se sube con un toque.
 
---
 
## Plan A: con tu agente
 
Pídele cada parte por separado y revisa el plan antes de decir que sí.
 
**Pedido 1 · la web**
 
```
Quiero publicar el juego estático de la carpeta juego/ en mi proyecto de AWS, región <tu región>.
- Un bucket S3 privado (bloqueo de acceso público activado) con nombre roxs-runner-<mi-nombre>-<números>.
- Una distribución de CloudFront con Origin Access Control hacia ese bucket, objeto raíz index.html,
  pago por uso, sin WAF.
- Etiqueta todo con proyecto=roxs-runner.
Antes de crear nada, muéstrame el plan y el costo estimado. Espera mi confirmación.
```
 
**Pedido 2 · el login y la API**
 
```
Con mi distribución https://<mi-dominio>.cloudfront.net:
- Crea un grupo de usuarios de Cognito (plan Essentials) con inicio de sesión por correo,
  autorregistro y atributo obligatorio name, con dominio de managed login.
- Un cliente de aplicación público (sin secreto), flujo authorization code con PKCE,
  ámbitos openid email profile, URL de retorno y de cierre de sesión https://<mi-dominio>.cloudfront.net/
- Actualiza la Lambda roxs-runner-ranking con el código de lambda/index.mjs.
- En mi API HTTP, un autorizador JWT de Cognito SOLO en POST /ranking.
- CORS: origen https://<mi-dominio>.cloudfront.net, métodos GET y POST, encabezados content-type y authorization.
Antes de crear nada, muéstrame el plan. Espera mi confirmación.
Al final dame el dominio de Cognito y el ID de cliente.
```
 
Checklist antes de decir “dale”: bucket **privado**, OAC (no un bucket público), sin WAF ni planes pagos, cliente **sin secreto**, autorizador **solo** en POST, CORS con tu dominio (no `*`), etiquetas.
 
---
 
## Errores comunes
 
| Síntoma | Causa | Solución |
| --- | --- | --- |
| `AccessDenied` al abrir CloudFront | Falta la política del bucket para OAC, o no pusiste `index.html` como objeto raíz | Copia la política que propone CloudFront en el bucket; revisa el objeto raíz |
| `GET /ranking` da 500 y en los logs: `Identifier 'handler' has already been declared` | Pegaste el código nuevo debajo del anterior: hay dos `handler` | En la pestaña Código: Ctrl+A, borra todo, pega `lambda/index.mjs` una sola vez y **Deploy** |
| Cambiaste `config.js` y no cambia nada | La caché del kiosco | Invalidación de `/config.js` (o `/*`) |
| Cognito dice `redirect_mismatch` o **Invalid request** | La URL de retorno no coincide letra por letra, o falta el ámbito `profile` | Paso B3: agrega `https://<dominio>.cloudfront.net/` (con barra) y el ámbito `profile` |
| El botón de login no aparece | `config.js` sin dominio o sin ID de cliente | Completa los dos y vuelve a subirlo |
| “No se pudo cargar el ranking” | CORS sin tu dominio, con barra final en el origen, o URL de API mal escrita | Paso C3: origen exacto sin `/`, métodos GET y POST |
| El login funciona pero “No se pudo subir: Failed to fetch” | CORS sin el encabezado `authorization` | Paso C3: agrega `authorization` en Allow-Headers |
| “Inicia sesión para subir tu puntaje” estando logueada | Audiencia o emisor del autorizador mal copiados, o el token venció (1 hora) | Revisa emisor y audiencia; cierra sesión y vuelve a entrar |
| En el ranking aparece la parte de tu correo antes de la @ | Tu cuenta no tiene el atributo `name` | Cognito › tu grupo › **Usuarios** › tu usuario › **Atributos de usuario** › Editar `name`. Cierra sesión, vuelve a entrar y supera tu récord |
 
## Costos
 
| Servicio | Para esta práctica |
| --- | --- |
| S3 | Unos pocos MB: centavos, que salen de tus créditos |
| CloudFront (pago por uso) | 1 TB de transferencia al mes siempre gratis |
| Cognito Essentials | 10.000 usuarios activos al mes sin costo |
| API Gateway + Lambda | Lambda dentro del millón gratis; API HTTP ≈ $1 por millón de solicitudes |
 
**No hay nada que cobre por hora.** Puedes dejarlo funcionando. Si quieres borrar todo: distribución de CloudFront (primero *Deshabilitar*), bucket (vaciar y eliminar), grupo de usuarios, autorizador.
 
## Probarlo en tu computadora
 
Sin `config.js` completo, `juego/index.html` funciona como siempre (sin ranking). El inicio de sesión necesita `https://` o `localhost`: pruébalo ya publicado en CloudFront.
 