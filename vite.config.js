import { defineConfig } from 'vite';

// Amplify pone la URL del backend y la clave publicable como variables de entorno
// cuando arma la web (y "aws amplifygen3 local run" hace lo mismo en tu compu).
// Acá las metemos en el JavaScript del navegador. No son secretas: lo que se puede
// leer o escribir lo deciden las reglas RLS de migrations/.
export default defineConfig({
  define: {
    'import.meta.env.AMPLIFY_BACKEND_URL': JSON.stringify(process.env.AMPLIFY_BACKEND_URL || ''),
    'import.meta.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY': JSON.stringify(process.env.AMPLIFY_BACKEND_PUBLISHABLE_KEY || ''),
  },
});
