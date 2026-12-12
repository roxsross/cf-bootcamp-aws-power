// ROXS RUNNER · ranking global (Amplify Gen 3)
// Llamamos a dos funciones de PostgreSQL por la API de datos de Amplify (backend.rpc):
//   top_ranking()                  → el top 10, público
//   subir_puntaje(puntaje, nombre) → guarda tu mejor puntaje (necesita sesión)
// Las dos están en migrations/20261211180000_crear_ranking.sql.
import { backend } from './backend.js';
import { usuario, abrirLogin, listo } from './auth.js';

const estilos = `
  .rk { margin-top: 12px; display: flex; flex-direction: column; gap: 8px; width: 100%; max-width: 360px; }
  .rk-form { display: flex; gap: 6px; align-items: center; }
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
`;

const escapeHtml = (t) => String(t).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

async function getTop() {
  const { data, error } = await backend.rpc('top_ranking');
  if (error) throw new Error(error.message);
  return data || [];
}

async function subir(puntaje) {
  const u = usuario();
  const { data, error } = await backend.rpc('subir_puntaje', { p_puntaje: puntaje, p_nombre: u?.nombre });
  if (error) throw new Error(error.code === '42501' ? 'Inicia sesión para subir tu puntaje' : error.message);
  return data?.[0] || {};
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

export function iniciarRanking() {
  if (!backend) return;
  const style = document.createElement('style');
  style.textContent = estilos;
  document.head.appendChild(style);
  const results = document.getElementById('panelResults');
  const panel = document.getElementById('panel');
  document.getElementById('primaryBtn').addEventListener('click', () => panel.classList.remove('rk-on'));

  window.addEventListener('roxs:gameover', async (e) => {
    const { score } = e.detail;
    await listo;
    const box = document.createElement('div');
    box.className = 'rk';
    panel.classList.add('rk-on');
    box.innerHTML = `
      <div class="rk-form"></div>
      <div class="rk-msg" aria-live="polite"></div>
      <div class="rk-title">🏆 TOP 5 GLOBAL</div>
      <ol class="rk-list"><li><span>Cargando…</span></li></ol>`;
    results.appendChild(box);
    const form = box.querySelector('.rk-form');
    const msg = box.querySelector('.rk-msg');

    const subirAhora = async (boton) => {
      if (boton) boton.disabled = true;
      msg.textContent = 'Subiendo…';
      try {
        const data = await subir(score);
        msg.textContent = data.record === false
          ? `Tu récord sigue siendo mejor: estás en el puesto ${data.posicion}.`
          : `¡Listo! Quedaste en el puesto ${data.posicion} de ${data.total}.`;
        renderList(box, await getTop(), data.nombre);
        if (boton) boton.remove();
      } catch (err) {
        msg.textContent = `No se pudo subir: ${err.message}`;
        if (boton) boton.disabled = false;
      }
    };

    const pintarForm = () => {
      const u = usuario();
      form.innerHTML = u
        ? `<span class="rk-who">Juegas como <b>${escapeHtml(u.nombre)}</b></span><button type="button" class="rk-up">📤 SUBIR</button>`
        : '<button type="button" class="rk-login">🔐 INICIA SESIÓN PARA SUBIR</button>';
      const up = form.querySelector('.rk-up');
      const login = form.querySelector('.rk-login');
      if (up) up.addEventListener('click', () => subirAhora(up));
      // Sin redirección: el login se abre encima del juego y, al entrar, sube el puntaje
      if (login) login.addEventListener('click', async () => {
        if (await abrirLogin()) { pintarForm(); subirAhora(form.querySelector('.rk-up')); }
      });
    };
    pintarForm();

    try { renderList(box, await getTop()); }
    catch { msg.textContent = 'No se pudo cargar el ranking.'; }
  });
}
