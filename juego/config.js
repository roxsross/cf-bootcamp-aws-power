// ROXS RUNNER · configuración de la Clase 8
// Ojo: la URL de la API es NUEVA (la crea el template de SAM: salida ApiUrl).
// Completa estos tres datos al final del laboratorio.

// 1. URL de la API del ranking (API Gateway). Ejemplo:
//    "https://abc123.execute-api.us-east-1.amazonaws.com"
window.RANKING_API = "";

// 2 y 3. Inicio de sesión con Amazon Cognito (managed login).
//    dominio:   "https://roxs-runner-ana.auth.us-east-1.amazoncognito.com"
//               (en Cognito › tu user pool › Dominio)
//    clienteId: el "ID de cliente" de tu app client (sin secreto)
window.COGNITO = {
  dominio: "",
  clienteId: "",
};

// Si dejas COGNITO vacío, el juego funciona como en la Clase 4:
// pide un nombre y sube el puntaje sin iniciar sesión.
