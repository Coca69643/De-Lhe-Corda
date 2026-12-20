// ═══════════════════════════════════════════════════════
// MUNDO — render do layout gerado por seed (gerador.js).
// Terreno em chunks com LOD · props em InstancedMesh ·
// POIs (píer/vila/naufrágio/guardiões) posicionados pelo layout.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { Rng } from '../core/rng.js';
import { CFG } from '../game/data.js';
import { texGrama, texAgua, texCeu, texFachada, texTijolos, texMadeira, canvasTex } from '../art/textures.js';
import { toon, malha, comOutline, blobShadow, matOutline } from '../art/materials.js';
import {
  gerarLayout, alturaEm as gAltura, profundidade as gProf, biomaEm as gBioma,
  inclinacao as gIncl, noPier as gNoPier, podeBeber as gBeber, bloqueadoTerreno,
  aplanar as gAplanar, pontoAndavel as gPontoAndavel,
  WG_VERSAO, LIM_RASO, PIER_Y, BIOMAS, CEL,
} from './gerador.js';

const ESFERA = new THREE.SphereGeometry(1, 12, 10);
const CAIXA = new THREE.BoxGeometry(1, 1, 1);
const CIL = (rt, rb, h, s = 10) => new THREE.CylinderGeometry(rt, rb, h, s);
const CONE = (r, h, s = 8) => new THREE.ConeGeometry(r, h, s);

const CH = 64;                          // lado do chunk (m)
const SEG0 = Math.round(CH / CEL);      // LOD0: nós exatos de alturaEm (2 m)
const SEG1 = 16;                        // LOD1: 4 m alinhado (visual distante)
const LOD0_DIST = 150;                  // LOD0 abaixo desta distância (m)

// ═══════ MALHA DE UM CHUNK ═══════
// LOD0: grade de nós com as ALTURAS EXATAS de alturaEm; células com
// curvatura |d| = |Δx + Δz| > 1,16 são subdivididas (S = 2,4,8) até o erro
// da interpolação linear ficar ≤ 0,3 m (d / 4S² ≤ 0,29).
// Sem isso, o raio do teste divergiria de alturaEm dentro das células.
const COR_BIOMA = {
  praia: new THREE.Color('#d9c9a0'),
  mata: new THREE.Color('#6f8f4a'),
  pantano: new THREE.Color('#5d7a52'),
  colina: new THREE.Color('#8a8f6b'),
  fundo: new THREE.Color('#b9ab84'),   // areia submersa
};
const _corV = new THREE.Color();
function corVertice(layout, x, z, y, out) {
  out.copy(COR_BIOMA[gBioma(layout, x, z)] ?? COR_BIOMA.fundo);
  if (y > -0.45 && y < 0) {            // linha d'água: areia umedecida → fundo
    const t = (y + 0.45) / 0.45;
    const areia = COR_BIOMA.praia.clone().multiplyScalar(0.95);
    out.copy(COR_BIOMA.fundo).lerp(areia, t);
  } else if (y <= -0.45) {
    out.copy(COR_BIOMA.fundo);
  }
  return out;
}

function geoChunk(layout, i, j, seg) {
  const x0 = i * CH, z0 = j * CH;        // referencial do layout [0, LADO]
  const passo = CH / seg;
  const n = seg + 1;
  const alt = (x, z) => gAltura(layout, x, z);
  const pos = [], cols = [], ind = [];
  const addVert = (x, z, y) => {
    pos.push(x, y, z);
    corVertice(layout, x, z, y, _corV);
    cols.push(_corV.r, _corV.g, _corV.b);
    return pos.length / 3 - 1;
  };
  const quad = (a, b, c, d) => { ind.push(a, c, d, a, d, b); };  // normal +y

  if (seg !== SEG0) {
    // LOD distante: PlaneGeometry alinhado (aproximação visual, não medido)
    const geoP = new THREE.PlaneGeometry(CH, CH, seg, seg);
    geoP.rotateX(-Math.PI / 2);
    const pp = geoP.attributes.position;
    const colsP = new Float32Array(pp.count * 3);
    for (let v = 0; v < pp.count; v++) {
      const x = x0 + pp.getX(v) + CH / 2, z = z0 + pp.getZ(v) + CH / 2;
      const y = alt(x, z);
      pp.setXYZ(v, x, y, z);
      corVertice(layout, x, z, y, _corV);
      colsP[v * 3] = _corV.r; colsP[v * 3 + 1] = _corV.g; colsP[v * 3 + 2] = _corV.b;
    }
    geoP.setAttribute('color', new THREE.BufferAttribute(colsP, 3));
    geoP.computeVertexNormals();
    return geoP;
  }

  // grade de nós (alturas exatas)
  const ni = new Int32Array(n * n);
  const ny = new Float32Array(n * n);
  for (let jj = 0; jj < n; jj++) {
    for (let ii = 0; ii < n; ii++) {
      const x = x0 + ii * passo, z = z0 + jj * passo;
      const y = alt(x, z);
      ny[jj * n + ii] = y;
      ni[jj * n + ii] = addVert(x, z, y);
    }
  }
  for (let jj = 0; jj < seg; jj++) {
    for (let ii = 0; ii < seg; ii++) {
      const y00 = ny[jj * n + ii], y10 = ny[jj * n + ii + 1];
      const y01 = ny[(jj + 1) * n + ii], y11 = ny[(jj + 1) * n + ii + 1];
      const d = Math.abs(y11 - y10 - y01 + y00);   // diferença mista real
      const S = d <= 1.16 ? 1 : d <= 4.64 ? 2 : d <= 18.56 ? 4 : 8;
      const a = ni[jj * n + ii], b = ni[jj * n + ii + 1];
      const c = ni[(jj + 1) * n + ii], e = ni[(jj + 1) * n + ii + 1];
      if (S === 1) { quad(a, b, c, e); continue; }
      const sub = [];
      for (let sj = 0; sj <= S; sj++) {
        sub[sj] = [];
        for (let si = 0; si <= S; si++) {
          if (si === 0 && sj === 0) sub[sj][si] = a;
          else if (si === S && sj === 0) sub[sj][si] = b;
          else if (si === 0 && sj === S) sub[sj][si] = c;
          else if (si === S && sj === S) sub[sj][si] = e;
          else {
            const x = x0 + (ii + si / S) * passo, z = z0 + (jj + sj / S) * passo;
            sub[sj][si] = addVert(x, z, alt(x, z));
          }
        }
      }
      for (let sj = 0; sj < S; sj++)
        for (let si = 0; si < S; si++)
          quad(sub[sj][si], sub[sj][si + 1], sub[sj + 1][si], sub[sj + 1][si + 1]);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(cols, 3));
  geo.setIndex(ind);
  geo.computeVertexNormals();
  return geo;
}

export const World = {
  raiz: null,
  layout: null,
  colisoes: [],        // {x,z,r} circulares · {x,z,w,d,rot} retângulos
  nos: [],             // recursos: {tipo,x,z,r,vida,vidaMax,meshRef?,idx?,grupo,respawn}
  aguas: [],           // {x,z,rx,rz} (água rasa p/ barreira/beber legado)
  lampadas: [],        // {x,z,mesh,emissivo}
  marcadores: {},      // pistas de missão {chave:{x,z,mesh}}
  sino: null, pedestal: null, relogioPonteiros: null, relogioLivre: false,
  _aguaMats: [], _ceu: null, _nuvens: [], _envolopes: [],
  _chunks: [],         // {mesh, i, j, lod}
  _nucleos: [],        // discos já aplanados (construções) — saias os protegem
  SEG0, SEG1,          // segmentos das malhas (testes forçam LOD0 = SEG0)
  tempo: 0,

  // ───────── leitura do terreno ─────────
  alturaEm(x, z) { return this.layout ? gAltura(this.layout, x, z) : 0; },
  profundidade(x, z) { return this.layout ? gProf(this.layout, x, z) : 0; },
  biomaEm(x, z) { return this.layout ? gBioma(this.layout, x, z) : 'fundo'; },
  inclinacao(x, z) { return this.layout ? gIncl(this.layout, x, z) : 0; },
  noPier(x, z) { return this.layout ? gNoPier(this.layout, x, z) : false; },
  podeBeber(x, z) { return this.layout ? gBeber(this.layout, x, z) : null; },

  // altura em que se põe o pé: deck do píer ou terreno
  deckY(x, z) {
    if (!this.layout) return 0;
    if (gNoPier(this.layout, x, z)) return PIER_Y;
    return gAltura(this.layout, x, z);
  },

  // há água (rasa/profunda) num raio? (plantação/animais)
  aguaPerto(x, z, r = 6) {
    if (!this.layout) return false;
    for (let a = 0; a < 10; a++) {
      const ang = (a / 10) * Math.PI * 2;
      for (let d = 2; d <= r; d += 2)
        if (gProf(this.layout, x + Math.cos(ang) * d, z + Math.sin(ang) * d) > 0.12) return true;
    }
    return false;
  },

  // ───────── colisões ─────────
  addCirculo(x, z, r) { const c = { x, z, r }; this.colisoes.push(c); return c; },
  addAABB(x, z, w, d) { const c = { x, z, w, d }; this.colisoes.push(c); return c; },

  // colide com mundo (círculo raio r)? terreno + estáticas (gerador + construídas)
  bloqueado(x, z, r = 0.5) {
    if (!this.layout) return false;
    if (bloqueadoTerreno(this.layout, x, z, r)) return true;
    for (const c of this.colisoes) {
      if (c.r !== undefined) {
        const dx = x - c.x, dz = z - c.z;
        if (dx * dx + dz * dz < (c.r + r) * (c.r + r)) return true;
      } else if (c.rot) {
        const co = Math.cos(-c.rot), si = Math.sin(-c.rot);
        const lx = (x - c.x) * co - (z - c.z) * si, lz = (x - c.x) * si + (z - c.z) * co;
        if (Math.abs(lx) < c.w / 2 + r && Math.abs(lz) < c.d / 2 + r) return true;
      } else {
        if (Math.abs(x - c.x) < c.w / 2 + r && Math.abs(z - c.z) < c.d / 2 + r) return true;
      }
    }
    return false;
  },

  livreDeRecursos(x, z, margem = 2) {
    for (const n of this.nos) {
      if (!n.ativo) continue;
      const dx = x - n.x, dz = z - n.z;
      if (dx * dx + dz * dz < (n.r + margem) ** 2) return false;
    }
    for (const c of this.colisoes) {
      if (c.r !== undefined) {
        if (c.r < 0.7) continue;
        const dx = x - c.x, dz = z - c.z;
        if (dx * dx + dz * dz < (c.r + margem) ** 2) return false;
      } else if (Math.abs(x - c.x) < c.w / 2 + margem && Math.abs(z - c.z) < c.d / 2 + margem) return false;
    }
    return true;
  },

  // ───────── construções: terreno nivelado ─────────
  // Mede o desnível do sítio (disco de raio `raio`): se ≤ lim, aplanar o
  // terreno até a altura do centro e devolver a base; senão rejeitar (null).
  aplanarSitio(x, z, raioBase, lim = 0.3) {
    if (!this.layout) return 0;
    const l = this.layout;
    let mn = Infinity, mx = -Infinity;
    const amostra = (px, pz) => {
      const a = gAltura(l, px, pz);
      if (a < mn) mn = a;
      if (a > mx) mx = a;
    };
    amostra(x, z);
    for (let k = 0; k < 16; k++) {          // desnível SOB A BASE (≤ 0,3 m)
      const a = (k / 16) * Math.PI * 2;
      amostra(x + Math.cos(a) * raioBase, z + Math.sin(a) * raioBase);
    }
    if (mx - mn > lim) return null;
    const y = gAltura(l, x, z);
    const rN = raioBase + 3;
    gAplanar(l, x, z, rN, y);                              // núcleo exato
    gAplanar(l, x, z, rN, y, rN + 3, this._nucleos);       // saia sem degrau
    this._nucleos.push({ x, z, r: rN });
    this._reconstruirChunks(x, z, rN + 3);
    return y;
  },

  // aplanar forçado (restauração de save: nunca rejeita)
  aplanarForcado(x, z, raioBase) {
    if (!this.layout) return 0;
    const y = gAltura(this.layout, x, z);
    const rN = raioBase + 3;
    gAplanar(this.layout, x, z, rN, y);
    gAplanar(this.layout, x, z, rN, y, rN + 3, this._nucleos);
    this._nucleos.push({ x, z, r: rN });
    this._reconstruirChunks(x, z, rN + 3);
    return y;
  },

  // ponto andável mais próximo (terra seca; nunca na água nem no píer)
  pontoAndavel(x, z, rMax = 90) {
    if (!this.layout) return { x, z };
    return gPontoAndavel(this.layout, x, z, rMax);
  },

  // refaz as malhas dos chunks que cobrem o disco (x, z, raio)
  _reconstruirChunks(x, z, raio) {
    const NC = Math.ceil(CFG.MUNDO / CH);
    const i0 = Math.max(0, Math.floor((x - raio) / CH));
    const i1 = Math.min(NC - 1, Math.floor((x + raio) / CH));
    const j0 = Math.max(0, Math.floor((z - raio) / CH));
    const j1 = Math.min(NC - 1, Math.floor((z + raio) / CH));
    for (const ch of this._chunks) {
      if (ch.i < i0 || ch.i > i1 || ch.j < j0 || ch.j > j1) continue;
      ch.mesh.geometry.dispose();
      ch.mesh.geometry = this._chunkGeo(ch.i, ch.j, ch.lod === 0 ? SEG0 : SEG1);
    }
  },

  // ═══════════════ GERAÇÃO ═══════════════
  gerar(seed = 12345) {
    const layout = gerarLayout(seed >>> 0, CFG.MUNDO);
    this.layout = layout;
    const rng = new Rng(seed);
    const raiz = new THREE.Group();
    raiz.name = 'mundo';
    this.raiz = raiz;
    this.colisoes = []; this.nos = []; this.aguas = []; this.lampadas = [];
    this.marcadores = {}; this._envolopes = []; this._chunks = []; this._aguaMats = [];
    this._nucleos = [];
    this.sino = null; this.pedestal = null; this.relogioPonteiros = null; this.relogioLivre = false;

    const alt = (x, z) => gAltura(layout, x, z);
    const LADO = CFG.MUNDO;

    // ═══ TERRENO EM CHUNKS (LOD por distância da câmera) ═══
    const NC = Math.ceil(LADO / CH);

    // ── vila nivelada ANTES de malhar: altura única sob TODOS os edifícios
    //    (discos sobrepostos com a mesma base → cantos exatos, sem conflito),
    //    com saia suave até o terreno natural e pedestal no mesmo nível ──
    if (layout.edificios.length) {
      let soma = 0;
      for (const p of layout.edificios) soma += gAltura(layout, p.x, p.z);
      const yPad = soma / layout.edificios.length;
      const nucleos = layout.edificios.map(p => ({
        x: p.x, z: p.z, r: Math.hypot(p.w, p.d) / 2 + 3,
      }));
      const vil = layout.pois.vila;
      if (vil) nucleos.push({ x: vil.x, z: vil.z, r: 5.5 });
      for (const c of nucleos) gAplanar(layout, c.x, c.z, c.r, yPad);
      for (const c of nucleos) gAplanar(layout, c.x, c.z, c.r, yPad, c.r + 3, nucleos);
      this._nucleos.push(...nucleos);
    }
    // torre: pátio próprio (isolada dos edifícios)
    const tor = layout.pois.torre;
    if (tor) {
      const yt = gAltura(layout, tor.x, tor.z);
      gAplanar(layout, tor.x, tor.z, 6, yt);
      gAplanar(layout, tor.x, tor.z, 6, yt, 9, this._nucleos);
      this._nucleos.push({ x: tor.x, z: tor.z, r: 6 });
    }

    const terrenoMat = new THREE.MeshLambertMaterial({ vertexColors: true });
    for (let j = 0; j < NC; j++) {
      for (let i = 0; i < NC; i++) {
        // vértices em coordenadas DO MUNDO [0, LADO] (mesh na origem)
        const mesh = new THREE.Mesh(geoChunk(layout, i, j, SEG0), terrenoMat);
        mesh.receiveShadow = false;
        raiz.add(mesh);
        this._chunks.push({ mesh, i, j, lod: 0 });
      }
    }

    // ═══ ÁGUA (plano único sobre o mapa inteiro) ═══
    const aguaTex = texAgua();
    {
      const mat = new THREE.MeshBasicMaterial({ map: aguaTex, transparent: true, opacity: 0.93, color: '#ffffff', depthWrite: false });
      const m = new THREE.Mesh(new THREE.PlaneGeometry(LADO + 600, LADO + 600), mat);
      m.rotation.x = -Math.PI / 2; m.position.set(LADO / 2, 0.05, LADO / 2); m.renderOrder = 3;
      raiz.add(m); this._aguaMats.push(mat);
      const mat2 = mat.clone(); mat2.opacity = 0.97; mat2.color = new THREE.Color('#dfeee8');
      const m2 = new THREE.Mesh(new THREE.PlaneGeometry(LADO + 1400, LADO + 1400), mat2);
      m2.rotation.x = -Math.PI / 2; m2.position.set(LADO / 2, -0.02, LADO / 2); m2.renderOrder = 2;
      raiz.add(m2); this._aguaMats.push(mat2);
      this.aguas = [{ x: LADO / 2, z: LADO / 2, rx: LADO, rz: LADO }];
    }

    // ═══ CÉU + NUVENS ═══
    const ceu = new THREE.Mesh(new THREE.SphereGeometry(LADO * 1.4, 20, 12),
      new THREE.MeshBasicMaterial({ map: texCeu(), side: THREE.BackSide, fog: false, depthWrite: false }));
    ceu.position.set(LADO / 2, 0, LADO / 2);
    ceu.renderOrder = -10;
    raiz.add(ceu); this._ceu = ceu;

    const texNuvem = canvasTex(256, 128, (c, w, h) => {
      c.clearRect(0, 0, w, h);
      c.fillStyle = 'rgba(245,240,225,.95)';
      const blobs = [[60, 80, 40], [110, 62, 52], [165, 76, 44], [205, 86, 30], [90, 90, 36], [140, 92, 40]];
      for (const [x, y, r] of blobs) { c.beginPath(); c.arc(x, y, r, 0, 7); c.fill(); }
      c.strokeStyle = 'rgba(60,50,30,.35)'; c.lineWidth = 4;
      c.beginPath(); c.moveTo(24, 96);
      for (const [x, y, r] of blobs) c.quadraticCurveTo(x - r * 0.5, y + r * 0.8, x, y + r * 0.75);
      c.stroke();
    });
    for (let i = 0; i < 9; i++) {
      const n = new THREE.Mesh(new THREE.PlaneGeometry(90 + rng.range(0, 70), 40 + rng.range(0, 24)),
        new THREE.MeshBasicMaterial({ map: texNuvem, transparent: true, depthWrite: false, fog: false, opacity: 0.92 }));
      n.position.set(rng.range(-LADO * 0.2, LADO * 1.2), rng.range(90, 160), rng.range(-LADO * 0.2, LADO * 1.2));
      n.rotation.x = Math.PI / 2 + rng.range(-0.2, 0.2);
      n.rotation.z = rng.ang();
      n.renderOrder = -5;
      raiz.add(n); this._nuvens.push(n);
    }

    // ═══ RUAS + PRAÇA (máscara do layout) ═══
    {
      const ruaTex = canvasTex(64, 64, (c, w, h) => {
        c.fillStyle = '#8d8574'; c.fillRect(0, 0, w, h);
        c.strokeStyle = 'rgba(60,52,40,.5)'; c.lineWidth = 3;
        c.strokeRect(1, 1, w - 2, h - 2);
        c.beginPath(); c.moveTo(w / 2, 4); c.lineTo(w / 2, h - 4); c.stroke();
      });
      const ruaMat = new THREE.MeshBasicMaterial({ map: ruaTex, transparent: true, opacity: 0.9, depthWrite: false });
      // praça
      const vila = layout.pois.vila;
      if (vila) {
        const pr = new THREE.Mesh(new THREE.CircleGeometry(34, 40), ruaMat);
        pr.rotation.x = -Math.PI / 2;
        pr.position.set(vila.x, alt(vila.x, vila.z) + 0.06, vila.z);
        pr.renderOrder = 1;
        raiz.add(pr);
      }
      // trilhos dos caminhos
      for (const cam of layout.caminhos) {
        for (let k = 0; k < cam.pts.length - 1; k++) {
          const [x1, z1] = cam.pts[k], [x2, z2] = cam.pts[k + 1];
          const dx = x2 - x1, dz = z2 - z1;
          const len = Math.hypot(dx, dz);
          if (len < 0.5) continue;
          const q = new THREE.Mesh(new THREE.PlaneGeometry(len, 3.4), ruaMat);
          q.rotation.x = -Math.PI / 2;
          q.rotation.z = -Math.atan2(dz, dx);
          const mx = (x1 + x2) / 2, mz = (z1 + z2) / 2;
          q.position.set(mx, alt(mx, mz) + 0.05, mz);
          q.renderOrder = 1;
          raiz.add(q);
        }
      }
    }

    // ═══ PROPS (árvores/pedras/arbustos do layout) ═══
    const dummy = new THREE.Object3D();
    const props = layout.props;

    // colisões estáticas do layout (árvores primeiro, depois pedras/arbustos, depois estruturas)
    const nArv = props.arvores.length, nPed = props.pedras.length, nArb = props.arbustos.length;
    const colDasArvores = layout.colisoes.slice(0, nArv);
    const colDasPedras = layout.colisoes.slice(nArv, nArv + nPed);
    const colDasArbustos = layout.colisoes.slice(nArv + nPed, nArv + nPed + nArb);
    const colOutras = layout.colisoes.slice(nArv + nPed + nArb);
    for (const c of layout.colisoes) this.colisoes.push(c);   // estáticas completas

    // — árvores (tronco + copa) —
    {
      const lista = props.arvores;
      const troncoGeo = CIL(0.32, 0.5, 3.4, 7);
      const tMesh = new THREE.InstancedMesh(troncoGeo, toon('#7a5a33'), lista.length);
      const tOut = new THREE.InstancedMesh(troncoGeo, matOutline(), lista.length);
      const copaGeo = new THREE.IcosahedronGeometry(1.9, 1);
      const cMesh = new THREE.InstancedMesh(copaGeo, toon('#5f7f3a'), lista.length);
      const cOut = new THREE.InstancedMesh(copaGeo, matOutline(), lista.length);
      lista.forEach((p, i) => {
        const y = alt(p.x, p.z);
        dummy.position.set(p.x, y + 1.7 * p.e, p.z);
        dummy.rotation.set(0, p.r, 0);
        dummy.scale.set(p.e, p.e, p.e); dummy.updateMatrix();
        tMesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.07); dummy.updateMatrix();
        tOut.setMatrixAt(i, dummy.matrix);
        dummy.position.set(p.x, y + (3.4 + 1.6 * p.e) * p.e * 0.62 + 1.6 * p.e, p.z);
        dummy.rotation.set(p.r * 0.3, p.r, p.r * 0.2);
        dummy.scale.set(p.e * 1.15, p.e * 0.95, p.e * 1.15); dummy.updateMatrix();
        cMesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.05); dummy.updateMatrix();
        cOut.setMatrixAt(i, dummy.matrix);
      });
      tMesh.instanceMatrix.needsUpdate = true; tOut.instanceMatrix.needsUpdate = true;
      cMesh.instanceMatrix.needsUpdate = true; cOut.instanceMatrix.needsUpdate = true;
      raiz.add(tMesh, tOut, cMesh, cOut);
      this._imArvore = { meshes: [tMesh, cMesh], outlines: [tOut, cOut] };
      lista.forEach((p, i) => this.nos.push({
        tipo: 'arvore', sub: 'arvore', x: p.x, z: p.z, r: 1.3 * p.e,
        vida: 4, vidaMax: 4, ativo: true, respawn: 0, e: p.e, ang: p.r,
        meshRefs: this._imArvore.meshes, outlineRefs: this._imArvore.outlines, instIdx: i,
        col: colDasArvores[i],
      }));
    }

    // — pedras (minério via instanceColor) —
    {
      const lista = props.pedras;
      const geo = new THREE.DodecahedronGeometry(1.15, 0);
      const mesh = new THREE.InstancedMesh(geo, toon('#9a958c'), lista.length);
      const outline = new THREE.InstancedMesh(geo, matOutline(), lista.length);
      lista.forEach((p, i) => {
        const y = alt(p.x, p.z);
        dummy.position.set(p.x, y + 0.55 * p.e, p.z);
        dummy.rotation.set(p.r * 0.4, p.r, p.r * 0.25);
        dummy.scale.set(p.e * 1.2, p.e * 0.8, p.e); dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.06); dummy.updateMatrix();
        outline.setMatrixAt(i, dummy.matrix);
        const c = p.tipo === 'ferro' ? new THREE.Color('#6d757b') : p.tipo === 'ouro' ? new THREE.Color('#b99a4a') : new THREE.Color('#9a958c');
        mesh.setColorAt(i, c);
      });
      mesh.instanceMatrix.needsUpdate = true; outline.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      raiz.add(mesh, outline);
      lista.forEach((p, i) => this.nos.push({
        tipo: p.tipo === 'ouro' ? 'ouro' : p.tipo === 'ferro' ? 'ferro' : 'pedra',
        sub: p.tipo === 'ouro' ? 'ouro' : p.tipo === 'ferro' ? 'ferro' : 'pedra',
        x: p.x, z: p.z, r: 1.25 * p.e, vida: 4, vidaMax: 4, ativo: true, respawn: 0,
        e: p.e, ang: p.r, meshRefs: [mesh], outlineRefs: [outline], instIdx: i, col: colDasPedras[i],
      }));
    }

    // — arbustos (frutas + fibra) —
    {
      const lista = props.arbustos;
      const geo = new THREE.IcosahedronGeometry(1, 1);
      const mesh = new THREE.InstancedMesh(geo, toon('#6d8f46'), lista.length);
      const outline = new THREE.InstancedMesh(geo, matOutline(), lista.length);
      const frutas = new THREE.InstancedMesh(ESFERA, toon('#c74b3c'), lista.length * 3);
      lista.forEach((p, i) => {
        const y = alt(p.x, p.z);
        dummy.position.set(p.x, y + 0.62 * p.e, p.z);
        dummy.rotation.set(0, p.r, 0);
        dummy.scale.set(p.e * 1.2, p.e * 0.85, p.e * 1.2); dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.07); dummy.updateMatrix();
        outline.setMatrixAt(i, dummy.matrix);
        for (let f = 0; f < 3; f++) {
          dummy.position.set(p.x + Math.cos(p.r + f * 2.1) * p.e * 0.8, y + (0.7 + f * 0.22) * p.e, p.z + Math.sin(p.r + f * 2.1) * p.e * 0.8);
          dummy.rotation.set(0, 0, 0); dummy.scale.setScalar(0.16 * p.e); dummy.updateMatrix();
          frutas.setMatrixAt(i * 3 + f, dummy.matrix);
        }
      });
      mesh.instanceMatrix.needsUpdate = true; outline.instanceMatrix.needsUpdate = true;
      frutas.instanceMatrix.needsUpdate = true;
      raiz.add(mesh, outline, frutas);
      lista.forEach((p, i) => this.nos.push({
        tipo: 'arbusto', sub: 'arbusto', x: p.x, z: p.z, r: 1.1 * p.e,
        vida: 2, vidaMax: 2, ativo: true, respawn: 0, e: p.e, ang: p.r,
        meshRefs: [mesh], outlineRefs: [outline], instIdx: i, col: colDasArbustos[i],
      }));
    }

    // — cogumelos do sono —
    for (const p of props.cogumelos) {
      const g = new THREE.Group();
      const haste = malha(CIL(0.1, 0.14, 0.5, 8), toon('#e8dcc0')); haste.position.y = 0.25;
      const topo = malha(ESFERA, toon('#7b4fa0'), 0.34, 0.24, 0.34); topo.position.y = 0.55;
      const pingos = [];
      for (let i = 0; i < 4; i++) {
        const pt = new THREE.Mesh(ESFERA, new THREE.MeshBasicMaterial({ color: 0xd9c4ff }));
        pt.scale.setScalar(0.06); pt.position.set(Math.cos(i * 1.7) * 0.2, 0.62, Math.sin(i * 1.7) * 0.2);
        g.add(pt); pingos.push(pt);
      }
      g.add(haste, topo);
      g.position.set(p.x, alt(p.x, p.z), p.z);
      g.scale.setScalar(p.e);
      g.add(blobShadow(0.5));
      raiz.add(g);
      this.nos.push({ tipo: 'cogumelo', sub: 'cogumelo', x: p.x, z: p.z, r: 0.8, vida: 1, vidaMax: 1, ativo: true, respawn: 0, e: p.e, ang: 0, grupo: g, pingos, col: null });
    }

    // ═══ EDIFÍCIOS DA VILA ═══
    {
      const tijoloTex = texTijolos();
      for (const p of layout.edificios) {
        const g = new THREE.Group();
        const hPredio = 4 + (p.f.andares ?? 2) * 2.6;
        const corpo = new THREE.Mesh(CAIXA, toon('#ffffff', { map: tijoloTex }));
        corpo.scale.set(p.w, hPredio, p.d);
        corpo.position.y = hPredio / 2;
        comOutline(corpo, 1.02);
        g.add(corpo);
        const tex = texFachada({ ...p.f, tom: Math.floor(rng.next() * 99) });
        const fachMat = new THREE.MeshBasicMaterial({ map: tex });
        for (const s of [1, -1]) {
          const f = new THREE.Mesh(new THREE.PlaneGeometry(p.w * 0.94, hPredio * 0.94), fachMat);
          f.position.set(0, hPredio / 2, s * (p.d / 2 + 0.06));
          f.rotation.y = s > 0 ? 0 : Math.PI;
          g.add(f);
        }
        const telhado = new THREE.Mesh(CAIXA, toon('#6b4a2a'));
        telhado.scale.set(p.w + 1, 0.7, p.d + 1);
        telhado.position.y = hPredio + 0.3;
        comOutline(telhado, 1.03);
        g.add(telhado);
        const y = alt(p.x, p.z);
        g.position.set(p.x, y, p.z);
        g.rotation.y = p.rot;
        raiz.add(g);
      }
    }

    // ═══ PRAÇA: pedestal do grande relógio + sino ═══
    const vila = layout.pois.vila;
    if (vila) {
      const g = new THREE.Group();
      const base = malha(CIL(1.6, 1.9, 0.8, 12), toon('#a99e83')); base.position.y = 0.4;
      const col = malha(CIL(1.0, 1.2, 1.6, 12), toon('#b3a68a')); col.position.y = 1.6;
      const placa = malha(CAIXA, toon('#57431f'), 1.6, 0.5, 0.12); placa.position.set(0, 1.6, 1.15);
      g.add(base, col, placa);

      const relogio = new THREE.Group(); relogio.position.set(0, 3.1, 0.15);
      const disco = malha(CIL(0.8, 0.8, 0.14, 26), toon('#f4ecd8'));
      disco.rotation.x = Math.PI / 2;
      const aro = malha(new THREE.TorusGeometry(0.85, 0.09, 10, 30), toon('#14110c'));
      relogio.add(disco, aro);
      for (let i = 0; i < 12; i++) {
        const a = (i / 12) * Math.PI * 2;
        const marca = malha(CAIXA, toon('#14110c'), 0.05, i % 3 === 0 ? 0.16 : 0.09, 0.04);
        marca.position.set(Math.sin(a) * 0.64, Math.cos(a) * 0.64, 0.09);
        marca.rotation.z = -a;
        relogio.add(marca);
      }
      const minG = new THREE.Group(); minG.position.z = 0.1; relogio.add(minG);
      const pontMin = malha(CAIXA, toon('#14110c'), 0.06, 0.56, 0.04); pontMin.position.y = 0.24; minG.add(pontMin);
      const horaG = new THREE.Group(); horaG.position.z = 0.1; horaG.rotation.z = -1.1; relogio.add(horaG);
      const pontHora = malha(CAIXA, toon('#14110c'), 0.07, 0.38, 0.05); pontHora.position.y = 0.16; horaG.add(pontHora);
      const miolo = malha(ESFERA, toon('#d9a441'), 0.09, 0.09, 0.06); miolo.position.z = 0.13; relogio.add(miolo);
      minG.rotation.z = 2.3;  // 3h47 — parado desde a tempestade
      g.add(relogio);
      this.relogioPonteiros = { min: minG, hora: horaG };
      this.relogioLivre = false;

      const yv = alt(vila.x, vila.z);
      g.position.set(vila.x, yv, vila.z);
      raiz.add(g);
      this.addCirculo(vila.x, vila.z, 2.1);
      this.pedestal = g;

      const sino = new THREE.Group();
      const sinoCorpo = malha(new THREE.LatheGeometry([
        new THREE.Vector2(0.05, 0), new THREE.Vector2(0.9, 0.1), new THREE.Vector2(1.0, 0.35),
        new THREE.Vector2(0.78, 1.1), new THREE.Vector2(0.4, 1.5), new THREE.Vector2(0.18, 1.62), new THREE.Vector2(0.0, 1.66),
      ], 16), toon('#c9963f'));
      const batente = malha(ESFERA, toon('#57431f'), 0.22, 0.28, 0.22); batente.position.y = 0.35;
      sino.add(sinoCorpo, batente);
      sino.position.set(vila.x, yv + 2.6, vila.z);
      sino.visible = false;
      raiz.add(sino);
      this.sino = sino;
    }

    // ═══ PÍER ═══
    const pier = layout.pois.pier;
    if (pier) {
      const dx = pier.bx - pier.ax, dz = pier.bz - pier.az;
      const len = Math.hypot(dx, dz);
      const ang = Math.atan2(dx, dz);          // rotação p/ o eixo Z
      const mx = (pier.ax + pier.bx) / 2, mz = (pier.az + pier.bz) / 2;
      const g = new THREE.Group();
      const deck = new THREE.Mesh(CAIXA, toon('#ffffff', { map: texMadeira('#8a6a3c') }));
      deck.scale.set(pier.larg, 0.3, len);
      deck.position.y = 0;
      comOutline(deck, 1.015);
      g.add(deck);
      for (let t = 2; t < len - 1; t += 4.5) {          // tábuas
        const linha = new THREE.Mesh(CAIXA, toon('#57431f'));
        linha.scale.set(pier.larg + 0.1, 0.32, 0.22);
        linha.position.set(0, 0, -len / 2 + t);
        g.add(linha);
      }
      for (let t = 3; t < len - 1; t += 7) for (const sx of [-1, 1]) {   // postes
        const poste = malha(CIL(0.22, 0.26, 2.4, 8), toon('#6b4a2a'));
        poste.position.set(sx * (pier.larg / 2 - 0.5), -0.9, -len / 2 + t);
        g.add(poste);
      }
      for (const sx of [-1, 1]) {                       // corrimãos
        const cor = new THREE.Mesh(CAIXA, toon('#8a6a3c'));
        cor.scale.set(0.18, 0.16, len - 2); cor.position.set(sx * (pier.larg / 2 + 0.1), 1.1, 0);
        comOutline(cor, 1.05); g.add(cor);
        for (let t = 3; t < len - 1; t += 7) {
          const p = new THREE.Mesh(CAIXA, toon('#6b4a2a'));
          p.scale.set(0.16, 1.1, 0.16); p.position.set(sx * (pier.larg / 2 + 0.1), 0.6, -len / 2 + t);
          g.add(p);
        }
      }
      g.position.set(mx, PIER_Y, mz);
      g.rotation.y = ang;
      raiz.add(g);

      // barco remo encalhado perto da ponta na areia
      const barco = new THREE.Group();
      const casco = malha(new THREE.SphereGeometry(1, 12, 8, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), toon('#b3312c'), 1.6, 1, 3.6);
      casco.rotation.x = Math.PI; casco.position.y = 0.6;
      const inside = new THREE.Mesh(new THREE.SphereGeometry(0.94, 12, 8, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), toon('#57431f'));
      inside.rotation.x = Math.PI; inside.position.y = 0.62; inside.scale.set(1.55, 1, 3.5);
      barco.add(casco, inside);
      const remo = malha(CIL(0.07, 0.09, 3.4, 6), toon('#9a7440'));
      remo.rotation.z = 1.2; remo.position.set(0.7, 1, 0.5);
      barco.add(remo);
      const bx = pier.ax - dz / len * 4 + dx / len * 9;
      const bz = pier.az + dx / len * 4 + dz / len * 9;
      barco.position.set(bx, alt(bx, bz), bz);
      barco.rotation.y = ang + 0.5;
      barco.add(blobShadow(2.4));
      raiz.add(barco);
      this.addCirculo(bx, bz, 3.4);
    }

    // ═══ NAUFRÁGIO ═══
    const nau = layout.pois.naufragio;
    if (nau) {
      const g = new THREE.Group();
      const casco = malha(CAIXA, toon('#6b4a2a'), 5.5, 3.2, 14);
      casco.position.y = 1.2; casco.rotation.z = 0.22;
      comOutline(casco, 1.02);
      const proa = malha(CONE(3.4, 6, 4), toon('#6b4a2a'));
      proa.rotation.x = -Math.PI / 2; proa.rotation.z = Math.PI / 4; proa.position.set(0, 1.4, 9.6);
      const mastro = malha(CIL(0.24, 0.3, 9, 8), toon('#57431f'));
      mastro.position.set(0.6, 5.4, -1); mastro.rotation.z = 0.35;
      const vela = new THREE.Mesh(new THREE.PlaneGeometry(5, 4.4), toon('#efe3c8', { side: THREE.DoubleSide }));
      vela.position.set(2, 6.4, -1); vela.rotation.y = 0.5; vela.rotation.z = 0.18;
      g.add(casco, proa, mastro, vela);
      const yn = alt(nau.x, nau.z);
      g.position.set(nau.x, yn - 0.7, nau.z);
      g.rotation.y = nau.rot;
      g.add(blobShadow(6));
      raiz.add(g);
      this.addCirculo(nau.x, nau.z, 3.6);
    }

    // ═══ GUARDIÕES (4 estátuas, 1 por bioma) ═══
    for (const gpo of layout.pois.guardianes) {
      const g = new THREE.Group();
      const pedestal = malha(CIL(1.7, 2.0, 0.7, 10), toon('#a99e83')); pedestal.position.y = 0.35;
      const corpo = malha(CIL(1.0, 1.35, 3.4, 8), toon('#b3a68a')); corpo.position.y = 2.4;
      const cabeca = malha(CAIXA, toon('#c4b795'), 1.5, 1.3, 1.4); cabeca.position.y = 4.6;
      const olhos = new THREE.Mesh(CAIXA, new THREE.MeshBasicMaterial({ color: 0xf5e9b0 }));
      olhos.scale.set(0.9, 0.2, 0.1); olhos.position.set(0, 4.7, 0.75);
      g.add(pedestal, corpo, cabeca, olhos);
      const yg = alt(gpo.x, gpo.z);
      g.position.set(gpo.x, yg, gpo.z);
      g.rotation.y = gpo.rot;
      g.add(blobShadow(2.2));
      raiz.add(g);
    }

    // ═══ POSTES (lampadas da vila) ═══
    for (const p of layout.postes) {
      const g = new THREE.Group();
      const haste = malha(CIL(0.1, 0.16, 4.4, 8), toon('#2f2a22')); haste.position.y = 2.2;
      const base = malha(CIL(0.34, 0.44, 0.4, 8), toon('#2f2a22')); base.position.y = 0.2;
      const globo = new THREE.Mesh(ESFERA, new THREE.MeshBasicMaterial({ color: 0x554c3a }));
      globo.scale.setScalar(0.42); globo.position.y = 4.6;
      const coroa = malha(CIL(0.3, 0.1, 0.3, 8), toon('#2f2a22')); coroa.position.y = 4.95;
      g.add(haste, base, globo, coroa);
      g.position.set(p.x, alt(p.x, p.z), p.z);
      g.add(blobShadow(0.7));
      raiz.add(g);
      this.lampadas.push({ x: p.x, z: p.z, mesh: globo });
    }

    // ═══ CAIXOTES + BARRIS ═══
    layout.caixotes.forEach((p, i) => {
      const g = new THREE.Group();
      const c = malha(CAIXA, toon('#9a7440'), 1.4, 1.2, 1.4);
      c.position.y = 0.6; c.rotation.y = i * 0.7;
      for (const yy of [0.25, 0.95]) {
        const tira = new THREE.Mesh(CAIXA, toon('#57431f'));
        tira.scale.set(1.45, 0.14, 1.45); tira.position.y = yy; tira.rotation.y = i * 0.7;
        comOutline(tira, 1.04); g.add(tira);
      }
      g.add(c);
      g.position.set(p.x, alt(p.x, p.z), p.z);
      g.add(blobShadow(0.9));
      raiz.add(g);
      const col = colOutras.find((cc) => Math.abs(cc.x - p.x) < 0.01 && Math.abs(cc.z - p.z) < 0.01 && cc.r === 0.95);
      this.nos.push({ tipo: 'caixote', sub: 'caixote', x: p.x, z: p.z, r: 0.95, vida: 3, vidaMax: 3, ativo: true, respawn: 0, e: 1, ang: i * 0.7, grupo: g, col: col ?? null });
    });
    layout.barris.forEach((p, i) => {
      const g = new THREE.Group();
      const b = malha(CIL(0.62, 0.68, 1.5, 12), toon('#7a4a33')); b.position.y = 0.75;
      for (const yy of [0.35, 1.15]) {
        const aro = new THREE.Mesh(new THREE.TorusGeometry(0.65, 0.05, 6, 16), toon('#3c3a38'));
        aro.rotation.x = Math.PI / 2; aro.position.y = yy;
        comOutline(aro, 1.05); g.add(aro);
      }
      g.add(b);
      g.position.set(p.x, alt(p.x, p.z), p.z); g.rotation.y = i;
      g.add(blobShadow(0.8));
      raiz.add(g);
      const col = colOutras.find((cc) => Math.abs(cc.x - p.x) < 0.01 && Math.abs(cc.z - p.z) < 0.01 && cc.r === 0.8);
      this.nos.push({ tipo: 'barril', sub: 'barril', x: p.x, z: p.z, r: 0.8, vida: 3, vidaMax: 3, ativo: true, respawn: 0, e: 1, ang: i, grupo: g, col: col ?? null });
    });

    // ═══ PISTAS (missões) + MARCOS ═══
    const envTex = canvasTex(128, 96, (c, w, h) => {
      c.fillStyle = '#efe3c8'; c.fillRect(0, 0, w, h);
      c.strokeStyle = '#1d1509'; c.lineWidth = 6; c.strokeRect(3, 3, w - 6, h - 6);
      c.beginPath(); c.moveTo(6, 8); c.lineTo(w / 2, h / 2 - 6); c.lineTo(w - 6, 8); c.stroke();
      c.fillStyle = '#b3312c'; c.beginPath(); c.arc(w / 2, h / 2 + 8, 14, 0, 7); c.fill();
      c.fillStyle = '#efe3c8'; c.font = '16px "Barlow Condensed"'; c.textAlign = 'center'; c.fillText('!', w / 2, h / 2 + 14);
    });
    const criarPista = (chave, x, z, y = 0.5) => {
      const g = new THREE.Group();
      const env = new THREE.Mesh(new THREE.BoxGeometry(0.9, 0.62, 0.1), new THREE.MeshBasicMaterial({ map: envTex }));
      env.position.y = y;
      const halo = new THREE.Mesh(new THREE.TorusGeometry(0.7, 0.06, 6, 20), new THREE.MeshBasicMaterial({ color: 0xf5e9b0 }));
      halo.rotation.x = Math.PI / 2; halo.position.y = 0.1;
      g.add(env, halo);
      g.position.set(x, alt(x, z), z);
      g.visible = false;
      raiz.add(g);
      this.marcadores[chave] = { x, z, mesh: g, env, pegou: false };
      this._envolopes.push(g);
      return g;
    };

    // toco antigo (clue2)
    const trunk = layout.marcos.trunk;
    if (trunk) {
      const g = new THREE.Group();
      const toco = malha(CIL(1.6, 1.9, 1.6, 10), toon('#6b4a2a')); toco.position.y = 0.8;
      const topo = malha(CIL(1.7, 1.7, 0.3, 10), toon('#8a6a3c')); topo.position.y = 1.7;
      const raiz1 = malha(CAIXA, toon('#6b4a2a'), 4.5, 0.5, 1); raiz1.position.set(1.6, 0.25, 0.6); raiz1.rotation.y = 0.4;
      const raiz2 = malha(CAIXA, toon('#6b4a2a'), 3.6, 0.45, 0.9); raiz2.position.set(-1.4, 0.22, -0.9); raiz2.rotation.y = -0.7;
      g.add(toco, topo, raiz1, raiz2);
      g.position.set(trunk.x, alt(trunk.x, trunk.z), trunk.z);
      g.add(blobShadow(2.4));
      raiz.add(g);
      criarPista('trunk', trunk.x, trunk.z, 1.9);
    }

    // caixa submersa (clue3)
    const crate = layout.marcos.crate;
    if (crate) {
      const g = new THREE.Group();
      const c = malha(CAIXA, toon('#8a6a3c'), 2.2, 1.4, 2.2);
      c.position.y = 0.3; c.rotation.set(0.25, 0.7, 0.18);
      g.add(c);
      g.position.set(crate.x, alt(crate.x, crate.z), crate.z);
      raiz.add(g);
      criarPista('crate', crate.x, crate.z, 1.0);
    }

    // pista do píer (sob o deck)
    if (pier) criarPista('pier', (pier.ax + pier.bx) / 2, (pier.az + pier.bz) / 2, 1.4);

    // ═══ DECOR: flores + juncos ═══
    {
      const flores = props.flores;
      const geo = new THREE.ConeGeometry(0.14, 0.5, 5);
      const mesh = new THREE.InstancedMesh(geo, toon('#d9c44a'), flores.length);
      flores.forEach((p, i) => {
        dummy.position.set(p.x, alt(p.x, p.z) + 0.25, p.z);
        dummy.rotation.set(0, p.r, 0);
        dummy.scale.setScalar(p.e); dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
      });
      mesh.instanceMatrix.needsUpdate = true;
      raiz.add(mesh);

      const juncos = props.juncos;
      const jgeo = new THREE.ConeGeometry(0.1, 1.6, 4);
      const jmesh = new THREE.InstancedMesh(jgeo, toon('#7d8b46'), juncos.length);
      juncos.forEach((p, i) => {
        dummy.position.set(p.x, alt(p.x, p.z) + 0.8 * p.e, p.z);
        dummy.rotation.set(rng.range(-0.15, 0.15), p.r, rng.range(-0.15, 0.15));
        dummy.scale.set(1, p.e, 1); dummy.updateMatrix();
        jmesh.setMatrixAt(i, dummy.matrix);
      });
      jmesh.instanceMatrix.needsUpdate = true;
      raiz.add(jmesh);
    }

    return raiz;
  },

  // ───────── estruturas construíveis ─────────
  criarEstrutura(tipo) {
    const g = new THREE.Group();
    let luz = null, raioLuz = 0, atualizar = null, raioCol = 1.4;

    if (tipo === 'fogueira') {
      for (let i = 0; i < 8; i++) {
        const a = (i / 8) * Math.PI * 2;
        const p = malha(new THREE.DodecahedronGeometry(0.3, 0), toon('#9a958c'));
        p.position.set(Math.cos(a) * 0.95, 0.18, Math.sin(a) * 0.95);
        p.rotation.set(i, i * 2, 0);
        p.scale.set(1, 0.7, 1);
        g.add(p);
      }
      for (let i = 0; i < 3; i++) {
        const l = malha(CIL(0.13, 0.15, 1.2, 7), toon('#6b4a2a'));
        l.rotation.z = Math.PI / 2; l.rotation.y = i * 1.1;
        l.position.y = 0.28; l.position.x = Math.cos(i * 2) * 0.15;
        g.add(l);
      }
      const chamas = [];
      const cores = ['#f5e9b0', '#f0a33c', '#d9524c'];
      cores.forEach((cor, i) => {
        const c = new THREE.Mesh(CONE(0.5 - i * 0.12, 1.4 - i * 0.3, 8), new THREE.MeshBasicMaterial({ color: cor }));
        c.position.y = 0.7 + i * 0.12;
        c.renderOrder = 4;
        g.add(c); chamas.push(c);
      });
      luz = new THREE.PointLight(0xffa64d, 0, 16, 1.8);
      luz.position.y = 1.4;
      g.add(luz);
      raioLuz = 11;
      raioCol = 1.15;
      let t = 0;
      atualizar = (dt) => {
        t += dt;
        chamas.forEach((c, i) => {
          const f = 1 + Math.sin(t * (9 + i * 3) + i) * 0.14 + Math.sin(t * 23 + i * 5) * 0.07;
          c.scale.set(f, 1 + Math.sin(t * 11 + i * 2) * 0.16, f);
          c.rotation.y = t * (2 + i);
        });
        luz.userData.flick = 2.4 + Math.sin(t * 13) * 0.5 + Math.sin(t * 31) * 0.3;
        luz.intensity = luz.userData.flick * (luz.userData.fator ?? 1);
      };
      g.add(blobShadow(1.4));
    }

    if (tipo === 'bancada') {
      const tampo = malha(CAIXA, toon('#9a7440'), 2.4, 0.24, 1.4); tampo.position.y = 1.0;
      const p1 = malha(CAIXA, toon('#6b4a2a'), 0.24, 1.0, 0.24); p1.position.set(-1, 0.5, -0.5);
      const p2 = malha(CAIXA, toon('#6b4a2a'), 0.24, 1.0, 0.24); p2.position.set(1, 0.5, -0.5);
      const p3 = malha(CAIXA, toon('#6b4a2a'), 0.24, 1.0, 0.24); p3.position.set(-1, 0.5, 0.5);
      const p4 = malha(CAIXA, toon('#6b4a2a'), 0.24, 1.0, 0.24); p4.position.set(1, 0.5, 0.5);
      const bigorna = malha(CAIXA, toon('#4a4a4a'), 0.7, 0.34, 0.34); bigorna.position.set(-0.6, 1.3, 0);
      const caixaF = malha(CAIXA, toon('#b3312c'), 0.6, 0.5, 0.4); caixaF.position.set(0.6, 1.35, 0.1);
      const martelo = malha(CIL(0.06, 0.07, 0.7, 6), toon('#9a7440'));
      martelo.rotation.z = 1.4; martelo.position.set(0.2, 1.3, -0.3);
      g.add(tampo, p1, p2, p3, p4, bigorna, caixaF, martelo);
      raioCol = 1.6;
      g.add(blobShadow(1.7));
    }

    if (tipo === 'cabana') {
      const parede = malha(CAIXA, toon('#ffffff', { map: texMadeira('#8a6a3c') }), 4.6, 3.0, 4.2);
      parede.position.y = 1.5;
      const telhado = malha(new THREE.ConeGeometry(3.6, 2.0, 4), toon('#7a5a33'));
      telhado.position.y = 4.0; telhado.rotation.y = Math.PI / 4;
      const porta = new THREE.Mesh(new THREE.BoxGeometry(1.3, 2.1, 0.16), toon('#57431f'));
      porta.position.set(0, 1.05, 2.16);
      comOutline(porta, 1.05);
      const janela = new THREE.Mesh(new THREE.BoxGeometry(1.0, 0.9, 0.14), new THREE.MeshBasicMaterial({ color: 0xf5e9b0 }));
      janela.position.set(1.5, 1.9, 2.15);
      const bandeira = malha(CAIXA, toon('#2e7f7f'), 0.9, 0.5, 0.05); bandeira.position.set(-1.5, 2.4, 2.14);
      g.add(parede, telhado, porta, janela, bandeira);
      raioCol = 3.0;
      g.add(blobShadow(3.4));
    }

    return { grupo: g, luz, raioLuz, atualizar, raioCol };
  },

  // ───────── recursos: quebrar / respawn ─────────
  desativarNo(no) {
    if (!no.ativo) return;
    no.ativo = false;
    no.respawn = 150 + Math.random() * 90;
    if (no.meshRefs && no.instIdx !== undefined) {
      if (!no._mats) {
        const off = no.instIdx * 16;
        no._mats = no.meshRefs.map(m => new THREE.Matrix4().fromArray(m.instanceMatrix.array, off));
        no._omats = (no.outlineRefs || []).map(m => new THREE.Matrix4().fromArray(m.instanceMatrix.array, off));
      }
      const zero = new THREE.Matrix4().makeScale(0, 0, 0);
      for (const m of no.meshRefs) { m.setMatrixAt(no.instIdx, zero); m.instanceMatrix.needsUpdate = true; }
      for (const m of (no.outlineRefs || [])) { m.setMatrixAt(no.instIdx, zero); m.instanceMatrix.needsUpdate = true; }
    }
    if (no.grupo) no.grupo.visible = false;
    if (no.col) {
      const i = this.colisoes.indexOf(no.col);
      if (i >= 0) this.colisoes.splice(i, 1);
    }
  },

  ativarNo(no) {
    if (no.ativo) return;
    no.ativo = true;
    no.vida = no.vidaMax;
    if (no.meshRefs && no.instIdx !== undefined && no._mats) {
      no.meshRefs.forEach((m, i) => { m.setMatrixAt(no.instIdx, no._mats[i]); m.instanceMatrix.needsUpdate = true; });
      (no.outlineRefs || []).forEach((m, i) => { m.setMatrixAt(no.instIdx, no._omats[i]); m.instanceMatrix.needsUpdate = true; });
    }
    if (no.grupo) no.grupo.visible = true;
    if (no.col && this.colisoes.indexOf(no.col) < 0) this.colisoes.push(no.col);
  },

  atualizarRespawns(dt) {
    for (const no of this.nos) {
      if (no.ativo) continue;
      no.respawn -= dt;
      if (no.respawn <= 0) this.ativarNo(no);
    }
  },

  // ───────── update por frame ─────────
  atualizar(dt, camera) {
    this.tempo += dt;
    for (const m of this._aguaMats) {
      if (m.map) { m.map.offset.x = Math.sin(this.tempo * 0.12) * 0.05; m.map.offset.y = this.tempo * 0.014; }
    }
    if (this._ceu && camera) {
      this._ceu.position.x = camera.position.x;
      this._ceu.position.z = camera.position.z;
    }
    for (const n of this._nuvens) {
      n.position.x += dt * 1.1;
      if (n.position.x > CFG.MUNDO * 1.2) n.position.x = -CFG.MUNDO * 0.2;
    }
    for (const m of this._envolopes) {
      if (!m.visible) continue;
      m.position.y = Math.sin(this.tempo * 2.4) * 0.12;
      m.rotation.y = this.tempo * 1.2;
    }
    if (this.sino && this.sino.visible) this.sino.rotation.y = Math.sin(this.tempo * 0.8) * 0.15;
    if (this.relogioLivre && this.relogioPonteiros) {
      this.relogioPonteiros.min.rotation.z -= dt * 1.4;
      this.relogioPonteiros.hora.rotation.z -= dt * 0.12;
    }
    // LOD dos chunks pela distância à câmera
    if (camera && this._chunks.length) {
      const LADO = CFG.MUNDO;
      for (const ch of this._chunks) {
        const cx = ch.i * CH + CH / 2;
        const cz = ch.j * CH + CH / 2;
        const d = Math.hypot(camera.position.x - cx, camera.position.z - cz);
        const quer = d < LOD0_DIST ? 0 : 1;
        if (quer !== ch.lod) {
          ch.mesh.geometry.dispose();
          ch.mesh.geometry = this._chunkGeo(ch.i, ch.j, quer === 0 ? SEG0 : SEG1);
          ch.lod = quer;
        }
      }
    }
  },

  _chunkGeo(i, j, seg) {
    return geoChunk(this.layout, i, j, seg);
  },
};
