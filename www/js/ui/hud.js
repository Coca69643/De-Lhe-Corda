// HUD — barras, relógio, missão, hotbar, notificações, dicas.

import { CFG, ITENS } from '../game/data.js';
import { bus } from '../core/events.js';
import { Jogo } from '../game/systems.js';
import { Ciclo } from '../world/daynight.js';
import { Criaturas } from '../game/creatures.js';
import { Config } from '../core/save.js';
import { Input } from '../core/input.js';

const $ = (id) => document.getElementById(id);

export const HUD = {
  _notifCd: 0, _fps: 60, _fpsT: 0, _fpsN: 0, _labelCd: 0, _repousoT: 0,
  _dicaIdx: 0, _dicaT: 0, _dicasMostradas: new Set(),
  dicas: [
    'Joystick à esquerda · arraste a tela para a câmera',
    'ATAQUE perto de árvores e pedras colhe materiais',
    'Beba na lagoa · coma frutas antes da fome bater',
    'Receitas ficam em MOCHILA › RECEITAS',
    'À noite, uma fogueira acende o escuro',
  ],

  init() {
    // hotbar
    const hb = $('hud-hotbar');
    hb.innerHTML = '';
    for (let i = 0; i < CFG.QNT_HOTBAR; i++) {
      const d = document.createElement('div');
      d.className = 'slot' + (i === 0 ? ' ativo' : '');
      d.dataset.i = i;
      d.innerHTML = `<span class="tecla">${i + 1}</span><span class="ico"></span><span class="qtd"></span>`;
      d.addEventListener('pointerdown', (e) => { e.preventDefault(); Input.vibrar(10); Jogo.equipar(i); this.renderHotbar(); });
      hb.appendChild(d);
    }
    this.renderHotbar();

    // notificações
    bus.on('notif', ({ txt, tipo }) => this.notificar(txt, tipo));
    bus.on('inv-mudou', () => this.renderHotbar());
    bus.on('equipou', () => this.renderHotbar());
    bus.on('xp-mudou', () => this.renderXp());

    // fps toggle
    $('hud-fps').classList.toggle('oculta', !Config.dados.fps);

    // repouso do HUD (Regra 3): qualquer toque/tecla acorda
    const acorda = () => {
      this._repousoT = 0;
      $('hud').classList.remove('repouso');
    };
    for (const ev of ['pointerdown', 'keydown', 'wheel'])
      window.addEventListener(ev, acorda, { passive: true, capture: true });
  },

  notificar(txt, tipo = '') {
    const box = $('hud-notificacoes');
    const n = document.createElement('div');
    n.className = 'notificacao ' + tipo;
    n.textContent = (tipo === 'ruim' ? '⚠ ' : tipo === 'bom' ? '✓ ' : '') + txt; // ícone + cor (nada só-por-cor)
    box.appendChild(n);
    while (box.children.length > 3) box.removeChild(box.firstChild);
    setTimeout(() => n.remove(), 1700); /* aviso curto: 1 linha, ~1,6 s (Regra 3) */
  },

  mostrarDica(txt) {
    const d = $('hud-dica');
    d.textContent = txt;
    d.classList.remove('oculta');
    clearTimeout(this._dicaTo);
    this._dicaTo = setTimeout(() => d.classList.add('oculta'), 3600);
  },

  renderHotbar() {
    const slots = document.querySelectorAll('#hud-hotbar .slot');
    slots.forEach((el, i) => {
      const s = Jogo.slots[i];
      const ico = el.querySelector('.ico');
      const qtd = el.querySelector('.qtd');
      let dur = el.querySelector('.dur');
      if (s) {
        const def = ITENS[s.id];
        ico.textContent = def?.icone || '?';
        qtd.textContent = s.qtd > 1 ? s.qtd : '';
        if (def?.dur !== undefined) {
          if (!dur) { dur = document.createElement('div'); dur.className = 'dur'; dur.innerHTML = '<i></i>'; el.appendChild(dur); }
          dur.querySelector('i').style.width = Math.max(0, Math.min(100, (s.dur / def.dur) * 100)) + '%';
        } else if (dur) dur.remove();
        if (s.id === 'cantil') qtd.textContent = '●'.repeat(s.usos ?? 0) || '○';
      } else {
        ico.textContent = ''; qtd.textContent = '';
        if (dur) dur.remove();
      }
      el.classList.toggle('ativo', i === Jogo.sel);
    });
  },

  renderXp() {
    $('nivel-num').textContent = Jogo.nivel;
    const alvo = CFG.XP_BASE + Jogo.nivel * CFG.XP_MULT;
    $('xp-fill').style.width = Math.min(100, (Jogo.xp / alvo) * 100) + '%';
  },

  update(dt, ctx) {
    const j = Jogo;
    // vitais
    const setBar = (id, v, max, warna) => {
      const fill = document.querySelector(`#${id} .v-fill`);
      const pct = Math.max(0, Math.min(100, (v / max) * 100));
      fill.style.width = pct + '%';
      fill.classList.toggle('blink', pct < (warna ?? 22));
    };
    setBar('v-vida', j.vida, CFG.VIDA_MAX, 25);
    setBar('v-fome', j.fome, CFG.FOME_MAX, 18);
    setBar('v-sede', j.sede, CFG.SEDE_MAX, 18);
    setBar('v-vigor', j.vigor, CFG.VIGOR_MAX, 1000);
    if (this._xpDirty !== j.xp + j.nivel * 1000) { this._xpDirty = j.xp + j.nivel * 1000; this.renderXp(); }

    // relógio
    $('relogio-hora').textContent = Ciclo.horaTexto();
    $('relogio-icone').textContent = Ciclo.icone();

    // missão
    const obj = j.objetivo();
    let alvo = null;
    if (obj.x !== undefined) alvo = { x: obj.x, z: obj.z };
    else if (obj.criaturaSelva) {
      let dm = Infinity;
      for (const c of Criaturas.lista) {
        if (!c.vivo || c.tamada || c.boss) continue;
        const d = Math.hypot(c.grupo.position.x - ctx.px, c.grupo.position.z - ctx.pz);
        if (d < dm) { dm = d; alvo = { x: c.grupo.position.x, z: c.grupo.position.z }; }
      }
    }
    // chip "!" (Regra 3): rótulo acessível = texto da missão; seta = direção
    const chip = $('chip-missao');
    if (chip.getAttribute('aria-label') !== obj.texto) chip.setAttribute('aria-label', obj.texto);
    if (alvo) {
      const fAng = Math.atan2(-Math.sin(ctx.yaw), -Math.cos(ctx.yaw));
      const tAng = Math.atan2(alvo.x - ctx.px, alvo.z - ctx.pz);
      let rel = tAng - fAng;
      while (rel > Math.PI) rel -= Math.PI * 2;
      while (rel < -Math.PI) rel += Math.PI * 2;
      $('quest-seta').style.transform = `rotate(${rel * 180 / Math.PI}deg)`;
      $('quest-seta').style.opacity = 1;
    } else $('quest-seta').style.opacity = 0.25;

    // botão de ação único contextual (Regra 3): colher/beber/abrir… ou ATAQUE
    this._labelCd -= dt;
    if (this._labelCd <= 0) {
      this._labelCd = 0.18;
      const it = ctx.labelInteracao?.();
      const b = $('btn-acao');
      if (it && !Jogo.morto) {
        if (b.dataset.modo !== 'interagir') {
          b.dataset.modo = 'interagir';
          b.classList.add('interagir');
          b.classList.remove('atacar');
          b._rot = null;
        }
        if (b._rot !== it.rotulo) { b._rot = it.rotulo; b.textContent = it.rotulo; }
      } else if (b.dataset.modo !== 'atacar') {
        b.dataset.modo = 'atacar';
        b.classList.remove('interagir');
        b.classList.add('atacar');
        b._rot = 'ATAQUE';
        b.textContent = 'ATAQUE';
      }
    }

    // repouso: recolhe o HUD após 4,5 s sem toque (Regra 3)
    if (ctx.emJogo && !Jogo.morto) {
      this._repousoT += dt;
      if (this._repousoT > 4.5) $('hud').classList.add('repouso');
    }

    // fps
    if (Config.dados.fps) {
      this._fpsN++; this._fpsT += dt;
      if (this._fpsT >= 0.5) {
        this._fps = Math.round(this._fpsN / this._fpsT);
        this._fpsT = 0; this._fpsN = 0;
        const el = $('hud-fps');
        el.textContent = this._fps + ' fps';
        el.style.color = this._fps >= 50 ? '#9fe08a' : this._fps >= 30 ? '#e8c33d' : '#e74c3c';
      }
    }

    // dicas (Regra 6): a 1ª presa à 1ª ação (andar/atacar) — 1 linha,
    // some sozinha; as demais a cada 20 s
    if (ctx.emJogo && !Jogo.morto) {
      if (this._dicaIdx === 0) {
        if (Input.move.x || Input.move.y || Input.atacar) {
          this.mostrarDica(this.dicas[0]);
          this._dicaIdx = 1;
          this._dicaT = 0;
        }
      } else {
        this._dicaT += dt;
        if (this._dicaT > 20 && this._dicaIdx < this.dicas.length) {
          this._dicaT = 0;
          this.mostrarDica(this.dicas[this._dicaIdx++]);
        }
      }
    }

    // modo construção
    const place = $('hud-place');
    if (Jogo.place && place.classList.contains('oculta')) place.classList.remove('oculta');
    if (!Jogo.place && !place.classList.contains('oculta')) place.classList.add('oculta');
  },
};
