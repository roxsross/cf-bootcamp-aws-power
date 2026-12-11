// ROXS RUNNER · ranking global (Clase 8: con inicio de sesión y ranking guardado en DynamoDB)
// Al perder: si iniciaste sesión, subes tu puntaje con tu nombre de Cognito.
// Si no, te lleva al login y, al volver, sube el puntaje que dejaste pendiente.
// Si window.RANKING_API está vacío, no hace nada y el juego sigue igual.
(() => {
  'use strict';
  const API = (window.RANKING_API || '').replace(/\/+$/, '');
  if (!API) return;
  const auth = window.RoxsAuth || { activo: false };

  const style = document.createElement('style');
  style.textContent = `
    .rk { margin-top: 12px; display: flex; flex-direction: column; gap: 8px; width: 100%; max-width: 360px; }
    .rk-form { display: flex; gap: 6px; align-items: center; }
    .rk-form input { flex: 1; min-width: 0; padding: 8px 10px; border-radius: 6px; border: 2px solid #8B5CF6; background: #090914; color: #fff; font: inherit; font-size: 14px; }
    .rk-form .rk-who { flex: 1; text-align: left; font-size: 13px; color: #c8bed5; }
    .rk-form .rk-who b { color: #fff; }
    .rk-form button { padding: 8px 12px; border-radius: 6px; border: none; background: #00F5FF; color: #090914; font: inherit; font-weight: 800; font-size: 13px; cursor: pointer; }
    .rk-form button.rk-login { flex: 1; background: #FF2D95; color: #fff; }
    .rk-form button:disabled { opacity: .5; cursor: default; }
    .rk-title { font-size: 13px; letter-spacing: 1px; color: #00F5FF; }
    .rk-list { list-style: none; margin: 0; padding: 0; font-size: 14px; text-align: left; }
    .rk-list li { display: flex; justify-content: space-between; padding: 3px 8px; border-radius: 4px; }
    .rk-list li:nth-child(odd) { background: rgba(139, 92, 246, .18); }
    .rk-list li.me { outline: 2px solid #FF2D95; }
    .rk-msg { font-size: 12px; color: #D946EF; min-height: 14px; }
    .panel.rk-on .panel-avatar { display: none; }
    .panel.rk-on .rk { margin: 8px auto 4px; }
    .panel.rk-on .rk-list li { padding: 2px 8px; }
    .rk-toast { position: fixed; top: 92px; left: 50%; transform: translateX(-50%); z-index: 50; background: #100f20; border: 2px solid #00F5FF; color: #fff; padding: 14px 20px; font: 700 14px ui-monospace, monospace; box-shadow: 6px 6px 0 #000; max-width: 92vw; }
  `;
  document.head.appendChild(style);

  const results = document.getElementById('panelResults');
  const panel = document.getElementById('panel');
  document.getElementById('primaryBtn').addEventListener('click', () => panel.classList.remove('rk-on'));
  const escapeHtml = (t) => String(t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  let lastName = '';
  try { lastName = localStorage.getItem('roxsRunnerName') || ''; } catch {}

  async function getTop() {
    const res = await fetch(`${API}/ranking`);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return res.json();
  }

  // Sube el puntaje. Con sesión: manda el token y el nombre lo pone la API.
  async function subir(puntaje, nombre) {
    const headers = { 'content-type': 'application/json' };
    const u = auth.activo && auth.usuario();
    if (u) headers.authorization = `Bearer ${u.token}`;
    const res = await fetch(`${API}/ranking`, {
      method: 'POST', headers,
      body: JSON.stringify(u ? { puntaje } : { nombre, puntaje }),
    });
    const data = await res.json().catch(() => ({}));
    if (res.status === 401) throw new Error('Inicia sesión para subir tu puntaje');
    if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
    return data;
  }

  function renderList(box, top, me) {
    const list = box.querySelector('.rk-list');
    if (!top.length) {
      list.innerHTML = '<li><span>Todavía no hay puntajes. ¡Sé la primera persona!</span></li>';
      return;
    }
    list.innerHTML = top.slice(0, 5).map((p, i) => {
      const mine = me && p.nombre === me ? ' class="me"' : '';
      return `<li${mine}><span>${i + 1}. ${escapeHtml(p.nombre)}</span><strong>${p.puntaje}</strong></li>`;
    }).join('');
  }

  function aviso(texto) {
    const t = document.createElement('div');
    t.className = 'rk-toast';
    t.setAttribute('role', 'status');
    t.textContent = texto;
    document.body.appendChild(t);
    setTimeout(() => t.remove(), 6000);
  }

  // Al volver del login: subir el puntaje que quedó pendiente
  (async () => {
    if (!auth.activo) return;
    await auth.listo;
    const pendiente = Number(sessionStorage.getItem('rr_pendiente'));
    sessionStorage.removeItem('rr_pendiente');
    const u = auth.usuario();
    if (!u || !pendiente) return;
    try {
      const data = await subir(pendiente);
      aviso(data.record === false
        ? `👋 ¡Hola, ${u.nombre}! Tu récord sigue siendo mejor: estás en el puesto ${data.posicion}.`
        : `🏆 ¡Hola, ${u.nombre}! Subimos tus ${pendiente} puntos: quedaste en el puesto ${data.posicion}.`);
    } catch (err) { aviso(`No se pudo subir: ${err.message}`); }
  })();

  window.addEventListener('roxs:gameover', async (e) => {
    const { score } = e.detail;
    const box = document.createElement('div');
    box.className = 'rk';
    panel.classList.add('rk-on');
    const u = auth.activo && auth.usuario();
    let form;
    if (!auth.activo) {
      form = `<input maxlength="20" placeholder="Tu nombre" aria-label="Tu nombre para el ranking" value="${escapeHtml(lastName)}"><button type="button" class="rk-up">📤 SUBIR</button>`;
    } else if (u) {
      form = `<span class="rk-who">Juegas como <b>${escapeHtml(u.nombre)}</b></span><button type="button" class="rk-up">📤 SUBIR</button>`;
    } else {
      form = `<button type="button" class="rk-login">🔐 INICIA SESIÓN PARA SUBIR</button>`;
    }
    box.innerHTML = `
      <div class="rk-form">${form}</div>
      <div class="rk-msg" aria-live="polite"></div>
      <div class="rk-title">🏆 TOP 5 GLOBAL</div>
      <ol class="rk-list"><li><span>Cargando…</span></li></ol>`;
    results.appendChild(box);
    const msg = box.querySelector('.rk-msg');
    const input = box.querySelector('input');
    const up = box.querySelector('.rk-up');
    const login = box.querySelector('.rk-login');
    if (input) input.addEventListener('keydown', (ev) => { ev.stopPropagation(); if (ev.key === 'Enter') up.click(); });

    try { renderList(box, await getTop()); }
    catch { msg.textContent = 'No se pudo cargar el ranking. Revisa la URL de la API o CORS.'; }

    if (login) login.addEventListener('click', () => {
      sessionStorage.setItem('rr_pendiente', String(score));
      msg.textContent = 'Te llevamos al inicio de sesión…';
      auth.iniciarSesion();
    });

    if (up) up.addEventListener('click', async () => {
      const nombre = input ? input.value.trim() : u.nombre;
      if (!nombre) { msg.textContent = 'Escribe tu nombre primero.'; input.focus(); return; }
      up.disabled = true;
      msg.textContent = 'Subiendo…';
      try {
        const data = await subir(score, nombre);
        if (input) { try { localStorage.setItem('roxsRunnerName', nombre); } catch {} lastName = nombre; }
        msg.textContent = data.record === false
          ? `Tu récord sigue siendo mejor: estás en el puesto ${data.posicion}.`
          : `¡Listo! Quedaste en el puesto ${data.posicion}.`;
        renderList(box, await getTop(), nombre);
      } catch (err) {
        msg.textContent = `No se pudo subir: ${err.message}`;
        up.disabled = false;
      }
    });
  });
})();
