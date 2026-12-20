// ═══════════════════════════════════════════════════════
// TEXTURAS PROCEDURAIS — tudo pintado em canvas (estilo
// cenário pintado à mão).
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { Rng, noise2 } from '../core/rng.js';

export function canvasTex(w, h, draw, opts = {}) {
  // fora do navegador (testes em Node): textura neutra
  if (typeof document === 'undefined') {
    const t = new THREE.Texture();
    if (opts.repeat) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(opts.repeat[0], opts.repeat[1]); }
    t.needsUpdate = true;
    return t;
  }
  const cv = document.createElement('canvas');
  cv.width = w; cv.height = h;
  const ctx = cv.getContext('2d');
  draw(ctx, w, h);
  const t = new THREE.CanvasTexture(cv);
  t.colorSpace = THREE.SRGBColorSpace;
  if (opts.repeat) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(opts.repeat[0], opts.repeat[1]); }
  if (opts.nearest) { t.magFilter = t.minFilter = THREE.NearestFilter; }
  t.anisotropy = 4;
  return t;
}

// traço "pincel" — pequenas elipses irregulares
function pincel(ctx, x, y, rx, ry, cor, alpha = 1) {
  ctx.save(); ctx.globalAlpha = alpha; ctx.fillStyle = cor;
  ctx.beginPath(); ctx.ellipse(x, y, rx, ry, Math.random() * 3, 0, Math.PI * 2); ctx.fill();
  ctx.restore();
}

// ───────────── GRAMA (tile base) ─────────────
export function texGrama() {
  return canvasTex(512, 512, (c, w, h) => {
    const r = new Rng(777);
    c.fillStyle = '#7c9450'; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 900; i++) {
      const x = r.range(0, w), y = r.range(0, h);
      const cor = r.pick(['#8fa85e', '#6d8544', '#93ad63', '#75904a', '#86a057']);
      pincel(c, x, y, r.range(3, 9), r.range(2, 5), cor, 0.5);
    }
    // fios de grama (traços curtos escuros)
    c.lineCap = 'round';
    for (let i = 0; i < 260; i++) {
      const x = r.range(0, w), y = r.range(0, h);
      c.strokeStyle = r.pick(['#5d753a', '#4f6631', '#688140']); c.globalAlpha = 0.55;
      c.lineWidth = r.range(1, 2);
      c.beginPath(); c.moveTo(x, y); c.quadraticCurveTo(x + r.range(-4, 4), y - r.range(4, 9), x + r.range(-6, 6), y - r.range(7, 13)); c.stroke();
    }
    // manchas de terra
    for (let i = 0; i < 14; i++) pincel(c, r.range(0, w), r.range(0, h), r.range(14, 34), r.range(9, 20), '#96824e', 0.28);
    c.globalAlpha = 1;
  }, { repeat: [40, 40] });
}

// ───────────── ÁGUA ─────────────
export function texAgua() {
  return canvasTex(512, 512, (c, w, h) => {
    const r = new Rng(4242);
    c.fillStyle = '#3d8f82'; c.fillRect(0, 0, w, h);
    for (let i = 0; i < 380; i++) pincel(c, r.range(0, w), r.range(0, h), r.range(8, 26), r.range(3, 7), r.pick(['#48a294', '#358376', '#57b3a4', '#2f7a6e']), 0.5);
    c.lineCap = 'round';
    for (let i = 0; i < 70; i++) {
      const x = r.range(0, w), y = r.range(0, h);
      c.strokeStyle = 'rgba(220,245,235,.6)'; c.lineWidth = 2;
      c.beginPath(); c.moveTo(x, y);
      c.bezierCurveTo(x + 14, y - 6, x + 30, y + 6, x + 48, y);
      c.stroke();
    }
  }, { repeat: [3, 3] });
}

// ───────────── CÉU (domo) ─────────────
export function texCeu(noite = false) {
  return canvasTex(64, 512, (c, w, h) => {
    const g = c.createLinearGradient(0, 0, 0, h);
    if (noite) {
      g.addColorStop(0, '#070a16'); g.addColorStop(0.55, '#14203a'); g.addColorStop(0.85, '#2c3a52'); g.addColorStop(1, '#4a4a52');
    } else {
      g.addColorStop(0, '#3f8f96'); g.addColorStop(0.5, '#7fb9b2'); g.addColorStop(0.82, '#d8d3a8'); g.addColorStop(1, '#efe3c8');
    }
    c.fillStyle = g; c.fillRect(0, 0, w, h);
  });
}

// ───────────── FACHADAS DE PRÉDIO ─────────────
export function texFachada(opts = {}) {
  const {
    cor = '#c7b287', cor2 = '#8f7a52', andares = 2, porta = true,
    placa = '', corPlaca = '#b3312c', toldo = false, janelas = 4, tom = 0,
  } = opts;
  return canvasTex(256, 320, (c, w, h) => {
    const r = new Rng(1000 + tom * 31);
    c.fillStyle = cor; c.fillRect(0, 0, w, h);
    // textura de parede
    for (let i = 0; i < 260; i++) pincel(c, r.range(0, w), r.range(0, h), r.range(3, 10), r.range(2, 6), cor2, 0.16);
    // faixa de base
    c.fillStyle = cor2; c.fillRect(0, h - 34, w, 34);
    c.strokeStyle = '#241b0e'; c.lineWidth = 5; c.strokeRect(-2, -2, w + 4, h + 4);

    const pisoH = (h - 70) / andares;
    for (let a = 0; a < andares; a++) {
      const y0 = 14 + a * pisoH;
      const n = janelas;
      const jw = 34, gap = (w - 20 - n * jw) / (n - 1 || 1);
      for (let j = 0; j < n; j++) {
        const x = 10 + j * (jw + gap), y = y0 + 10, jh = Math.min(58, pisoH - 24);
        // janela art-déco (topo arredondado)
        c.fillStyle = '#2c2416';
        c.beginPath();
        c.moveTo(x, y + jh); c.lineTo(x, y + 12);
        c.arc(x + jw / 2, y + 12, jw / 2, Math.PI, 0);
        c.lineTo(x + jw, y + jh); c.closePath(); c.fill();
        c.fillStyle = r.chance(0.35) ? '#f5e9b0' : '#7fa8b0';
        c.beginPath();
        c.moveTo(x + 5, y + jh - 4); c.lineTo(x + 5, y + 13);
        c.arc(x + jw / 2, y + 13, jw / 2 - 5, Math.PI, 0);
        c.lineTo(x + jw - 5, y + jh - 4); c.closePath(); c.fill();
        // brilho
        c.strokeStyle = 'rgba(255,255,255,.7)'; c.lineWidth = 2.5;
        c.beginPath(); c.moveTo(x + 8, y + jh - 8); c.lineTo(x + 16, y + 16); c.stroke();
        // caixilho
        c.strokeStyle = '#241b0e'; c.lineWidth = 3;
        c.beginPath(); c.moveTo(x + jw / 2, y + 4); c.lineTo(x + jw / 2, y + jh); c.stroke();
      }
    }
    // placa
    if (placa) {
      c.fillStyle = corPlaca; c.fillRect(8, 2, w - 16, 34);
      c.strokeStyle = '#241b0e'; c.lineWidth = 4; c.strokeRect(8, 2, w - 16, 34);
      c.fillStyle = '#efe3c8'; c.textAlign = 'center'; c.textBaseline = 'middle';
      c.font = `${Math.min(24, 150 / placa.length + 8)}px 'Barlow Condensed', sans-serif`;
      c.fillText(placa, w / 2, 20);
    }
    // porta
    if (porta) {
      const pw = 52, px = w / 2 - pw / 2, py = h - 34 - 78;
      c.fillStyle = '#3a2c18';
      c.beginPath(); c.moveTo(px, h - 34); c.lineTo(px, py + 14);
      c.arc(px + pw / 2, py + 14, pw / 2, Math.PI, 0); c.lineTo(px + pw, h - 34); c.closePath(); c.fill();
      c.fillStyle = '#57431f'; c.fillRect(px + 7, py + 26, pw - 14, h - 34 - py - 30);
      c.fillStyle = '#d9a441'; c.beginPath(); c.arc(px + pw - 16, h - 60, 4, 0, 7); c.fill();
    }
    // toldo listrado
    if (toldo) {
      const ty = h - 34 - 92;
      for (let x = 0; x < w; x += 26) {
        c.fillStyle = (x / 26) % 2 ? '#efe3c8' : corPlaca;
        c.beginPath(); c.moveTo(x, ty); c.lineTo(x + 26, ty);
        c.lineTo(x + 20, ty + 30); c.lineTo(x + 6, ty + 30); c.closePath(); c.fill();
      }
      c.strokeStyle = '#241b0e'; c.lineWidth = 4; c.strokeRect(-2, ty, w + 4, 34);
    }
  });
}

// ───────────── SPRITES DE HQ ("POW!" etc) ─────────────
export function texPalavra(palavra, corFundo = '#d9a441', corTexto = '#1d1509') {
  return canvasTex(340, 260, (c, w, h) => {
    const cx = w / 2, cy = h / 2;
    // estouro estrelado
    c.fillStyle = corFundo; c.strokeStyle = '#1d1509'; c.lineWidth = 9;
    c.beginPath();
    const pontas = 14;
    for (let i = 0; i < pontas * 2; i++) {
      const ang = (i / (pontas * 2)) * Math.PI * 2 - Math.PI / 2;
      const rr = i % 2 ? 78 : 122;
      const x = cx + Math.cos(ang) * rr * 1.28, y = cy + Math.sin(ang) * rr;
      i ? c.lineTo(x, y) : c.moveTo(x, y);
    }
    c.closePath(); c.fill(); c.stroke();
    // sombra do texto
    c.textAlign = 'center'; c.textBaseline = 'middle';
    c.font = "86px 'Barlow Condensed', sans-serif";
    c.fillStyle = '#1d1509';
    c.fillText(palavra, cx + 7, cy + 8);
    c.fillStyle = corTexto === '#1d1509' ? '#efe3c8' : corTexto;
    c.fillText(palavra, cx, cy);
  });
}

export function texZzz() {
  return canvasTex(160, 140, (c, w, h) => {
    c.textAlign = 'center'; c.textBaseline = 'middle';
    c.font = "44px 'Barlow Condensed', sans-serif";
    c.fillStyle = '#1d1509'; c.fillText('z', 40, 96);
    c.fillStyle = '#efe3c8'; c.fillText('z', 40, 93);
    c.font = "58px 'Barlow Condensed', sans-serif";
    c.fillStyle = '#1d1509'; c.fillText('z', 92, 62);
    c.fillStyle = '#efe3c8'; c.fillText('z', 92, 59);
    c.font = "72px 'Barlow Condensed', sans-serif";
    c.fillStyle = '#1d1509'; c.fillText('z', 140, 26);
    c.fillStyle = '#efe3c8'; c.fillText('z', 140, 23);
  });
}

// sombra macia (blob)
export function texSombra() {
  const t = canvasTex(128, 128, (c, w, h) => {
    const g = c.createRadialGradient(64, 64, 6, 64, 64, 62);
    g.addColorStop(0, 'rgba(10,8,4,.55)');
    g.addColorStop(0.7, 'rgba(10,8,4,.28)');
    g.addColorStop(1, 'rgba(10,8,4,0)');
    c.fillStyle = g; c.fillRect(0, 0, w, h);
  });
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// ───────────── PAREDE DE TIJOLOS / MADEIRA p/ cenários ─────────────
export function texTijolos(cor = '#a05a44') {
  return canvasTex(256, 256, (c, w, h) => {
    const r = new Rng(99);
    c.fillStyle = '#8d8168'; c.fillRect(0, 0, w, h);
    const bh = 26, bw = 62;
    for (let y = 0, row = 0; y < h; y += bh, row++) {
      const off = row % 2 ? -bw / 2 : 0;
      for (let x = off; x < w; x += bw) {
        c.fillStyle = `rgb(${150 + r.int(-16, 16)},${86 + r.int(-12, 12)},${64 + r.int(-10, 10)})`;
        c.strokeStyle = 'rgba(40,30,20,.8)'; c.lineWidth = 3;
        c.fillRect(x + 2, y + 2, bw - 4, bh - 4); c.strokeRect(x + 2, y + 2, bw - 4, bh - 4);
      }
    }
  }, { repeat: [2, 2] });
}

export function texMadeira(cor = '#9a7440') {
  return canvasTex(256, 256, (c, w, h) => {
    const r = new Rng(1234);
    c.fillStyle = cor; c.fillRect(0, 0, w, h);
    for (let y = 0; y < h; y += 42) {
      c.fillStyle = 'rgba(40,28,14,.55)'; c.fillRect(0, y, w, 4);
      c.fillStyle = `rgba(${r.int(120, 170)},${r.int(90, 120)},${r.int(45, 70)},.35)`;
      c.fillRect(0, y + 4, w, 38);
      for (let i = 0; i < 6; i++) {
        c.strokeStyle = 'rgba(70,50,26,.4)'; c.lineWidth = 1.5;
        const yy = y + 8 + r.range(0, 26);
        c.beginPath(); c.moveTo(0, yy); c.bezierCurveTo(w * 0.3, yy + r.range(-5, 5), w * 0.6, yy + r.range(-5, 5), w, yy + r.range(-4, 4)); c.stroke();
      }
    }
  }, { repeat: [1.5, 1.5] });
}
