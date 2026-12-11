# Ejemplo SAM · El más chico: un bucket de S3

La receta más simple posible: **1 recurso**, un bucket privado. Sirve para ver las partes de un template y el ciclo completo de SAM (revisar, desplegar, cambiar, borrar) en un par de minutos, sin esperar a CloudFront.

Después de este, sigue con [`example-sam/`](../example-sam/README.md): el mismo bucket con CloudFront delante.

## Qué hay en esta carpeta

```
template.yaml   la receta: 1 bucket, con comentarios en cada parte
```

| Parte del template | Qué es |
| --- | --- |
| `Resources` | Lo que quieres que exista. Acá, `MiBucket` de tipo `AWS::S3::Bucket` |
| `Properties` | Las opciones del recurso: acceso público bloqueado y etiquetas |
| `Outputs` | Lo que la receta te devuelve: el nombre y el ARN del bucket |
| `!Ref` / `!GetAtt` | `!Ref` da el nombre del bucket; `!GetAtt MiBucket.Arn` pide un atributo |

## Paso 1 · Revisar la receta (en tu compu, no crea nada)

```bash
source scripts/credenciales-sandbox.sh   # solo en el sandbox, desde la raíz del repo
cd example-sam-s3
sam validate --lint
```

## Paso 2 · Desplegar

```bash
sam deploy --guided
#  Stack Name: ejemplo-s3
#  AWS Region: <tu región>               (en el sandbox: us-west-2)
#  Confirm changes before deploy: y      ← para ver el change set
#  Allow SAM CLI IAM role creation: n    ← esta receta no crea roles
#  Save arguments to configuration file: y
```

El change set muestra **1 recurso** con `+ Add`. Confirma con `y`: en unos segundos está listo.

```bash
BUCKET=$(aws cloudformation describe-stacks --stack-name ejemplo-s3 \
  --query "Stacks[0].Outputs[?OutputKey=='BucketName'].OutputValue" --output text)
echo "$BUCKET"
```

Mira el nombre: algo como `ejemplo-s3-mibucket-1a2b3c4d5e6f`. Lo armó CloudFormation con el stack y el nombre lógico.

## Paso 3 · Usar el bucket

```bash
echo "hola desde SAM" > hola.txt
aws s3 cp hola.txt "s3://$BUCKET/"
aws s3 ls "s3://$BUCKET/"
```

Prueba que es privado de verdad:

```bash
curl -s "https://$BUCKET.s3.${AWS_REGION:-us-west-2}.amazonaws.com/hola.txt"   # AccessDenied
aws s3 presign "s3://$BUCKET/hola.txt" --expires-in 300        # un link que dura 5 minutos
```

Abre el link de `presign` en el navegador: ese sí funciona, y deja de funcionar a los 5 minutos. Así compartes un archivo sin abrir el bucket.

## Paso 4 · Cambiar la receta y ver la diferencia

En `template.yaml`, borra el `#` de las dos líneas de la etiqueta `clase`. Después:

```bash
sam deploy
```

El change set muestra **1 recurso con `* Modify`**, con `Replacement: False`: CloudFormation actualiza el mismo bucket, no crea otro. Tus archivos siguen ahí (`aws s3 ls "s3://$BUCKET/"`).

## Paso 5 · Borrar todo

CloudFormation no borra un bucket con archivos: primero vacíalo.

```bash
aws s3 rm "s3://$BUCKET/" --recursive
sam delete --stack-name ejemplo-s3
rm hola.txt
```

## Costos

Un bucket vacío no cuesta nada. Unos KB guardados cuestan centavos o nada.

## Errores comunes

| Síntoma | Causa | Solución |
| --- | --- | --- |
| `sam delete` falla con `The bucket you tried to delete is not empty` | El bucket tiene archivos | `aws s3 rm "s3://$BUCKET/" --recursive` y vuelve a intentar |
| `$BUCKET` está vacío | Otra región o se cerró la terminal | Agrega `--region us-west-2` al comando del paso 2 y vuelve a correrlo |
| `Stack ... is in ROLLBACK_COMPLETE state` | Quedó un intento fallido con ese nombre | `sam delete --stack-name ejemplo-s3` y despliega de nuevo |
