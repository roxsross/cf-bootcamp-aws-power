# ROXS RUNNER · Clase 8: de prototipo a producción

Después de las clases 4 y 6, ROXS RUNNER se juega con HTTPS desde CloudFront y solo sube puntajes quien inicia sesión. Pero todavía no está listo para producción:

| Problema | Hoy lo resolvemos con |
| --- | --- |
| El ranking vive en memoria y se borra (el plot twist de la Clase 4) | **DynamoDB**: una tabla que guarda el mejor puntaje de cada persona |
| Si la API falla, te enteras cuando alguien se queja | **Logs en JSON + alarma de CloudWatch** que te manda un correo |
| Todo se armó a mano, con clics: nadie más podría repetirlo | **Infraestructura como código con AWS SAM**: una receta (`template.yaml`) |
| No sabes cuánto gastas hasta que llega la factura | **Presupuesto de AWS Budgets** con aviso al 80 % |

![Arquitectura de la Clase 8](diagramas/1-arquitectura.png)

## Qué hay en el zip

```
example-sam-s3/ el ejemplo más chico de SAM: un bucket de S3 (1 recurso)
example-sam/    segundo paso: una web en S3 + CloudFront (4 recursos)
template.yaml   la receta: tabla + función + API con login + logs + alarma + presupuesto
template-sandbox.yaml   para un sandbox: TODO ROXS RUNNER (Clase 6 + hoy) en una receta, con un rol que ya existe
lambda/         index.mjs: la API del ranking, ahora con DynamoDB y logs JSON
juego/          el juego de la Clase 6 (con login); ranking.js avisa si superaste tu récord
scripts/        probar-api.sh, probar-memoria.sh, provocar-alarma.sh, probar-web.sh
                credenciales-sandbox.sh, desplegar-sandbox.sh, borrar-sandbox.sh (solo sandbox)
diagramas/      los 4 diagramas de la clase (PNG y SVG)
```

## Antes de empezar

Necesitas de la Clase 6:

- El **ID del grupo de usuarios** de Cognito (ej. `us-east-1_AbCdEf123`).
- El **ID de cliente** de la app de Cognito.
- Tu **dominio de CloudFront** (ej. `https://d123abc.cloudfront.net`, sin barra final).
- Un **correo** para las alertas.

Y en tu computadora: AWS CLI con sesión (`aws login`) y **AWS SAM CLI** (`sam --version`). Si no tienes SAM CLI, tu agente puede desplegar la receta por ti (plan A).

> ¿No hiciste la Clase 6? Puedes crear un grupo de usuarios de Cognito ahora siguiendo el README de la Clase 6 (Parte B), o pedírselo a tu agente.

---

## Misión 1 · Desplegar la receta (20 min)

![De la receta al stack con AWS SAM](diagramas/2-receta-sam.png)

### Plan A: con tu agente

```
En la carpeta roxs-runner-clase8 hay un template de AWS SAM (template.yaml).
Despliégalo en mi proyecto, región <tu región>, con el nombre de stack roxs-runner-backend.
Parámetros:
- CognitoUserPoolId: <mi user pool id>
- CognitoClientId: <mi client id>
- WebOrigin: https://<mi-dominio>.cloudfront.net
- AlertEmail: <mi correo>
Antes de desplegar, muéstrame el conjunto de cambios (change set): qué recursos crea
y el costo estimado. Espera mi confirmación. Al final dame la salida ApiUrl.
```

Checklist antes de decir “dale”:

- [ ] El template define **7 recursos**: tabla, API, función, grupo de logs, tema SNS, alarma, presupuesto. SAM agrega solo el rol de la función, la etapa `$default` de la API y los 2 permisos para que la API llame a la función: en el change set vas a ver **11**. Nada de EC2, NAT ni balanceadores.
- [ ] La tabla es **a demanda** (`PAY_PER_REQUEST`), no con capacidad reservada.
- [ ] El permiso de la función es **solo sobre su tabla** (`DynamoDBCrudPolicy`).
- [ ] `POST /ranking` lleva el autorizador `cognito`; `GET /ranking` no.
- [ ] CORS con tu dominio, no `*`.

### Plan B: con SAM CLI

```bash
cd roxs-runner-clase8
sam validate --lint
sam build
sam deploy --guided
#  Stack Name: roxs-runner-backend
#  AWS Region: <tu región>
#  Parameter CognitoUserPoolId / CognitoClientId / WebOrigin / AlertEmail
#  Confirm changes before deploy: Y        ← para ver el change set
#  Allow SAM CLI IAM role creation: Y
#  VerRanking may not have authorization defined, Is this okay? Y  ← GET es pública a propósito
#  Save arguments to configuration file: Y ← la próxima vez: sam deploy
```

Al terminar, SAM muestra la salida **ApiUrl**. La próxima vez alcanza con `sam deploy`.

### Si usas un sandbox: todo con un solo comando (us-west-2)

Un sandbox de laboratorio llega vacío: no tiene el Cognito, el bucket ni el CloudFront de la Clase 6, y no te deja crear roles de IAM. Para eso está `template-sandbox.yaml`, que crea **todo ROXS RUNNER** en una sola receta:

- Lo de la Clase 6: bucket privado, CloudFront con OAC, grupo de usuarios de Cognito, página de login y cliente de la app.
- Lo de hoy: tabla, API con login, función, logs, tema SNS y alarma.
- Sin presupuesto (AWS Budgets es de toda la cuenta) y sin roles: la función usa el rol del sandbox (parámetro `RolArn`).

```bash
source scripts/credenciales-sandbox.sh          # pega las claves del sandbox: quedan solo en esta terminal
./scripts/desplegar-sandbox.sh tu@correo.com    # revisa, empaqueta, despliega y sube el juego
```

El script hace todo en orden:

1. Comprueba con qué cuenta estás conectado.
2. `sam validate --lint` y `sam build`, en tu compu.
3. `sam deploy` sin preguntas: el único parámetro es tu correo. Te muestra el **change set**: revísalo y confirma con `y`.
4. Lee las salidas del stack, arma `config.js` (tu carpeta `juego/` no se toca) y sube el juego al bucket.
5. Invalida la caché de CloudFront y te da la URL del juego.

Tarda entre 10 y 15 minutos, casi todo esperando a CloudFront. Al final abre la URL, toca **INICIAR SESIÓN › Registrarse** y juega.

- La sesión del sandbox dura **1 hora**: despliega al principio.
- El stack se llama `roxs-runner-sandbox`. Para desinstalar todo: `./scripts/borrar-sandbox.sh`. Te muestra qué va a borrar y pide que escribas `BORRAR`: el stack del juego, el intento viejo `sam-app` si quedó, el bucket donde SAM sube el código y, en tu compu, `.aws-sam/` y `samconfig.toml`. No se puede deshacer: se pierden el ranking y las cuentas de Cognito.
- Si tu sandbox te da otro rol, cambia el valor por defecto de `RolArn` en `template-sandbox.yaml`. El rol tiene que dejar que Lambda lo use: en **Lambda › Crear función › Usar un rol existente** solo aparecen los que sirven.

### Confirma el correo

Te llega un correo de **AWS Notifications**: toca **Confirm subscription**. Sin eso, la alarma no te puede avisar.

---

## Misión 2 · Conectar el juego y comprobar que el ranking sobrevive (15 min)

![Qué pasa cuando subes un puntaje](diagramas/3-subir-puntaje.png)

> En el sandbox, `desplegar-sandbox.sh` ya hizo los pasos 1 y 2: empieza en el 3.

1. En `juego/config.js` cambia **solo** `RANKING_API` por la nueva **ApiUrl** (el dominio y el ID de Cognito son los mismos de la Clase 6).
2. Sube `config.js` al bucket de la Clase 6 e **invalida** `/config.js` en CloudFront.
3. Abre tu juego, inicia sesión, juega y sube tu puntaje.
4. Comprueba que se guarda de verdad:

```bash
API=https://abc123.execute-api.us-east-1.amazonaws.com   # tu ApiUrl
export AWS_REGION=<tu región>       # los scripts usan la AWS CLI en esta región
./scripts/probar-api.sh $API        # GET 200, POST sin token 401
./scripts/probar-memoria.sh $API    # el ranking sigue igual después de reiniciar la función
```

5. En la consola: **DynamoDB › Tablas › roxs-runner-ranking › Explorar elementos**. Ahí está tu fila: `id`, `nombre`, `puntaje`, `fecha`.
6. Juega otra vez con menos puntos: el juego dice *“Tu récord sigue siendo mejor”*. Se guarda solo el mejor.

---

## Misión 3 · Ver, alarmar y cuidar el bolsillo (15 min)

![Provocar la alarma y entender el drift](diagramas/4-alarma.png)

### Logs en JSON

**CloudWatch › Grupos de registros › /aws/lambda/roxs-runner-ranking-v2**. Cada línea trae fecha, ID del pedido e `INFO` delante, y después el JSON que escribe la función:

```json
{"nivel":"INFO","evento":"nuevo_record","usuario":"7f3a…","nombre":"Ana","puntaje":512,"posicion":1,"ms":38}
```

En **Logs Insights**, elige ese grupo y pregunta (Logs Insights lee los campos de ese JSON solo):

```
fields @timestamp, nombre, puntaje
| filter evento = "nuevo_record"
| sort puntaje desc
| limit 5
```

### Provocar la alarma

```bash
./scripts/provocar-alarma.sh $API
```

El script apunta la función a una tabla que no existe, hace 3 pedidos que fallan y después lo arregla. En unos 5 minutos llega el correo **ALARM: "roxs-runner-errores"**.

> Ojo con el “drift”: si cambias algo a mano en la consola, la receta no se entera. `sam deploy` no lo deshace porque el template no cambió. Regla: los cambios, siempre en `template.yaml`.

### Presupuesto

**Billing › Presupuestos**: aparece `roxs-runner-mensual` (USD 5 al mes, aviso al 80 %). En el sandbox no se crea: ahí la cuenta y sus costos son del laboratorio.

---

## Limpieza

| Qué | Cómo | ¿Cobra por hora? |
| --- | --- | --- |
| API y Lambda de las clases 4 y 6, hechas a mano | Bórralas: ahora la API vive en la receta | No, pero ya no las usas |
| EC2 de la Clase 4 | Terminar instancia | **Sí** |
| Stack `roxs-runner-backend` | Déjalo para el hackathon. Para borrarlo todo: `sam delete` | No |
| CloudFront, S3 y Cognito de la Clase 6 | Déjalos | No |

`sam delete` borra **todo** lo que creó la receta, incluida la tabla con el ranking.

## Costos

| Servicio | Para esta práctica |
| --- | --- |
| DynamoDB a demanda | 25 GB de almacenamiento siempre gratis; los pedidos del bootcamp cuestan centavos |
| Lambda | Dentro del millón de solicitudes gratis al mes |
| API HTTP | ≈ USD 1 por millón de solicitudes |
| CloudWatch | Logs, métricas básicas y 10 alarmas dentro de la capa gratuita |
| SNS (correo) | Los primeros 1.000 correos al mes, gratis |
| AWS Budgets | Gratis: los presupuestos con avisos por correo no tienen costo (solo cobran los que tienen acciones, desde el tercero) |

## Errores comunes

| Síntoma | Causa | Solución |
| --- | --- | --- |
| `sam: command not found` | No tienes SAM CLI | Plan A (agente) o instala SAM CLI |
| `Budget name already exists` | Ya tienes un presupuesto con ese nombre | Cambia `BudgetName` en el template |
| `roxs-runner-ranking already exists` | Una tabla con ese nombre ya existe en la región | Bórrala o cambia `TableName` |
| El juego dice “No se pudo cargar el ranking” | `WebOrigin` con barra final o distinto a tu dominio | `https://d123abc.cloudfront.net`, sin barra |
| 401 con sesión iniciada | `CognitoUserPoolId` o `CognitoClientId` mal copiados | Revísalos y `sam deploy` |
| No llega el correo de la alarma | No confirmaste la suscripción | Busca el correo de AWS Notifications (y en spam) |
| `Internal Server Error` al subir | Error en la función | Logs: busca `"nivel":"ERROR"` |
| Sandbox: `The role defined for the function cannot be assumed by Lambda` | El rol del sandbox no confía en Lambda | Pide al sandbox un rol para Lambda y pásalo en `RolArn` |
| Sandbox: `AccessDenied` al crear el tema SNS u otro recurso | El sandbox no permite ese servicio | Avísale a tu docente: ese recurso no se puede crear en el sandbox |
| `Parameter ... failed to satisfy constraint` | Un parámetro quedó vacío o mal escrito | Vuelve a correr `sam deploy --guided` y complétalo |
| `Stack ... is in ROLLBACK_COMPLETE state` | Quedó un intento fallido con ese nombre | `sam delete --stack-name <nombre> --region <región>` y despliega de nuevo |

## Reto para el hackathon

- Agrega al template el bucket y la distribución de CloudFront de la Clase 6: todo ROXS RUNNER en una sola receta.
- Un workflow de GitHub Actions que haga `sam deploy` en cada push a `main`.
