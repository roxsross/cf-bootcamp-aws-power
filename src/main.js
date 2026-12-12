// ROXS RUNNER · punto de entrada (Amplify Gen 3)
// Vite junta todo en un solo paquete: el juego, el estilo, el login y el ranking.
// El login y el ranking hablan con el backend de Amplify (ver src/backend.js).
import './style.css';
import './game.js';
import { iniciarAuth } from './auth.js';
import { iniciarRanking } from './ranking.js';

iniciarAuth();
iniciarRanking();
