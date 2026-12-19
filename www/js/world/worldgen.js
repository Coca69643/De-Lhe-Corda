// ═══════════════════════════════════════════════════════
// MUNDO — geração com semente: praia/píer, cidade velha,
// bosque, lagoa. Props em InstancedMesh (draw calls baixos).
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { Rng } from '../core/rng.js';
import { CFG } from '../game/data.js';
import { texGrama, texMundo, texAgua, texCeu, texFachada, texTijolos, texMadeira, canvasTex } from '../art/textures.js';
import { toon, malha, comOutline, blobShadow, matOutline } from '../art/materials.js';

const ESFERA = new THREE.SphereGeometry(1, 12, 10);
const CAIXA = new THREE.BoxGeometry(1, 1, 1);
const CIL = (rt, rb, h, s = 10) => new THREE.CylinderGeometry(rt, rb, h, s);
const CONE = (r, h, s = 8) => new THREE.ConeGeometry(r, h, s);

export const World = {
  raiz: null,
  colisoes: [],        // {x,z,r} circulares · {x,z,w,d} aabb
  nos: [],             // recursos: {tipo,x,z,r,vida,vidaMax,meshRef?,idx?,grupo,respawn}
  aguas: [],           // {x,z,rx,rz,tipo:'circulo'|'retangulo'}
  lampadas: [],        // {x,z,mesh,emissivo}
  marcadores: {},      // pistas de missão {chave:{x,z,mesh}}
  sino: null, pedestal: null, relogioPonteiros: null, relogioLivre: false,
  deckY: (x, z) => (Math.abs(x) < 3.4 && z > 156 && z < 217 ? 0.15 : 0),
  _aguaMats: [], _ceu: null, _nuvens: [], _envolopes: [],
  tempo: 0,

  // ───────── colisões ─────────
  addCirculo(x, z, r) { const c = { x, z, r }; this.colisoes.push(c); return c; },
  addAABB(x, z, w, d) { const c = { x, z, w, d }; this.colisoes.push(c); return c; },

  // colide com mundo (círculo raio r)?
  bloqueado(x, z, r = 0.5) {
    if (x < -236 + r || x > 236 - r || z < -236 + r || z > 236 - r) return true;
    for (const c of this.colisoes) {
      if (c.r !== undefined) {
        const dx = x - c.x, dz = z - c.z;
        if (dx * dx + dz * dz < (c.r + r) * (c.r + r)) return true;
      } else {
        if (Math.abs(x - c.x) < c.w / 2 + r && Math.abs(z - c.z) < c.d / 2 + r) return true;
      }
    }
    if (this.barreiraAgua(x, z, r)) return true;
    return false;
  },

  barreiraAgua(x, z, r = 0.4) {
    // lagoa profunda
    const dl = Math.hypot(x - 132, z + 50);
    if (dl < 41 + r) return true;
    // lago da floresta
    const dp = Math.hypot(x + 60, z - 112);
    if (dp < 18.5 + r) return true;
    // oceano (sul) — exceto sobre o píer
    if (z > 209.5 - r && !(Math.abs(x) < 3.4 - r && z < 217)) return true;
    return false;
  },

  podeBeber(x, z) {
    const dl = Math.hypot(x - 132, z + 50);
    if (dl > 41 && dl < 56) return 'lagoa';
    const dp = Math.hypot(x + 60, z - 112);
    if (dp > 18.5 && dp < 30) return 'lago';
    if (z > 203 && z < 212 && Math.abs(x) > 4) return 'oceano';
    return null;
  },

  livreDeRecursos(x, z, margem = 2) {
    for (const n of this.nos) {
      if (!n.ativo) continue;
      const dx = x - n.x, dz = z - n.z;
      if (dx * dx + dz * dz < (n.r + margem) ** 2) return false;
    }
    // evita colisões estáticas (árvores já instaladas, prédios, postes…)
    for (const c of this.colisoes) {
      if (c.r !== undefined) {
        if (c.r < 0.7) continue;
        const dx = x - c.x, dz = z - c.z;
        if (dx * dx + dz * dz < (c.r + margem) ** 2) return false;
      } else if (Math.abs(x - c.x) < c.w / 2 + margem && Math.abs(z - c.z) < c.d / 2 + margem) return false;
    }
    return true;
  },

  // ───────── geração ─────────
  gerar(seed = 12345) {
    const rng = new Rng(seed);
    const raiz = new THREE.Group();
    raiz.name = 'mundo';
    this.raiz = raiz;
    this.colisoes = []; this.nos = []; this.aguas = []; this.lampadas = [];
    this.marcadores = {}; this._envolopes = [];

    // — chão —
    const grama = texGrama();
    const chao = new THREE.Mesh(new THREE.PlaneGeometry(CFG.MUNDO, CFG.MUNDO), toon('#ffffff', { map: grama }));
    chao.rotation.x = -Math.PI / 2; chao.receiveShadow = false;
    raiz.add(chao);

    const sob = new THREE.Mesh(
      new THREE.PlaneGeometry(CFG.MUNDO, CFG.MUNDO),
      new THREE.MeshBasicMaterial({ map: texMundo(CFG.MUNDO), transparent: true, depthWrite: false })
    );
    sob.rotation.x = -Math.PI / 2; sob.position.y = 0.02; sob.renderOrder = 2;
    raiz.add(sob);

    // — águas —
    const aguaTex = texAgua();
    const mkAgua = (w, h, x, z, cor = '#ffffff') => {
      const mat = new THREE.MeshBasicMaterial({ map: aguaTex, transparent: true, opacity: 0.93, color: cor, depthWrite: false });
      const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), mat);
      m.rotation.x = -Math.PI / 2; m.position.set(x, 0.07, z); m.renderOrder = 3;
      raiz.add(m); this._aguaMats.push(mat);
      return m;
    };
    mkAgua(110, 96, 132, -50);                       // lagoa
    mkAgua(52, 46, -60, 112);                        // lago
    const oceano = mkAgua(CFG.MUNDO, 66, 0, 237, '#dfeee8'); // oceano sul
    oceano.material.opacity = 0.97;
    this.aguas = [
      { x: 132, z: -50, rx: 52, rz: 44 },
      { x: -60, z: 112, rx: 24, rz: 20 },
      { x: 0, z: 237, rx: 240, rz: 33 },
    ];

    // — céu + nuvens —
    const ceu = new THREE.Mesh(new THREE.SphereGeometry(640, 20, 12), new THREE.MeshBasicMaterial({ map: texCeu(), side: THREE.BackSide, fog: false, depthWrite: false }));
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
      n.position.set(rng.range(-300, 300), rng.range(70, 130), rng.range(-300, 300));
      n.rotation.x = Math.PI / 2 + rng.range(-0.2, 0.2);
      n.rotation.z = rng.ang();
      n.renderOrder = -5;
      raiz.add(n); this._nuvens.push(n);
    }

    // ═══════ FLORESTA (árvores instanciadas) ═══════
    const posArvores = [];
    const posPedras = [];
    const posArbustos = [];
    const posCogumelos = [];

    const dentroCidade = (x, z) => x > -82 && x < 82 && z > -124 && z < 28;
    const naRua = (x, z) => (z > -58 && z < -32) || (x > -11 && x < 11);
    const naPraia = (z) => z > 158;

    // árvores: densas no bosque, esparsas no resto
    for (let i = 0; i < 640 && posArvores.length < 130; i++) {
      const floresta = rng.chance(0.72);
      const x = floresta ? rng.range(-234, -44) : rng.range(-226, 226);
      const z = floresta ? rng.range(-156, 176) : rng.range(-230, 150);
      if (dentroCidade(x, z) && rng.chance(0.85)) continue;
      if (naRua(x, z) && dentroCidade(x, z)) continue;
      if (naPraia(z)) continue;
      if (Math.hypot(x - 132, z + 50) < 62) continue;   // lagoa
      if (Math.hypot(x + 60, z - 112) < 32) continue;   // lago
      if (Math.hypot(x, z + 86) < 40) continue;         // praça
      if (!this.livreDeRecursos(x, z, 3.4)) continue;
      const colT = this.addCirculo(x, z, 1.15);
      posArvores.push({ x, z, e: rng.range(0.85, 1.35), r: rng.ang(), col: colT });
    }
    // pedras
    for (let i = 0; i < 300 && posPedras.length < 78; i++) {
      const x = rng.range(-232, 232), z = rng.range(-232, 232);
      if (dentroCidade(x, z) && naRua(x, z)) continue;
      if (naPraia(z) && z > 172) continue;
      if (Math.hypot(x - 132, z + 50) < 56 || Math.hypot(x + 60, z - 112) < 26) continue;
      if (Math.hypot(x, z + 86) < 36) continue;
      if (!this.livreDeRecursos(x, z, 3)) continue;
      const sorte = rng.next();
      const tipo = sorte < 0.16 ? 'ferro' : sorte < 0.19 ? 'ouro' : 'pedra';
      const col = this.addCirculo(x, z, 1.05 * 1.2);
      posPedras.push({ x, z, e: rng.range(0.8, 1.6), r: rng.ang(), tipo, col });
    }
    // arbustos (frutas + fibra)
    for (let i = 0; i < 300 && posArbustos.length < 64; i++) {
      const x = rng.range(-230, 230), z = rng.range(-226, 176);
      if (dentroCidade(x, z) && naRua(x, z)) continue;
      if (Math.hypot(x - 132, z + 50) < 54 || Math.hypot(x + 60, z - 112) < 25) continue;
      if (Math.hypot(x, z + 86) < 34) continue;
      if (!this.livreDeRecursos(x, z, 2.6)) continue;
      posArbustos.push({ x, z, e: rng.range(0.8, 1.25), r: rng.ang() });
    }
    // cogumelos do sono (pântano/lagoa)
    for (let i = 0; i < 40 && posCogumelos.length < 15; i++) {
      const ang = rng.ang(), rr = rng.range(50, 64);
      const x = 132 + Math.cos(ang) * rr, z = -50 + Math.sin(ang) * rr * 0.85;
      if (x > 232 || z < -232 || Math.hypot(x, z + 86) < 40) continue;
      if (!this.livreDeRecursos(x, z, 2)) continue;
      posCogumelos.push({ x, z, e: rng.range(0.8, 1.3), r: 0 });
    }

    // — instâncias —
    const dummy = new THREE.Object3D();
    function instanciar(geo, cor, lista, escala, y = 0, cor2 = null) {
      const mesh = new THREE.InstancedMesh(geo, toon(cor), lista.length);
      const outline = new THREE.InstancedMesh(geo, matOutline(), lista.length);
      lista.forEach((p, i) => {
        dummy.position.set(p.x, y, p.z);
        dummy.rotation.set(0, p.r, 0);
        dummy.scale.setScalar(p.e * escala);
        if (escala !== 1) dummy.scale.multiplyScalar(1);
        dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.06);
        dummy.updateMatrix();
        outline.setMatrixAt(i, dummy.matrix);
      });
      mesh.instanceMatrix.needsUpdate = true;
      outline.instanceMatrix.needsUpdate = true;
      return { mesh, outline };
    }

    // árvores: tronco + copa (2 esferas mescladas visualmente = 1 instância cônica)
    const troncos = posArvores.map(p => ({ ...p }));
    const copas = posArvores.map(p => ({ ...p }));
    {
      const troncoGeo = CIL(0.32, 0.5, 3.4, 7);
      const t = instanciar(troncoGeo, '#7a5a33', troncos, 1, 1.7 * 1);
      // ajusta altura por escala: refaz matrizes com y proporcional
      troncos.forEach((p, i) => {
        dummy.position.set(p.x, 1.7 * p.e, p.z); dummy.rotation.set(0, p.r, 0);
        dummy.scale.set(p.e, p.e, p.e); dummy.updateMatrix();
        t.mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.07); dummy.updateMatrix();
        t.outline.setMatrixAt(i, dummy.matrix);
      });
      t.mesh.instanceMatrix.needsUpdate = true; t.outline.instanceMatrix.needsUpdate = true;
      raiz.add(t.mesh, t.outline);

      const copaGeo = new THREE.IcosahedronGeometry(1.9, 1);
      const c = instanciar(copaGeo, '#5f7f3a', copas, 1, 0);
      copas.forEach((p, i) => {
        dummy.position.set(p.x, (3.4 + 1.6 * p.e) * p.e * 0.62 + 1.6 * p.e, p.z);
        dummy.rotation.set(p.r * 0.3, p.r, p.r * 0.2);
        dummy.scale.set(p.e * 1.15, p.e * 0.95, p.e * 1.15); dummy.updateMatrix();
        c.mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.05); dummy.updateMatrix();
        c.outline.setMatrixAt(i, dummy.matrix);
      });
      c.mesh.instanceMatrix.needsUpdate = true; c.outline.instanceMatrix.needsUpdate = true;
      raiz.add(c.mesh, c.outline);
      this._imArvore = { meshes: [t.mesh, c.mesh], outlines: [t.outline, c.outline] };
    }

    // pedras (com variação de cor por minério via instanceColor)
    {
      const geo = new THREE.DodecahedronGeometry(1.15, 0);
      const mesh = new THREE.InstancedMesh(geo, toon('#9a958c'), posPedras.length);
      const outline = new THREE.InstancedMesh(geo, matOutline(), posPedras.length);
      posPedras.forEach((p, i) => {
        dummy.position.set(p.x, 0.55 * p.e, p.z);
        dummy.rotation.set(p.r * 0.4, p.r, p.r * 0.25);
        dummy.scale.set(p.e * 1.2, p.e * 0.8, p.e); dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.06); dummy.updateMatrix();
        outline.setMatrixAt(i, dummy.matrix);
        const cor = p.tipo === 'ferro' ? new THREE.Color('#6d757b') : p.tipo === 'ouro' ? new THREE.Color('#b99a4a') : new THREE.Color('#9a958c');
        mesh.setColorAt(i, cor);
      });
      mesh.instanceMatrix.needsUpdate = true; outline.instanceMatrix.needsUpdate = true;
      if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true;
      raiz.add(mesh, outline);
      // registro p/ mineração
      posPedras.forEach((p, i) => {
        this.nos.push({
          tipo: p.tipo === 'ouro' ? 'ouro' : p.tipo === 'ferro' ? 'ferro' : 'pedra',
          sub: p.tipo === 'ouro' ? 'ouro' : p.tipo === 'ferro' ? 'ferro' : 'pedra',
          x: p.x, z: p.z, r: 1.25 * p.e, vida: 4, vidaMax: 4, ativo: true, respawn: 0,
          e: p.e, ang: p.r, meshRefs: [mesh], outlineRefs: [outline], instIdx: i, col: p.col,
        });
      });
    }

    // arbustos
    {
      const geo = new THREE.IcosahedronGeometry(1, 1);
      const mesh = new THREE.InstancedMesh(geo, toon('#6d8f46'), posArbustos.length);
      const outline = new THREE.InstancedMesh(geo, matOutline(), posArbustos.length);
      const frutas = new THREE.InstancedMesh(ESFERA, toon('#c74b3c'), posArbustos.length * 3);
      posArbustos.forEach((p, i) => {
        dummy.position.set(p.x, 0.62 * p.e, p.z);
        dummy.rotation.set(0, p.r, 0);
        dummy.scale.set(p.e * 1.2, p.e * 0.85, p.e * 1.2); dummy.updateMatrix();
        mesh.setMatrixAt(i, dummy.matrix);
        dummy.scale.multiplyScalar(1.07); dummy.updateMatrix();
        outline.setMatrixAt(i, dummy.matrix);
        for (let f = 0; f < 3; f++) {
          dummy.position.set(p.x + Math.cos(p.r + f * 2.1) * p.e * 0.8, (0.7 + f * 0.22) * p.e, p.z + Math.sin(p.r + f * 2.1) * p.e * 0.8);
          dummy.rotation.set(0, 0, 0); dummy.scale.setScalar(0.16 * p.e); dummy.updateMatrix();
          frutas.setMatrixAt(i * 3 + f, dummy.matrix);
        }
      });
      mesh.instanceMatrix.needsUpdate = true; outline.instanceMatrix.needsUpdate = true;
      frutas.instanceMatrix.needsUpdate = true;
      raiz.add(mesh, outline, frutas);
      posArbustos.forEach((p, i) => this.nos.push({
        tipo: 'arbusto', sub: 'arbusto', x: p.x, z: p.z, r: 1.1 * p.e,
        vida: 2, vidaMax: 2, ativo: true, respawn: 0, e: p.e, ang: p.r,
        meshRefs: [mesh], outlineRefs: [outline], instIdx: i, col: null,
      }));
    }

    // cogumelos (instanced separado p/ poder sumir individual? → viram nos normais c/ grupo próprio)
    posCogumelos.forEach((p) => {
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
      g.position.set(p.x, 0, p.z);
      g.scale.setScalar(p.e);
      g.add(blobShadow(0.5));
      raiz.add(g);
      this.nos.push({ tipo: 'cogumelo', sub: 'cogumelo', x: p.x, z: p.z, r: 0.8, vida: 1, vidaMax: 1, ativo: true, respawn: 0, e: p.e, ang: 0, grupo: g, pingos });
    });

    // árvores/arbustos como nos (respawn)
    posArvores.forEach((p, i) => this.nos.push({
      tipo: 'arvore', sub: 'arvore', x: p.x, z: p.z, r: 1.3 * p.e,
      vida: 4, vidaMax: 4, ativo: true, respawn: 0, e: p.e, ang: p.r,
      meshRefs: this._imArvore.meshes, outlineRefs: this._imArvore.outlines, instIdx: i, col: p.col,
    }));

    // ═══════ CIDADE ═══════
    const tijoloTex = texTijolos();
    const predios = [
      // x, z, w, d, h, fachada p/ +z ou -z… rot: 0=frente p/ +z, π=frente p/ -z, ±π/2
      { x: -62, z: -70, w: 20, d: 16, h: 12, rot: 0, f: { placa: 'HOTEL', cor: '#c7b287', andares: 3, corPlaca: '#8e241f' } },
      { x: -36, z: -72, w: 16, d: 14, h: 9, rot: 0, f: { placa: 'CAFÉ', cor: '#cbb894', andares: 2, toldo: true, corPlaca: '#2e7f7f' } },
      { x: -14, z: -74, w: 14, d: 12, h: 8, rot: 0, f: { placa: 'JORNAL', cor: '#b8a488', andares: 2, corPlaca: '#1d1509' } },
      { x: 16, z: -74, w: 15, d: 12, h: 9, rot: 0, f: { placa: 'FRUTAS', cor: '#c9b98f', andares: 2, toldo: true, corPlaca: '#5a8f3c' } },
      { x: 40, z: -72, w: 17, d: 14, h: 11, rot: 0, f: { placa: 'BANCO', cor: '#d3c6a4', andares: 3, corPlaca: '#b3312c' } },
      { x: 64, z: -70, w: 18, d: 15, h: 9, rot: 0, f: { placa: 'MERCADO', cor: '#c2ad83', andares: 2, toldo: true, corPlaca: '#d9a441' } },
      { x: -60, z: -40, w: 16, d: 13, h: 8, rot: Math.PI, f: { placa: 'TABERNA', cor: '#b39b74', andares: 2, toldo: true, corPlaca: '#8e241f' } },
      { x: -34, z: -40, w: 15, d: 12, h: 10, rot: Math.PI, f: { placa: 'SEBO', cor: '#c7b287', andares: 3, corPlaca: '#57431f' } },
      { x: 34, z: -40, w: 16, d: 12, h: 9, rot: Math.PI, f: { placa: 'CINEMA', cor: '#d3c6a4', andares: 2, corPlaca: '#b3312c', toldo: true } },
      { x: 60, z: -40, w: 15, d: 13, h: 8, rot: Math.PI, f: { placa: 'CORREIOS', cor: '#c9b98f', andares: 2, corPlaca: '#2e7f7f' } },
      { x: -50, z: -100, w: 18, d: 14, h: 10, rot: 0, f: { placa: 'AGÊNCIA', cor: '#bfae87', andares: 3, corPlaca: '#1d1509' } },
      { x: 50, z: -100, w: 18, d: 14, h: 12, rot: 0, f: { placa: 'PRÉDIO', cor: '#c7b287', andares: 4, corPlaca: '#57431f' } },
      { x: -46, z: -20, w: 14, d: 12, h: 7, rot: Math.PI / 2, f: { placa: 'BARBEARIA', cor: '#d3c6a4', andares: 2, corPlaca: '#2e7f7f' } },
      { x: 48, z: -18, w: 14, d: 12, h: 7, rot: -Math.PI / 2, f: { placa: 'LAVANDERIA', cor: '#c2ad83', andares: 2, corPlaca: '#8e241f' } },
    ];
    predios.forEach((p) => {
      const g = new THREE.Group();
      const corpo = new THREE.Mesh(CAIXA, toon('#ffffff', { map: tijoloTex }));
      corpo.scale.set(p.w, p.h, p.d);
      corpo.position.y = p.h / 2;
      comOutline(corpo, 1.02);
      g.add(corpo);
      // fachadas (frente e costas)
      const tex = texFachada({ ...p.f, tom: Math.floor(Math.random() * 99) });
      const fachMat = new THREE.MeshBasicMaterial({ map: tex });
      for (const s of [1, -1]) {
        const f = new THREE.Mesh(new THREE.PlaneGeometry(p.w * 0.94, p.h * 0.94), fachMat);
        f.position.set(0, p.h / 2, s * (p.d / 2 + 0.06));
        f.rotation.y = s > 0 ? 0 : Math.PI;
        g.add(f);
      }
      // telhado
      const telhado = new THREE.Mesh(CAIXA, toon('#6b4a2a'));
      telhado.scale.set(p.w + 1, 0.7, p.d + 1);
      telhado.position.y = p.h + 0.3;
      comOutline(telhado, 1.03);
      g.add(telhado);
      g.position.set(p.x, 0, p.z);
      g.rotation.y = p.rot;
      raiz.add(g);
      // colisão (AABB aproximado girando o mais largo)
      const w = Math.abs(p.rot) === Math.PI / 2 ? p.d : p.w;
      const d = Math.abs(p.rot) === Math.PI / 2 ? p.w : p.d;
      this.addAABB(p.x, p.z, w + 1, d + 1);
    });

    // — praça: pedestal do grande relógio (mostrador + sino) —
    {
      const g = new THREE.Group();
      const base = malha(CIL(1.6, 1.9, 0.8, 12), toon('#a99e83')); base.position.y = 0.4;
      const col = malha(CIL(1.0, 1.2, 1.6, 12), toon('#b3a68a')); col.position.y = 1.6;
      const placa = malha(CAIXA, toon('#57431f'), 1.6, 0.5, 0.12); placa.position.set(0, 1.6, 1.15);
      g.add(base, col, placa);

      // mostrador do relógio — ponteiros congelados (o tempo parou!)
      const relogio = new THREE.Group(); relogio.position.set(0, 3.1, 0.15);
      const disco = malha(CIL(0.8, 0.8, 0.14, 26), toon('#f4ecd8'));
      disco.rotation.x = Math.PI / 2;
      const aro = malha(new THREE.TorusGeometry(0.85, 0.09, 10, 30), toon('#14110c'));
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

      g.position.set(0, 0, -86);
      raiz.add(g);
      this.addCirculo(0, -86, 2.1);
      this.pedestal = g;

      const sino = new THREE.Group();
      const sinoCorpo = malha(new THREE.LatheGeometry([
        new THREE.Vector2(0.05, 0), new THREE.Vector2(0.9, 0.1), new THREE.Vector2(1.0, 0.35),
        new THREE.Vector2(0.78, 1.1), new THREE.Vector2(0.4, 1.5), new THREE.Vector2(0.18, 1.62), new THREE.Vector2(0.0, 1.66),
      ], 16), toon('#c9963f'));
      const batente = malha(ESFERA, toon('#57431f'), 0.22, 0.28, 0.22); batente.position.y = 0.35;
      sino.add(sinoCorpo, batente);
      sino.position.set(0, 2.6, -86);
      sino.visible = false;
      raiz.add(sino);
      this.sino = sino;
    }

    // — postes de luz (art-déco) —
    const postes = [
      [-16, -60], [16, -60], [-16, -30], [16, -30],
      [-44, -86], [44, -86], [-16, -96], [16, -96],
      [-8, 40], [8, 90], [-8, 140],
    ];
    postes.forEach(([x, z]) => {
      const g = new THREE.Group();
      const haste = malha(CIL(0.1, 0.16, 4.4, 8), toon('#2f2a22')); haste.position.y = 2.2;
      const base = malha(CIL(0.34, 0.44, 0.4, 8), toon('#2f2a22')); base.position.y = 0.2;
      const globo = new THREE.Mesh(ESFERA, new THREE.MeshBasicMaterial({ color: 0x554c3a }));
      globo.scale.setScalar(0.42); globo.position.y = 4.6;
      const coroa = malha(CIL(0.3, 0.1, 0.3, 8), toon('#2f2a22')); coroa.position.y = 4.95;
      g.add(haste, base, globo, coroa);
      g.position.set(x, 0, z);
      g.add(blobShadow(0.7));
      raiz.add(g);
      this.addCirculo(x, z, 0.35);
      this.lampadas.push({ x, z, mesh: globo });
    });

    // — caixotes, barris, bancos —
    const caixotes = [[10, 168], [13, 170], [11, 172], [-12, 168], [-14, 171], [24, -34], [27, -36], [-24, -54], [55, -57], [-55, -34], [70, -57]];
    caixotes.forEach(([x, z], i) => {
      const g = new THREE.Group();
      const c = malha(CAIXA, toon('#9a7440'), 1.4, 1.2, 1.4);
      c.position.y = 0.6; c.rotation.y = i * 0.7;
      // tiras
      for (const yy of [0.25, 0.95]) {
        const tira = new THREE.Mesh(CAIXA, toon('#57431f'));
        tira.scale.set(1.45, 0.14, 1.45); tira.position.y = yy; tira.rotation.y = i * 0.7;
        comOutline(tira, 1.04); g.add(tira);
      }
      g.add(c);
      g.position.set(x, 0, z);
      g.add(blobShadow(0.9));
      raiz.add(g);
      const colC = this.addCirculo(x, z, 0.95);
      this.nos.push({ tipo: 'caixote', sub: 'caixote', x, z, r: 0.95, vida: 3, vidaMax: 3, ativo: true, respawn: 0, e: 1, ang: i * 0.7, grupo: g, col: colC });
    });
    const barris = [[6, 164], [9, 162], [-7, 163], [66, -60], [68, -57], [-66, -58]];
    barris.forEach(([x, z], i) => {
      const g = new THREE.Group();
      const b = malha(CIL(0.62, 0.68, 1.5, 12), toon('#7a4a33')); b.position.y = 0.75;
      for (const yy of [0.35, 1.15]) {
        const aro = new THREE.Mesh(new THREE.TorusGeometry(0.65, 0.05, 6, 16), toon('#3c3a38'));
        aro.rotation.x = Math.PI / 2; aro.position.y = yy;
        comOutline(aro, 1.05); g.add(aro);
      }
      g.add(b);
      g.position.set(x, 0, z); g.rotation.y = i;
      g.add(blobShadow(0.8));
      raiz.add(g);
      const colB = this.addCirculo(x, z, 0.8);
      this.nos.push({ tipo: 'barril', sub: 'barril', x, z, r: 0.8, vida: 3, vidaMax: 3, ativo: true, respawn: 0, e: 1, ang: i, grupo: g, col: colB });
    });

    // ═══════ PÍER + BARCO ═══════
    {
      const deck = new THREE.Mesh(CAIXA, toon('#ffffff', { map: texMadeira('#8a6a3c') }));
      deck.scale.set(6.8, 0.3, 58);
      deck.position.set(0, 0.1, 187);
      comOutline(deck, 1.015);
      raiz.add(deck);
      // tábuas (linhas)
      for (let z = 160; z <= 214; z += 4.5) {
        const linha = new THREE.Mesh(CAIXA, toon('#57431f'));
        linha.scale.set(6.9, 0.32, 0.22);
        linha.position.set(0, 0.1, z);
        raiz.add(linha);
      }
      // postes
      for (let z = 162; z <= 214; z += 7) for (const sx of [-1, 1]) {
        const poste = malha(CIL(0.22, 0.26, 2.4, 8), toon('#6b4a2a'));
        poste.position.set(sx * 3.1, -0.6, z);
        raiz.add(poste);
      }
      // corrimãos
      for (const sx of [-1, 1]) {
        const cor = new THREE.Mesh(CAIXA, toon('#8a6a3c'));
        cor.scale.set(0.18, 0.16, 56); cor.position.set(sx * 3.3, 1.1, 187);
        comOutline(cor, 1.05); raiz.add(cor);
        for (let z = 162; z <= 214; z += 7) {
          const p = new THREE.Mesh(CAIXA, toon('#6b4a2a'));
          p.scale.set(0.16, 1.1, 0.16); p.position.set(sx * 3.3, 0.6, z);
          raiz.add(p);
        }
      }
      // barco remo encalhado
      const barco = new THREE.Group();
      const casco = malha(new THREE.SphereGeometry(1, 12, 8, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), toon('#b3312c'), 1.6, 1, 3.6);
      casco.rotation.x = Math.PI; casco.position.y = 0.6;
      const inside = new THREE.Mesh(new THREE.SphereGeometry(0.94, 12, 8, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2), toon('#57431f'));
      inside.rotation.x = Math.PI; inside.position.y = 0.62; inside.scale.set(1.55, 1, 3.5);
      barco.add(casco, inside);
      const remo = malha(CIL(0.07, 0.09, 3.4, 6), toon('#9a7440'));
      remo.rotation.z = 1.2; remo.position.set(0.7, 1, 0.5);
      barco.add(remo);
      barco.position.set(8.5, 0, 214);
      barco.rotation.y = 0.5;
      barco.add(blobShadow(2.4));
      raiz.add(barco);
      this.addCirculo(8.5, 214, 3.4);
    }

    // ═══════ PISTAS (missões) ═══════
    const envTex = canvasTex(128, 96, (c, w, h) => {
      c.fillStyle = '#efe3c8'; c.fillRect(0, 0, w, h);
      c.strokeStyle = '#1d1509'; c.lineWidth = 6; c.strokeRect(3, 3, w - 6, h - 6);
      c.beginPath(); c.moveTo(6, 8); c.lineTo(w / 2, h / 2 - 6); c.lineTo(w - 6, 8); c.stroke();
      c.fillStyle = '#b3312c'; c.beginPath(); c.arc(w / 2, h / 2 + 8, 14, 0, 7); c.fill();
      c.fillStyle = '#efe3c8'; c.font = '16px Rye'; c.textAlign = 'center'; c.fillText('!', w / 2, h / 2 + 14);
    });
    const criarPista = (chave, x, z, y = 0.5) => {
      const g = new THREE.Group();
      const env = new THREE.Mesh(new THREE.BoxGeometry(0.9, 0.62, 0.1), new THREE.MeshBasicMaterial({ map: envTex }));
      env.position.y = y;
      const halo = new THREE.Mesh(new THREE.TorusGeometry(0.7, 0.06, 6, 20), new THREE.MeshBasicMaterial({ color: 0xf5e9b0 }));
      halo.rotation.x = Math.PI / 2; halo.position.y = 0.1;
      g.add(env, halo);
      g.position.set(x, 0, z);
      g.visible = false;
      raiz.add(g);
      this.marcadores[chave] = { x, z, mesh: g, env, pegou: false };
      this._envolopes.push(g);
      return g;
    };
    criarPista('pier', 2.6, 205, 0.75);          // sob o píer
    criarPista('trunk', -150, 26);                // toco antigo no bosque
    criarPista('crate', 118, -84);                // caixa submersa na lagoa

    // toco antigo (clue2)
    {
      const g = new THREE.Group();
      const toco = malha(CIL(1.6, 1.9, 1.6, 10), toon('#6b4a2a')); toco.position.y = 0.8;
      const topo = malha(CIL(1.7, 1.7, 0.3, 10), toon('#8a6a3c')); topo.position.y = 1.7;
      const raiz1 = malha(CAIXA, toon('#6b4a2a'), 4.5, 0.5, 1); raiz1.position.set(1.6, 0.25, 0.6); raiz1.rotation.y = 0.4;
      const raiz2 = malha(CAIXA, toon('#6b4a2a'), 3.6, 0.45, 0.9); raiz2.position.set(-1.4, 0.22, -0.9); raiz2.rotation.y = -0.7;
      g.add(toco, topo, raiz1, raiz2);
      g.position.set(-150, 0, 26);
      g.add(blobShadow(2.4));
      raiz.add(g);
      this.addCirculo(-150, 26, 2.2);
    }
    // caixa submersa (clue3)
    {
      const g = new THREE.Group();
      const c = malha(CAIXA, toon('#8a6a3c'), 2.2, 1.4, 2.2);
      c.position.y = 0.3; c.rotation.set(0.25, 0.7, 0.18);
      g.add(c);
      g.position.set(118, 0, -84);
      raiz.add(g);
      this.addCirculo(118, -84, 1.6);
    }

    // ═══════ DECOR: flores, juncos ═══════
    {
      const flores = [];
      for (let i = 0; i < 220; i++) {
        const x = rng.range(-230, 230), z = rng.range(-230, 200);
        if (dentroCidade(x, z) && naRua(x, z)) continue;
        if (Math.hypot(x - 132, z + 50) < 50 || Math.hypot(x + 60, z - 112) < 22) continue;
        flores.push({ x, z, e: rng.range(0.6, 1.2), r: rng.ang() });
      }
      const geo = new THREE.ConeGeometry(0.14, 0.5, 5);
      const mesh = new THREE.InstancedMesh(geo, toon('#d9c44a'), flores.length);
      flores.forEach((p, i) => {
        dummy.position.set(p.x, 0.25, p.z); dummy.rotation.set(0, p.r, 0);
        dummy.scale.setScalar(p.e); dummy.updateMatrix(); mesh.setMatrixAt(i, dummy.matrix);
      });
      mesh.instanceMatrix.needsUpdate = true;
      raiz.add(mesh);

      const juncos = [];
      for (let i = 0; i < 130; i++) {
        const ang = rng.ang();
        const qual = rng.chance(0.6);
        const cx = qual ? 132 : -60, cz = qual ? -50 : 112;
        const rx = qual ? 54 : 26, rz = qual ? 46 : 22;
        const rr = rng.range(0.98, 1.14);
        const x = cx + Math.cos(ang) * rx * rr, z = cz + Math.sin(ang) * rz * rr;
        if (x > 234 || Math.abs(x) > 234 || z > 205) continue;
        juncos.push({ x, z, e: rng.range(0.8, 1.6), r: rng.ang() });
      }
      const jgeo = new THREE.ConeGeometry(0.1, 1.6, 4);
      const jmesh = new THREE.InstancedMesh(jgeo, toon('#7d8b46'), juncos.length);
      juncos.forEach((p, i) => {
        dummy.position.set(p.x, 0.8 * p.e, p.z); dummy.rotation.set(rng.range(-0.15, 0.15), p.r, rng.range(-0.15, 0.15));
        dummy.scale.set(1, p.e, 1); dummy.updateMatrix(); jmesh.setMatrixAt(i, dummy.matrix);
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
      // anel de pedras
      for (let i = 0; i < 8; i++) {
        const a = (i / 8) * Math.PI * 2;
        const p = malha(new THREE.DodecahedronGeometry(0.3, 0), toon('#9a958c'));
        p.position.set(Math.cos(a) * 0.95, 0.18, Math.sin(a) * 0.95);
        p.rotation.set(i, i * 2, 0);
        p.scale.set(1, 0.7, 1);
        g.add(p);
      }
      // lenha
      for (let i = 0; i < 3; i++) {
        const l = malha(CIL(0.13, 0.15, 1.2, 7), toon('#6b4a2a'));
        l.rotation.z = Math.PI / 2; l.rotation.y = i * 1.1;
        l.position.y = 0.28; l.position.x = Math.cos(i * 2) * 0.15;
        g.add(l);
      }
      // chama (3 cones basic p/ "brilho")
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
        // intensidade = cintilação × fator noturno (daynight grava em luz.userData.fator)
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
      // galho de toalha (respawn marker)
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
    // água
    for (const m of this._aguaMats) {
      if (m.map) { m.map.offset.x = Math.sin(this.tempo * 0.12) * 0.05; m.map.offset.y = this.tempo * 0.014; }
    }
    // céu segue a câmera
    if (this._ceu && camera) {
      this._ceu.position.x = camera.position.x;
      this._ceu.position.z = camera.position.z;
    }
    // nuvens à deriva
    for (const n of this._nuvens) {
      n.position.x += dt * 1.1;
      if (n.position.x > 340) n.position.x = -340;
    }
    // envelopes brilham
    for (const m of this._envolopes) {
      if (!m.visible) continue;
      m.position.y = Math.sin(this.tempo * 2.4) * 0.12;
      m.rotation.y = this.tempo * 1.2;
    }
    if (this.sino && this.sino.visible) this.sino.rotation.y = Math.sin(this.tempo * 0.8) * 0.15;
    // depois da corda, os ponteiros voltam a correr (o meio-dia chega)
    if (this.relogioLivre && this.relogioPonteiros) {
      this.relogioPonteiros.min.rotation.z -= dt * 1.4;
      this.relogioPonteiros.hora.rotation.z -= dt * 0.12;
    }
  },
};
