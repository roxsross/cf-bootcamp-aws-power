// ROXS RUNNER · API del ranking en AWS Lambda (Node.js 22) · Clase 8
// Novedades: el ranking se guarda en DynamoDB (ya no se borra) y los logs son JSON.
// POST /ranking sigue protegida con el autorizador JWT de Cognito (Clase 6).
// No necesitas saber programar para usarla: léela como una receta.
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, ScanCommand, UpdateCommand } from "@aws-sdk/lib-dynamodb";

// Fuera del handler: se crea una vez y se reutiliza en cada pedido
const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const TABLA = process.env.TABLA;

// Logs estructurados: una línea JSON por evento, fácil de buscar en CloudWatch
const log = (nivel, evento, datos = {}) =>
  console.log(JSON.stringify({ nivel, evento, ...datos }));

const responder = (codigo, datos) => ({
  statusCode: codigo,
  headers: { "content-type": "application/json" },
  body: JSON.stringify(datos),
});

// Lee toda la tabla (sirve para un ranking chico, como el del bootcamp)
async function leerRanking() {
  const filas = [];
  let desde;
  do {
    const r = await db.send(new ScanCommand({ TableName: TABLA, ExclusiveStartKey: desde }));
    filas.push(...(r.Items || []));
    desde = r.LastEvaluatedKey;
  } while (desde);
  return filas.sort((a, b) => b.puntaje - a.puntaje);
}

export const handler = async (event) => {
  const inicio = Date.now();
  log("INFO", "pedido", { ruta: event.routeKey });

  try {
    switch (event.routeKey) {
      // Ver el top 10: pública
      case "GET /ranking": {
        const ranking = await leerRanking();
        return responder(200, ranking.slice(0, 10).map(({ nombre, puntaje }) => ({ nombre, puntaje })));
      }

      // Subir un puntaje: { "puntaje": 512 } + Authorization: Bearer <token>
      case "POST /ranking": {
        const quien = event.requestContext?.authorizer?.jwt?.claims;
        if (!quien) return responder(401, { error: "Inicia sesión para subir tu puntaje" });

        let datos;
        try {
          datos = JSON.parse(event.isBase64Encoded
            ? Buffer.from(event.body || "", "base64").toString()
            : event.body || "{}");
        } catch {
          return responder(400, { error: "El cuerpo debe ser JSON" });
        }
        const puntaje = Number(datos.puntaje);
        if (!Number.isInteger(puntaje) || puntaje < 0 || puntaje > 100000) {
          log("WARN", "puntaje_invalido", { valor: datos.puntaje });
          return responder(400, { error: "Puntaje inválido" });
        }

        const id = quien.sub;
        const nombre = String(quien.given_name || quien.name || String(quien.email || "").split("@")[0] || quien["cognito:username"]).slice(0, 20);

        // Guarda solo si es tu primer puntaje o si superaste tu récord
        let record = true;
        try {
          await db.send(new UpdateCommand({
            TableName: TABLA,
            Key: { id },
            UpdateExpression: "SET nombre = :n, puntaje = :p, fecha = :f",
            ConditionExpression: "attribute_not_exists(puntaje) OR puntaje < :p",
            ExpressionAttributeValues: { ":n": nombre, ":p": puntaje, ":f": new Date().toISOString() },
          }));
        } catch (err) {
          if (err.name !== "ConditionalCheckFailedException") throw err;
          record = false; // no superó su mejor puntaje: no se cambia nada
        }

        const ranking = await leerRanking();
        const posicion = ranking.findIndex((p) => p.id === id) + 1;
        log("INFO", record ? "nuevo_record" : "sin_record", { usuario: id, nombre, puntaje, posicion, ms: Date.now() - inicio });
        return responder(201, { nombre, posicion, total: ranking.length, record });
      }

      default:
        return responder(404, { error: "Ruta no encontrada" });
    }
  } catch (err) {
    // Lo registramos y lo volvemos a lanzar: así cuenta como error en CloudWatch
    // y la alarma del template te avisa por correo.
    log("ERROR", "fallo", { ruta: event.routeKey, tipo: err.name, mensaje: err.message });
    throw err;
  }
};
