# Ejemplo SAM · Primer acercamiento: una web en S3 + CloudFront

Antes de la receta completa de ROXS RUNNER, una receta chica para entender cómo funciona SAM. Si recién empiezas, haz primero [`example-sam-s3/`](../example-sam-s3/README.md): solo el bucket. Es lo mismo que armaste a mano en la Parte A de la Clase 6, pero escrito en `template.yaml`.

```
Navegador ──HTTPS──► CloudFront ──OAC──► S3 (privado)
                                         index.html
```

## Qué hay en esta carpeta

```
template.yaml   la receta: 4 recursos, con comentarios en cada línea importante
web/            index.html: la página que vas a publicar
```

| Recurso del template | Qué es |
| --- | --- |
| `WebBucket` | El bucket de S3, con todo el acceso público bloqueado |
| `WebOAC` | El "pase" (Origin Access Control) para que CloudFront entre al bucket |
| `WebDistribution` | La distribución de CloudFront: HTTPS y caché |
| `WebBucketPolicy` | La regla del bucket: solo **esta** distribución puede leer los archivos |

Fíjate en las referencias entre recursos: `!Ref WebBucket` y `!GetAtt WebOAC.Id`. Con eso CloudFormation sabe en qué orden crear las cosas, sin que se lo digas.

## Paso 1 · Revisar la receta (en tu compu, no crea nada)

```bash
cd example-sam
sam validate --lint
```

## Paso 2 · Desplegar

```bash
sam deploy --guided
#  Stack Name: ejemplo-web
#  AWS Region: <tu región>               (en el sandbox: us-west-2)
#  Confirm changes before deploy: y      ← para ver el change set
#  Allow SAM CLI IAM role creation: n    ← esta receta no crea roles
#  Save arguments to configuration file: y
```

SAM te muestra el **change set**: 4 recursos con `+ Add`. Confirma con `y`. CloudFront tarda entre 5 y 10 minutos.

Al terminar, SAM muestra las salidas `WebUrl`, `BucketName` y `DistributionId`. Guárdalas en variables:

```bash
salida() { aws cloudformation describe-stacks --stack-name ejemplo-web \
  --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }
WEB=$(salida WebUrl); BUCKET=$(salida BucketName); DIST=$(salida DistributionId)
```

## Paso 3 · Subir la web y abrirla

CloudFormation crea el bucket, pero no sube archivos. Eso lo haces tú:

```bash
aws s3 sync web/ "s3://$BUCKET/"
echo "$WEB"
```

Abre la URL. Prueba también:

- `http://` en lugar de `https://`: CloudFront te pasa a HTTPS solo.
- La URL directa del bucket (`https://<bucket>.s3.amazonaws.com/index.html`): da **AccessDenied**. El bucket es privado de verdad.

## Paso 4 · Cambiar la receta y ver la diferencia

En `template.yaml`, dentro de `WebDistribution`, cambia el `Comment` por otro texto. Después:

```bash
sam deploy
```

Ahora el change set muestra **1 recurso con `* Modify`**: CloudFormation solo toca lo que cambió. Eso es infraestructura como código. (CloudFront tarda unos minutos en aplicar el cambio.)

Si en cambio editas `web/index.html`, súbelo de nuevo e invalida la caché:

```bash
aws s3 sync web/ "s3://$BUCKET/"
aws cloudfront create-invalidation --distribution-id "$DIST" --paths "/*"
```

## Paso 5 · Borrar todo

CloudFormation no borra un bucket con archivos: primero vacíalo.

```bash
aws s3 rm "s3://$BUCKET/" --recursive
sam delete --stack-name ejemplo-web
```

## Costos

| Servicio | Para este ejemplo |
| --- | --- |
| S3 | Unos pocos KB guardados: centavos o nada |
| CloudFront | 1 TB de transferencia al mes siempre gratis |

## Errores comunes

| Síntoma | Causa | Solución |
| --- | --- | --- |
| La URL da `AccessDenied` | No subiste `index.html` o CloudFront todavía se está desplegando | Paso 3, y espera a que la distribución diga *Implementada* |
| Ves la versión vieja de la página | La caché de CloudFront | Invalida `/*` (paso 4) |
| `sam delete` falla con `The bucket you tried to delete is not empty` | El bucket tiene archivos | `aws s3 rm "s3://$BUCKET/" --recursive` y vuelve a intentar |
| `Stack ... is in ROLLBACK_COMPLETE state` | Quedó un intento fallido con ese nombre | `sam delete --stack-name ejemplo-web` y despliega de nuevo |
