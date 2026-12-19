// VFX — palavras de HQ, poeira, faíscas, tremor de tela.

import * as THREE from '../../vendor/three.module.js';
import { texPalavra, canvasTex } from './textures.js';

const POOL = 46;
let cena = null;
const sprites = [];          // pool {spr, vida, vidaMax, vel, esc0, esc1, rotVel, flutuar}
let texPow = [], texPoeira = null, texEstrela = null;
let shake = 0;

export function vfxInit(scene) {
  cena = scene;
  texPow = [
    texPalavra('POW!', '#d9a441'),
    texPalavra('BAM!', '#14110c', '#efe3c8'),
    texPalavra('WHAM!', '#efe3c8', '#14110c'),
    texPalavra('ZAP!', '#d9a441'),
  ];
  texPoeira = canvasTex(64, 64, (c) => {
    const g = c.createRadialGradient(32, 32, 4, 32, 32, 30);
    g.addColorStop(0, 'rgba(239,227,200,.9)'); g.addColorStop(1, 'rgba(239,227,200,0)');
    c.fillStyle = g; c.fillRect(0, 0, 64, 64);
  });
  texEstrela = canvasTex(64, 64, (c) => {
    c.fillStyle = '#f5e9b0'; c.strokeStyle = '#1d1509'; c.lineWidth = 4;
    c.beginPath();
    for (let i = 0; i < 10; i++) {
      const a = (i / 10) * Math.PI * 2 - Math.PI / 2, r = i % 2 ? 12 : 28;
      const x = 32 + Math.cos(a) * r, y = 32 + Math.sin(a) * r;
      i ? c.lineTo(x, y) : c.moveTo(x, y);
    }
    c.closePath(); c.fill(); c.stroke();
  });

  for (let i = 0; i < POOL; i++) {
    const mat = new THREE.SpriteMaterial({ transparent: true, depthWrite: false, opacity: 0 });
    const spr = new THREE.Sprite(mat);
    spr.visible = false; spr.renderOrder = 950;
    cena.add(spr);
    sprites.push({ spr, ativo: false, vida: 0, vidaMax: 1, vel: new THREE.Vector3(), esc0: 1, esc1: 1, rot: 0, grav: 0 });
  }
}

function pego() {
  for (const s of sprites) if (!s.ativo) return s;
  return sprites[0]; // recicla o mais antigo se esgotar
}

export const VFX = {
  init: vfxInit,

  spawn(nome, pos, opts = {}) {
    if (!cena) return;
    const s = pego();
    s.ativo = true;
    s.spr.visible = true;
    s.vida = 0;
    s.vidaMax = opts.vida ?? 0.8;
    s.esc0 = opts.esc0 ?? 0.6;
    s.esc1 = opts.esc1 ?? 1.5;
    s.rot = opts.rot ?? (Math.random() - 0.5) * 0.7;
    s.grav = opts.grav ?? 0;
    s.vel.set(opts.vx ?? (Math.random() - 0.5) * 1.4, opts.vy ?? 2.4, opts.vz ?? (Math.random() - 0.5) * 1.4);
    s.spr.position.copy(pos);
    let mat = s.spr.material;
    if (nome === 'pow') { mat.map = texPow[Math.floor(Math.random() * texPow.length)]; mat.opacity = 1; s.spr.scale.setScalar(s.esc0); }
    else if (nome === 'poeira') { mat.map = texPoeira; mat.opacity = 0.85; s.spr.scale.setScalar(s.esc0); }
    else if (nome === 'estrela') { mat.map = texEstrela; mat.opacity = 1; s.spr.scale.setScalar(s.esc0); }
    else { mat.map = texPoeira; mat.opacity = 0.7; s.spr.scale.setScalar(s.esc0); }
    mat.needsUpdate = true;
    s.spr.material.rotation = s.rot;
  },

  poeira(pos, n = 4) {
    for (let i = 0; i < n; i++)
      this.spawn('poeira', new THREE.Vector3(pos.x + (Math.random() - .5) * .8, pos.y + Math.random() * .5, pos.z + (Math.random() - .5) * .8),
        { vida: 0.5, esc0: 0.7, esc1: 1.6, vy: 1.1, vx: (Math.random() - .5) * 2, vz: (Math.random() - .5) * 2 });
  },

  batida(pos) { this.spawn('pow', new THREE.Vector3(pos.x, pos.y + 1.6, pos.z), { vida: 0.7, esc0: 0.4, esc1: 1.7, vy: 1.4, rot: (Math.random() - .5) * .5 }); },
  estrelas(pos, n = 5) {
    for (let i = 0; i < n; i++)
      this.spawn('estrela', new THREE.Vector3(pos.x + (Math.random() - .5) * 1.6, pos.y + 1.4 + Math.random(), pos.z + (Math.random() - .5) * 1.6),
        { vida: 1.1, esc0: 0.5, esc1: 0.15, vy: 2.6, vx: (Math.random() - .5) * 2, vz: (Math.random() - .5) * 2 });
  },

  treme(v) { shake = Math.min(1.2, shake + v); },
  tremor() { return shake; },

  update(dt) {
    shake = Math.max(0, shake - dt * 3.4);
    for (const s of sprites) {
      if (!s.ativo) continue;
      s.vida += dt;
      if (s.vida >= s.vidaMax) { s.ativo = false; s.spr.visible = false; continue; }
      const k = s.vida / s.vidaMax;
      s.spr.position.addScaledVector(s.vel, dt);
      if (s.grav) s.vel.y -= s.grav * dt;
      s.vel.multiplyScalar(1 - dt * 1.6);
      const esc = s.esc0 + (s.esc1 - s.esc0) * (1 - Math.pow(1 - k, 2));
      s.spr.scale.setScalar(Math.max(0.01, esc));
      s.spr.material.opacity = k < 0.15 ? k / 0.15 : 1 - Math.max(0, (k - 0.55) / 0.45);
      s.spr.material.rotation = s.rot * (1 - k);
    }
  },
};
