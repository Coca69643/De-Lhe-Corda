// Telas & modais — menu, dossiê (mochila/receitas/missão), configs,
// morte, final, botões de construção.

import { CFG, ITENS, RECEITAS } from '../game/data.js';
import { Input } from '../core/input.js';
import { bus } from '../core/events.js';
import { Audio } from '../core/audio.js';
import { Config, temPartida } from '../core/save.js';
import { Jogo, MISSOES } from '../game/systems.js';

const $ = (id) => document.getElementById(id);

export const Screens = {
  onNovo: null, onContinuar: null, onSairMenu: null,

  init() {
    // ── menu ──
    $('btn-novo').addEventListener('click', () => { Audio.init(); Audio.sfx('clicar'); this.onNovo?.(); });
    $('btn-continuar').addEventListener('click', () => { Audio.init(); Audio.sfx('clicar'); this.onContinuar?.(); });
    $('btn-continuar').disabled = !temPartida();
    $('btn-config').addEventListener('click', () => { Audio.init(); Audio.sfx('clicar'); this.abrir('modal-config'); });
    $('btn-sobre').addEventListener('click', () => { Audio.init(); Audio.sfx('clicar'); this.abrir('modal-sobre'); });

    // chip da missão + botão MOCHILA (Regra 3; MOCHILA antes só funcionava no teclado)
    $('chip-missao').addEventListener('click', () => { Audio.sfx('clicar', 0.7); Input.vibrar(12); this.abrir('modal-inv'); this.abrirAba('missao'); });
    $('btn-mochila').addEventListener('click', () => { Audio.sfx('clicar', 0.7); Input.vibrar(12); this.abrir('modal-inv'); this.abrirAba('mochila'); });

    // ── fechar modais ──
    document.querySelectorAll('[data-fecha]').forEach(b =>
      b.addEventListener('click', () => { Audio.sfx('clicar'); this.fechar(b.dataset.fecha); }));
    document.querySelectorAll('.modal').forEach(m =>
      m.addEventListener('pointerdown', (e) => { if (e.target === m) this.fechar(m.id); }));

    // ── abas do dossiê ──
    document.querySelectorAll('.aba').forEach(a =>
      a.addEventListener('click', () => { Audio.sfx('clicar', 0.7); this.abrirAba(a.dataset.aba); }));

    // ── mochila ──
    bus.on('inv-mudou', () => { if (!$('modal-inv').classList.contains('oculta') && this._aba === 'mochila') this.renderMochila(); });
    bus.on('engrama-mudou', () => { if (this._aba === 'receitas') this.renderReceitas(); });
    bus.on('xp-mudou', () => { if (this._aba === 'receitas') this.renderReceitas(); });
    bus.on('nivel', () => { if (this._aba === 'receitas') this.renderReceitas(); });
    bus.on('abrir-receitas', () => { this.abrir('modal-inv'); this.abrirAba('receitas'); });

    // ── morte / final ──
    $('btn-recomecar').addEventListener('click', () => {
      Audio.sfx('clicar');
      $('tela-morte').classList.add('oculta');
      Jogo.recomecar();
    });
    $('btn-final-menu').addEventListener('click', () => { Audio.sfx('clicar'); this.onSairMenu?.(); });

    // ── construção ──
    $('btn-place-ok').addEventListener('click', () => bus.emit('place-confirmar'));
    $('btn-place-cancel').addEventListener('click', () => { Audio.sfx('clicar'); Jogo.cancelarPlace(); });
    $('btn-place-girar').addEventListener('click', () => { Audio.sfx('clicar', 0.7); bus.emit('place-girar'); });

    // ── config ──
    this._bindConfig();

    // ── pause ──
    $('btn-pause').addEventListener('click', () => { Audio.sfx('clicar'); this.abrir('modal-config'); });

    this._aba = 'mochila';
    this._selSlot = -1;
  },

  // ─────────── modais ───────────
  abrir(id) {
    $(id).classList.remove('oculta');
    bus.emit('ui-aberta', true);
    if (id === 'modal-inv') { this.abrirAba(this._aba); this.renderMochila(); }
  },
  fechar(id) {
    $(id).classList.add('oculta');
    const alguma = [...document.querySelectorAll('.modal')].some(m => !m.classList.contains('oculta'));
    if (!alguma) bus.emit('ui-aberta', false);
  },
  algumaAberta() {
    return [...document.querySelectorAll('.modal')].some(m => !m.classList.contains('oculta')) ||
      !$('tela-morte').classList.contains('oculta') ||
      !$('tela-final').classList.contains('oculta');
  },

  abrirAba(aba) {
    this._aba = aba;
    document.querySelectorAll('.aba').forEach(a => a.classList.toggle('ativa', a.dataset.aba === aba));
    for (const id of ['mochila', 'receitas', 'construir', 'missao'])
      $('aba-' + id).classList.toggle('oculta', id !== aba);
    if (aba === 'mochila') this.renderMochila();
    if (aba === 'receitas') this.renderReceitas();
    if (aba === 'construir') this.renderConstruir();
    if (aba === 'missao') this.renderMissao();
  },

  // ─────────── mochila ───────────
  renderMochila() {
    const grid = $('inv-grid');
    grid.innerHTML = '';
    Jogo.slots.forEach((s, i) => {
      const d = document.createElement('div');
      d.className = 'inv-slot' + (this._selSlot === i ? ' selecionado' : '');
      if (s) {
        const def = ITENS[s.id];
        d.innerHTML = `${def?.icone || '?'}<span class="qtd">${s.qtd > 1 ? s.qtd : ''}</span>`;
        d.addEventListener('click', () => { Audio.sfx('clicar', 0.6); this._selSlot = i; this.renderMochila(); this.renderDetalhe(); });
      } else {
        d.addEventListener('click', () => { this._selSlot = i; this.renderMochila(); this.renderDetalhe(); });
      }
      grid.appendChild(d);
    });
    this.renderDetalhe();
  },

  renderDetalhe() {
    const i = this._selSlot;
    const s = i >= 0 ? Jogo.slots[i] : null;
    const ic = $('det-icone'), nm = $('det-nome'), ds = $('det-desc'), ac = $('det-acoes');
    ac.innerHTML = '';
    if (!s) {
      ic.textContent = '—';
      nm.textContent = i >= 0 ? 'Slot vazio' : 'Toque num item';
      ds.textContent = 'para ver os detalhes da missão.';
      return;
    }
    const def = ITENS[s.id];
    ic.textContent = def?.icone || '?';
    nm.textContent = def?.nome || s.id;
    let extra = '';
    if (def?.dur !== undefined) extra = `\nDurabilidade: ${s.dur}/${def.dur}`;
    if (s.id === 'cantil') extra = `\nGoles: ${s.usos ?? 0}/3`;
    ds.textContent = (def?.desc || '') + extra;

    if (def?.tipo === 'comida' || s.id === 'cantil') {
      const b = document.createElement('button');
      b.className = 'mini-btn';
      b.textContent = s.id === 'cantil' ? 'BEBER' : 'COMER';
      b.addEventListener('click', () => { Jogo.usarItem(i); this.renderMochila(); });
      ac.appendChild(b);
    }
    if (i >= CFG.QNT_HOTBAR) {
      const b = document.createElement('button');
      b.className = 'mini-btn';
      b.textContent = 'MANDAR P/ BARRA ⇄';
      b.addEventListener('click', () => {
        const tmp = Jogo.slots[Jogo.sel];
        Jogo.slots[Jogo.sel] = Jogo.slots[i];
        Jogo.slots[i] = tmp;
        bus.emit('inv-mudou');
        this.renderMochila();
        Audio.sfx('clicar');
      });
      ac.appendChild(b);
    } else {
      const b = document.createElement('button');
      b.className = 'mini-btn';
      b.textContent = 'EQUIPADO (BARRA ' + (i + 1) + ')';
      b.disabled = true;
      ac.appendChild(b);
    }
  },

  // ─────────── receitas ───────────
  _linhaReceita(rec, modo) {
    const v = Jogo.podeCraft(rec);
    const aprendida = Jogo.desbloq.has(rec.id);
    const podeAprender = !aprendida && Jogo.nivel >= rec.nv && Jogo.pontos >= rec.pts;
    const div = document.createElement('div');
    div.className = 'receita' + (!aprendida ? ' bloqueada' : '');
    const icone = Jogo.recIcone(rec);
    const nome = Jogo.recNome(rec);
    const custo = rec.custo.map(([id, q]) => {
      const tem = Jogo.conta(id);
      const ok = tem >= q;
      return `<span class="${ok ? '' : 'falta'}">${ITENS[id].icone}${tem}/${q}</span>`;
    }).join(' ');
    let status = '';
    if (Jogo.nivel < rec.nv) status = `<div class="r-nv">🔒 Requer nível ${rec.nv}</div>`;
    else if (!aprendida) status = `<div class="r-nv">Engrama: ${rec.pts} ponto${rec.pts > 1 ? 's' : ''} · ${Jogo.pontos} disponível${Jogo.pontos !== 1 ? 'is' : ''}</div>`;
    else if (rec.est && !Jogo.estacaoPerto(rec.est)) status = `<div class="r-nv">📍 ${rec.est === 'fogueira' ? 'Perto da fogueira' : 'Na bancada'}</div>`;

    div.innerHTML = `
      <div class="r-icone">${icone}</div>
      <div class="r-info">
        <div class="r-nome">${nome}${rec.out[1] > 1 ? ' ×' + rec.out[1] : ''}</div>
        <div class="r-custo">${custo}</div>
        ${status}
      </div>`;

    const btn = document.createElement('button');
    btn.className = 'r-craft';
    if (!aprendida) {
      btn.textContent = 'APRENDER';
      btn.disabled = !podeAprender;
      btn.addEventListener('click', () => { Jogo.aprender(rec.id); this.renderReceitas(); });
    } else {
      btn.textContent = rec.place ? 'COLOCAR' : 'CRAFTAR';
      btn.disabled = !v.ok;
      btn.addEventListener('click', () => {
        if (Jogo.craft(rec)) { this.fechar('modal-inv'); this.renderReceitas(); }
      });
    }
    div.appendChild(btn);
    return div;
  },

  renderReceitas() {
    const box = $('receitas-lista');
    box.innerHTML = '';
    const cab = document.createElement('div');
    cab.style.cssText = 'font-size:13px;margin-bottom:10px;';
    cab.innerHTML = `Pontos de engrama: <b style="color:#b3312c">${Jogo.pontos}</b> · Nível ${Jogo.nivel}`;
    box.appendChild(cab);
    const lista = RECEITAS.filter(r => !r.place);
    // ordena: aprendidas primeiro, depois nível
    lista.sort((a, b) => (Jogo.desbloq.has(b.id) - Jogo.desbloq.has(a.id)) || (a.nv - b.nv));
    for (const rec of lista) box.appendChild(this._linhaReceita(rec));
  },

  renderConstruir() {
    const box = $('construir-lista');
    box.innerHTML = '';
    const cab = document.createElement('div');
    cab.style.cssText = 'font-size:13px;margin-bottom:10px;';
    cab.innerHTML = `Estruturas · pontos: <b style="color:#b3312c">${Jogo.pontos}</b>`;
    box.appendChild(cab);
    for (const rec of RECEITAS.filter(r => r.place)) box.appendChild(this._linhaReceita(rec));
    const d = document.createElement('div');
    d.style.cssText = 'font-size:12px;color:#6b5735;margin-top:8px;';
    d.textContent = 'Após craftar, arraste para posicionar e toque em COLOCAR.';
    box.appendChild(d);
  },

  renderMissao() {
    const box = $('missao-pagina');
    const etapa = Jogo.missao.etapa;
    let html = `<h3>DÊ-LHE CORDA</h3>`;
    MISSOES.forEach((m, i) => {
      const cls = i < etapa ? 'feito' : i === etapa ? 'atual' : '';
      html += `<div class="passo ${cls}">${m.texto}</div>`;
    });
    const p = Jogo.missao.pistas;
    const n = Object.values(p).filter(Boolean).length;
    if (etapa >= 1 && n < 3) {
      html += `<div style="margin-top:10px;font-size:13px;">Peças: ${n}/3 — sob o píer · no toco antigo · na caixa da lagoa</div>`;
    }
    html += `<div style="margin-top:14px;font-size:12px;color:#6b5735;">
      Estatísticas: ${Jogo.stats.colhido} colheitas · ${Jogo.stats.craft} criações ·
      ${Jogo.stats.domado} domadas · ${Jogo.stats.mortes} mortes</div>`;
    box.innerHTML = html;
  },

  // ─────────── config ───────────
  _bindConfig() {
    const slider = (id, chave, fmt = v => v) => {
      const el = $(id), lab = $(id + '-v');
      el.value = Config.dados[chave];
      if (lab) lab.textContent = fmt(Config.dados[chave]);
      el.addEventListener('input', () => {
        Config.set(chave, Number(el.value));
        if (lab) lab.textContent = fmt(el.value);
        if (chave === 'som' || chave === 'musica') Audio.setVol(Config.dados.som / 100, Config.dados.musica / 100);
      });
    };
    slider('cfg-som', 'som');
    slider('cfg-musica', 'musica');
    slider('cfg-camera', 'camera');

    const seg = (id, chave, aoMudar) => {
      const box = $(id);
      box.querySelectorAll('button').forEach(b => {
        b.classList.toggle('ativo', String(Config.dados[chave]) === b.dataset.valor);
        b.addEventListener('click', () => {
          const v = b.dataset.valor === 'auto' || isNaN(Number(b.dataset.valor)) ? b.dataset.valor : Number(b.dataset.valor);
          Config.set(chave, v);
          box.querySelectorAll('button').forEach(x => x.classList.toggle('ativo', x === b));
          Audio.sfx('clicar', 0.7);
          aoMudar?.(v);
        });
      });
    };
    seg('cfg-qualidade', 'qualidade', (v) => bus.emit('qualidade', v));
    seg('cfg-vibracao', 'vibracao');
    seg('cfg-fps', 'fps', () => $('hud-fps').classList.toggle('oculta', !Config.dados.fps));
    seg('cfg-mao', 'mao', (v) => bus.emit('mao', v));
    const aplicaJsk = (v) => document.body.classList.toggle('jsk-flutuante', v === 'flutuante');
    aplicaJsk(Config.dados.joystick);
    seg('cfg-joystick', 'joystick', aplicaJsk);
    // Regra 7: escala do HUD e tamanho do texto (padrão = normal, sem mexer)
    const aplicaHud = (v) => document.body.classList.toggle('hud-grande', v === 'grande');
    const aplicaTexto = (v) => document.body.classList.toggle('texto-grande', v === 'grande');
    aplicaHud(Config.dados.hud);
    aplicaTexto(Config.dados.texto);
    seg('cfg-hud', 'hud', aplicaHud);
    seg('cfg-texto', 'texto', aplicaTexto);
    // Regra 8: ritmo (Tranquilo/Normal/Difícil)
    seg('cfg-dific', 'dific');
  },

  // ─────────── telas ───────────
  mostrarMorte(razao) {
    $('morte-razao').textContent = razao || 'A corda se rompeu. O tempo parou de novo.';
    $('tela-morte').classList.remove('oculta');
    bus.emit('ui-aberta', true);
  },
  esconderMorte() {
    $('tela-morte').classList.add('oculta');
    bus.emit('ui-aberta', false);
  },
  mostrarFinal(stats) {
    $('final-stats').innerHTML = stats;
    $('tela-final').classList.remove('oculta');
    bus.emit('ui-aberta', true);
  },
};
