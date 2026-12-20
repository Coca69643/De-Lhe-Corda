// ═══════════════════════════════════════════════════════
// CICLO DIA/NOITE — iluminação, escuro radial com buracos
// de luz (lanterna, fogueiras, postes), relógio do jogo.
// ═══════════════════════════════════════════════════════

import * as THREE from '../../vendor/three.module.js';
import { CFG } from '../game/data.js';

const SUAVE = (t, a, b) => {
  const k = Math.min(1, Math.max(0, (t - a) / (b - a)));
  return k * k * (3 - 2 * k);
};
const COR_DIA = new THREE.Color('#e7e1d2');
const COR_NOITE = new THREE.Color('#0c0b0a');
const COR_CEU_DIA = new THREE.Color('#ffffff');
const COR_CEU_NOITE = new THREE.Color('#34322e');
const COR_AGUA_DIA = new THREE.Color('#ffffff');
const COR_AGUA_NOITE = new THREE.Color('#46494e');
const COR_SOL_DIA = new THREE.Color('#fff2d0');
const COR_SOL_NOITE = new THREE.Color('#9ba0a6');
const COR_NUVEM_DIA = new THREE.Color('#ffffff');
const COR_NUVEM_NOITE = new THREE.Color('#4a4740');

// Overlay em TELA CHEIA (Regra 9): o raio de cada pixel é reconstruído no
// mundo — a escuridão não depende mais de pitch nem da altura da câmera
// (o plano horizontal y=6 era descartado de frente/baixo e a noite sumia).
const shaderVert = /* glsl */`
  varying vec2 vNdc;
  void main() {
    vNdc = position.xy;
    gl_Position = vec4(position.xy, 0.0, 1.0);
  }
`;
const shaderFrag = /* glsl */`
  precision mediump float;
  uniform float uForca;
  uniform vec4 uLuz[8]; // (x, z, raio, altura)
  uniform mat4 uInvProj;
  uniform mat4 uCamMat;
  uniform vec3 uCamPos;
  varying vec2 vNdc;
  void main() {
    vec4 pVS = uInvProj * vec4(vNdc, 1.0, 1.0);
    pVS /= pVS.w;
    vec3 dir = normalize((uCamMat * vec4(normalize(pVS.xyz), 0.0)).xyz);
    // céu/nuvens/névoa seguem a própria curva de luz (cor do céu lerp)
    if (dir.y > 0.02) discard;
    float clara = 0.0;
    for (int i = 0; i < 8; i++) {
      vec4 L = uLuz[i];
      if (L.z > 0.5) {
        vec3 w0 = vec3(L.x, L.w, L.y) - uCamPos;
        float b = dot(w0, dir);
        float d = length(w0 - dir * max(b, 0.0));
        float k = 1.0 - smoothstep(L.z * 0.3, L.z, d);
        clara = max(clara, k);
      }
    }
    float a = uForca * (1.0 - clara);
    if (a < 0.015) discard;
    gl_FragColor = vec4(0.02, 0.025, 0.06, a);
  }
`;

export const Ciclo = {
  tempo: 0,           // 0..DIA+NOITE
  fator: 0,           // 0 dia pleno · 1 noite plena
  cena: null, camera: null,
  hemi: null, sol: null, ceuMat: null, aguaMats: [],
  quad: null, uLuz: null, nuvens: null,
  fontes: [],         // [{grupo, raio, ativo?}] — fogueiras/postes dinâmicos
  _lampadas: [],
  dia: 1,

  init(scene, camera) {
    this.cena = scene; this.camera = camera;
    this.hemi = new THREE.HemisphereLight(0xeae6da, 0x55504a, 1.05);
    scene.add(this.hemi);
    this.sol = new THREE.DirectionalLight(0xfffdf4, 1.15);
    this.sol.position.set(70, 110, 40);
    scene.add(this.sol);

    // overlay de escuridão em tela cheia (depthTest off p/ cobrir tudo)
    this.uLuz = [];
    for (let i = 0; i < 8; i++) this.uLuz.push(new THREE.Vector4(0, 0, 0, 0));
    const mat = new THREE.ShaderMaterial({
      uniforms: {
        uForca: { value: 0 },
        uLuz: { value: this.uLuz },
        uInvProj: { value: new THREE.Matrix4() },
        uCamMat: { value: new THREE.Matrix4() },
        uCamPos: { value: new THREE.Vector3() },
      },
      vertexShader: shaderVert, fragmentShader: shaderFrag,
      transparent: true, depthTest: false, depthWrite: false,
    });
    this.quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), mat);
    this.quad.frustumCulled = false;
    this.quad.renderOrder = 900;
    scene.add(this.quad);
  },

  registrarLuz(ref) { this.fontes.push(ref); },
  removerLuz(ref) { const i = this.fontes.indexOf(ref); if (i >= 0) this.fontes.splice(i, 1); },
  ligarLampadas(list) { this._lampadas = list; },

  // hora do jogo em minutos (0..1439)
  minutos() {
    const t = this.tempo;
    if (t < CFG.DIA_S) return (6 * 60 + (t / CFG.DIA_S) * 13 * 60) % 1440;
    return (19 * 60 + ((t - CFG.DIA_S) / CFG.NOITE_S) * 11 * 60) % 1440;
  },
  horaTexto() {
    const m = Math.floor(this.minutos());
    const h = Math.floor(m / 60), mm = m % 60;
    return `${String(h).padStart(2, '0')}:${String(mm).padStart(2, '0')}`;
  },
  ehNoite() { return this.fator > 0.55; },
  icone() { return this.fator > 0.55 ? '🌙' : this.fator > 0.2 ? '🌇' : '☀'; },

  update(dt, posJogador) {
    const antes = this.tempo;
    this.tempo += dt;
    if (this.tempo >= CFG.DIA_S + CFG.NOITE_S) { this.tempo -= CFG.DIA_S + CFG.NOITE_S; this.dia++; }
    const t = this.tempo;

    // fator de escuridão
    let f = 0;
    if (t >= 380 && t < CFG.DIA_S) f = SUAVE(t, 380, CFG.DIA_S - 5);
    else if (t >= CFG.DIA_S && t < CFG.DIA_S + CFG.NOITE_S - 55) f = 1;
    else if (t >= CFG.DIA_S + CFG.NOITE_S - 55) f = 1 - SUAVE(t, CFG.DIA_S + CFG.NOITE_S - 55, CFG.DIA_S + CFG.NOITE_S);
    this.fator = f;

    // luz base
    this.hemi.intensity = 1.05 - f * 0.82;
    this.sol.intensity = 1.15 - f * 1.0;
    this.sol.color.copy(COR_SOL_DIA).lerp(COR_SOL_NOITE, f);
    if (this.cena.fog) {
      this.cena.fog.color.copy(COR_DIA).lerp(COR_NOITE, f);
      this.cena.fog.near = 130 - f * 40;
      this.cena.fog.far = 330 - f * 60;
    }
    // céu, nuvens e água — mesma curva de luz
    if (this.ceuMat) this.ceuMat.color.copy(COR_CEU_DIA).lerp(COR_CEU_NOITE, f);
    if (this.nuvens) for (const n of this.nuvens) n.material.color.copy(COR_NUVEM_DIA).lerp(COR_NUVEM_NOITE, f);
    for (const m of this.aguaMats) m.color.copy(COR_AGUA_DIA).lerp(COR_AGUA_NOITE, f);

    // postes acendem à noite
    for (const l of this._lampadas) {
      if (!l.mesh) continue;
      l.mesh.material.color.setHex(f > 0.45 ? 0xffe9a8 : 0x554c3a);
    }

    // overlay em tela cheia
    this.quad.material.uniforms.uForca.value = CFG.NOITE_ESCURO * f;
    this.quad.visible = f > 0.01;
    if (this.quad.visible) {
      this.camera.updateMatrixWorld();
      this.quad.material.uniforms.uInvProj.value.copy(this.camera.projectionMatrixInverse);
      this.quad.material.uniforms.uCamMat.value.copy(this.camera.matrixWorld);
      this.quad.material.uniforms.uCamPos.value.copy(this.camera.position);
    }

    // monta as 8 maiores luzes próximas (x, z, raio, altura)
    const cand = [];
    if (posJogador) cand.push({ x: posJogador.x, z: posJogador.z, r: 7.5, y: 1.4 });
    for (const ref of this.fontes) {
      if (!ref.grupo || !ref.grupo.visible) continue;
      if (ref.ativo && !ref.ativo()) continue;
      cand.push({ x: ref.grupo.position.x, z: ref.grupo.position.z, r: ref.raio, y: 1.6 });
    }
    for (const l of this._lampadas) cand.push({ x: l.x, z: l.z, r: 6.5, y: 3.0 });
    if (posJogador) {
      cand.sort((a, b) =>
        ((a.x - posJogador.x) ** 2 + (a.z - posJogador.z) ** 2) -
        ((b.x - posJogador.x) ** 2 + (b.z - posJogador.z) ** 2));
    }
    for (let i = 0; i < 8; i++) {
      const c = cand[i];
      if (c) this.uLuz[i].set(c.x, c.z, c.r, c.y ?? 1.5);
      else this.uLuz[i].set(0, 0, 0, 0);
    }

    // virada de dia (salva/notify no main)
    return { fator: f, virouDia: antes > t, dia: this.dia, noite: this.ehNoite() };
  },
};
