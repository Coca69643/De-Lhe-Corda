// ═══════════════════════════════════════════════════════
// GERADOR DE MUNDO (v1) — puro, sem THREE, por seed.
// Determinístico: mesma seed = mesma ilha (hash estável).
// Produz UMA estrutura: heights · água · biomas · props ·
// POIs · caminhos · spawn. O render (worldgen.js) lê daqui.
// ═══════════════════════════════════════════════════════
import { mulberry32 } from '../core/rng.js';

export const WG_VERSAO = 1;        // versionamento do layout (save antigo migra)
export const NIVEL_MAR = 0;        // altura do oceano (m)
export const LIM_RASO = 0.55;      // profundidade máxima vadeável (m)
export const PIER_Y = 0.55;        // altura do deck do píer
export const CEL = 2;              // resolução do heightfield (m)
export const BIOMAS = ['praia', 'mata', 'pantano', 'colina', 'fundo'];

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const suave = (a, b, t) => { const x = clamp((t - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); };
const hash2 = (a, b) => {
  let h = Math.imul(a | 0, 374761393) + Math.imul(b | 0, 668265263);
  h = (h ^ (h >>> 13)) >>> 0; h = Math.imul(h, 1274126177) >>> 0;
  return (h ^ (h >>> 16)) >>> 0;
};

// gradient noise 2D (padrão clássico)
function noise2(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y);
  const xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const dot = (a, b) => {
    const h = hash2(xi + a, yi + b);
    const ang = (h / 4294967296) * Math.PI * 2;
    const dx = a === 1 ? xf : xf - 1;
    const dy = b === 1 ? yf : yf - 1;
    return Math.cos(ang) * dx + Math.sin(ang) * dy;
  };
  const n00 = dot(0, 0), n10 = dot(1, 0), n01 = dot(0, 1), n11 = dot(1, 1);
  const nx0 = n00 + u * (n10 - n00), nx1 = n01 + u * (n11 - n01);
  return nx0 + v * (nx1 - nx0); // ~[-1.4, 1.4]
}

function fbm(seed, x, y, oct = 5) {
  let amp = 1, freq = 1, sum = 0, norm = 0;
  for (let o = 0; o < oct; o++) {
    sum += amp * noise2(x * freq + seed * 0.13, y * freq - seed * 0.19);
    norm += amp; amp *= 0.5; freq *= 2;
  }
  return sum / norm;
}

// offsets determinísticos por chamada (evita reordenações mudarem o stream)
function offs(seed, n) { const h = hash2(seed ^ 0x9e3779b9, n); return [h % 65536, (h >>> 16) % 65536]; }

// ═══════════════ ENTRADA ═══════════════
// lado: tamanho do quadrado em metros (ex.: 640)
export function gerarLayout(seed = 12345, lado = 640) {
  seed = seed >>> 0;
  const rng = mulberry32(seed ^ 0x51ed2701);
  const ESC = CEL;
  const N = Math.round(lado / CEL) + 1; // nós por lado

  // ── ALTURA: fractal + máscara de ilha + planaltos + cristas ──
  const h = new Float32Array(N * N);

  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) {
      const x = (i - N / 2) * CEL, z = (j - N / 2) * CEL;
      const d = Math.hypot(x, z) / (lado * 0.5);
      const cont = fbm(seed ^ 0x6666, x * 0.004, z * 0.004, 3) * 8;    // warp sutil do contorno
      const mask = 1 - suave(0.78, 1.05, d);             // ilha com folga p/ a borda do mapa
      const base = (fbm(cont, x * 0.0055, z * 0.0055, 5)) * 1.6;
      let e = (base + 0.22) * 3.0 * mask - (1 - mask) * 1.6;
      // relevo: planaltos (pow em BAIXA frequência p/ n virar penhasco) + cristas
      const terra = suave(0, 2.5, e);            // morros crescem devagar da praia p/ o alto
      const alt0 = fbm(cont, x * 0.0035, z * 0.0035, 3);   // driver liso do planalto
      const planalto = Math.pow(clamp((alt0 - 0.10) / 0.55, 0, 1), 1.1) * 16;
      const crista = Math.pow(1 - Math.abs(fbm(seed ^ 0x4444, x * 0.009, z * 0.009, 4)), 3) * 2.5;
      e += (planalto + crista) * mask * terra;
      h[j * N + i] = e;
    }
  }

  // suaviza p/ água correr p/ valas
  {
    const s = Float32Array.from(h);
    for (let p = 0; p < 2; p++) {
      for (let j = 1; j < N - 1; j++)
        for (let i = 1; i < N - 1; i++)
          s[j * N + i] = (h[j * N + i] * 4 + (h[j * N + i - 1] + h[j * N + i + 1] + h[(j - 1) * N + i] + h[(j + 1) * N + i]) * 2
            + h[(j - 1) * N + i - 1] + h[(j - 1) * N + i + 1] + h[(j + 1) * N + i - 1] + h[(j + 1) * N + i + 1]) / 16;
      h.set(s);
    }
  }

  // fundeia o oceano DEPOIS da suavização (píer + vadeio)
  for (let k = 0; k < h.length; k++) if (h[k] < 0) h[k] *= 4.5;

  // ── COMPONENTES DE TERRA (ilhas separadas) ──
  const comp = new Int16Array(N * N).fill(-1);
  let nComp = 0;
  const compMainSize = [];
  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) {
      if (h[j * N + i] <= 0 || comp[j * N + i] >= 0) continue;
      const id = nComp++;
      const fila = [j * N + i];
      comp[j * N + i] = id;
      let tam = 0;
      while (fila.length) {
        const k = fila.pop(); tam++;
        const ci = k % N, cj = (k / N) | 0;
        for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          const ni = ci + di, nj = cj + dj;
          if (ni < 0 || nj < 0 || ni >= N || nj >= N) continue;
          const nk = nj * N + ni;
          if (h[nk] > 0 && comp[nk] < 0) { comp[nk] = id; fila.push(nk); }
        }
      }
      compMainSize.push(tam);
    }
  }
  let main = 0;
  if (nComp) { let best = -1; for (let c = 0; c < nComp; c++) if (compMainSize[c] > best) { best = compMainSize[c]; main = c; } }

  // ── BIOMAS adaptativos: limiares por quantil da terra principal ──
  // ordem: fundo → praia → colina (h ≥ colinaMin) → pântano (úmido e baixo) → mata
  const bio = new Uint8Array(N * N); // 0 praia 1 mata 2 pantano 3 colina 4 fundo
  {
    const [u1, u2] = offs(seed, 5);
    const umDe = (i, j) => fbm(seed ^ 0x7777, (i * CEL + u1) * 0.008, (j * CEL + u2) * 0.008, 4) * 0.5 + 0.5;
    // amostra da terra principal p/ achar quantis
    const alturas = [], umidades = [];
    for (let j = 0; j < N; j += 3)
      for (let i = 0; i < N; i += 3) {
        const k = j * N + i;
        if (h[k] > 0 && comp[k] === main) { alturas.push(h[k]); umidades.push(umDe(i, j)); }
      }
    const quantil = (arr, q) => {
      if (!arr.length) return 0;
      const s = [...arr].sort((a, b) => a - b);
      return s[clamp(Math.floor(q * (s.length - 1)), 0, s.length - 1)];
    };
    const contaColina = (min) => {
      let n = 0;
      for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
        const k = j * N + i;
        if (h[k] > 0 && comp[k] === main && h[k] >= min) n++;
      }
      return n;
    };
    let colinaMin = clamp(quantil(alturas, 0.85), 7, 15);
    if (contaColina(colinaMin) < 300) colinaMin = clamp(quantil(alturas, 0.97), 7, 15);
    let umMin = 0.6;
    const contaPantano = (u) => {
      let n = 0;
      for (let j = 0; j < N; j += 3) for (let i = 0; i < N; i += 3) {
        const k = j * N + i;
        if (h[k] > 0 && comp[k] === main && h[k] < 7 && umDe(i, j) >= u && h[k] >= 1.6 && h[k] < colinaMin) n++;
      }
      return n;
    };
    if (contaPantano(umMin) < 100) {
      for (const fb of [0.8, 0.65, 0.5]) {
        umMin = quantil(umidades, fb);
        if (contaPantano(umMin) >= 100) break;
      }
    }
    for (let j = 0; j < N; j++) {
      for (let i = 0; i < N; i++) {
        const k = j * N + i;
        const y = h[k];
        if (y <= 0 || comp[k] !== main) { bio[k] = 4; continue; }
        if (y < 1.6) bio[k] = 0;                       // praia
        else if (y >= colinaMin) bio[k] = 3;           // colina
        else if (y < 7 && umDe(i, j) >= umMin) bio[k] = 2; // pântano
        else bio[k] = 1;                               // mata
      }
    }
  }

  // ── helpers de leitura (usados por tudo abaixo) ──
  const alt = (x, z) => {                  // altura contínua (interpolação bilinear)
    const fi = x / ESC, fj = z / ESC;
    const i = clamp(Math.floor(fi), 0, N - 2), j = clamp(Math.floor(fj), 0, N - 2);
    const tx = clamp(fi - i, 0, 1), tz = clamp(fj - j, 0, 1);
    const a = h[j * N + i], b = h[j * N + i + 1], c = h[(j + 1) * N + i], d2 = h[(j + 1) * N + i + 1];
    return a + (b - a) * tx + (c - a) * tz + (a - b - c + d2) * tx * tz;
  };
  const prof = (x, z) => Math.max(0, NIVEL_MAR - alt(x, z));
  const incl = (x, z) => Math.max(
    Math.abs(alt(x + ESC, z) - alt(x - ESC, z)) / (2 * ESC),
    Math.abs(alt(x, z + ESC) - alt(x, z - ESC)) / (2 * ESC));
  const noComp = (x, z) => {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    return comp[j * N + i] === main;
  };
  const bioma = (x, z) => {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    return bio[j * N + i];
  };

  // ═══════════════ POIs ═══════════════
  // (sobrePier é definido já com o píer conhecido — usado p/ props e edifícios)

  // — PÍER: no ponto com o mar mais fundo perto da costa —
  let pier = null;
  {
    let melhor = null;
    for (let j = 2; j < N - 2; j++) {
      for (let i = 2; i < N - 2; i++) {
        const x = i * ESC, z = j * ESC;
        const y = h[j * N + i];
        if (y < 0.15 || y > 1.5 || !noComp(x, z)) continue;
        // profundidade máxima em 16 direções a 26 m
        let maxD = 0, bestA = 0;
        for (let a = 0; a < 16; a++) {
          const ang = (a / 16) * Math.PI * 2;
          const d = prof(x + Math.cos(ang) * 26, z + Math.sin(ang) * 26);
          if (d > maxD) { maxD = d; bestA = ang; }
        }
        if (maxD < 4) continue;
        // costa baia ATRÁS do deck (a câmera e o jogador chegam pela areia)
        const ldx = Math.cos(bestA), ldz = Math.sin(bestA);
        let costa = true;
        for (const t of [3, 7, 11]) {
          const li = Math.round((x - ldx * t) / ESC), lj = Math.round((z - ldz * t) / ESC);
          if (li < 1 || li >= N - 1 || lj < 1 || lj >= N - 1 || h[lj * N + li] > 1.8 || h[lj * N + li] < 0.05) { costa = false; break; }
        }
        if (!costa) continue;
        const flat = 1 - Math.min(1, incl(x, z) * 4);
        const score = maxD * 2 + flat + y;
        if (!melhor || score > melhor.score) melhor = { x, z, ang: bestA, score };
      }
    }
    if (melhor) {
      const dx = Math.cos(melhor.ang), dz = Math.sin(melhor.ang);
      pier = {
        x: melhor.x, z: melhor.z, dirX: dx, dirZ: dz,
        ax: melhor.x - dx * 9, az: melhor.z - dz * 9,   // ponta na areia
        bx: melhor.x + dx * 38, bz: melhor.z + dz * 38, // ponta no mar
        larg: 6.8, y: PIER_Y,
      };
    }
  }

  const sobrePier = (x, z) => {
    if (!pier) return false;
    const dx = pier.bx - pier.ax, dz = pier.bz - pier.az;
    const t = clamp(((x - pier.ax) * dx + (z - pier.az) * dz) / (dx * dx + dz * dz), 0, 1);
    return Math.hypot(x - (pier.ax + dx * t), z - (pier.az + dz * t)) < pier.larg / 2 + 1.5;
  };

  // — VILA + TORRE (praça achatada) —
  let vila = null, torre = null;
  {
    let melhor = null;
    const tiersV = [
      { y0: 2.5, y1: 6.5, desv: 1.6 },
      { y0: 2, y1: 7, desv: 2.4 },
      { y0: 1.5, y1: 7.5, desv: 3.4 },
      { y0: 1.2, y1: 8, desv: 99 },
      { y0: 1, y1: 9, desv: 999, agua: -0.5 },   // desespero: só água PEQUENA rejeita
      { y0: 1, y1: 9, desv: 999, agua: -0.5, semCap: true }, // último recurso: sem raio do píer
    ];
    for (const T of tiersV) {
      melhor = null;
      for (let j = 0; j < N; j += 2) {
        for (let i = 0; i < N; i += 2) {
          const x = i * ESC, z = j * ESC;
          const y = h[j * N + i];
          if (y < T.y0 || y > T.y1 || !noComp(x, z)) continue;
          if (incl(x, z) > 0.45) continue;                     // centro plano (penhasco n conta)
          if (pier && Math.hypot(x - pier.x, z - pier.z) < 70) continue;
          // planície: desvio-padrão da altura num raio de 55 m (recusa, não "menos-ruim")
          let s = 0, s2 = 0, n = 0;
          const limAgua = T.agua ?? 0.5;
          for (let a = 0; a < 16; a++) {
            const ang = (a / 16) * Math.PI * 2;
            for (const rr of [25, 45, 60]) {
              const yy = alt(x + Math.cos(ang) * rr, z + Math.sin(ang) * rr);
              if (yy < limAgua && rr <= 45) { n = -999; break; }
              s += yy; s2 += yy * yy; n++;
            }
            if (n < 0) break;
          }
          if (n < 0 || n < 40) continue;
          const media = s / n, desv = Math.sqrt(Math.max(0, s2 / n - media * media));
          if (desv > T.desv) continue;
          const pertoPier = pier ? Math.hypot(x - pier.x, z - pier.z) : 0;
          // todos os tiers ficam p/ do píer (raio dos guardiões) — salvo o último recurso
          if (!T.semCap && pier && pertoPier > 195) continue;
          // diversidade na INTERSEÇÃO dos raios do guardião (dv80 ∩ dg90)
          const vistos = new Set();
          for (let a = 0; a < 24; a++) {
            const ang = (a / 24) * Math.PI * 2;
            for (const rr of [25, 50, 78]) {
              const qx = x + Math.cos(ang) * rr, qz = z + Math.sin(ang) * rr;
              if (pier && Math.hypot(qx - pier.x, qz - pier.z) > 90) continue;
              const bb = bioma(qx, qz);
              if (bb !== 4) vistos.add(bb);
            }
          }
          const score = T.desv > 100
            ? -pertoPier * 1.5 - desv * 0.5 + vistos.size * 5
            : -desv * 3 - Math.abs(media - 4) * 0.4 - pertoPier * 0.35 + vistos.size * 8;
          if (!melhor || score > melhor.score) melhor = { x, z, score };
        }
      }
      if (melhor) break;
    }
    if (melhor) {
      vila = { x: melhor.x, z: melhor.z, r: 55 };
      // torre fora dos edifícios e da praça central
      let melhorT = null;
      for (let a = 0; a < 16; a++) {
        const ang = (a / 16) * Math.PI * 2;
        const tx = vila.x + Math.cos(ang) * 30, tz = vila.z + Math.sin(ang) * 30;
        if (!noComp(tx, tz)) continue;
        if (prof(tx, tz) > 0) continue;
        const score = -incl(tx, tz) * 4;
        if (!melhorT || score > melhorT.score) melhorT = { x: tx, z: tz, score };
      }
      torre = melhorT ? { x: melhorT.x, z: melhorT.z } : { x: vila.x + 18, z: vila.z + 14 };
    }
  }

  // — NAUFRÁGIO: outra praia, longe do píer —
  let naufragio = null;
  {
    let melhor = null;
    for (let j = 3; j < N - 3; j += 3) {
      for (let i = 3; i < N - 3; i += 3) {
        const x = i * ESC, z = j * ESC;
        if (bioma(x, z) !== 0 || !noComp(x, z)) continue;   // só praia
        if (pier && Math.hypot(x - pier.x, z - pier.z) < 190) continue;
        if (vila && Math.hypot(x - vila.x, z - vila.z) < 120) continue;
        // mar fundo razoável p/ o casco (5–12 m em volta)
        let dmin = 99, dmax = 0;
        for (let a = 0; a < 8; a++) {
          const d = prof(x + Math.cos(a * 0.785) * 14, z + Math.sin(a * 0.785) * 14);
          dmin = Math.min(dmin, d); dmax = Math.max(dmax, d);
        }
        if (dmin < 1.5 || dmax > 14) continue;
        const score = (pier ? Math.hypot(x - pier.x, z - pier.z) : 300) - Math.abs(dmin - 4) * 6;
        if (!melhor || score > melhor.score) melhor = { x, z, score };
      }
    }
    if (melhor && pier) {
      const angPraia = Math.atan2(pier.x - melhor.x, pier.z - melhor.z);
      naufragio = { x: melhor.x, z: melhor.z, rot: angPraia + 0.6 };
    }
  }

  // — SÍTIOS DE GUARDIÃO: 1 por bioma de terra (praia/mata/pântano/colina) —
  const guardianes = [];
  {
    const tiers = [
      { dv: 130, dg: 140, inc: 0.35, y0: 0.6, y1: 16 },
      { dv: 125, dg: 125, inc: 0.55, y0: 0.2, y1: 20 },
      { dv: 140, dg: 135, inc: 0.62, y0: 0.05, y1: 24 },
      { dv: 45, dg: 45, inc: 0.95, y0: 0, y1: 40 },
    ];
    for (const b of [0, 1, 2, 3]) {
      let melhor = null;
      for (const T of tiers) {
        melhor = null;
        for (let j = 4; j < N - 4; j += 2) {
          for (let i = 4; i < N - 4; i += 2) {
            const x = i * ESC, z = j * ESC;
            if (bioma(x, z) !== b || !noComp(x, z)) continue;
            const y = h[j * N + i];
            if (y < T.y0 || y > T.y1) continue;
            if (incl(x, z) > T.inc) continue;
            let dVila = 999, dPier = 999;
            if (vila) dVila = Math.hypot(x - vila.x, z - vila.z);
            if (dVila > T.dv) continue;
            if (pier) dPier = Math.hypot(x - pier.x, z - pier.z);
            if (dPier > T.dg) continue;
            if (naufragio && Math.hypot(x - naufragio.x, z - naufragio.z) < 30) continue;
            const score = -dVila * 0.05 - dPier * 0.02 - incl(x, z);
            if (!melhor || score > melhor.score) melhor = { x, z, score };
          }
        }
        if (melhor) break;
      }
      if (melhor) {
        const face = vila ? Math.atan2(vila.x - melhor.x, vila.z - melhor.z) : 0;
        guardianes.push({ x: melhor.x, z: melhor.z, bioma: BIOMAS[b], rot: face });
      }
    }
  }

  // ═══════════════ EDIFÍCIOS DA VILA (pé achado no terreno) ═══════════════
  const edificios = [];
  let statsRef = { edifTent: 0, edifOk: 0, edifFalhas: 0, colinaMain: 0 };
  if (vila) {
    const rua = pier ? Math.atan2(pier.x - vila.x, pier.z - vila.z) : 0;
    const dirX = Math.cos(rua), dirZ = Math.sin(rua);
    const perpX = -dirZ, perpZ = dirX;
    // 14 fachadas de rua (6+6 nas laterais,2 pontas)
    const padrao = [
      [-64, 16, 0, { placa: 'HOTEL', cor: '#c7b287', andares: 3, corPlaca: '#8e241f' }],
      [-46, 16, 0, { placa: 'CAFÉ', cor: '#cbb894', andares: 2, toldo: true, corPlaca: '#2e7f7f' }],
      [-28, 16, 0, { placa: 'JORNAL', cor: '#b8a488', andares: 2, corPlaca: '#1d1509' }],
      [28, 16, 0, { placa: 'FRUTAS', cor: '#c9b98f', andares: 2, toldo: true, corPlaca: '#5a8f3c' }],
      [46, 16, 0, { placa: 'BANCO', cor: '#d3c6a4', andares: 3, corPlaca: '#b3312c' }],
      [64, 16, 0, { placa: 'MERCADO', cor: '#c2ad83', andares: 2, toldo: true, corPlaca: '#d9a441' }],
      [-64, -16, Math.PI, { placa: 'TABERNA', cor: '#b39b74', andares: 2, toldo: true, corPlaca: '#8e241f' }],
      [-46, -16, Math.PI, { placa: 'SEBO', cor: '#c7b287', andares: 3, corPlaca: '#57431f' }],
      [-28, -16, Math.PI, { placa: 'CINEMA', cor: '#d3c6a4', andares: 2, corPlaca: '#b3312c', toldo: true }],
      [28, -16, Math.PI, { placa: 'CORREIOS', cor: '#c9b98f', andares: 2, corPlaca: '#2e7f7f' }],
      [46, -16, Math.PI, { placa: 'AGÊNCIA', cor: '#bfae87', andares: 3, corPlaca: '#1d1509' }],
      [64, -16, Math.PI, { placa: 'PRÉDIO', cor: '#c7b287', andares: 4, corPlaca: '#57431f' }],
      [80, 5, Math.PI / 2, { placa: 'BARBEARIA', cor: '#d3c6a4', andares: 2, corPlaca: '#2e7f7f' }],
      [-82, -7, -Math.PI / 2, { placa: 'LAVANDERIA', cor: '#c2ad83', andares: 2, corPlaca: '#8e241f' }],
    ];
    const cantoDe = (x, z, rot, w, d) => {
      const cos = Math.cos(rot), sin = Math.sin(rot);
      return [[-w / 2, -d / 2], [w / 2, -d / 2], [-w / 2, d / 2], [w / 2, d / 2]]
        .map(([ox, oz]) => [x + ox * cos + oz * sin, z - ox * sin + oz * cos]);
    };
    for (const [t, s0, rl, fach] of padrao) {
      statsRef.edifTent++;
      const w = 14 + ((Math.abs(t * 7 + s0 * 3) | 0) % 5), d = 12 + ((Math.abs(t * 3 + s0 * 5) | 0) % 4);
      const rot = rua + rl;
      const passoT = t > 0 ? -7 : 7;           // desliza em direção à praça
      let ok = false, fx = 0, fz = 0;
      for (const [dt, ds] of [[0, 0], [passoT, 0], [2 * passoT, 0], [0, -3], [passoT, -3], [3 * passoT, 0], [0, 3]]) {
        const tt = t + dt, ss = s0 + ds;
        if (Math.hypot(tt, ss) < 24) continue;               // nunca dentro da praça
        const x = vila.x + dirX * tt + perpX * ss;
        const z = vila.z + dirZ * tt + perpZ * ss;
        const cs = cantoDe(x, z, rot, w, d);
        let bom = true, soma = 0;
        for (const [cx, cz] of cs) {
          const y = alt(cx, cz);
          if (y < 0.4 || y > 11.5 || !noComp(cx, cz)) { bom = false; break; }
          if (torre && Math.hypot(cx - torre.x, cz - torre.z) < 20) { bom = false; break; }
          if (sobrePier(cx, cz)) { bom = false; break; }   // prédio não em cima do píer
          soma += y;
        }
        if (!bom) continue;
        // pé do prédio: terreno plano (ergue o lote se o terreno for baixo)
        const media = Math.max(soma / 4, 1.15);
        const R = Math.hypot(w, d) / 2 + 4;
        for (let j = Math.max(0, Math.round((z - R) / ESC)); j <= Math.min(N - 1, Math.round((z + R) / ESC)); j++)
          for (let i = Math.max(0, Math.round((x - R) / ESC)); i <= Math.min(N - 1, Math.round((x + R) / ESC)); i++) {
            const dd = Math.hypot(i * ESC - x, j * ESC - z);
            if (dd > R) continue;
            const k = 1 - suave(R * 0.7, R, dd);
            h[j * N + i] += (media - h[j * N + i]) * k;
          }
        let firme = true;
        for (const [cx, cz] of cs) {
          const y = alt(cx, cz);
          if (y < 0.9 || y > 12.5 || incl(cx, cz) > 0.45 || !noComp(cx, cz)) { firme = false; break; }
        }
        if (firme) { ok = true; fx = x; fz = z; break; }
      }
      if (ok) { edificios.push({ x: fx, z: fz, rot, w, d, t, s: s0, f: fach }); statsRef.edifOk++; }
      else statsRef.edifFalhas++;
    }
  }

  // ═══════════════ MARCOS (pistas de missão) ═══════════════
  const marcos = {};
  {
    // toco: terra firme entre a vila e o píer
    if (vila && pier) {
      for (let f = 0.2; f <= 0.85 && !marcos.trunk; f += 0.05) {
        for (const off of [10, -10, 16, -16, 24, -24, 32, -32]) {
          const x = vila.x + (pier.x - vila.x) * f + perpPier(off);
          const z = vila.z + (pier.z - vila.z) * f + perpPierB(off);
          if (x < 8 || z < 8 || x > lado - 8 || z > lado - 8) continue;
          if (prof(x, z) > 0 || !noComp(x, z) || incl(x, z) > 0.55) continue;
          if (edificios.some((e) => Math.hypot(e.x - x, e.z - z) < 14)) continue;
          if (torre && Math.hypot(torre.x - x, torre.z - z) < 12) continue;
          if (guardianes.some((g) => Math.hypot(g.x - x, g.z - z) < 9)) continue;
          if (naufragio && Math.hypot(naufragio.x - x, naufragio.z - z) < 11) continue;
          marcos.trunk = { x, z };
          break;
        }
      }
      function perpPier(o) { const dx = pier.x - vila.x, dz = pier.z - vila.z; const n = Math.hypot(dx, dz) || 1; return (-dz / n) * o; }
      function perpPierB(o) { const dx = pier.x - vila.x, dz = pier.z - vila.z; const n = Math.hypot(dx, dz) || 1; return (dx / n) * o; }
    }
  }

  // ═══════════════ RUAS + PRAÇA (máscara de pintura) ═══════════════
  const tinta = new Uint8Array(N * N); // 0 nada 1 rua 2 praça
  {
    const pinta = (x, z, raio, v) => {
      const i0 = clamp(Math.floor((x - raio) / ESC), 0, N - 1), i1 = clamp(Math.ceil((x + raio) / ESC), 0, N - 1);
      const j0 = clamp(Math.floor((z - raio) / ESC), 0, N - 1), j1 = clamp(Math.ceil((z + raio) / ESC), 0, N - 1);
      for (let j = j0; j <= j1; j++)
        for (let i = i0; i <= i1; i++) {
          const dd = Math.hypot(i * ESC - x, j * ESC - z);
          if (dd <= raio) tinta[j * N + i] = Math.max(tinta[j * N + i], v);
        }
    };
    if (vila) {
      pinta(vila.x, vila.z, 34, 2);                    // praça
      if (pier) {                                       // rua da praça p/ o píer
        const n = Math.ceil(Math.hypot(pier.x - vila.x, pier.z - vila.z) / ESC);
        for (let t = 0; t <= n; t++) {
          const x = vila.x + (pier.x - vila.x) * (t / n), z = vila.z + (pier.z - vila.z) * (t / n);
          pinta(x, z, 4.5, 1);
        }
      }
      if (naufragio) {                                  // rua p/ o naufrágio
        const n = Math.ceil(Math.hypot(naufragio.x - vila.x, naufragio.z - vila.z) / ESC);
        for (let t = 0; t <= n; t++) {
          const x = vila.x + (naufragio.x - vila.x) * (t / n), z = vila.z + (naufragio.z - vila.z) * (t / n);
          pinta(x, z, 3.4, 1);
        }
      }
      for (const g of guardianes) {                     // trilhas p/ os guardiões
        const n = Math.ceil(Math.hypot(g.x - vila.x, g.z - vila.z) / ESC);
        for (let t = 0; t <= n; t++) {
          const x = vila.x + (g.x - vila.x) * (t / n), z = vila.z + (g.z - vila.z) * (t / n);
          pinta(x, z, 2.6, 1);
        }
      }
    }
    if (marcos.trunk && vila) {                         // trilha p/ o toco
      const n = Math.ceil(Math.hypot(marcos.trunk.x - vila.x, marcos.trunk.z - vila.z) / ESC);
      for (let t = 0; t <= n; t++) {
        const x = vila.x + (marcos.trunk.x - vila.x) * (t / n), z = vila.z + (marcos.trunk.z - vila.z) * (t / n);
        pinta(x, z, 2.2, 1);
      }
    }
  }

  // ═══════════════ POSTES + CAIXOTES + BARRIS (vila) ═══════════════
  const postes = [], caixotes = [], barris = [];
  if (vila) {
    // postes ladeando a rua da praça p/ o píer
    if (pier) {
      const dx = pier.x - vila.x, dz = pier.z - vila.z;
      const n = Math.ceil(Math.hypot(dx, dz) / 16);
      for (let t = 1; t < n; t++) {
        const f = t / n;
        const bx = vila.x + dx * f, bz = vila.z + dz * f;
        const px = -dz / (Math.hypot(dx, dz) || 1), pz = dx / (Math.hypot(dx, dz) || 1);
        for (const s of [1, -1]) {
          const x = bx + px * 5.5 * s, z = bz + pz * 5.5 * s;
          if (prof(x, z) > 0 || !noComp(x, z)) continue;
          if (pier) {                              // longe do deck (5 m)
            const dx = pier.bx - pier.ax, dz = pier.bz - pier.az;
            const tt = clamp(((x - pier.ax) * dx + (z - pier.az) * dz) / (dx * dx + dz * dz), 0, 1);
            if (Math.hypot(x - (pier.ax + dx * tt), z - (pier.az + dz * tt)) < pier.larg / 2 + 5) continue;
          }
          if (postes.some((q) => Math.hypot(q.x - x, q.z - z) < 6)) continue;
          if (marcos.trunk && Math.hypot(x - marcos.trunk.x, z - marcos.trunk.z) < 6) continue;
          postes.push({ x, z });
        }
      }
    }
    // caixotes e barris espalhados p/ os edifícios
    for (const e of edificios) {
      if (rng() < 0.5) {
        const a = rng() * Math.PI * 2;
        const x = e.x + Math.cos(a) * (Math.hypot(e.w, e.d) / 2 + 3);
        const z = e.z + Math.sin(a) * (Math.hypot(e.w, e.d) / 2 + 3);
        if (prof(x, z) === 0 && noComp(x, z) && !postes.some((q) => Math.hypot(q.x - x, q.z - z) < 2)
          && !(marcos.trunk && Math.hypot(x - marcos.trunk.x, z - marcos.trunk.z) < 3.5)
          && !sobrePier(x, z))
          (rng() < 0.55 ? caixotes : barris).push({ x, z });
      }
    }
  }

  // ═══════════════ PROPS (Poisson-disk por categoria) ═══════════════
  function poisson(lado2, r, rng2) {
    const cell = r / Math.SQRT2;
    const gn = Math.ceil(lado2 / cell);
    const grid = new Int32Array(gn * gn).fill(-1);
    const pts = [];
    const ativa = [];
    const put = (p) => {
      const gi = Math.floor(p[0] / cell), gj = Math.floor(p[1] / cell);
      grid[gj * gn + gi] = pts.length;
      pts.push(p); ativa.push(pts.length - 1);
    };
    const ok = (x, z) => {
      if (x < 4 || x > lado2 - 4 || z < 4 || z > lado2 - 4) return false;
      const gi = Math.floor(x / cell), gj = Math.floor(z / cell);
      for (let j = Math.max(0, gj - 2); j <= Math.min(gn - 1, gj + 2); j++)
        for (let i = Math.max(0, gi - 2); i <= Math.min(gn - 1, gi + 2); i++) {
          const k = grid[j * gn + i];
          if (k >= 0 && Math.hypot(pts[k][0] - x, pts[k][1] - z) < r) return false;
        }
      return true;
    };
    put([rng2() * lado2, rng2() * lado2]);
    while (ativa.length) {
      const ai = Math.floor(rng2() * ativa.length);
      const base = pts[ativa[ai]];
      let novo = false;
      for (let t = 0; t < 24; t++) {
        const ang = rng2() * Math.PI * 2;
        const rr = r * (1 + rng2());
        const x = base[0] + Math.cos(ang) * rr, z = base[1] + Math.sin(ang) * rr;
        if (ok(x, z)) { put([x, z]); novo = true; break; }
      }
      if (!novo) ativa.splice(ai, 1);
    }
    return pts;
  }

  // zonas: pés dos POIs — prop não nasce dentro
  const zonas = [];
  for (const e of edificios) zonas.push([e.x, e.z, Math.hypot(e.w, e.d) / 2 + 2]);
  if (torre) zonas.push([torre.x, torre.z, 6]);
  for (const g of guardianes) zonas.push([g.x, g.z, 6]);
  if (marcos.trunk) zonas.push([marcos.trunk.x, marcos.trunk.z, 4]);
  for (const c of caixotes) zonas.push([c.x, c.z, 2]);
  for (const b of barris) zonas.push([b.x, b.z, 2]);
  for (const p of postes) zonas.push([p.x, p.z, 1.5]);
  if (naufragio) zonas.push([naufragio.x, naufragio.z, 9]);
  if (vila) zonas.push([vila.x, vila.z, 30]);
  const livre = (x, z) => {
    for (const [zx, zr0, zr] of zonas) if (Math.hypot(x - zx, z - zr0) < zr) return false;
    return true;
  };

  const [oF1, oF2] = offs(seed, 11);   // bosques
  const [oC1, oC2] = offs(seed, 12);   // clareiras
  const floresta = (x, z) => noise2(x * 0.01 + oF1, z * 0.01 + oF2);
  const clareira = (x, z) => noise2(x * 0.016 + oC1, z * 0.016 + oC2);

  const aceita = (x, z, y, b, pBase, extra = 0) => {
    if (alt(x, z) < 0.02 || !livre(x, z) || sobrePier(x, z)) return 0;   // nem em cima do deck
    if (b === 4) return 0; // nunca na água
    if (incl(x, z) > 0.55) return 0;                       // limite de inclinação
    const cl = clareira(x, z);                             // <0.3 = clareira
    const fo = floresta(x, z);                             // >0.6 = bosque
    let p = pBase * (cl < 0.3 ? 0.22 : 1) * (fo > 0.6 ? 1.9 : 1) + extra;
    return rng() < p ? 1 : 0;
  };

  const props = { arvores: [], pedras: [], arbustos: [], cogumelos: [], flores: [], juncos: [] };
  // árvores
  for (const [x, z] of poisson(lado, 9, rng)) {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    const b = bio[j * N + i], y = h[j * N + i];
    const dens = b === 1 ? 0.6 : b === 2 ? 0.2 : b === 3 ? 0.13 : b === 0 ? 0.04 : 0;
    if (aceita(x, z, y, b, dens)) props.arvores.push({ x, z, e: 0.8 + rng() * 0.6, r: rng() * Math.PI * 2 });
  }
  // pedras (ferro/ouro raros)
  for (const [x, z] of poisson(lado, 9, rng)) {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    const b = bio[j * N + i], y = h[j * N + i];
    const dens = b === 3 ? 0.3 : b === 0 ? 0.28 : b === 1 ? 0.08 : b === 2 ? 0.07 : 0;
    if (!aceita(x, z, y, b, dens)) continue;
    const s = rng();
    const tipo = s < 0.16 ? 'ferro' : s < 0.19 ? 'ouro' : 'pedra';
    props.pedras.push({ x, z, e: 0.8 + rng() * 0.8, r: rng() * Math.PI * 2, tipo });
  }
  // arbustos (fibra/fruta)
  for (const [x, z] of poisson(lado, 8, rng)) {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    const b = bio[j * N + i], y = h[j * N + i];
    const dens = b === 1 ? 0.15 : b === 2 ? 0.13 : b === 3 ? 0.11 : b === 0 ? 0.1 : 0;
    if (aceita(x, z, y, b, dens)) props.arbustos.push({ x, z, e: 0.8 + rng() * 0.5, r: rng() * Math.PI * 2 });
  }
  // cogumelos do sono (pântano + margens)
  for (const [x, z] of poisson(lado, 13, rng)) {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    const b = bio[j * N + i], y = h[j * N + i];
    let margem = false;
    for (let a = 0; a < 8 && !margem; a++) {
      const ang = (a / 8) * Math.PI * 2;
      const ii = clamp(Math.round((x + Math.cos(ang) * 7) / ESC), 0, N - 1);
      const jj = clamp(Math.round((z + Math.sin(ang) * 7) / ESC), 0, N - 1);
      if (bio[jj * N + ii] === 4) margem = true;
    }
    const dens = b === 2 ? 0.5 : margem && b === 1 ? 0.18 : 0;
    if (aceita(x, z, y, b, dens)) props.cogumelos.push({ x, z, e: 0.8 + rng() * 0.5, r: 0 });
  }
  // flores (decor)
  for (const [x, z] of poisson(lado, 7, rng)) {
    const i = clamp(Math.round(x / ESC), 0, N - 1), j = clamp(Math.round(z / ESC), 0, N - 1);
    const b = bio[j * N + i], y = h[j * N + i];
    const dens = b === 1 || b === 2 ? 0.16 : b === 3 ? 0.08 : 0.06;
    if (aceita(x, z, y, b, dens)) props.flores.push({ x, z, e: 0.6 + rng() * 0.7, r: rng() * Math.PI * 2 });
  }
  // juncos (beira d'água, lado de terra)
  for (const [x, z] of poisson(lado, 5, rng)) {
    const y = alt(x, z);
    if (y < 0 || y > 0.45) continue;
    if (!livre(x, z)) continue;
    if (rng() < 0.5) props.juncos.push({ x, z, e: 0.8 + rng() * 0.9, r: rng() * Math.PI * 2 });
  }

  // ═══════════════ COLISÕES (dados p/ render + bloqueado) — antes do spawn ═══════════════
  const colisoes = [];
  for (const p of props.arvores) colisoes.push({ x: p.x, z: p.z, r: 1.15 * p.e });
  for (const p of props.pedras) colisoes.push({ x: p.x, z: p.z, r: 1.2 * p.e });
  for (const e of edificios) colisoes.push({ x: e.x, z: e.z, w: e.w + 1, d: e.d + 1, rot: e.rot });
  for (const p of postes) colisoes.push({ x: p.x, z: p.z, r: 0.35 });
  for (const c of caixotes) colisoes.push({ x: c.x, z: c.z, r: 0.95 });
  for (const b of barris) colisoes.push({ x: b.x, z: b.z, r: 0.8 });
  if (torre) colisoes.push({ x: torre.x, z: torre.z, r: 2.6 });
  if (naufragio) colisoes.push({ x: naufragio.x, z: naufragio.z, r: 3.6 });
  for (const g of guardianes) colisoes.push({ x: g.x, z: g.z, r: 2.2 });

  // ═══════════════ SPAWN — DEPOIS dos recursos ═══════════════
  let spawn = null;
  {
    const temAgua = (x, z, r) => {
      for (let a = 0; a < 12; a++) {
        const ang = (a / 12) * Math.PI * 2;
        for (let d = 3; d <= r; d += 3)
          if (prof(x + Math.cos(ang) * d, z + Math.sin(ang) * d) > 0.15) return true;
      }
      return false;
    };
    const tem = (lista, x, z, r) => lista.some((q) => Math.hypot(q.x - x, q.z - z) < r);
    const R = 45;
    const cand = [];
    // mini-layout p/ usar bloqueado() ainda durante a geração
    const shim = { lado, h, nivelMar: NIVEL_MAR, colisoes, pois: { pier } };
    if (pier) {
      for (let a = 0; a < 48; a++) {
        const ang = (a / 48) * Math.PI * 2;
        for (const rr of [14, 24, 34, 42]) {
          const x = pier.x + Math.cos(ang) * rr, z = pier.z + Math.sin(ang) * rr;
          const y = alt(x, z);
          if (y < 0.6 || y > 2.6 || !noComp(x, z)) continue;
          if (bloqueado(shim, x, z, 0.7)) continue;   // livre de colisão e do deck
          cand.push({ x, z });
        }
      }
    }
    let melhor = null;
    for (const c of cand) {
      const okA = temAgua(c.x, c.z, R);
      const okM = tem(props.arvores, c.x, c.z, R);
      const okP = tem(props.pedras, c.x, c.z, R);
      const okF = tem(props.arbustos, c.x, c.z, R);
      const nota = (okA ? 1 : 0) + (okM ? 1 : 0) + (okP ? 1 : 0) + (okF ? 1 : 0);
      const pertoPier = pier ? Math.hypot(c.x - pier.x, c.z - pier.z) : 999;
      const score = nota * 10 - pertoPier * 0.1;
      if (nota === 4 && (!melhor || score > melhor.score)) melhor = { ...c, score };
    }
    if (!melhor && cand.length) melhor = { ...cand[0], score: 0 };
    spawn = melhor || (pier ? { x: pier.x + 6, z: pier.z + 6, score: 0 } : { x: lado / 2, z: lado / 2, score: 0 });
    // garante os4 recursos no raio: planta o que faltar (decisão do gerador)
    const plantar = (lista, colR, eMin) => {
      for (let a = 0; a < 64; a++) {
        const ang = (a / 64) * Math.PI * 2;
        for (let d = 18; d <= 42; d += 3) {
          const x = spawn.x + Math.cos(ang) * d, z = spawn.z + Math.sin(ang) * d;
          if (x < 6 || z < 6 || x > lado - 6 || z > lado - 6) continue;   // dentro do mapa
          const y = alt(x, z);
          if (y < 0.15 || incl(x, z) > 0.5 || !noComp(x, z) || !livre(x, z)) continue;
          let aguaPerto = false;
          for (let b = 0; b < 8; b++) {
            const bb = (b / 8) * Math.PI * 2;
            if (prof(x + Math.cos(bb) * 5, z + Math.sin(bb) * 5) > 0.2) { aguaPerto = true; break; }
          }
          if (aguaPerto && lista === props.arvores) continue;
          const e = eMin + rng() * 0.4;
          lista.push({ x, z, e, r: rng() * Math.PI * 2, ...(lista === props.pedras ? { tipo: 'pedra' } : {}) });
          if (colR) colisoes.push({ x, z, r: colR * e });
          return;
        }
      }
    };
    if (!tem(props.arvores, spawn.x, spawn.z, R)) plantar(props.arvores, 1.15, 0.9);
    if (!tem(props.pedras, spawn.x, spawn.z, R)) plantar(props.pedras, 1.2, 0.9);
    if (!tem(props.arbustos, spawn.x, spawn.z, R)) plantar(props.arbustos, 0, 0.85);
    // clareira do spawn: nada de colisão a <3,2 m (BFS e campismo)
    for (const nome of ['arvores', 'pedras', 'arbustos']) {
      const lista = props[nome];
      for (let i = lista.length - 1; i >= 0; i--) {
        if (Math.hypot(lista[i].x - spawn.x, lista[i].z - spawn.z) < 3.2) {
          const q = lista[i];
          lista.splice(i, 1);
          const ci = colisoes.findIndex((c) => c.x === q.x && c.z === q.z && c.r !== undefined);
          if (ci >= 0) colisoes.splice(ci, 1);
        }
      }
    }
    if (alt(spawn.x, spawn.z) < 0.05) { // garante terra
      for (let d = 2; d < 60 && alt(spawn.x, spawn.z) < 0.05; d += 2)
        for (let a = 0; a < 12; a++) {
          const ang = (a / 12) * Math.PI * 2;
          const x = spawn.x + Math.cos(ang) * d, z = spawn.z + Math.sin(ang) * d;
          if (alt(x, z) > 0.3 && noComp(x, z)) { spawn = { x, z, score: spawn.score }; break; }
        }
    }
  }

  // ═══════════════ CAMINHOS entre POIs (A* simples) ═══════════════
  const caminhos = [];
  {
    const passo = 4;                       // grade do A*
    const GN = Math.round(lado / passo);
    const idx = (i, j) => j * GN + i;
    const okPt = (x, z) => prof(x, z) <= LIM_RASO && noComp(x, z) && incl(x, z) <= 1.2;
    const livreCel = (i, j) => {
      if (i < 0 || j < 0 || i >= GN || j >= GN) return false;
      const x = i * passo, z = j * passo;
      // sub-amostras: passos estreitos entre águas caem FORA do centro da célula
      return okPt(x, z) || okPt(x + 2, z) || okPt(x, z + 2) || okPt(x + 2, z + 2)
        || okPt(x - 2, z - 2) || okPt(x + 2, z - 2) || okPt(x - 2, z + 2);
    };
    const aStar = (sx, sz, alvoX, alvoZ) => {
      if (!Number.isFinite(alvoX) || !Number.isFinite(alvoZ)) return null;
      const livrePerto = (ci, cj) => {
        if (livreCel(ci, cj)) return [ci, cj];
        let melhor = null, md = 1e9;
        for (let dj = -6; dj <= 6; dj++) for (let di = -6; di <= 6; di++) {
          const ni = ci + di, nj = cj + dj;
          if (livreCel(ni, nj) && di * di + dj * dj < md) { md = di * di + dj * dj; melhor = [ni, nj]; }
        }
        return melhor;
      };
      const s0 = livrePerto(clamp(Math.round(sx / passo), 0, GN - 1), clamp(Math.round(sz / passo), 0, GN - 1));
      if (!s0) return null;
      const si = s0[0], sj = s0[1];
      const t0 = livrePerto(clamp(Math.round(alvoX / passo), 0, GN - 1), clamp(Math.round(alvoZ / passo), 0, GN - 1));
      if (!t0) return null;
      const ti = t0[0], tj = t0[1];
      const aberto = new Map(); const fechado = new Set(); const vem = new Map();
      const chave = idx(si, sj);
      aberto.set(chave, { i: si, j: sj, g: 0, f: Math.hypot(ti - si, tj - sj) });
      while (aberto.size) {
        let atual = null, aK = -1;
        for (const [k, v] of aberto) if (!atual || v.f < atual.f) { atual = v; aK = k; }
        aberto.delete(aK); fechado.add(aK);
        if (atual.i === ti && atual.j === tj) {
          const pts = []; let k = aK;
          while (k !== undefined) { const i = k % GN, j = (k / GN) | 0; pts.push([i * passo, j * passo]); k = vem.get(k); }
          return pts.reverse();
        }
        for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]) {
          const ni = atual.i + di, nj = atual.j + dj;
          if (!livreCel(ni, nj)) continue;
          const nk = idx(ni, nj);
          if (fechado.has(nk)) continue;
          const custo = (di && dj ? 1.41 : 1) + (tinta[nk] === 1 ? -0.25 : 0); // rua = mais rápido
          const g = atual.g + custo;
          const ant = aberto.get(nk);
          if (!ant || g < ant.g) {
            aberto.set(nk, { i: ni, j: nj, g, f: g + Math.hypot(ti - ni, tj - nj) });
            vem.set(nk, aK);
          }
        }
      }
      return null;
    };
    const ligas = [];
    if (vila) {
      if (pier) ligas.push([vila, { x: pier.x, z: pier.z }, 'pier']);
      if (naufragio) ligas.push([vila, naufragio, 'naufragio']);
      for (const g of guardianes) ligas.push([vila, g, 'guardiao-' + g.bioma]);
      if (torre) ligas.push([vila, torre, 'torre']);
    }
    for (const [a, b, nome] of ligas) {
      const alvoX = b.x, alvoZ = b.z;
      const pts = aStar(a.x, a.z, alvoX, alvoZ);
      if (pts && pts.length > 1) caminhos.push({ de: nome, pts });
    }
  }

  const _ref = { lado, h, nivelMar: NIVEL_MAR, cel: ESC, colisoes, pois: { pier }, bio, comp, mainComp: main };
  const layoutRef = () => _ref;

  // ═══════════════ CAIXA SUBMERSA — validada com o BFS real do spawn ═══════════════
  {
    const passo2 = 2, GN2 = Math.round(lado / passo2);
    const livre2 = (i, j) => {
      if (i < 0 || j < 0 || i >= GN2 || j >= GN2) return false;
      const x = i * passo2, z = j * passo2;
      if (noPier(layoutRef(), x, z)) return true;
      if (prof(x, z) > LIM_RASO) return false;
      if (bloqueado(layoutRef(), x, z, 0.35)) return false;
      return true;
    };
    // BFS do spawn (mesmas regras do teste)
    let si = clamp(Math.round(spawn.x / passo2), 0, GN2 - 1);
    let sj = clamp(Math.round(spawn.z / passo2), 0, GN2 - 1);
    const visto = new Uint8Array(GN2 * GN2);
    const fila0 = [sj * GN2 + si];
    visto[sj * GN2 + si] = 1;
    while (fila0.length) {
      const k = fila0.pop();
      const i = k % GN2, j = (k / GN2) | 0;
      for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
        const ni = i + di, nj = j + dj;
        if (ni < 0 || nj < 0 || ni >= GN2 || nj >= GN2) continue;
        const nk = nj * GN2 + ni;
        if (!visto[nk] && livre2(ni, nj)) { visto[nk] = 1; fila0.push(nk); }
      }
    }
    const pertoVisto = (x, z, r) => {
      const ci = clamp(Math.round(x / passo2), 0, GN2 - 1);
      const cj = clamp(Math.round(z / passo2), 0, GN2 - 1);
      const raio = Math.ceil(r / passo2);
      for (let dj = -raio; dj <= raio; dj++)
        for (let di = -raio; di <= raio; di++) {
          const ni = ci + di, nj = cj + dj;
          if (ni < 0 || nj < 0 || ni >= GN2 || nj >= GN2) continue;
          if (visto[nj * GN2 + ni]) return true;
        }
      return false;
    };
    // candidatos
    if (pier) {
      const vadeiaAteTerra = (x, z) => {
        for (let a = 0; a < 16; a++) {
          const ang = (a / 16) * Math.PI * 2;
          let bom = true;
          for (let d = 1; d <= 13; d += 1) {
            const qx = x + Math.cos(ang) * d, qz = z + Math.sin(ang) * d;
            if (qx < 4 || qz < 4 || qx > lado - 4 || qz > lado - 4) { bom = false; break; }
            const pq = prof(qx, qz);
            if (pq === 0) return d;                       // chegou na terra
            if (pq > LIM_RASO) { bom = false; break; }    // poça isolada
          }
        }
        return null;
      };
      let melhor = null, melhorD = 99;
      for (let j = 3; j < N - 3; j += 2) {
        for (let i = 3; i < N - 3; i += 2) {
          const x = i * ESC, z = j * ESC;
          const p = prof(x, z);
          if (p < 0.12 || p > 0.45) continue;              // raso de verdade
          const dPier = Math.hypot(x - pier.x, z - pier.z);
          if (dPier > 160 || dPier < 30) continue;
          const dTerra = vadeiaAteTerra(x, z);
          if (!dTerra || dTerra > 13) continue;
          const score = -Math.abs(dPier - 70) - dTerra * 2;
          if (!melhor || score > melhor.score) { melhor = { x, z, score }; melhorD = dTerra; }
        }
      }
      if (melhor) marcos.crate = { x: melhor.x, z: melhor.z, aguaX: melhor.x, aguaZ: melhor.z };
    }
    if (pier) {
      let melhor = null;
      for (let j = 3; j < N - 3; j += 2) {
        for (let i = 3; i < N - 3; i += 2) {
          const x = i * ESC, z = j * ESC;
          const p = prof(x, z);
          if (p < 0.12 || p > 0.45) continue;
          const dPier = Math.hypot(x - pier.x, z - pier.z);
          if (dPier > 160 || dPier < 30) continue;
          if (!pertoVisto(x, z, 7)) continue;              // alcança a pé (vadeio)
          const score = -Math.abs(dPier - 70);
          if (!melhor || score > melhor.score) melhor = { x, z, score };
        }
      }
      if (melhor) marcos.crate = { x: melhor.x, z: melhor.z, aguaX: melhor.x, aguaZ: melhor.z };
    }
  }

  // ═══════════════ STATS + HASH ═══════════════
  let colinaMain = 0;
  for (let idx2 = 0; idx2 < bio.length; idx2++) if (bio[idx2] === 3 && comp[idx2] === main) colinaMain++;
  statsRef.colinaMain = colinaMain;

  const layout = {
    versao: WG_VERSAO, seed, lado, cel: ESC, nivelMar: NIVEL_MAR,
    h, bio, comp, mainComp: main, tinta,
    pois: { pier, vila, torre, naufragio, guardianes },
    caminhos, spawn: { x: spawn.x, z: spawn.z }, marcos,
    edificios, postes, caixotes, barris, props, colisoes,
    stats: {
      ...statsRef,
      arvores: props.arvores.length, pedras: props.pedras.length,
      arbustos: props.arbustos.length, cogumelos: props.cogumelos.length,
      flores: props.flores.length, juncos: props.juncos.length,
      edificios: edificios.length, guardianes: guardianes.length,
      caminhos: caminhos.length,
    },
  };
  return layout;
}

// debug: A* puro sobre um layout (mesma grade do gerador)
export function aStar(l, sx, sz, alvoX, alvoZ) {
  const passo = 4, GN = Math.round(l.lado / passo);
  const idx = (i, j) => j * GN + i;
  const NN = Math.round(l.lado / l.cel) + 1;
  const okPt = (x, z) => profundidade(l, x, z) <= LIM_RASO
    && l.comp[clampi(Math.round(z / l.cel), 0, NN - 1) * NN + clampi(Math.round(x / l.cel), 0, NN - 1)] === l.mainComp
    && inclinacao(l, x, z) <= 1.2;
  const livreCel = (i, j) => {
    if (i < 0 || j < 0 || i >= GN || j >= GN) return false;
    const x = i * passo, z = j * passo;
    return okPt(x, z) || okPt(x + 2, z) || okPt(x, z + 2) || okPt(x + 2, z + 2)
      || okPt(x - 2, z - 2) || okPt(x + 2, z - 2) || okPt(x - 2, z + 2);
  };
  if (!Number.isFinite(alvoX) || !Number.isFinite(alvoZ)) return null;
  const livrePerto = (ci, cj) => {
    if (livreCel(ci, cj)) return [ci, cj];
    let melhor = null, md = 1e9;
    for (let dj = -6; dj <= 6; dj++) for (let di = -6; di <= 6; di++) {
      const ni = ci + di, nj = cj + dj;
      if (livreCel(ni, nj) && di * di + dj * dj < md) { md = di * di + dj * dj; melhor = [ni, nj]; }
    }
    return melhor;
  };
  const s0 = livrePerto(clamp(Math.round(sx / passo), 0, GN - 1), clamp(Math.round(sz / passo), 0, GN - 1));
  if (!s0) return null;
  const si = s0[0], sj = s0[1];
  const t0 = livrePerto(clamp(Math.round(alvoX / passo), 0, GN - 1), clamp(Math.round(alvoZ / passo), 0, GN - 1));
  if (!t0) return null;
  const ti = t0[0], tj = t0[1];
  const aberto = new Map(); const fechado = new Set(); const vem = new Map();
  aberto.set(idx(si, sj), { i: si, j: sj, g: 0, f: Math.hypot(ti - si, tj - sj) });
  while (aberto.size) {
    let atual = null, aK = -1;
    for (const [k, v] of aberto) if (!atual || v.f < atual.f) { atual = v; aK = k; }
    aberto.delete(aK); fechado.add(aK);
    if (atual.i === ti && atual.j === tj) {
      const pts = []; let k = aK;
      while (k !== undefined) { const i = k % GN, j = (k / GN) | 0; pts.push([i * passo, j * passo]); k = vem.get(k); }
      return pts.reverse();
    }
    for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]) {
      const ni = atual.i + di, nj = atual.j + dj;
      if (!livreCel(ni, nj)) continue;
      const nk = idx(ni, nj);
      if (fechado.has(nk)) continue;
      const g = atual.g + (di && dj ? 1.41 : 1);
      const ant = aberto.get(nk);
      if (!ant || g < ant.g) {
        aberto.set(nk, { i: ni, j: nj, g, f: g + Math.hypot(ti - ni, tj - nj) });
        vem.set(nk, aK);
      }
    }
  }
  return null;
}

// ═══════════════ LEITURA (API p/ render + jogo) ═══════════════
export function alturaEm(l, x, z) {
  const { h, cel, lado } = l;
  const N = Math.round(lado / cel) + 1;
  const fi = x / cel, fj = z / cel;
  if (fi < 0 || fj < 0 || fi >= N - 1 || fj >= N - 1) return -12; // fora = fundo
  const i = Math.floor(fi), j = Math.floor(fj);
  const tx = fi - i, tz = fj - j;
  const a = h[j * N + i], b = h[j * N + i + 1], c = h[(j + 1) * N + i], d = h[(j + 1) * N + i + 1];
  return a + (b - a) * tx + (c - a) * tz + (a - b - c + d) * tx * tz;
}
export function profundidade(l, x, z) { return Math.max(0, l.nivelMar - alturaEm(l, x, z)); }
export function biomaEm(l, x, z) {
  const N = Math.round(l.lado / l.cel) + 1;
  const i = clamp(Math.round(x / l.cel), 0, N - 1);
  const j = clamp(Math.round(z / l.cel), 0, N - 1);
  return BIOMAS[l.bio[j * N + i]] ?? 'fundo';
}
export function inclinacao(l, x, z) {
  const c = l.cel;
  return Math.max(
    Math.abs(alturaEm(l, x + c, z) - alturaEm(l, x - c, z)) / (2 * c),
    Math.abs(alturaEm(l, x, z + c) - alturaEm(l, x, z - c)) / (2 * c));
}
// píer: dentro do retângulo do deck
export function noPier(l, x, z) {
  const p = l.pois.pier;
  if (!p) return false;
  const dx = p.bx - p.ax, dz = p.bz - p.az;
  const len2 = dx * dx + dz * dz;
  const t = clamp(((x - p.ax) * dx + (z - p.az) * dz) / len2, 0, 1);
  const cx = p.ax + dx * t, cz = p.az + dz * t;
  return Math.hypot(x - cx, z - cz) <= p.larg / 2 + 0.4;
}
// só o terreno: borda · píer (passarela) · água funda
export function bloqueadoTerreno(l, x, z, r = 0.5) {
  const m = 5 + r;
  if (x < m || x > l.lado - m || z < m || z > l.lado - m) return true;
  if (noPier(l, x, z)) return false;          // deck é passarela sobre o mar
  if (profundidade(l, x, z) > LIM_RASO) return true;  // água funda = barreira natural
  return false;
}

// só as estáticas (árvores/pedras/estruturas) — compartilhado
function colideEstaticas(l, x, z, r) {
  for (const c of l.colisoes) {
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
}

// colisão pura (terreno + estáticas) — é o que os testes usam
export function bloqueado(l, x, z, r = 0.5) {
  if (bloqueadoTerreno(l, x, z, r)) return true;
  return colideEstaticas(l, x, z, r);
}

// ═══════════ CONSTRUÇÕES: terreno nivelado ═══════════
// Aplanar os nós do heightfield até a altura y.
// · núcleo: d ≤ raio → y (base de construção, exata);
// · saia:   raio < d ≤ raioSaida → mistura y↔terreno original (sem degrau);
// · nucleos: [{x,z,r}] já aplanados por OUTRAS construções — nunca sobrescritos.
export function aplanar(l, x, z, raio, y, raioSaida = 0, nucleos = null) {
  const { h, cel, lado } = l;
  const N = Math.round(lado / cel) + 1;
  const rMax = Math.max(raio, raioSaida);
  const i0 = Math.max(0, Math.floor((x - rMax) / cel));
  const i1 = Math.min(N - 1, Math.ceil((x + rMax) / cel));
  const j0 = Math.max(0, Math.floor((z - rMax) / cel));
  const j1 = Math.min(N - 1, Math.ceil((z + rMax) / cel));
  let n = 0;
  for (let j = j0; j <= j1; j++) {
    for (let i = i0; i <= i1; i++) {
      const gx = i * cel, gz = j * cel;
      const dx = gx - x, dz = gz - z;
      const d2 = dx * dx + dz * dz;
      if (d2 > rMax * rMax) continue;
      if (nucleos) {
        let protegido = false;
        for (const c of nucleos) {
          const px = gx - c.x, pz = gz - c.z;
          if (px * px + pz * pz <= c.r * c.r) { protegido = true; break; }
        }
        if (protegido) continue;
      }
      const k = j * N + i;
      if (d2 <= raio * raio) {
        h[k] = y;
      } else {
        const d = Math.sqrt(d2);
        let t = (d - raio) / (raioSaida - raio);
        t = t < 0 ? 0 : t > 1 ? 1 : t;
        t = t * t * (3 - 2 * t);                 // smoothstep: sem degrau visível
        h[k] = y + (h[k] - y) * t;
      }
      n++;
    }
  }
  return n;
}

// ponto andável mais próximo: terra seca, longe do píer e dos obstáculos.
// Nunca na água; se nada em rMax der certo, devolve o spawn (sempre andável).
export function pontoAndavel(l, x, z, rMax = 90) {
  const ok = (px, pz) => {
    if (px < 6 || pz < 6 || px > l.lado - 6 || pz > l.lado - 6) return false;
    if (noPier(l, px, pz)) return false;
    if (alturaEm(l, px, pz) < 0.1) return false;          // seco de verdade
    if (bloqueadoTerreno(l, px, pz, 0.6)) return false;
    if (colideEstaticas(l, px, pz, 0.6)) return false;
    return true;
  };
  if (ok(x, z)) return { x, z };
  for (let r = 2; r <= rMax; r += 2) {
    const n = Math.max(12, Math.round(r * 1.7));
    const off = r * 0.37;                                  // desfase p/ cobrir os anéis
    for (let k = 0; k < n; k++) {
      const a = (k / n) * Math.PI * 2 + off;
      const px = x + Math.cos(a) * r, pz = z + Math.sin(a) * r;
      if (ok(px, pz)) return { x: px, z: pz };
    }
  }
  return { x: l.spawn.x, z: l.spawn.z };
}

// pode beber em pé? (água rasa ou deck p/ água limpa)
export function podeBeber(l, x, z) {
  const p = profundidade(l, x, z);
  if (noPier(l, x, z)) return { tipo: 'pier', nome: 'Água de baixo do píer' };
  if (p > LIM_RASO && p < 6) return { tipo: 'lago', nome: 'Água do lago' };
  return null;
}
// hash estável p/ determinismo nos testes
export function hashLayout(l) {
  let h1 = 0x811c9dc5;
  const mix = (v) => {
    const s = String(v);
    for (let i = 0; i < s.length; i++) { h1 ^= s.charCodeAt(i); h1 = Math.imul(h1, 0x01000193) >>> 0; }
  };
  mix(l.versao); mix(l.seed); mix(l.lado);
  const passo = 7;
  for (let j = 0; j * passo < l.h.length; j++) mix(l.h[j * passo].toFixed(3));
  for (let j = 0; j < l.bio.length; j += 13) mix(l.bio[j]);
  mix(l.spawn.x.toFixed(2)); mix(l.spawn.z.toFixed(2));
  mix(l.pois.pier ? `${l.pois.pier.ax.toFixed(1)},${l.pois.pier.bz.toFixed(1)}` : 'np');
  mix(l.caminhos.length);
  return (h1 >>> 0).toString(16).padStart(8, '0');
}
