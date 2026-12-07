# ROXS RUNNER · Clase 6: frontend, autenticación y redes

En la Clase 4, ROXS RUNNER corrió en una EC2 (`http://<IP>`) y su ranking en Lambda. Cualquiera podía subir un puntaje con cualquier nombre.

Hoy lo llevamos a producción de verdad:

| Antes (Clase 4) | Hoy (Clase 6) |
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

Archivos nuevos o cambiados respecto de la Clase 4:

- `juego/auth.js`: inicio de sesión con Cognito (flujo con código + PKCE). No guarda secretos.
- `juego/ranking.js`: si no iniciaste sesión, el botón te lleva al login y, al volver, sube el puntaje pendiente.
- `juego/config.js`: ahora tiene tres datos: la URL de la API, el dominio de Cognito y el ID de cliente.
- `lambda/index.mjs`: el nombre sale del token; sin token responde 401.

## Antes de empezar

- Región: usa la misma en todo (por ejemplo `us-east-1`).
- Etiqueta todo con `proyecto=roxs-runner`.
- Si quieres reutilizar tu API de la Clase 4, perfecto. Si no la tienes, la creas en la Parte C.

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

1. **Cognito › Crear grupo de usuarios** (*Set up resources for your application*).
2. **Tipo de aplicación:** Aplicación de una sola página (SPA). Nombre: `roxs-runner`.
3. **Opciones de inicio de sesión:** correo electrónico. **Autorregistro:** activado.
4. **Atributos obligatorios para registrarse:** `name` (así el ranking muestra tu nombre y no tu correo).
5. **URL de retorno:** `https://d123abc.cloudfront.net/` (tu dominio de CloudFront, **con la barra final**).
6. Crear. Anota tres datos:
   - **Dominio** de Cognito: *Personalización de marca › Dominio* (algo como `https://us-east-1abcd.auth.us-east-1.amazoncognito.com`).
   - **ID de cliente:** *Clientes de aplicación › tu cliente*.
   - **ID del grupo de usuarios:** `us-east-1_AbCdEf123`.
7. En el cliente de aplicación › **Páginas de inicio de sesión** › Editar: revisa que la URL de retorno sea la tuya, agrega la misma como **URL de cierre de sesión** y que los ámbitos sean `openid`, `email` y `profile`.

> El grupo de usuarios nuevo usa el plan **Essentials**: las primeras 10.000 personas activas al mes no tienen costo.

---

## Parte C · Proteger la API (15 min)

### C1. Código nuevo de la Lambda

Lambda › `roxs-runner-ranking` › Código › reemplaza `index.mjs` por `lambda/index.mjs` › **Deploy**.

*¿No tienes la API de la Clase 4?* Lambda › Crear función › Node.js 22 › `roxs-runner-ranking` › pega el código › Deploy. Luego API Gateway › Crear API › API HTTP › integración con la función › rutas `GET /ranking` y `POST /ranking` › etapa `$default` con despliegue automático.

### C2. Autorizador JWT

1. API Gateway › tu API › **Autorización** › pestaña *Administrar autorizadores* › **Crear** › tipo **JWT**.
2. Nombre: `cognito`. Fuente de identidad: `$request.header.Authorization`.
3. **Emisor:** `https://cognito-idp.<region>.amazonaws.com/<ID del grupo de usuarios>`.
4. **Audiencia:** tu ID de cliente.
5. Pestaña *Adjuntar autorizadores a rutas*: elige **solo `POST /ranking`** › adjuntar `cognito`. `GET /ranking` queda pública.

### C3. CORS

API Gateway › tu API › **CORS** › Configurar:

- Origen: `https://d123abc.cloudfront.net` (ya no `*`)
- Métodos: `GET`, `POST`
- Encabezados: `content-type`, `authorization`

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
| Cambiaste `config.js` y no cambia nada | La caché del kiosco | Invalidación de `/config.js` (o `/*`) |
| Cognito dice `redirect_mismatch` | La URL de retorno no coincide letra por letra | Usa exactamente `https://<dominio>.cloudfront.net/`, con la barra final |
| El botón de login no aparece | `config.js` sin dominio o sin ID de cliente | Completa los dos y vuelve a subirlo |
| “No se pudo cargar el ranking” | CORS sin tu dominio o URL de API mal escrita | Revisa CORS (origen, métodos, encabezados) |
| “Inicia sesión para subir tu puntaje” estando logueada | Audiencia o emisor del autorizador mal copiados, o el token venció (1 hora) | Revisa emisor y audiencia; cierra sesión y vuelve a entrar |
| En el ranking aparece tu correo en lugar de tu nombre | El grupo de usuarios no pide `name` | Es solo estético; el código usa el correo como respaldo |

## Costos

| Servicio | Para esta práctica |
| --- | --- |
| S3 | Unos pocos MB: centavos, que salen de tus créditos |
| CloudFront (pago por uso) | 1 TB de transferencia al mes siempre gratis |
| Cognito Essentials | 10.000 usuarios activos al mes sin costo |
| API Gateway + Lambda | Lambda dentro del millón gratis; API HTTP ≈ $1 por millón de solicitudes |

**No hay nada que cobre por hora.** Puedes dejarlo funcionando para la Clase 8. Si quieres borrar todo: distribución de CloudFront (primero *Deshabilitar*), bucket (vaciar y eliminar), grupo de usuarios, autorizador.

## Probarlo en tu computadora

Sin `config.js` completo, `juego/index.html` funciona como siempre (sin ranking). El inicio de sesión necesita `https://` o `localhost`: pruébalo ya publicado en CloudFront.
