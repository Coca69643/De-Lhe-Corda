// ═══════════════════════════════════════════════════════
// ENTRADA — joystick virtual, arrasto de câmera, teclado.
// Pointer Events (multitouch) + fallback de teclas p/ desktop.
// ═══════════════════════════════════════════════════════

import { Config } from './save.js';

export const Input = {
  move: { x: 0, y: 0 },          // vetor joystick (-1..1), y p/ cima na tela
  _camDX: 0, _camDY: 0,          // deltas acumulados p/ câmera
  atacar: false,                 // botão de ataque pressionado (segurar)
  interagirReq: false,           // pedido de interação (edge)
  hotbarSel: 0,
  keys: {},
  _joyId: null, _camId: null,
  _joyBase: { x: 0, y: 0 }, _raio: 46,
  onHotbar: null, onAtacar: null, onInteragir: null, onAbrirMochila: null, onEsc: null, onToqueMundo: null,

  init(palco) {
    const zona = document.getElementById('hud-joystick');
    const knob = document.getElementById('joystick-knob');
    const base = document.getElementById('joystick-base');

    // — joystick —
    // modo flutuante (Regra 2): a base nasce onde o dedo toca;
    // modo fixo: base na posição fixa do CSS.
    zona.addEventListener('pointerdown', (e) => {
      if (this._joyId !== null) return;
      this._joyId = e.pointerId;
      if (Config.dados.joystick !== 'fixo') {
        const raio = base.offsetWidth / 2 || 59;
        const zr = zona.getBoundingClientRect();
        const cx = Math.min(Math.max(e.clientX, zr.left + raio + 4), zr.right - raio - 4);
        const cy = Math.min(Math.max(e.clientY, zr.top + raio + 56), zr.bottom - raio - 4);
        base.style.left = (cx - raio) + 'px';
        base.style.top = (cy - raio) + 'px';
        base.style.right = 'auto';
        base.style.bottom = 'auto';
        zona.classList.add('ativo');
      }
      const r = base.getBoundingClientRect();
      this._joyBase.x = r.left + r.width / 2;
      this._joyBase.y = r.top + r.height / 2;
      try { zona.setPointerCapture(e.pointerId); } catch (err) { /* ponteiro sintético */ }
      this._atualiza(e.clientX, e.clientY, knob);
      e.preventDefault();
    });
    zona.addEventListener('pointermove', (e) => {
      if (e.pointerId !== this._joyId) return;
      this._atualiza(e.clientX, e.clientY, knob);
    });
    const solta = (e) => {
      if (e.pointerId !== this._joyId) return;
      this._joyId = null; this.move.x = 0; this.move.y = 0;
      knob.style.transform = 'translate(0px,0px)';
      zona.classList.remove('ativo'); // flutuante: some no repouso
    };
    zona.addEventListener('pointerup', solta);
    zona.addEventListener('pointercancel', solta);

    // — câmera (arrasto no palco) —
    palco.addEventListener('pointerdown', (e) => {
      if (this._camId !== null) return;
      this._camId = e.pointerId; this._camX = e.clientX; this._camY = e.clientY;
      this._camSX = e.clientX; this._camSY = e.clientY; this._camT = performance.now();
      palco.setPointerCapture(e.pointerId);
    });
    palco.addEventListener('pointermove', (e) => {
      if (e.pointerId !== this._camId) return;
      const sens = (Config.dados.camera / 80) * 0.0052;
      this._camDX += (e.clientX - this._camX) * sens;
      this._camDY += (e.clientY - this._camY) * sens;
      this._camX = e.clientX; this._camY = e.clientY;
    });
    const soltaCam = (e) => {
      if (e.pointerId !== this._camId) return;
      // toque curto e firme no mundo = interagir com o objeto ali perto
      // (Regra 4: tocar no objeto interage, sem botão extra)
      const dt = performance.now() - (this._camT || 0);
      const mov = Math.hypot(e.clientX - (this._camSX ?? e.clientX), e.clientY - (this._camSY ?? e.clientY));
      if (dt < 280 && mov < 12) this.onToqueMundo?.({ x: e.clientX, y: e.clientY });
      this._camId = null;
    };
    palco.addEventListener('pointerup', soltaCam);
    palco.addEventListener('pointercancel', soltaCam);

    // — botão de ação único contextual (Regra 3) —
    // modo 'interagir' (HUD decide): pede interação; senão: segurar = atacar
    const bAcao = document.getElementById('btn-acao');
    bAcao.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      if (bAcao.dataset.modo === 'interagir') this.interagirReq = true;
      else this.atacar = true;
    });
    for (const ev of ['pointerup', 'pointercancel', 'pointerleave'])
      bAcao.addEventListener(ev, () => { this.atacar = false; });

    // — teclado (desktop) —
    window.addEventListener('keydown', (e) => {
      if (e.repeat) return;
      this.keys[e.code] = true;
      if (e.code === 'Space') { this.atacar = true; e.preventDefault(); }
      if (e.code === 'KeyE') this.interagirReq = true;
      if (e.code === 'KeyI' || e.code === 'KeyM') this.onAbrirMochila?.();
      if (e.code === 'Escape') this.onEsc?.();
      if (/^Digit[1-6]$/.test(e.code)) this._sel(Number(e.code.slice(5)) - 1);
      if (e.code === 'KeyQ') this._sel((this.hotbarSel + 5) % 6);
    });
    window.addEventListener('keyup', (e) => {
      this.keys[e.code] = false;
      if (e.code === 'Space') this.atacar = false;
    });
    // mouse p/ câmera em desktop
    palco.addEventListener('wheel', (e) => { this._camDY += e.deltaY * 0.0012; }, { passive: true });

    window.addEventListener('contextmenu', (e) => e.preventDefault());
  },

  _atualiza(cx, cy, knob) {
    let dx = cx - this._joyBase.x, dy = cy - this._joyBase.y;
    const d = Math.hypot(dx, dy);
    const r = this._raio;
    if (d > r) { dx = dx / d * r; dy = dy / d * r; }
    knob.style.transform = `translate(${dx}px,${dy}px)`;
    this.move.x = dx / r;
    this.move.y = -dy / r;
  },

  _sel(i) { this.hotbarSel = i; this.onHotbar?.(i); },

  // teclado move
  _moveTeclado() {
    let x = 0, y = 0;
    if (this.keys['KeyW'] || this.keys['ArrowUp']) y += 1;
    if (this.keys['KeyS'] || this.keys['ArrowDown']) y -= 1;
    if (this.keys['KeyA'] || this.keys['ArrowLeft']) x -= 1;
    if (this.keys['KeyD'] || this.keys['ArrowRight']) x += 1;
    if (x || y) { const n = Math.hypot(x, y); return { x: x / n, y: y / n }; }
    return null;
  },

  // vetor de movimento já relativo à câmera (yaw)
  // frente da câmera = (-sin yaw, -cos yaw) · direita = (cos yaw, -sin yaw)
  moveRelativo(yaw) {
    let mx = this.move.x, my = this.move.y;
    const tk = this._moveTeclado();
    if (tk) { mx = tk.x; my = tk.y; }
    const n = Math.hypot(mx, my);
    if (n > 1) { mx /= n; my /= n; }
    const s = Math.sin(yaw), c = Math.cos(yaw);
    return { x: mx * c - my * s, y: -mx * s - my * c, forca: Math.min(1, n) };
  },

  consomeCam() { const d = { dx: this._camDX, dy: this._camDY }; this._camDX = 0; this._camDY = 0; return d; },
  consomeInteragir() { const v = this.interagirReq; this.interagirReq = false; return v; },

  vibrar(ms) {
    if (Config.dados.vibracao && navigator.vibrate) { try { navigator.vibrate(ms); } catch (e) {} }
  },
};
