// ROXS RUNNER · API del ranking en AWS Lambda (Node.js 22) · Clase 6
// Para una API HTTP de API Gateway (formato de payload 2.0).
// Novedad: POST /ranking está protegida con un autorizador JWT de Cognito.
// El nombre ya no lo escribe el jugador: sale del token de inicio de sesión.
// No necesitas saber programar para usarla: léela como una receta.

// El ranking sigue viviendo en memoria: si Lambda crea un entorno nuevo, se borra.
// Guarda UN puntaje por persona: el mejor.
const ranking = [];

const responder = (codigo, datos) => ({
  statusCode: codigo,
  headers: { "content-type": "application/json" },
  body: JSON.stringify(datos),
});

export const handler = async (event) => {
  console.log(JSON.stringify({ nivel: "INFO", ruta: event.routeKey }));

  switch (event.routeKey) {
    // Ver el top 10: pública, cualquiera puede mirarla
    case "GET /ranking":
      return responder(200, ranking.slice(0, 10).map(({ nombre, puntaje }) => ({ nombre, puntaje })));

    // Subir un puntaje: { "puntaje": 512 } + encabezado Authorization: Bearer <token>
    case "POST /ranking": {
      // API Gateway ya validó el token y nos pasa sus datos (claims)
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
        return responder(400, { error: "Puntaje inválido" });
      }

      const id = quien.sub;
      const nombre = String(quien.given_name || quien.name || String(quien.email || "").split("@")[0] || quien["cognito:username"]).slice(0, 20);

      const actual = ranking.find((p) => p.id === id);
      if (!actual) ranking.push({ id, nombre, puntaje });
      else if (puntaje > actual.puntaje) Object.assign(actual, { nombre, puntaje });

      ranking.sort((a, b) => b.puntaje - a.puntaje);
      const posicion = ranking.findIndex((p) => p.id === id) + 1;
      return responder(201, { nombre, posicion, total: ranking.length });
    }

    default:
      return responder(404, { error: "Ruta no encontrada" });
  }
};
