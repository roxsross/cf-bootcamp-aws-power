// ROXS RUNNER · inicio de sesión con Amazon Cognito (managed login)
// Flujo de autorización con código + PKCE: el frontend no guarda secretos.
// Analogía: dejas el abrigo, te dan un ticket (code) y para retirarlo
// también dices tu palabra secreta (code_verifier).
(() => {
  'use strict';
  const cfg = window.COGNITO || {};
  const DOMINIO = (cfg.dominio || '').replace(/\/+$/, '');
  const CLIENTE = cfg.clienteId || '';
  const activo = Boolean(DOMINIO && CLIENTE);
  // La URL a la que Cognito te devuelve: la misma página, sin index.html
  const VUELTA = location.origin + location.pathname.replace(/index\.html$/, '');
  const ss = window.sessionStorage;

  const b64url = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const azar = () => b64url(crypto.getRandomValues(new Uint8Array(32)));

  function leerToken(jwt) {
    try {
      const p = jwt.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
      return JSON.parse(decodeURIComponent(escape(atob(p))));
    } catch { return null; }
  }

  function usuario() {
    const token = ss.getItem('rr_id_token');
    const datos = token && leerToken(token);
    if (!datos || datos.exp * 1000 < Date.now()) return null;
    const nombre = datos.given_name || datos.name || (datos.email || '').split('@')[0] || datos['cognito:username'];
    return { nombre: String(nombre).slice(0, 20), token };
  }

  async function iniciarSesion() {
    const verificador = azar();
    const estado = azar();
    const huella = b64url(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verificador)));
    ss.setItem('rr_verificador', verificador);
    ss.setItem('rr_estado', estado);
    const q = new URLSearchParams({
      response_type: 'code', client_id: CLIENTE, redirect_uri: VUELTA,
      scope: 'openid email profile', state: estado,
      code_challenge_method: 'S256', code_challenge: huella,
    });
    location.assign(`${DOMINIO}/oauth2/authorize?${q}`);
  }

  function cerrarSesion() {
    ss.removeItem('rr_id_token');
    const q = new URLSearchParams({ client_id: CLIENTE, logout_uri: VUELTA });
    location.assign(`${DOMINIO}/logout?${q}`);
  }

  // Al volver de Cognito: cambiar el código por los tokens
  async function alVolver() {
    const url = new URL(location.href);
    const codigo = url.searchParams.get('code');
    if (!codigo) return false;
    const estado = url.searchParams.get('state');
    history.replaceState(null, '', VUELTA); // limpia ?code= de la barra
    if (estado !== ss.getItem('rr_estado')) throw new Error('El estado no coincide');
    const res = await fetch(`${DOMINIO}/oauth2/token`, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'authorization_code', client_id: CLIENTE, code: codigo,
        redirect_uri: VUELTA, code_verifier: ss.getItem('rr_verificador') || '',
      }),
    });
    if (!res.ok) throw new Error(`Cognito respondió ${res.status}`);
    const tokens = await res.json();
    ss.setItem('rr_id_token', tokens.id_token);
    ss.removeItem('rr_verificador');
    ss.removeItem('rr_estado');
    return true;
  }

  // Botón de sesión en la barra superior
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
    const u = usuario();
    b.textContent = u ? `👤 ${u.nombre.toUpperCase()} · SALIR` : '🔐 INICIAR SESIÓN';
    b.onclick = u ? cerrarSesion : iniciarSesion;
  }

  const listo = (async () => {
    if (!activo) return;
    try { await alVolver(); } catch (e) { console.warn('Inicio de sesión:', e.message); }
    pintarBoton();
  })();

  window.RoxsAuth = { activo, usuario, iniciarSesion, cerrarSesion, listo };
})();
