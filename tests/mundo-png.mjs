// ═══════════════════════════════════════════════════════
// MAPA TOP-DOWN do mundo gerado — puro node (sem browser).
// Gera tests/worldgen/mapa-seed-<seed>.png p/ conferência visual.
// Uso: node tests/mundo-png.mjs [seed …]
// ═══════════════════════════════════════════════════════
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { PNG } from 'pngjs';
import { gerarLayout, biomaEm, alturaEm } from '../www/js/world/gerador.js';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const OUT = path.join(ROOT, 'worldgen');
fs.mkdirSync(OUT, { recursive: true });

const seeds = process.argv.slice(2).map(Number);
const lista = seeds.length ? seeds : [12345, 7, 999];

const CORES = {
  fundo: [38, 74, 96],
  praia: [217, 201, 160],
  mata: [95, 127, 74],
  pantano: [93, 122, 82],
  colina: [138, 143, 107],
};
const esc = (y) => Math.max(0, Math.min(1, (y + 6) / 34));

for (const seed of lista) {
  const t0 = Date.now();
  const l = gerarLayout(seed);
  const lado = l.lado;
  const PX = Math.min(640, lado);            // 1 px ≈ 1–2 m
  const k = lado / PX;
  const png = new PNG({ width: PX, height: PX });

  for (let j = 0; j < PX; j++) {
    for (let i = 0; i < PX; i++) {
      const x = i * k, z = j * k;
      const b = biomaEm(l, x, z);
      const y = alturaEm(l, x, z);
      let [r, g, bl] = CORES[b] ?? CORES.fundo;
      if (y > 0) {                              // sombreamento por relevo
        const s = 0.72 + esc(y) * 0.55;
        r = Math.min(255, r * s); g = Math.min(255, g * s); bl = Math.min(255, bl * s);
      } else {
        const d = Math.min(1, -y / 10);         // fundo mais escuro com a profundidade
        r = 38 - d * 18; g = 74 - d * 34; bl = 96 - d * 34;
      }
      const idx = (j * PX + i) << 2;
      png.data[idx] = r; png.data[idx + 1] = g; png.data[idx + 2] = bl; png.data[idx + 3] = 255;
    }
  }

  const pinta = (x, z, raio, cor) => {
    const ci = Math.round(x / k), cj = Math.round(z / k), rr = Math.max(1, Math.round(raio / k));
    for (let dj = -rr; dj <= rr; dj++) for (let di = -rr; di <= rr; di++) {
      const i = ci + di, j = cj + dj;
      if (i < 0 || j < 0 || i >= PX || j >= PX || di * di + dj * dj > rr * rr) continue;
      const idx = (j * PX + i) << 2;
      png.data[idx] = cor[0]; png.data[idx + 1] = cor[1]; png.data[idx + 2] = cor[2];
    }
  };

  // caminhos
  for (const c of l.caminhos)
    for (const [x, z] of c.pts) pinta(x, z, 3, [235, 226, 200]);
  // píer
  const p = l.pois.pier;
  if (p) for (let t = 0; t <= 1; t += 0.02) pinta(p.ax + (p.bx - p.ax) * t, p.az + (p.bz - p.az) * t, 4, [255, 240, 120]);
  // vila + torre
  if (l.pois.vila) pinta(l.pois.vila.x, l.pois.vila.z, 8, [255, 120, 90]);
  if (l.pois.torre) pinta(l.pois.torre.x, l.pois.torre.z, 5, [255, 170, 90]);
  if (l.pois.naufragio) pinta(l.pois.naufragio.x, l.pois.naufragio.z, 6, [220, 90, 60]);
  // guardiões (1 por bioma)
  for (const g of l.pois.guardianes) pinta(g.x, g.z, 5, [140, 220, 255]);
  // spawn
  pinta(l.spawn.x, l.spawn.z, 4, [255, 255, 255]);
  // marcos
  if (l.marcos.trunk) pinta(l.marcos.trunk.x, l.marcos.trunk.z, 4, [160, 110, 60]);
  if (l.marcos.crate) pinta(l.marcos.crate.x, l.marcos.crate.z, 4, [90, 240, 220]);

  const out = path.join(OUT, `mapa-seed-${seed}.png`);
  png.pack().pipe(fs.createWriteStream(out)).on('finish', () => {
    console.log(`✓ ${path.relative(ROOT, out)}  (${Date.now() - t0}ms)`);
  });
}
