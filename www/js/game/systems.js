// ═══════════════════════════════════════════════════════
// SISTEMAS — inventário, XP/engramas, receitas, construção,
// missões (Dê-lhe Corda), morte/mala, interações.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { CFG, ITENS, RECEITAS, xpProximo } from './data.js';
import { bus } from '../core/events.js';
import { Audio } from '../core/audio.js';
import { World } from '../world/worldgen.js';
import { Ciclo } from '../world/daynight.js';

export const MISSOES = [
  { id: 'cidade',   texto: 'Explore as ruínas da ilha',            alvoKey: 'vila' },
  { id: 'pistas',   texto: 'Reúna as 3 peças do grande relógio',  alvoKey: 'vila' },
  { id: 'domar',    texto: 'Domine uma criatura da ilha',         alvoKey: null },
  { id: 'gato',     texto: 'Enfrente o Gato na praça — à noite',  alvoKey: 'vila' },
  { id: 'sino',     texto: 'Dê corda ao grande relógio',          alvoKey: 'vila' },
  { id: 'fim',      texto: 'Tempo refeito',                       alvoKey: null },
];

// alvo do waypoint em coordenadas DO MUNDO GERADO (nunca do mapa antigo)
export function alvoMundo(m) {
  if (!m) return null;
  if (!m.alvoKey) return null;
  const l = World.layout;
  if (!l) return null;
  switch (m.alvoKey) {
    case 'spawn': return [l.spawn.x, l.spawn.z];
    case 'pier': {
      const p = l.pois.pier;
      return p ? [(p.ax + p.bx) / 2, (p.az + p.bz) / 2] : null;
    }
    case 'vila': return l.pois.vila ? [l.pois.vila.x, l.pois.vila.z] : null;
    case 'torre': return l.pois.torre ? [l.pois.torre.x, l.pois.torre.z] : null;
    default: return null;
  }
}

export const Jogo = {
  // — estado persistente —
  slots: null, sel: 0,
  vida: CFG.VIDA_MAX, fome: CFG.FOME_MAX, sede: CFG.SEDE_MAX, vigor: CFG.VIGOR_MAX,
  xp: 0, nivel: 1, pontos: 0, desbloq: null,
  estruturas: [], mala: null, respawn: null,
  missao: { etapa: 0, pistas: { pier: false, trunk: false, crate: false }, domou: false, bossMorreu: false, sinoTocado: false },
  stats: { colhido: 0, craft: 0, domado: 0, mortes: 0, inicio: 0 },
  place: null,       // {rec} em modo construção
  morto: false,
  seed: 1,
  // elenco (save 1.3.x migra com estes padrões)
  personagemAtivo: 'relogio',
  desbloqueados: ['relogio'],
  moedas: 0,

  init() {
    if (this._iniciado) return;
    this._iniciado = true;
    this.slots = new Array(CFG.QNT_SLOTS).fill(null);
    this.desbloq = new Set(['machado_madeira', 'picareta_madeira']);
    this.stats.inicio = Date.now();
    // escuta eventos externos (uma única vez)
    bus.on('pista-pegou', (k) => this.pegouPista(k));
    bus.on('boss-morto', () => {
      this.missao.bossMorreu = true;
      if (this.missao.etapa === 3) this.avancar();
      if (World.sino) World.sino.visible = true;
      Audio.sfx('vitoria');
      this.notificar('A sombra fugiu! O grande relógio apareceu na praça.', 'bom');
    });
    bus.on('criatura-domada', () => {
      this.missao.domou = true;
      this.ganharXp(70, 'doma');
      if (this.missao.etapa === 2) this.avancar();
      Audio.sfx('domar');
      this.notificar('Criatura domada! Ela lhe seguirá.', 'bom');
    });
  },

  // zera o estado para um caso novo
  reset() {
    for (const e of this.estruturas) {
      World.raiz?.remove(e.grupo);
      if (e._luzRef) Ciclo.removerLuz(e._luzRef);
    }
    if (this.malaGrupo) World.raiz?.remove(this.malaGrupo);
    this.estruturas = [];
    this.mala = null; this.malaGrupo = null;
    this.respawn = null; this.place = null;
    this.slots = new Array(CFG.QNT_SLOTS).fill(null);
    this.sel = 0;
    this.vida = CFG.VIDA_MAX; this.fome = CFG.FOME_MAX;
    this.sede = CFG.SEDE_MAX; this.vigor = CFG.VIGOR_MAX;
    this.xp = 0; this.nivel = 1; this.pontos = 0;
    this.desbloq = new Set(['machado_madeira', 'picareta_madeira']);
    this.missao = { etapa: 0, pistas: { pier: false, trunk: false, crate: false }, domou: false, bossMorreu: false, sinoTocado: false };
    this.stats = { colhido: 0, craft: 0, domado: 0, mortes: 0, inicio: Date.now() };
    this.morto = false;
    this.seed = 0;
  },

  // ───────── INVENTÁRIO ─────────
  add(id, qtd = 1, silencioso = false) {
    const def = ITENS[id]; if (!def) return false;
    let rest = qtd;
    // empilha
    for (let i = 0; i < this.slots.length && rest > 0; i++) {
      const s = this.slots[i];
      if (s && s.id === id && s.qtd < def.stack) {
        const cabe = Math.min(def.stack - s.qtd, rest);
        s.qtd += cabe; rest -= cabe;
      }
    }
    // novos slots
    for (let i = 0; i < this.slots.length && rest > 0; i++) {
      if (!this.slots[i]) {
        const cabe = Math.min(def.stack, rest);
        this.slots[i] = { id, qtd: cabe, dur: def.dur ?? undefined, usos: def.usos ?? undefined };
        rest -= cabe;
      }
    }
    if (rest > 0) { if (!silencioso) { Audio.sfx('erro'); this.notificar('Mochila cheia!', 'ruim'); } return false; }
    if (!silencioso && qtd > 0) bus.emit('inv-mudou');
    return rest === 0;
  },

  conta(id) {
    let n = 0;
    for (const s of this.slots) if (s && s.id === id) n += s.qtd;
    return n;
  },

  remover(id, qtd = 1) {
    if (this.conta(id) < qtd) return false;
    let rest = qtd;
    for (let i = this.slots.length - 1; i >= 0 && rest > 0; i--) {
      const s = this.slots[i];
      if (s && s.id === id) {
        const tira = Math.min(s.qtd, rest);
        s.qtd -= tira; rest -= tira;
        if (s.qtd <= 0) this.slots[i] = null;
      }
    }
    bus.emit('inv-mudou');
    return rest === 0;
  },

  gastarDur(slot, quanto = 1) {
    if (!slot || slot.dur === undefined) return;
    slot.dur -= quanto;
    if (slot.dur <= 0) {
      const nome = ITENS[slot.id].nome;
      const idx = this.slots.indexOf(slot);
      if (idx >= 0) this.slots[idx] = null;
      Audio.sfx('quebrar');
      this.notificar(`${nome} quebrou!`, 'ruim');
      bus.emit('inv-mudou');
    }
  },

  itemSel() { return this.slots[this.sel] || null; },

  equipar(i) {
    if (i < 0 || i >= CFG.QNT_HOTBAR) return;
    this.sel = i;
    Audio.sfx('clicar', 0.6);
    bus.emit('equipou', this.slots[i]);
  },

  usarItem(idx) {
    const s = this.slots[idx]; if (!s) return;
    const def = ITENS[s.id];
    if (def.tipo === 'comida') {
      if (this.fome >= CFG.FOME_MAX - 1 && this.sede >= CFG.SEDE_MAX - 1) { this.notificar('Você não tem fome agora.'); return; }
      this.fome = Math.min(CFG.FOME_MAX, this.fome + (def.fome || 0));
      this.sede = Math.min(CFG.SEDE_MAX, this.sede + (def.sede || 0));
      if (def.risco && Math.random() < 0.3) { this.vida = Math.max(1, this.vida - 6); this.notificar('Carne crua… o estômago protestou.', 'ruim'); }
      s.qtd--; if (s.qtd <= 0) this.slots[idx] = null;
      Audio.sfx('comer');
      bus.emit('inv-mudou');
    } else if (s.id === 'cantil') {
      if (this.sede >= CFG.SEDE_MAX - 1) { this.notificar('Você não tem sede.'); return; }
      if ((s.usos ?? 0) <= 0) { this.notificar('Cantil vazio — reabasteça numa lagoa.', 'ruim'); Audio.sfx('erro'); return; }
      this.sede = Math.min(CFG.SEDE_MAX, this.sede + 34);
      s.usos--;
      Audio.sfx('beber');
      bus.emit('inv-mudou');
    } else {
      this.notificar('Use isto na barra de ações.');
    }
  },

  refillCantil() {
    let achou = false;
    for (const s of this.slots) {
      if (s && s.id === 'cantil' && (s.usos ?? 0) < 3) { s.usos = 3; achou = true; }
    }
    if (achou) { Audio.sfx('beber'); this.notificar('Cantil reabastecido!', 'bom'); bus.emit('inv-mudou'); }
    return achou;
  },

  // ───────── XP / ENGRAMAS ─────────
  ganharXp(n, motivo = '') {
    if (this.morto) return;
    this.xp += Math.round(n);
    let subiu = false;
    while (this.xp >= xpProximo(this.nivel)) {
      this.xp -= xpProximo(this.nivel);
      this.nivel++;
      this.pontos += CFG.PONTOS_POR_NIVEL;
      subiu = true;
    }
    if (subiu) {
      Audio.sfx('nivel');
      this.notificar(`NÍVEL ${this.nivel}! +${CFG.PONTOS_POR_NIVEL} engrama`, 'bom');
      bus.emit('nivel', this.nivel);
    }
    bus.emit('xp-mudou');
  },

  aprender(recId) {
    const rec = RECEITAS.find(r => r.id === recId); if (!rec) return false;
    if (this.desbloq.has(recId)) return false;
    if (this.nivel < rec.nv || this.pontos < rec.pts) { Audio.sfx('erro'); return false; }
    this.pontos -= rec.pts;
    this.desbloq.add(recId);
    Audio.sfx('aprender');
    this.notificar(`Receita aprendida: ${rec.nome || ITENS[rec.out[0]]?.nome || rec.id}`, 'bom');
    bus.emit('engrama-mudou');
    return true;
  },

  // ───────── RECEITAS ─────────
  recNome(rec) { return rec.nome || ITENS[rec.out[0]]?.nome || rec.id; },
  recIcone(rec) { return rec.place ? (rec.id === 'fogueira' ? '🔥' : rec.id === 'bancada' ? '🛠️' : '🏠') : ITENS[rec.out[0]]?.icone || '📦'; },

  estacaoPerto(tipo) {
    const p = this._pos?.() || { x: 0, z: 0 };
    for (const e of this.estruturas)
      if (e.tipo === tipo && Math.hypot(e.grupo.position.x - p.x, e.grupo.position.z - p.z) < 4.6) return e;
    return null;
  },

  podeCraft(rec) {
    if (!this.desbloq.has(rec.id)) return { ok: false, motivo: 'Aprenda o engrama' };
    if (this.nivel < rec.nv) return { ok: false, motivo: `Nível ${rec.nv}` };
    if (rec.est && !this.estacaoPerto(rec.est)) return { ok: false, motivo: rec.est === 'fogueira' ? 'Perto da fogueira' : 'Na bancada' };
    for (const [id, q] of rec.custo) if (this.conta(id) < q) return { ok: false, motivo: 'Falta material' };
    return { ok: true, motivo: '' };
  },

  craft(rec) {
    const v = this.podeCraft(rec);
    if (!v.ok) { Audio.sfx('erro'); this.notificar(v.motivo, 'ruim'); return false; }
    if (rec.place) { this.place = { rec }; bus.emit('place-iniciou', rec); return true; }
    for (const [id, q] of rec.custo) this.remover(id, q);
    const [oid, oq] = rec.out;
    if (!this.add(oid, oq)) { // devolve se falhou
      for (const [id, q] of rec.custo) this.add(id, q);
      return false;
    }
    this.stats.craft++;
    this.ganharXp(9 + rec.nv * 2, 'craft');
    Audio.sfx('craft');
    this.notificar(`Craftou: ${ITENS[oid].nome}${oq > 1 ? ' ×' + oq : ''}`, 'bom');
    bus.emit('craft', rec);
    return true;
  },

  // ───────── CONSTRUÇÃO ─────────
  cancelarPlace() { if (this.place) { this.place = null; bus.emit('place-cancelou'); } },

  confirmarPlace(x, z, rot) {
    if (!this.place) return false;
    const tipo = this.place.rec.id;
    const est = World.criarEstrutura(tipo);
    est.tipo = tipo;
    // validação (nada é cobrado nem aplanado até passar em tudo)
    if (World.bloqueado(x, z, est.raioCol + 0.4)) { Audio.sfx('erro'); this.notificar('Não dá pra colocar aí.', 'ruim'); return false; }
    // discos de aplanamento (raioCol + 3) precisam ficar separados
    for (const e of this.estruturas)
      if (Math.hypot(e.grupo.position.x - x, e.grupo.position.z - z) < e.raioCol + est.raioCol + 6) {
        Audio.sfx('erro'); this.notificar('Muito perto de outra estrutura.', 'ruim'); return false;
      }
    // sítio: aplane o terreno sob a base (desnível ≤ 0,3 m) ou rejeite
    const y = World.aplanarSitio(x, z, est.raioCol);
    if (y === null) { Audio.sfx('erro'); this.notificar('Terreno irregular demais pra construir aqui.', 'ruim'); return false; }
    for (const [id, q] of this.place.rec.custo) this.remover(id, q);
    est.grupo.position.set(x, y, z);
    est.grupo.rotation.y = rot || 0;
    World.raiz.add(est.grupo);
    World.addCirculo(x, z, est.raioCol * 0.75);
    if (est.luz) { est._luzRef = { grupo: est.grupo, raio: est.raioLuz }; Ciclo.registrarLuz(est._luzRef); }
    this.estruturas.push(est);
    this.place = null;
    this.stats.craft++;
    this.ganharXp(16, 'build');
    Audio.sfx('craft');
    if (tipo === 'cabana') {
      this.respawn = { x, z };
      this.notificar('Cabana pronta! Ponto de retorno definido.', 'bom');
    } else this.notificar('Estrutura colocada!', 'bom');
    bus.emit('place-ok', est);
    return true;
  },

  temFogueiraPerto() { return !!this.estacaoPerto('fogueira'); },

  // ───────── MISSÃO ─────────
  missaoAtual() { return MISSOES[Math.min(this.missao.etapa, MISSOES.length - 1)]; },

  objetivo() {
    const m = this.missaoAtual();
    if (m.id === 'pistas') {
      const falta = Object.entries(this.missao.pistas).filter(([, v]) => !v).map(([k]) => k);
      const k = falta[0];
      const mk = k ? World.marcadores[k] : null;
      return { texto: `${m.texto} (${3 - falta.length}/3)`, ...(mk ? { x: mk.x, z: mk.z } : {}) };
    }
    if (m.id === 'domar') return { texto: m.texto, criaturaSelva: true };
    const a = alvoMundo(m);
    return { texto: m.texto, ...(a ? { x: a[0], z: a[1] } : {}) };
  },

  avancar() {
    this.missao.etapa = Math.min(this.missao.etapa + 1, MISSOES.length - 1);
    // revela envelopes ao entrar na etapa das pistas
    if (this.missaoAtual().id === 'pistas') {
      for (const mk of Object.values(World.marcadores)) if (!mk.pegou) mk.mesh.visible = true;
    }
    Audio.sfx('sininho');
    this.notificar(`NOVA MISSÃO: ${this.missaoAtual().texto}`, 'bom');
    bus.emit('missao', this.missao.etapa);
  },

  checarMissaoCidade(px, pz) {
    if (this.missao.etapa !== 0) return;
    const l = World.layout;
    if (!l?.pois) return;
    for (const v of [l.pois.vila, l.pois.torre]) {
      if (v && Math.hypot(px - v.x, pz - v.z) < 50) { this.avancar(); return; }
    }
  },

  pegouPista(chave) {
    if (this.missao.pistas[chave]) return;
    this.missao.pistas[chave] = true;
    const n = Object.values(this.missao.pistas).filter(Boolean).length;
    Audio.sfx('coletar2');
    this.ganharXp(45, 'pista');
    this.notificar(`Pista encontrada! (${n}/3)`, 'bom');
    if (n >= 3 && this.missao.etapa <= 1) {
      if (this.missao.etapa === 0) this.missao.etapa = 1;
      this.avancar();
    }
    bus.emit('pista', n);
  },

  // ───────── INTERAÇÕES ─────────
  _pos: null,   // injetado pelo main: () => {x,z}

  interacao(px, pz) {
    // 1) envelopes de missão
    for (const [k, mk] of Object.entries(World.marcadores)) {
      if (mk.pegou) continue;
      if (Math.hypot(mk.x - px, mk.z - pz) < CFG.RAIO_INTERACAO)
        return { rotulo: 'PEGAR PEÇA', tipo: 'pista', chave: k };
    }
    // 2) mala
    if (this.mala && Math.hypot(this.mala.x - px, this.mala.z - pz) < CFG.RAIO_INTERACAO)
      return { rotulo: 'ABRIR MALA', tipo: 'mala' };
    // 3) sino
    if (World.sino?.visible && Math.hypot(World.sino.position.x - px, World.sino.position.z - pz) < 4.5 && this.missao.bossMorreu)
      return { rotulo: 'DÊ-LHE CORDA', tipo: 'sino' };
    // 4) recursos colhíveis
    const no = this._noPerto(px, pz);
    if (no) return { rotulo: no.tipo === 'arvore' ? 'CORTAR' : no.tipo === 'pedra' || no.tipo === 'ferro' || no.tipo === 'ouro' ? 'MINERAR' : no.tipo === 'cogumelo' ? 'COLHER' : 'RECOLHER', tipo: 'coleta', no };
    // 5) criatura inconsciente (alimentar)
    const cri = this._criaturaPerto?.(px, pz);
    if (cri && cri.inconsciente) return { rotulo: 'ALIMENTAR', tipo: 'alimentar', cri };
    if (cri && cri.tamada) return { rotulo: cri.seguindo ? 'SEGUIR/AQUI' : 'VOLTAR PRA MIM', tipo: 'pet' };
    // 6) estações
    for (const e of this.estruturas) {
      const d = Math.hypot(e.grupo.position.x - px, e.grupo.position.z - pz);
      if (d < e.raioCol + 2.2) {
        if (e.tipo === 'cabana') return { rotulo: 'SALVAR/DESCANSAR', tipo: 'cabana', e };
        if (e.tipo === 'fogueira') return { rotulo: 'COZINHAR', tipo: 'estacao', e };
        if (e.tipo === 'bancada') return { rotulo: 'TRABALHAR', tipo: 'estacao', e };
      }
    }
    // 7) beber
    const fonte = World.podeBeber(px, pz);
    if (fonte) return { rotulo: this.conta('cantil') ? 'BEBER/CHEIAR' : 'BEBER', tipo: 'beber', fonte };
    return null;
  },

  _noPerto(px, pz) {
    let melhor = null, dm = CFG.RAIO_INTERACAO;
    for (const n of World.nos) {
      if (!n.ativo) continue;
      const d = Math.hypot(n.x - px, n.z - pz) - n.r * 0.5;
      if (d < dm) { dm = d; melhor = n; }
    }
    return melhor;
  },

  executarInteracao(it, px, pz) {
    if (!it) return false;
    switch (it.tipo) {
      case 'pista': {
        const mk = World.marcadores[it.chave];
        mk.pegou = true; mk.mesh.visible = false;
        bus.emit('pista-pegou', it.chave);
        return true;
      }
      case 'mala': {
        let n = 0;
        for (const s of this.mala.slots) if (s) { this.add(s.id, s.qtd); n++; }
        this.mala = null;
        if (this.malaGrupo) { World.raiz.remove(this.malaGrupo); this.malaGrupo = null; }
        Audio.sfx('pegar_mala');
        this.notificar(n ? 'Mala recuperada!' : 'Mala vazia…', 'bom');
        bus.emit('inv-mudou');
        return true;
      }
      case 'sino': {
        this.missao.sinoTocado = true;
        World.relogioLivre = true;
        this.missao.etapa = MISSOES.length - 1;
        Audio.sfx('sininho');
        bus.emit('caso-encerrado');
        return true;
      }
      case 'coleta': return bus.emit('colher', it.no), true;
      case 'beber': {
        this.sede = Math.min(CFG.SEDE_MAX, this.sede + 26);
        Audio.sfx('beber');
        this.notificar('Água fresca da ilha.', 'bom');
        if (this.conta('cantil')) this.refillCantil();
        return true;
      }
      case 'alimentar': return bus.emit('alimentar', it.cri), true;
      case 'pet': return bus.emit('pet-toggle', it.cri), true;
      case 'estacao': {
        bus.emit('abrir-receitas');
        return true;
      }
      case 'cabana': {
        bus.emit('salvar-agora');
        this.vida = Math.min(CFG.VIDA_MAX, this.vida + 15);
        this.notificar('Você descansou. Jogo salvo.', 'bom');
        return true;
      }
      default: return false;
    }
  },

  // ───────── MORTE / MALA ─────────
  morrer(razao) {
    if (this.morto) return;
    this.morto = true;
    this.stats.mortes++;
    Audio.sfx('morte');
    // dropa tudo numa mala
    const slots = this.slots.filter(Boolean).map(s => ({ ...s }));
    this.slots = new Array(CFG.QNT_SLOTS).fill(null);
    const px = this._pos().x, pz = this._pos().z;
    if (this.malaGrupo) World.raiz.remove(this.malaGrupo);
    const malinha = this._criarMalaReal(px, pz);
    this.mala = { x: px, z: pz, slots, grupo: malinha };
    this.malaGrupo = malinha;
    bus.emit('inv-mudou');
    bus.emit('morreu', razao);
  },

  recomecar() {
    this.morto = false;
    this.vida = CFG.VIDA_MAX;
    this.fome = Math.max(55, this.fome);
    this.sede = Math.max(55, this.sede);
    this.vigor = CFG.VIGOR_MAX;
    const alvo = this.respawn || World.layout?.spawn || { x: CFG.MUNDO / 2, z: CFG.MUNDO / 2 };
    const r = World.pontoAndavel(alvo.x, alvo.z);
    bus.emit('respawn', { x: r.x, z: r.z });
    this.notificar('De volta à ilha. Sua mala espera onde você caiu.', 'bom');
  },

  // ───────── NOTIFICAÇÕES ─────────
  notificar(txt, tipo = '') { bus.emit('notif', { txt, tipo }); },

  // ───────── SAVE ─────────
  serializar() {
    return {
      slots: this.slots, sel: this.sel,
      vida: this.vida, fome: this.fome, sede: this.sede, vigor: this.vigor,
      xp: this.xp, nivel: this.nivel, pontos: this.pontos, desbloq: [...this.desbloq],
      estruturas: this.estruturas.map(e => ({ tipo: e.tipo, x: e.grupo.position.x, z: e.grupo.position.z, rot: e.grupo.rotation.y })),
      mala: this.mala ? { x: this.mala.x, z: this.mala.z, slots: this.mala.slots } : null,
      respawn: this.respawn, missao: this.missao, stats: this.stats, seed: this.seed,
      personagemAtivo: this.personagemAtivo, desbloqueados: [...this.desbloqueados],
      moedas: this.moedas,
    };
  },

  restaurar(d) {
    this.slots = d.slots?.length === CFG.QNT_SLOTS ? d.slots : new Array(CFG.QNT_SLOTS).fill(null);
    this.sel = d.sel ?? 0;
    this.vida = d.vida ?? CFG.VIDA_MAX; this.fome = d.fome ?? CFG.FOME_MAX;
    this.sede = d.sede ?? CFG.SEDE_MAX; this.vigor = d.vigor ?? CFG.VIGOR_MAX;
    this.xp = d.xp ?? 0; this.nivel = d.nivel ?? 1; this.pontos = d.pontos ?? 0;
    this.desbloq = new Set(d.desbloq || ['machado_madeira', 'picareta_madeira']);
    this.respawn = d.respawn || null;
    this.missao = d.missao || this.missao;
    this.stats = d.stats || this.stats;
    this.seed = d.seed || this.seed;
    // elenco: save 1.3.x não tem estes campos → padrão da v1.4.0
    this.personagemAtivo = d.personagemAtivo ?? 'relogio';
    this.desbloqueados = d.desbloqueados?.length ? [...d.desbloqueados] : ['relogio'];
    this.moedas = d.moedas ?? 0;
    // estruturas
    for (const e of d.estruturas || []) {
      const est = World.criarEstrutura(e.tipo);
      const y = World.aplanarForcado(e.x, e.z, est.raioCol);
      est.grupo.position.set(e.x, y, e.z);
      est.grupo.rotation.y = e.rot || 0;
      est.tipo = e.tipo;
      World.raiz.add(est.grupo);
      World.addCirculo(e.x, e.z, est.raioCol * 0.75);
      if (est.luz) { est._luzRef = { grupo: est.grupo, raio: est.raioLuz }; Ciclo.registrarLuz(est._luzRef); }
      this.estruturas.push(est);
    }
    // mala
    if (d.mala) {
      const malinha = this._criarMalaReal(d.mala.x, d.mala.z);
      this.mala = { ...d.mala, grupo: malinha };
      this.malaGrupo = malinha;
    }
    // pistas
    for (const [k, mk] of Object.entries(World.marcadores)) {
      mk.pegou = !!this.missao.pistas[k];
      mk.mesh.visible = !mk.pegou && this.missao.etapa >= 1;
    }
    if (World.sino) World.sino.visible = this.missao.bossMorreu;
    World.relogioLivre = !!this.missao.sinoTocado;
  },

  _criarMalaReal(x, z) {
    // montagem leve da mala
    const g = new THREE.Group();
    const corpo = new THREE.Mesh(new THREE.BoxGeometry(1.4, 0.9, 0.5), new THREE.MeshToonMaterial({ color: 0x6b4a2a }));
    corpo.position.y = 0.45;
    const alca = new THREE.Mesh(new THREE.TorusGeometry(0.3, 0.06, 6, 14, Math.PI), new THREE.MeshToonMaterial({ color: 0x3a2c18 }));
    alca.position.y = 0.95;
    const fecho = new THREE.Mesh(new THREE.BoxGeometry(0.3, 0.16, 0.08), new THREE.MeshToonMaterial({ color: 0xd9a441 }));
    fecho.position.set(0, 0.62, 0.27);
    g.add(corpo, alca, fecho);
    g.position.set(x, World.deckY(x, z), z);
    World.raiz?.add(g);
    return g;
  },

  atualizarMala() {
    if (this.malaGrupo) this.malaGrupo.rotation.y = (this.malaGrupo.rotation.y + 0.01) % (Math.PI * 2);
  },
};
