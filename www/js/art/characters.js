// ═══════════════════════════════════════════════════════
// PERSONAGENS PROCEDURAIS — estilo rubber-hose anos 30:
// membros de mangueira, luvas brancas, olhos-pizza,
// sapões, chapéu-cartola. Tudo montado com primitivas.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { toon, malha, comOutline } from './materials.js';

const ESFERA = new THREE.SphereGeometry(1, 18, 14);
const CAP = (r, l, s = 10) => new THREE.CapsuleGeometry(r, l, 4, s);
const CIL = (rt, rb, h, s = 16) => new THREE.CylinderGeometry(rt, rb, h, s);
const CAIXA = new THREE.BoxGeometry(1, 1, 1);

function m(geo, cor, sx = 1, sy = 1, sz = 1) {
  const mesh = malha(geo, toon(cor));
  mesh.scale.set(sx, sy, sz);
  return mesh;
}
function grupo(...filhos) { const g = new THREE.Group(); filhos.forEach(f => f && g.add(f)); return g; }

// ───────────── PATO DETETIVE (Patico) ─────────────
export function criarPato() {
  const root = new THREE.Group();
  const corpo = new THREE.Group(); root.add(corpo);

  // corpo + casaco
  const corpoBola = m(ESFERA, '#f2ead6', 0.5, 0.48, 0.44); corpoBola.position.y = 0.62;
  const casaco = m(CIL(0.56, 0.74, 0.78), '#b99a63'); casaco.position.y = 0.42;
  const ombreira = m(CIL(0.6, 0.58, 0.16), '#a8874f'); ombreira.position.y = 0.86;
  corpo.add(corpoBola, casaco, ombreira);

  // cabeça
  const cabeca = new THREE.Group(); cabeca.position.y = 1.28; corpo.add(cabeca);
  const cabecota = m(ESFERA, '#f2ead6', 0.4, 0.38, 0.37); cabeca.add(cabecota);
  // bico
  const bicoCima = m(ESFERA, '#e8a33d', 0.3, 0.11, 0.24); bicoCima.position.set(0, -0.02, 0.3); cabeca.add(bicoCima);
  const bicoBaixo = m(ESFERA, '#d18f2f', 0.26, 0.07, 0.2); bicoBaixo.position.set(0, -0.1, 0.28); cabeca.add(bicoBaixo);
  // olhos-pizza
  const olhos = [];
  for (const sx of [-1, 1]) {
    const olho = m(ESFERA, '#171009', 0.085, 0.1, 0.06); olho.position.set(sx * 0.16, 0.1, 0.31);
    const brilho = new THREE.Mesh(ESFERA, new THREE.MeshBasicMaterial({ color: 0xffffff }));
    brilho.scale.setScalar(0.028); brilho.position.set(0.03, 0.035, 0.05); olho.add(brilho);
    cabeca.add(olho); olhos.push(olho);
  }
  // sobrancelhas (duas caixinhas)
  for (const sx of [-1, 1]) {
    const sob = m(CAIXA, '#171009', 0.12, 0.025, 0.03);
    sob.position.set(sx * 0.16, 0.22, 0.31); sob.rotation.z = sx * -0.15;
    cabeca.add(sob);
  }
  // cartola
  aba: {
    const abaChapeu = m(CIL(0.5, 0.5, 0.05, 20), '#4a3a24'); abaChapeu.position.y = 0.32;
    const copo = m(CIL(0.29, 0.32, 0.3, 18), '#57431f'); copo.position.y = 0.48;
    const faixa = m(CIL(0.325, 0.325, 0.09, 18), '#8e241f'); faixa.position.y = 0.37;
    cabeca.add(abaChapeu, copo, faixa);
  }

  // braços de mangueira
  const bracos = [];
  for (const sx of [-1, 1]) {
    const ombro = new THREE.Group(); ombro.position.set(sx * 0.5, 0.9, 0); corpo.add(ombro);
    const sup = m(CAP(0.075, 0.3), '#b99a63'); sup.position.y = -0.19; ombro.add(sup);
    const cotovelo = new THREE.Group(); cotovelo.position.y = -0.42; ombro.add(cotovelo);
    const inf = m(CAP(0.068, 0.26), '#b99a63'); inf.position.y = -0.17; cotovelo.add(inf);
    const luva = m(ESFERA, '#f5f0e2', 0.15, 0.14, 0.15); luva.position.y = -0.36; cotovelo.add(luva);
    const punho = m(CIL(0.1, 0.1, 0.06, 10), '#8e241f'); punho.position.y = -0.24; cotovelo.add(punho);
    // mão segura item (âncora)
    const mao = new THREE.Group(); mao.position.y = -0.4; cotovelo.add(mao);
    bracos.push({ ombro, cotovelo, mao, sx });
  }

  // pernas + sapões
  const pernas = [];
  for (const sx of [-1, 1]) {
    const quadril = new THREE.Group(); quadril.position.set(sx * 0.19, 0.2, 0); corpo.add(quadril);
    const perna = m(CAP(0.07, 0.2), '#e8a33d'); perna.position.y = -0.14; quadril.add(perna);
    const pe = m(ESFERA, '#e8c33d', 0.17, 0.1, 0.26); pe.position.set(0, -0.3, 0.07); quadril.add(pe);
    pernas.push({ quadril, sx });
  }

  // estado de animação
  let proximoPiscar = 1.5;
  const estado = { piscando: 0 };
  const raiz = root;

  function update(t, dt, st = {}) {
    const andando = st.andando || 0;         // 0..1 velocidade
    const atk = st.atacando ?? -1;           // -1 = parado, senão progresso 0..1
    const agachado = st.agachado;

    // ciclo andar
    const fase = t * (4 + andando * 7);
    const passo = Math.sin(fase) * andando;
    const bob = Math.abs(Math.sin(t * 3.1)) * 0.045 + Math.abs(Math.sin(fase)) * 0.09 * andando;

    raiz.position.y = bob;
    // squash & stretch sutil
    const sq = 1 + Math.sin(fase * 2) * 0.03 * andando;
    corpo.scale.set(1 / Math.sqrt(sq), sq, 1 / Math.sqrt(sq));
    corpo.rotation.x = andando * 0.1;

    for (const p of pernas) {
      p.quadril.rotation.x = passo * 0.75 * p.sx * (p.sx > 0 ? 1 : 1) * (p.sx === 1 ? 1 : 1);
      p.quadril.rotation.x = Math.sin(fase) * 0.8 * (p.sx === 1 ? 1 : -1) * andando + (agachado ? -0.9 : 0);
    }
    for (const b of bracos) {
      if (atk >= 0) {
        // arco de pancada
        const a = atk < 0.35 ? -2.4 + (atk / 0.35) * 1.2 : -1.2 + ((atk - 0.35) / 0.65) * 2.0;
        b.ombro.rotation.x = b.sx === 1 ? a : -0.3;
        b.ombro.rotation.z = b.sx === 1 ? -0.5 : 0.35;
        b.cotovelo.rotation.x = atk < 0.3 ? -0.9 : 0.4;
        corpo.rotation.y = b.sx === 1 ? -atk * 0.7 : 0;
      } else {
        b.ombro.rotation.x = Math.sin(fase + (b.sx === 1 ? 0 : Math.PI)) * 0.55 * andando + Math.sin(t * 2.2) * 0.06;
        b.ombro.rotation.z = b.sx * (0.24 + andando * 0.1);
        b.cotovelo.rotation.x = -0.25 - andando * 0.35 + Math.sin(t * 2.6 + b.sx) * 0.05;
        corpo.rotation.y *= 0.85;
      }
    }

    // cabeça olha na direção do movimento (virada suave)
    if (st.olhar !== undefined) {
      const alvo = st.olhar;
      let d = alvo - raiz.rotation.y;
      while (d > Math.PI) d -= Math.PI * 2;
      while (d < -Math.PI) d += Math.PI * 2;
      raiz.rotation.y += d * Math.min(1, dt * 10);
    }
    cabeca.rotation.z = Math.sin(t * 2.0) * 0.045 * (1 - andando) + passo * 0.05;
    cabeca.position.y = 1.28 + Math.sin(t * 3.1) * 0.02 * andando;

    // piscar
    proximoPiscar -= dt;
    if (proximoPiscar <= 0) { estado.piscando = 0.14; proximoPiscar = 1.6 + Math.random() * 3.2; }
    if (estado.piscando > 0) { estado.piscando -= dt; }
    const aberto = estado.piscando > 0 ? 0.12 : 1;
    for (const o of olhos) o.scale.y = aberto;

    // tombo / inconsciente
    if (st.inconsciente) {
      raiz.rotation.z = Math.PI / 2.4;
      raiz.position.y = 0.3;
    } else raiz.rotation.z *= 0.8;
    if (st.atividade === 'pancada') { /* flash via vfx */ }
  }

  return { root, update, maoDir: bracos[1].mao, maoEsq: bracos[0].mao, cabeca };
}

// ───────────── GENÉRICO QUADRÚPEDE ─────────────
function quadrupede(o) {
  const {
    cor = '#a3763f', cor2 = '#7a5a33', esc = 1,
    corpoL = 1.0, corpoR = 0.42, cabecaR = 0.3, focinhoL = 0.22, focinhoAbaixo = false,
    pernaL = 0.4, rabo = 'curto', orelhas = 'pinos', corOlho = '#171009',
    barriga = null, espinhos = false, crista = false,
  } = o;

  const root = new THREE.Group();
  const corpo = new THREE.Group(); corpo.position.y = pernaL + corpoR * 0.8; root.add(corpo);

  const tronco = m(ESFERA, cor, corpoR * 1.15, corpoR, corpoL);
  corpo.add(tronco);
  if (barriga) {
    const b = m(ESFERA, barriga, corpoR * 0.95, corpoR * 0.8, corpoL * 0.82);
    b.position.y = -corpoR * 0.22; corpo.add(b);
  }
  if (espinhos) {
    for (let i = -2; i <= 2; i++) {
      const e = m(new THREE.ConeGeometry(0.1, 0.28, 6), cor2);
      e.position.set(0, corpoR * 0.9, i * corpoL * 0.3);
      e.rotation.x = -0.25; corpo.add(e);
    }
  }
  if (crista) {
    for (let i = -1; i <= 1; i++) {
      const e = m(new THREE.ConeGeometry(0.14, 0.34, 6), cor2);
      e.position.set(0, corpoR * 0.95, i * corpoL * 0.34); corpo.add(e);
    }
  }

  // cabeça
  const cabeca = new THREE.Group();
  cabeca.position.set(0, corpoR * 0.35, corpoL * 0.95);
  corpo.add(cabeca);
  const cabecota = m(ESFERA, cor, cabecaR, cabecaR * 0.95, cabecaR * 1.05); cabeca.add(cabecota);
  const focinho = m(ESFERA, cor2, cabecaR * 0.72, cabecaR * (focinhoAbaixo ? 0.5 : 0.62), focinhoL);
  focinho.position.set(0, focinhoAbaixo ? -cabecaR * 0.25 : -cabecaR * 0.1, cabecaR * 0.85);
  cabeca.add(focinho);
  // narinas
  if (focinhoL > 0.15) {
    for (const sx of [-1, 1]) {
      const n = new THREE.Mesh(ESFERA, new THREE.MeshBasicMaterial({ color: 0x171009 }));
      n.scale.setScalar(0.035); n.position.set(sx * 0.06, focinho.position.y + 0.04, focinho.position.z + focinhoL * 0.8);
      cabeca.add(n);
    }
  }
  const olhos = [];
  for (const sx of [-1, 1]) {
    const olho = m(ESFERA, corOlho, 0.07, 0.08, 0.05);
    olho.position.set(sx * cabecaR * 0.5, cabecaR * 0.3, cabecaR * 0.82);
    cabeca.add(olho); olhos.push(olho);
  }
  // orelhas
  if (orelhas === 'pinos') {
    for (const sx of [-1, 1]) {
      const ou = m(new THREE.ConeGeometry(cabecaR * 0.4, cabecaR * 0.9, 8), cor);
      ou.position.set(sx * cabecaR * 0.55, cabecaR * 0.85, 0);
      ou.rotation.z = sx * 0.25; cabeca.add(ou);
      const ouInt = m(new THREE.ConeGeometry(cabecaR * 0.2, cabecaR * 0.5, 8), '#e8b0a0');
      ouInt.position.set(sx * cabecaR * 0.55, cabecaR * 0.8, 0.04); ouInt.rotation.z = sx * 0.25;
      cabeca.add(ouInt);
    }
  } else if (orelhas === 'abalos') {
    for (const sx of [-1, 1]) {
      const ou = m(ESFERA, cor, cabecaR * 0.32, cabecaR * 0.5, cabecaR * 0.18);
      ou.position.set(sx * cabecaR * 0.7, cabecaR * 0.75, 0); cabeca.add(ou);
    }
  }

  // rabo
  const raboG = new THREE.Group();
  raboG.position.set(0, corpoR * 0.3, -corpoL * 1.05);
  corpo.add(raboG);
  if (rabo === 'cauda') {
    const r1 = m(ESFERA, cor2, 0.2, 0.2, 0.42); r1.position.z = -0.3; raboG.add(r1);
    const r2 = m(ESFERA, cor2, 0.14, 0.14, 0.3); r2.position.z = -0.62; raboG.add(r2);
    const ponta = m(ESFERA, '#efe3c8', 0.1, 0.1, 0.16); ponta.position.z = -0.86; raboG.add(ponta);
  } else if (rabo === 'leque') {
    for (let i = -2; i <= 2; i++) {
      const p = m(ESFERA, cor2, 0.1, 0.34, 0.05);
      p.position.set(i * 0.1, 0.14 + Math.abs(i) * -0.03, -0.12);
      p.rotation.z = i * 0.32; p.rotation.x = -0.5;
      raboG.add(p);
    }
  } else if (rabo === 'longo') {
    const r1 = m(ESFERA, cor2, 0.13, 0.13, 0.55); r1.position.z = -0.4; raboG.add(r1);
    raboG.userData.r1 = r1;
  } else {
    const r1 = m(ESFERA, cor2, 0.13, 0.13, 0.18); r1.position.z = -0.14; raboG.add(r1);
  }

  // pernas
  const pernas = [];
  const offs = [[-1, 1], [1, 1], [-1, -1], [1, -1]]; // x, z
  for (const [sx, sz] of offs) {
    const quadril = new THREE.Group();
    quadril.position.set(sx * corpoR * 0.6, pernaL + corpoR * 0.5, sz * corpoL * 0.62);
    root.add(quadril);
    const perna = m(CAP(0.09 * esc, pernaL * 0.7, 8), cor); perna.position.y = -pernaL * 0.42; quadril.add(perna);
    const pe = m(ESFERA, cor2, 0.12 * esc, 0.07, 0.16); pe.position.set(0, -pernaL * 0.8, 0.05); quadril.add(pe);
    pernas.push({ quadril, sx, sz });
  }

  root.scale.setScalar(esc);

  let proximoPiscar = 1 + Math.random() * 2;
  let piscar = 0;

  function update(t, dt, st = {}) {
    const andando = st.andando || 0;
    const fase = t * (4.5 + andando * 7);
    const bob = Math.abs(Math.sin(fase)) * 0.06 * (0.3 + andando);
    corpo.position.y = pernaL + corpoR * 0.8 + bob;
    const sq = 1 + Math.sin(fase * 2) * 0.04 * andando;
    tronco.scale.set(corpoR * 1.15 / Math.sqrt(sq), corpoR * sq, corpoL);
    if (barriga) bobb(barriga);

    for (const p of pernas) {
      const faseP = fase + (p.sz > 0 ? 0 : Math.PI) + (p.sx > 0 ? 0.35 : 0);
      p.quadril.rotation.x = Math.sin(faseP) * 0.7 * andando;
    }
    // cabeça
    cabeca.rotation.x = -0.05 + Math.sin(t * 2.4) * 0.05 * (1 - andando);
    cabeca.rotation.z = Math.sin(t * 2.1) * 0.05 * (1 - andando);
    raboG.rotation.y = Math.sin(t * 5 + andando * 4) * (0.25 + andando * 0.4);

    // olhar/movimento
    if (st.olhar !== undefined) {
      let d = st.olhar - root.rotation.y;
      while (d > Math.PI) d -= Math.PI * 2;
      while (d < -Math.PI) d += Math.PI * 2;
      root.rotation.y += d * Math.min(1, dt * (st.boss ? 6 : 9));
    }
    // ataque: investida
    if (st.atacando !== undefined && st.atacando >= 0) {
      const a = st.atacando;
      corpo.rotation.x = a < 0.4 ? -a * 0.9 : -0.36 + (a - 0.4) * 1.4;
      cabeca.rotation.x = a < 0.4 ? -0.5 : 0.4;
    } else corpo.rotation.x *= 0.85;

    // agachar (tatu)
    if (st.agachado) {
      corpo.position.y = pernaL * 0.4 + corpoR * 0.5;
      for (const p of pernas) p.quadril.rotation.x = 1.6;
      cabeca.position.z = corpoL * 0.55; cabeca.position.y = -corpoR * 0.1;
      root.scale.setScalar(esc * 1.06);
    } else {
      cabeca.position.z = corpoL * 0.95; cabeca.position.y = corpoR * 0.35;
      root.scale.setScalar(esc);
    }

    // piscar
    proximoPiscar -= dt;
    if (proximoPiscar <= 0) { piscar = 0.12; proximoPiscar = 1.4 + Math.random() * 3; }
    if (piscar > 0) piscar -= dt;
    for (const o of olhos) o.scale.y = piscar > 0 ? 0.15 : 1;

    if (st.inconsciente) { root.rotation.z = Math.PI / 2.3; root.position.y = 0.32 * esc; }
    else root.rotation.z *= 0.8;
  }

  function bobb() {}
  return { root, update, cabeca };
}

// ───────────── ESPÉCIES ─────────────
export function criarBicho(chave) {
  switch (chave) {
    case 'peru': {
      const g = quadrupede({
        cor: '#9c6b3f', cor2: '#c74b3c', esc: 0.85,
        corpoL: 0.72, corpoR: 0.4, cabecaR: 0.24, focinhoL: 0.14, focinhoAbaixo: true,
        pernaL: 0.34, rabo: 'leque', orelhas: 'nenhuma', barriga: '#d8b070',
      });
      // pescoço + cabeça de peru (acima do corpo)
      const pescoco = m(CAP(0.1, 0.3, 8), '#9c6b3f');
      pescoco.position.set(0, 0.34, 0.5); pescoco.rotation.x = 0.4;
      g.cabeca.parent.add(pescoco);
      const barbela = m(ESFERA, '#c74b3c', 0.06, 0.14, 0.05);
      barbela.position.set(0, -0.16, 0.1); g.cabeca.add(barbela);
      return g;
    }
    case 'capivara':
      return quadrupede({
        cor: '#a3763f', cor2: '#8a6234', esc: 1.15,
        corpoL: 1.05, corpoR: 0.44, cabecaR: 0.3, focinhoL: 0.26, focinhoAbaixo: true,
        pernaL: 0.42, rabo: 'curto', orelhas: 'abalos', barriga: '#c49a62',
      });
    case 'tatu': {
      const g = quadrupede({
        cor: '#8d6b4a', cor2: '#5e4630', esc: 0.95,
        corpoL: 0.8, corpoR: 0.4, cabecaR: 0.22, focinhoL: 0.16, focinhoAbaixo: true,
        pernaL: 0.3, rabo: 'curto', orelhas: 'abalos',
      });
      // casco com faixas
      const casco = m(ESFERA, '#6b4f33', 0.5, 0.42, 0.62);
      casco.position.y = 0.14;
      g.root.children[0].add(casco);
      for (let i = -1; i <= 1; i++) {
        const faixa = m(new THREE.TorusGeometry(0.4 - Math.abs(i) * 0.07, 0.035, 6, 14, Math.PI), '#4a3524');
        faixa.rotation.x = Math.PI / 2; faixa.rotation.z = Math.PI / 2;
        faixa.position.set(0, 0.16, i * 0.26);
        g.root.children[0].add(faixa);
      }
      return g;
    }
    case 'lobo':
      return quadrupede({
        cor: '#c96a2a', cor2: '#3a2c22', esc: 1.1,
        corpoL: 1.1, corpoR: 0.42, cabecaR: 0.29, focinhoL: 0.3,
        pernaL: 0.48, rabo: 'cauda', orelhas: 'pinos', barriga: '#e89a5a', crista: false,
      });
    case 'jacare': {
      const g = quadrupede({
        cor: '#4e7a3a', cor2: '#39592b', esc: 1.45,
        corpoL: 1.5, corpoR: 0.4, cabecaR: 0.3, focinhoL: 0.55, focinhoAbaixo: true,
        pernaL: 0.28, rabo: 'longo', orelhas: 'nenhuma', espinhos: true,
      });
      // mandíbula
      const mand = m(ESFERA, '#5d8f46', 0.26, 0.1, 0.5);
      mand.position.set(0, -0.16, 0.4); g.cabeca.add(mand);
      const dentes = [];
      for (let i = -2; i <= 2; i++) {
        const d = m(new THREE.ConeGeometry(0.04, 0.1, 4), '#efe3c8');
        d.position.set(i * 0.1, -0.05, 0.62 + Math.abs(i) * -0.06);
        d.rotation.x = Math.PI; g.cabeca.add(d); dentes.push(d);
      }
      return g;
    }
    case 'gato_sombrio': {
      const g = quadrupede({
        cor: '#17131d', cor2: '#0c0a10', esc: 1.9,
        corpoL: 1.25, corpoR: 0.5, cabecaR: 0.36, focinhoL: 0.2,
        pernaL: 0.55, rabo: 'longo', orelhas: 'pinos',
      });
      // olhos brilhantes
      for (const o of g.cabeca.children) {
        if (o.name === 'outline') continue;
      }
      const olhosBrilho = [];
      g.cabeca.traverse((c) => {
        if (c.isMesh && c.material && c.material.color && c.material.color.getHex() === 0x171009 && c.scale.x < 0.2) olhosBrilho.push(c);
      });
      for (const o of olhosBrilho) {
        o.material = new THREE.MeshBasicMaterial({ color: 0xffe14d });
        o.scale.set(0.1, 0.11, 0.06);
      }
      // bigodes
      for (const sx of [-1, 1]) for (let i = -1; i <= 1; i++) {
        const bg = m(CAIXA(0.012, 0.012, 0.012), '#efe3c8', 1, 1, 6);
        bg.scale.set(0.015, 0.015, 0.4);
        bg.position.set(sx * 0.14, -0.04 + i * 0.05, 0.3);
        bg.rotation.y = sx * 0.5; bg.rotation.x = i * 0.12;
        g.cabeca.add(bg);
      }
      return g;
    }
    default:
      return quadrupede({});
  }
}

// ───────────── ITENS NA MÃO ─────────────
export function criarNaMao(id) {
  const g = new THREE.Group();
  switch (id) {
    case 'machado_madeira': case 'machado_pedra': case 'machado_ferro': {
      const corHead = id === 'machado_madeira' ? '#8a6a3c' : id === 'machado_pedra' ? '#9a958c' : '#b8c4c9';
      const cabo = m(CIL(0.045, 0.05, 0.62, 8), '#9a7440'); g.add(cabo);
      const cabeca = m(CAIXA, corHead, 0.3, 0.2, 0.09); cabeca.position.set(0.1, 0.26, 0); g.add(cabeca);
      break;
    }
    case 'picareta_madeira': case 'picareta_pedra': case 'picareta_ferro': {
      const corHead = id === 'picareta_madeira' ? '#8a6a3c' : id === 'picareta_pedra' ? '#9a958c' : '#b8c4c9';
      const cabo = m(CIL(0.045, 0.05, 0.66, 8), '#9a7440'); g.add(cabo);
      const bico = m(CAIXA, corHead, 0.5, 0.1, 0.1); bico.position.y = 0.3; bico.rotation.z = 0.12; g.add(bico);
      break;
    }
    case 'porrete': {
      const p = m(CIL(0.07, 0.13, 0.6, 8), '#9a7440'); g.add(p);
      for (let i = 0; i < 4; i++) {
        const es = m(new THREE.ConeGeometry(0.035, 0.1, 4), '#8a8578');
        const a = (i / 4) * Math.PI * 2;
        es.position.set(Math.cos(a) * 0.11, 0.18, Math.sin(a) * 0.11);
        es.rotation.z = -Math.cos(a) * 1.4; es.rotation.x = Math.sin(a) * 1.4;
        g.add(es);
      }
      break;
    }
    case 'lanco_ferro': {
      const haste = m(CIL(0.04, 0.04, 1.3, 8), '#9a7440'); g.add(haste);
      const ponta = m(new THREE.ConeGeometry(0.09, 0.3, 6), '#c8d2d6'); ponta.position.y = 0.75; g.add(ponta);
      break;
    }
    case 'estilingue': {
      const y = m(CAIXA, '#9a7440', 0.06, 0.3, 0.06); y.position.y = 0.1; g.add(y);
      for (const sx of [-1, 1]) {
        const bra = m(CAP(0.03, 0.3, 6), '#9a7440');
        bra.position.set(sx * 0.11, 0.36, 0); bra.rotation.z = sx * -0.5; g.add(bra);
      }
      const elas = m(CAIXA, '#5e4630', 0.26, 0.02, 0.02); elas.position.y = 0.5; g.add(elas);
      break;
    }
    case 'revolvel': {
      const corpo = m(CAIXA, '#3c3a38', 0.1, 0.14, 0.28); corpo.position.y = 0.05; g.add(corpo);
      const cano = m(CIL(0.045, 0.045, 0.34, 8), '#57544f');
      cano.rotation.x = Math.PI / 2; cano.position.set(0, 0.09, 0.28); g.add(cano);
      const cabo = m(CAIXA, '#6b4a2a', 0.09, 0.22, 0.1); cabo.position.set(0, -0.1, -0.08); cabo.rotation.x = 0.3; g.add(cabo);
      break;
    }
    case 'bola': {
      for (let i = 0; i < 2; i++) {
        const ped = m(ESFERA, '#8a8578', 0.1, 0.1, 0.1); ped.position.set((i - 0.5) * 0.16, 0, 0); g.add(ped);
        const corda = m(CAIXA, '#c9b287', 0.02, 0.02, 0.3); corda.position.set((i - 0.5) * 0.08, 0.02, 0.16); corda.rotation.y = (i - 0.5) * 0.6; g.add(corda);
      }
      break;
    }
    case 'dardo_soro': {
      const h = m(CIL(0.03, 0.03, 0.4, 6), '#c9b287'); g.add(h);
      const t = m(new THREE.ConeGeometry(0.05, 0.12, 6), '#7b4fa0'); t.position.y = 0.26; g.add(t);
      const a = m(new THREE.ConeGeometry(0.06, 0.1, 6), '#efe3c8'); a.position.y = -0.2; a.rotation.x = Math.PI; g.add(a);
      break;
    }
    case 'cantil': {
      const c = m(CIL(0.12, 0.1, 0.3, 10), '#7a5a33'); g.add(c);
      const tampo = m(CIL(0.07, 0.07, 0.06, 8), '#d9a441'); tampo.position.y = 0.17; g.add(tampo);
      break;
    }
    default: {
      // mão vazia: luva já existe; nada
      const nada = m(CAIXA, '#f5f0e2', 0.01, 0.01, 0.01); g.add(nada);
    }
  }
  g.scale.setScalar(1.15);
  return g;
}
