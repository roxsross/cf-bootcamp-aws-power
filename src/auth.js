// ROXS RUNNER · inicio de sesión con el backend de Amplify (Better Auth)
// Un formulario dentro del juego: crear cuenta, entrar y salir, con correo y contraseña.
// El SDK guarda la sesión y manda el token en cada pedido: tú no tocas tokens.
// Con sesión, la API corre como el rol "authenticated"; sin sesión, como "anon".
import { backend } from './backend.js';

let actual = null; // { id, nombre } o null

const estilos = `
  .rr-modal { position: fixed; inset: 0; z-index: 60; display: grid; place-items: center; background: rgba(9, 9, 20, .82); }
  .rr-modal form { width: min(360px, 92vw); display: flex; flex-direction: column; gap: 10px; padding: 22px; background: #100f20; border: 2px solid #00F5FF; box-shadow: 6px 6px 0 #000; font: 700 13px ui-monospace, monospace; color: #fff; }
  .rr-modal h3 { margin: 0 0 4px; color: #00F5FF; letter-spacing: 1px; }
  .rr-modal input { padding: 9px 10px; border: 2px solid #8B5CF6; background: #090914; color: #fff; font: inherit; }
  .rr-modal .rr-fila { display: flex; gap: 8px; }
  .rr-modal button { flex: 1; padding: 10px; border: none; cursor: pointer; font: inherit; font-weight: 800; }
  .rr-modal .rr-entrar { background: #00F5FF; color: #090914; }
  .rr-modal .rr-crear { background: #FF2D95; color: #fff; }
  .rr-modal .rr-cancelar { background: transparent; color: #c8bed5; border: 1px solid #c8bed5; }
  .rr-modal .rr-error { min-height: 16px; color: #FF2D95; font-size: 12px; }
`;

const mensajes = {
  INVALID_EMAIL_OR_PASSWORD: 'Correo o contraseña incorrectos.',
  USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL: 'Ese correo ya tiene cuenta: toca ENTRAR.',
  PASSWORD_TOO_SHORT: 'La contraseña necesita al menos 8 caracteres.',
  over_request_rate_limit: 'Demasiados intentos: espera un minuto.',
};
const textoError = (error) =>
  error?.status === 0 ? 'No se pudo conectar con el servidor.' : mensajes[error?.code] || error?.message || 'Algo salió mal.';

export function usuario() { return actual; }
export const activo = () => Boolean(backend);

async function leerSesion() {
  if (!backend) return (actual = null);
  const { data } = await backend.auth.getSession();
  const u = data?.session?.user;
  actual = u ? { id: u.id, nombre: String(u.name || u.email.split('@')[0]).slice(0, 20) } : null;
  return actual;
}

// Abre el formulario. Devuelve una promesa: true si quedó con sesión, false si canceló.
export function abrirLogin() {
  return new Promise((resolver) => {
    const fondo = document.createElement('div');
    fondo.className = 'rr-modal';
    fondo.innerHTML = `
      <form novalidate>
        <h3>🔐 ROXS RUNNER</h3>
        <input name="email" type="email" placeholder="Correo" autocomplete="email" required>
        <input name="password" type="password" placeholder="Contraseña (mínimo 8)" autocomplete="current-password" required minlength="8">
        <input name="nombre" maxlength="20" placeholder="Tu nombre en el ranking (solo al crear la cuenta)" autocomplete="nickname">
        <div class="rr-error" aria-live="polite"></div>
        <div class="rr-fila">
          <button type="submit" class="rr-entrar">ENTRAR</button>
          <button type="button" class="rr-crear">CREAR CUENTA</button>
        </div>
        <button type="button" class="rr-cancelar">Cancelar</button>
      </form>`;
    document.body.appendChild(fondo);
    const form = fondo.querySelector('form');
    const error = fondo.querySelector('.rr-error');
    const botones = fondo.querySelectorAll('button');
    // Que ESPACIO y ↑ escriban en los campos en lugar de hacer saltar a Roxs
    form.addEventListener('keydown', (e) => e.stopPropagation());
    form.email.focus();

    const cerrar = (ok) => { fondo.remove(); pintarBoton(); resolver(ok); };
    const enviar = async (crear) => {
      const email = form.email.value.trim();
      const password = form.password.value;
      if (!email || !password) { error.textContent = 'Completa correo y contraseña.'; return; }
      botones.forEach((b) => { b.disabled = true; });
      error.textContent = crear ? 'Creando tu cuenta…' : 'Entrando…';
      const nombre = form.nombre.value.trim() || undefined;
      const { error: err } = crear
        ? await backend.auth.signUp.email({ email, password, name: nombre })
        : await backend.auth.signIn.email({ email, password });
      botones.forEach((b) => { b.disabled = false; });
      if (err) { error.textContent = textoError(err); return; }
      await leerSesion();
      cerrar(Boolean(actual));
    };
    form.addEventListener('submit', (e) => { e.preventDefault(); enviar(false); });
    fondo.querySelector('.rr-crear').addEventListener('click', () => enviar(true));
    fondo.querySelector('.rr-cancelar').addEventListener('click', () => cerrar(false));
  });
}

export async function cerrarSesion() {
  await backend.auth.signOut();
  actual = null;
  pintarBoton();
}

// El botón de sesión en la barra superior del juego
function pintarBoton() {
  const barra = document.querySelector('.topbar');
  if (!barra) return;
  let b = document.getElementById('rrSesion');
  if (!b) {
    b = document.createElement('button');
    b.id = 'rrSesion';
    b.type = 'button';
    b.style.cssText = 'margin-left:auto;margin-right:10px;border:1px solid #00F5FF;background:#0b1424;color:#00F5FF;padding:12px 15px;font:800 11px ui-monospace,monospace;letter-spacing:1px;cursor:pointer';
    barra.insertBefore(b, barra.querySelector('.event-link'));
  }
  b.textContent = actual ? `👤 ${actual.nombre.toUpperCase()} · SALIR` : '🔐 INICIAR SESIÓN';
  b.onclick = actual ? cerrarSesion : abrirLogin;
}

export let listo = Promise.resolve();

export function iniciarAuth() {
  if (!backend) return;
  const style = document.createElement('style');
  style.textContent = estilos;
  document.head.appendChild(style);
  listo = leerSesion().catch(() => null).then(pintarBoton);
}
