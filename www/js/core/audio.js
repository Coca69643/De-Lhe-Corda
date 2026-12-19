// ═══════════════════════════════════════════════════════
// ÁUDIO PROCEDURAL — WebAudio puro, zero assets.
// Música: ragtime/swing (dia/menu), music-box sinistra (noite),
// chase em menor (luta). SFX: cartoons sintetizados.
// ═══════════════════════════════════════════════════════

import { Rng } from './rng.js';

const A4 = 440;
const n2f = (n) => A4 * Math.pow(2, (n - 69) / 12); // MIDI → Hz

// progressões (semitons relativos a C=60): [I, vi, ii, V] etc.
const ACORDES_DIA = [[60, 64, 67], [57, 60, 64], [62, 65, 69], [55, 59, 62, 65]]; // C Am Dm7 G7
const ACORDES_NOITE = [[57, 60, 64], [53, 57, 60], [50, 53, 57], [52, 56, 59]];   // Am F Dm E
const BASE_BAIXO = [36, 45, 38, 43]; // C2 A1 D2 G1 (raízes por compasso)

export const Audio = {
  ctx: null, pronto: false,
  _musica: null, _modo: 'off', _timer: null,
  _passo: 0, _proximoTempo: 0, _rngMel: null, _melodia: [], _loop: 0,
  _volS: 0.8, _volM: 0.7,
  _ruido: null, _nearFire: 0, _cricketTimer: 0,

  init() {
    if (this.pronto) return;
    try {
      const AC = window.AudioContext || window.webkitAudioContext;
      this.ctx = new AC();
      const c = this.ctx;
      this.master = c.createGain(); this.master.gain.value = 0.9; this.master.connect(c.destination);
      this.gSfx = c.createGain(); this.gSfx.gain.value = this._volS; this.gSfx.connect(this.master);
      this.gMus = c.createGain(); this.gMus.gain.value = this._volM * 0.5; this.gMus.connect(this.master);
      // buffer de ruído branco p/ percussão
      const len = c.sampleRate * 1;
      this._ruido = c.createBuffer(1, len, c.sampleRate);
      const d = this._ruido.getChannelData(0);
      for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
      this.pronto = true;
      if (c.state === 'suspended') c.resume();
      // retoma a música salva antes do init (ex.: chamado só após gesto)
      if (this._modo && this._modo !== 'off') { const m = this._modo; this._modo = null; this.setMusic(m); }
    } catch (e) { console.warn('audio indisponível', e); }
  },
  retomar() { if (this.ctx && this.ctx.state === 'suspended') this.ctx.resume(); },
  setVol(som, mus) {
    this._volS = som; this._volM = mus;
    if (this.gSfx) this.gSfx.gain.value = som;
    if (this.gMus) this.gMus.gain.value = mus * 0.5;
  },

  // ─────────── SFX ───────────
  _env(g, t0, a, peak, dec) {
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.linearRampToValueAtTime(peak, t0 + a);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + a + dec);
  },
  _osc(tipo, freq, t0, dur, peak, destino, glide) {
    const c = this.ctx, o = c.createOscillator(), g = c.createGain();
    o.type = tipo; o.frequency.setValueAtTime(freq, t0);
    if (glide) o.frequency.exponentialRampToValueAtTime(Math.max(20, glide), t0 + dur);
    this._env(g, t0, 0.008, peak, dur);
    o.connect(g); g.connect(destino);
    o.start(t0); o.stop(t0 + dur + 0.05);
  },
  _trem(t0, dur, peak, freq, q, destino, tipo = 'bandpass') {
    const c = this.ctx, src = c.createBufferSource(); src.buffer = this._ruido;
    src.loop = true;
    const f = c.createBiquadFilter(); f.type = tipo; f.frequency.value = freq; f.Q.value = q;
    const g = c.createGain(); this._env(g, t0, 0.005, peak, dur);
    src.connect(f); f.connect(g); g.connect(destino);
    src.start(t0); src.stop(t0 + dur + 0.05);
  },

  sfx(nome, vol = 1) {
    if (!this.pronto || this._volS <= 0) return;
    const c = this.ctx, t = c.currentTime, D = this.gSfx;
    const v = (p) => p * vol;
    switch (nome) {
      case 'clicar':    this._osc('square', 900, t, 0.05, v(0.14), D, 500); break;
      case 'coletar':   this._osc('triangle', 660, t, 0.09, v(0.2), D); this._osc('triangle', 990, t + 0.07, 0.12, v(0.18), D); break;
      case 'coletar2':  [523, 659, 784].forEach((f, i) => this._osc('triangle', f, t + i * 0.06, 0.1, v(0.16), D)); break;
      case 'cutucar':   this._trem(t, 0.07, v(0.5), 700, 1, D); this._osc('sine', 130, t, 0.09, v(0.3), D, 70); break;
      case 'cortar':    this._trem(t, 0.1, v(0.55), 1600, 1.4, D); this._osc('sine', 95, t + 0.02, 0.12, v(0.4), D, 55); break;
      case 'quebrar':   this._trem(t, 0.2, v(0.6), 900, 0.7, D); this._trem(t + 0.05, 0.25, v(0.4), 2400, 0.6, D); break;
      case 'pancada':   this._trem(t, 0.1, v(0.6), 500, 0.8, D); this._osc('sine', 160, t, 0.14, v(0.5), D, 60); break;
      case 'machucar':  this._osc('sawtooth', 320, t, 0.22, v(0.3), D, 90); break;
      case 'comer':     for (let i = 0; i < 3; i++) this._trem(t + i * 0.09, 0.06, v(0.3), 400 + i * 150, 2, D); break;
      case 'beber':     for (let i = 0; i < 4; i++) this._osc('sine', 300 + i * 60, t + i * 0.07, 0.07, v(0.2), D, 240); break;
      case 'erro':      this._osc('square', 220, t, 0.12, v(0.2), D, 140); this._osc('square', 200, t + 0.13, 0.18, v(0.2), D, 110); break;
      case 'nivel':     [523, 659, 784, 1047].forEach((f, i) => this._osc('triangle', f, t + i * 0.08, 0.16, v(0.22), D)); break;
      case 'aprender':  [392, 523, 659, 784, 880].forEach((f, i) => this._osc('square', f, t + i * 0.05, 0.1, v(0.1), D)); break;
      case 'craft':     this._trem(t, 0.06, v(0.5), 3000, 2, D); this._osc('square', 700, t + 0.09, 0.07, v(0.2), D); this._trem(t + 0.12, 0.07, v(0.4), 2600, 2, D); break;
      case 'tiro':      this._trem(t, 0.16, v(0.7), 1800, 0.5, D, 'highpass'); this._osc('square', 180, t, 0.09, v(0.4), D, 60); break;
      case 'estilingue':this._trem(t, 0.07, v(0.4), 2800, 3, D); this._osc('sine', 420, t, 0.08, v(0.2), D, 900); break;
      case 'sopro':     this._trem(t, 0.14, v(0.25), 900, 0.8, D); break;
      case 'dor':       this._osc('sawtooth', 500, t, 0.3, v(0.3), D, 120); break;
      case 'morte':     [440, 349, 262, 196].forEach((f, i) => this._osc('triangle', f, t + i * 0.16, 0.3, v(0.3), D)); break;
      case 'domar':     [523, 659, 784, 1047, 1319].forEach((f, i) => this._osc('triangle', f, t + i * 0.09, 0.2, v(0.24), D)); break;
      case 'dormir':    this._osc('sine', 520, t, 0.4, v(0.2), D, 180); break;
      case 'pegar_mala':[392, 494, 587, 784].forEach((f, i) => this._osc('triangle', f, t + i * 0.07, 0.14, v(0.2), D)); break;
      case 'sininho':   [1047, 1319, 1568, 2093].forEach((f, i) => this._osc('sine', f, t + i * 0.12, 0.5, v(0.2), D)); break;
      case 'boss':      this._osc('sawtooth', 80, t, 0.7, v(0.4), D, 40); this._trem(t, 0.5, v(0.3), 300, 0.6, D); break;
      case 'rugido':    this._osc('sawtooth', 140, t, 0.5, v(0.35), D, 55); this._trem(t, 0.45, v(0.4), 600, 0.5, D); break;
      case 'noite':     [330, 294, 262, 220].forEach((f, i) => this._osc('sine', f, t + i * 0.3, 0.5, v(0.14), D)); break;
      case 'fogueira':  this._trem(t, 0.3, v(0.2), 1200, 0.4, D); break;
      case 'alarme':    [880, 660, 880, 660].forEach((f, i) => this._osc('square', f, t + i * 0.1, 0.09, v(0.16), D)); break;
      case 'vitoria':   [523, 659, 784, 1047, 784, 1047, 1319, 1568].forEach((f, i) => this._osc(i % 2 ? 'triangle' : 'square', f, t + i * 0.1, 0.22, v(0.2), D)); break;
      default: break;
    }
  },

  // ─────────── MÚSICA ───────────
  setMusic(modo) {
    if (modo === this._modo) return;
    this._modo = modo;
    if (!this.pronto) return;
    if (this._timer) { clearInterval(this._timer); this._timer = null; }
    if (modo === 'off' || modo === null) return;
    this._passo = 0; this._loop = 0;
    this._proximoTempo = this.ctx.currentTime + 0.08;
    this._gerarMelodia();
    this._timer = setInterval(() => this._agenda(), 30);
  },

  _cfgModo() {
    switch (this._modo) {
      case 'menu':  return { bpm: 116, acordes: ACORDES_DIA, base: BASE_BAIXO, swing: 0.6, esc: 'dia', mel: 0.9 };
      case 'dia':   return { bpm: 126, acordes: ACORDES_DIA, base: BASE_BAIXO, swing: 0.62, esc: 'dia', mel: 1.0 };
      case 'noite': return { bpm: 74,  acordes: ACORDES_NOITE, base: [45, 41, 38, 40], swing: 0.5, esc: 'noite', mel: 0.55 };
      case 'luta':  return { bpm: 148, acordes: ACORDES_NOITE, base: [45, 41, 38, 40], swing: 0.58, esc: 'luta', mel: 1.15 };
      default:      return { bpm: 120, acordes: ACORDES_DIA, base: BASE_BAIXO, swing: 0.6, esc: 'dia', mel: 0.8 };
    }
  },

  _gerarMelodia() {
    const cfg = this._cfgModo();
    const escala = cfg.esc === 'noite' ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]; // menor natural / maior
    const rng = new Rng((Date.now() ^ (this._loop * 7919)) >>> 0);
    const mel = [];
    let nota = 72;
    for (let i = 0; i < 64; i++) {
      const compasso = Math.floor(i / 16) % 4;
      const t = i % 16;
      let tocar = false;
      if (cfg.esc === 'noite') tocar = (t % 8 === 0) || (t === 11 && rng.chance(0.4));
      else if (cfg.esc === 'luta') tocar = t % 2 === 0 || rng.chance(0.25);
      else tocar = (t % 2 === 0 && rng.chance(0.85)) || rng.chance(0.18);
      if (!tocar) { mel.push(null); continue; }
      // movimento melódico por graus da escala
      if (rng.chance(0.6)) nota += rng.pick([-2, -1, -1, 1, 1, 2, 3, -3]);
      else nota = 67 + escala[compasso % escala.length] + rng.pick([0, 12, 12]);
      nota = Math.max(62, Math.min(84, nota));
      const grau = escala[((nota - 60) % 12 + 12) % 12] !== undefined ? nota : nota;
      mel.push({ n: grau, t });
    }
    this._melodia = mel;
  },

  _voz(t, freq, tipo, dur, peak, glide) {
    const c = this.ctx, o = c.createOscillator(), g = c.createGain(), f = c.createBiquadFilter();
    f.type = 'lowpass'; f.frequency.value = 3200;
    o.type = tipo; o.frequency.setValueAtTime(freq, t);
    if (glide) o.frequency.exponentialRampToValueAtTime(glide, t + dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(peak, t + 0.012);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(f); f.connect(g); g.connect(this.gMus);
    o.start(t); o.stop(t + dur + 0.05);
  },

  _baixoCamp(t, freq, dur, peak) {
    const c = this.ctx, o = c.createOscillator(), g = c.createGain(), f = c.createBiquadFilter();
    f.type = 'lowpass'; f.frequency.value = 500;
    o.type = 'triangle'; o.frequency.value = freq;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(peak, t + 0.01);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(f); f.connect(g); g.connect(this.gMus);
    o.start(t); o.stop(t + dur + 0.05);
  },

  _chicote(t, peak, freq = 6000) {
    const c = this.ctx, src = c.createBufferSource(); src.buffer = this._ruido;
    const f = c.createBiquadFilter(); f.type = 'highpass'; f.frequency.value = freq;
    const g = c.createGain();
    g.gain.setValueAtTime(peak, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.05);
    src.connect(f); f.connect(g); g.connect(this.gMus);
    src.start(t); src.stop(t + 0.08);
  },

  _agenda() {
    if (!this.pronto || this._modo === 'off') return;
    const cfg = this._cfgModo();
    const segPasso = 60 / cfg.bpm / 4; // semicolcheias
    const c = this.ctx;
    while (this._proximoTempo < c.currentTime + 0.15) {
      const t = Math.max(this._proximoTempo, c.currentTime + 0.01);
      const p = this._passo;
      const compasso = Math.floor(p / 16) % 4;
      const dentro = p % 16;
      // swing: pares ímpares atrasados
      const sw = (dentro % 2 === 1) ? segPasso * (cfg.swing * 2 - 1) : 0;
      const tt = t + sw;
      const acorde = cfg.acordes[compasso];
      const baixo = cfg.base[compasso];

      if (cfg.esc === 'dia' || cfg.esc === 'luta') {
        // oom-pah: baixo 1/3, acorde 2/4
        if (dentro === 0 || dentro === 8) this._baixoCamp(tt, n2f(baixo), segPasso * 1.7, 0.5);
        if (dentro === 4 || dentro === 12) this._baixoCamp(tt, n2f(baixo + 7), segPasso * 1.7, 0.42);
        if (dentro === 4 || dentro === 12) for (const n of acorde) this._voz(tt, n2f(n), 'square', segPasso * 1.3, 0.05);
        if (cfg.esc === 'dia' && (dentro === 6 || dentro === 14)) this._chicote(tt, 0.06);
        if (cfg.esc === 'luta' && dentro % 4 === 2) this._chicote(tt, 0.1);
      } else {
        // noite: drone + acordes suaves nos tempos fortes
        if (dentro === 0) { this._baixoCamp(tt, n2f(baixo), segPasso * 6, 0.3); for (const n of acorde) this._voz(tt, n2f(n - 12), 'sine', segPasso * 7, 0.05); }
        if (dentro === 8 && (compasso % 2 === 1)) this._voz(tt, n2f(acorde[0]), 'sine', segPasso * 3, 0.06);
      }
      // melodia
      const m = this._melodia[p % 64];
      if (m) {
        const freq = n2f(m.n);
        if (cfg.esc === 'noite') this._voz(tt, freq, 'sine', segPasso * 3.4, 0.16 * cfg.mel);
        else if (cfg.esc === 'luta') this._voz(tt, freq, 'sawtooth', segPasso * 1.1, 0.1 * cfg.mel, freq * 0.985);
        else { this._voz(tt, freq, 'triangle', segPasso * 1.6, 0.14 * cfg.mel); this._voz(tt, freq * 2, 'sine', segPasso * 0.9, 0.05 * cfg.mel); }
      }
      this._proximoTempo += segPasso;
      this._passo++;
      if (this._passo % 64 === 0) { this._loop++; if (this._loop % 2 === 0) this._gerarMelodia(); }
    }
  },

  // grilos da noite + crepitar da fogueira (chamado por frame, barato)
  ambiente(dt, noturno, pertoFogueira) {
    if (!this.pronto || this._volS <= 0) return;
    this._cricketTimer -= dt;
    if (noturno && this._cricketTimer <= 0) {
      this._cricketTimer = 0.9 + Math.random() * 2.2;
      const t = this.ctx.currentTime;
      for (let i = 0; i < 3; i++) this._trem(t + i * 0.07, 0.04, 0.045, 4200 + Math.random() * 600, 8, this.gSfx);
    }
    if (pertoFogueira > 0 && Math.random() < dt * 6) {
      const t = this.ctx.currentTime;
      this._trem(t, 0.05, 0.1 * Math.min(1, pertoFogueira), 900 + Math.random() * 1400, 1.2, this.gSfx);
    }
  },
};
