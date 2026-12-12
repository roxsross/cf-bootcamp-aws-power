// El cliente del backend de Amplify: login (/auth) y datos (/rest) con un solo objeto.
// Si falta la URL o la clave (por ejemplo, "npm run dev" sin Amplify), el juego
// funciona igual, sin login ni ranking.
import { createClient } from '@aws-amplifygen3/backend-client-js';

const URL = import.meta.env.AMPLIFY_BACKEND_URL;
const CLAVE = import.meta.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY;

export const backend = URL && CLAVE ? createClient(URL, CLAVE) : null;

if (!backend) {
  console.info('ROXS RUNNER: sin backend de Amplify (falta AMPLIFY_BACKEND_URL). Juego sin ranking.');
}
