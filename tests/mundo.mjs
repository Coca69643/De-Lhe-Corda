// ═══════════════════════════════════════════════════════
// TESTE DO MUNDO — Chromium headless (@sparticuz/chromium, sem download).
//
// 1) ESTÁTICO: nenhuma coordenada do mapa antigo (172 · -86 · 82 · -124)
//    fora de world/gerador.js.
// 2) POR SEED (1 · 42 · 12345), em jogo real:
//    · raio vertical contra as MALHAS DE TERRENO em spawn, respawn,
//      píer, vila, torre e 200 pontos andáveis → |y do raio − alturaEm| ≤ 0,3 m;
//    · morrer sem cabana → renasce pisando em chão seco (nunca na água);
//    · cantos de cada construção (3 colocadas + edifícios da vila)
//      a ≤ 0,3 m da base;
// 3) SCREENSHOTS 800×360 (spawn · vila · píer) por seed
//    em tests/screenshots/mundo-s<seed>-<ponto>.png
// ═══════════════════════════════════════════════════════
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { spawn, execSync } from 'node:child_process';
import { pipeline } from 'node:stream/promises';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHOTS = path.join(ROOT, 'tests', 'screenshots');
const PORT = 8097;
const SEEDS = [1, 42, 12345];

const erros = [];
const ok = (cond, msg) => { if (!cond) erros.push(msg); };

// ── 1) ESTÁTICO: literais do mapa antigo fora do gerador ──
{
  const alvos = [
    ['172', /(?<![\w.#])-?172(?![\w.])/],
    ['-86', /(?<![\w.#])-86(?![\w.])/],
    ['82', /(?<![\w.#])-?82(?![\w.])/],
    ['-124', /(?<![\w.#])-?124(?![\w.])/],
  ];
  const varrer = (dir) => {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const p = path.join(dir, e.name);
      if (e.isDirectory()) { varrer(p); continue; }
      if (!e.name.endsWith('.js')) continue;
      if (path.resolve(p) === path.resolve(ROOT, 'www/js/world/gerador.js')) continue;
      const linhas = fs.readFileSync(p, 'utf8').split('\n');
      linhas.forEach((ln, i) => {
        for (const [nome, re] of alvos) {
          if (re.test(ln)) {
            const rel = path.relative(ROOT, p).replace(/\\/g, '/');
            erros.push(`literal ${nome} do mapa antigo em ${rel}:${i + 1} → ${ln.trim().slice(0, 80)}`);
          }
        }
      });
    }
  };
  varrer(path.join(ROOT, 'www', 'js'));
}

// ── binário do Chromium (vem no npm) + libs NSS/NSPR (al2023) ──
async function prepararChromium() {
  const spart = require('@sparticuz/chromium').default;
  const libDir = '/tmp/al2023/lib';
  if (!fs.existsSync(path.join(libDir, 'libnss3.so'))) {
    const br = path.join(ROOT, 'node_modules', '@sparticuz', 'chromium', 'bin', 'al2023.tar.br');
    const tar = '/tmp/al2023.tar';
    await pipeline(fs.createReadStream(br), zlib.createBrotliDecompress(), fs.createWriteStream(tar));
    fs.mkdirSync('/tmp/al2023', { recursive: true });
    execSync(`tar -xf ${tar} -C /tmp/al2023`, { stdio: 'ignore' });
  }
  process.env.LD_LIBRARY_PATH = libDir + (process.env.LD_LIBRARY_PATH ? ':' + process.env.LD_LIBRARY_PATH : '');
  const exe = await spart.executablePath();
  return { spart, exe };
}

async function servidor() {
  const proc = spawn('python3', ['-m', 'http.server', String(PORT), '-d', 'www'], { cwd: ROOT, stdio: 'ignore' });
  for (let i = 0; i < 60; i++) {
    try { await fetch(`http://127.0.0.1:${PORT}/`); return proc; } catch { await new Promise(r => setTimeout(r, 250)); }
  }
  proc.kill();
  throw new Error('servidor não subiu');
}

// ── medições DENTRO da página ──
const TESTE = `(async () => {
  const { World, Jogador, Jogo, THREE } = window.__mundo;
  const falhas = [];
  const L = World.layout;
  const alt = (x, z) => World.alturaEm(x, z);

  // força LOD0: medição na malha de fidelidade cheia (2,7 m)
  for (const ch of World._chunks) {
    if (ch.lod !== 0 || ch.mesh.geometry.attributes.position.count < 1000) {
      ch.mesh.geometry.dispose();
      ch.mesh.geometry = World._chunkGeo(ch.i, ch.j, World.SEG0);
      ch.lod = 0;
    }
  }
  const meshes = World._chunks.map(c => c.mesh);
  const ray = new THREE.Raycaster();
  const baixo = new THREE.Vector3(0, -1, 0);
  const medir = (nome, x, z) => {
    ray.set(new THREE.Vector3(x, 500, z), baixo);
    const hits = ray.intersectObjects(meshes, false);
    if (!hits.length) { falhas.push(nome + ': sem malha de terreno em (' + x.toFixed(1) + ', ' + z.toFixed(1) + ')'); return; }
    const dy = Math.abs(hits[0].point.y - alt(x, z));
    if (dy > 0.3) falhas.push(nome + ': |raio−alturaEm| = ' + dy.toFixed(2) + ' m em (' + x.toFixed(1) + ', ' + z.toFixed(1) + ')');
  };

  // pontos-fixos do layout
  medir('spawn', L.spawn.x, L.spawn.z);
  if (L.pois.vila) medir('vila', L.pois.vila.x, L.pois.vila.z);
  if (L.pois.torre) medir('torre', L.pois.torre.x, L.pois.torre.z);
  if (L.pois.pier) {
    const p = L.pois.pier;
    medir('píer', (p.ax + p.bx) / 2, (p.az + p.bz) / 2);
  }

  // 200 pontos andáveis (grade determinística)
  const pts = [];
  for (let z = 12; z < L.lado - 12; z += 11)
    for (let x = 12; x < L.lado - 12; x += 11)
      if (!World.bloqueado(x, z, 0.6) && !World.noPier(x, z) && alt(x, z) >= 0.1) pts.push([x, z]);
  const passo = Math.max(1, Math.floor(pts.length / 200));
  const amostra = pts.filter((_, i) => i % passo === 0).slice(0, 200);
  if (amostra.length < 200) falhas.push('só ' + amostra.length + ' pontos andáveis na grade (esperado ≥ 200)');
  amostra.forEach(([x, z], i) => medir('andável#' + i, x, z));

  // morrer sem cabana → pisar em chão seco
  Jogo.respawn = null;
  Jogo.recomecar();
  const rx = Jogador.x, rz = Jogador.z;
  const ra = alt(rx, rz);
  if (ra < 0.1) falhas.push('respawn na água (alt=' + ra.toFixed(2) + ') em (' + rx.toFixed(1) + ', ' + rz.toFixed(1) + ')');
  medir('respawn', rx, rz);

  // construções colocadas: cantos ≤ 0,3 m da base
  for (const id of ['fogueira', 'bancada', 'cabana']) {
    let est = null;
    acha: for (let r = 6; r <= 130 && !est; r += 3) {
      for (let k = 0; k < 32 && !est; k++) {
        const a = (k / 32) * Math.PI * 2 + r * 0.13;
        const x = L.spawn.x + Math.cos(a) * r, z = L.spawn.z + Math.sin(a) * r;
        Jogo.place = { rec: { id, custo: [] } };
        if (Jogo.confirmarPlace(x, z, 0)) est = Jogo.estruturas[Jogo.estruturas.length - 1];
      }
    }
    if (!est) { falhas.push('construção ' + id + ': nenhum sítio aceito perto do spawn'); continue; }
    const base = est.grupo.position.y;
    for (let k = 0; k < 16; k++) {
      const a = (k / 16) * Math.PI * 2;
      const cx = est.grupo.position.x + Math.cos(a) * est.raioCol;
      const cz = est.grupo.position.z + Math.sin(a) * est.raioCol;
      const d = Math.abs(alt(cx, cz) - base);
      if (d > 0.3) { falhas.push(id + ': canto a ' + d.toFixed(2) + ' m da base'); break; }
    }
  }

  // edifícios gerados: cantos do perímetro a ≤ 0,3 m da base
  for (let i = 0; i < L.edificios.length; i++) {
    const e = L.edificios[i];
    const base = alt(e.x, e.z);
    const raio = Math.hypot(e.w, e.d) / 2;
    for (let k = 0; k < 16; k++) {
      const a = (k / 16) * Math.PI * 2;
      const d = Math.abs(alt(e.x + Math.cos(a) * raio, e.z + Math.sin(a) * raio) - base);
      if (d > 0.3) { falhas.push('edifício#' + i + ': canto a ' + d.toFixed(2) + ' m da base'); break; }
    }
  }

  return { falhas, andaveis: amostra.length, edificios: L.edificios.length };
})()`;

const TIRAR = (ponto) => {
  const { World, Jogador } = window.__mundo;
  const L = World.layout;
  const p = ponto === 'spawn' ? { x: L.spawn.x, z: L.spawn.z }
    : ponto === 'vila' ? { x: L.pois.vila.x, z: L.pois.vila.z }
    : { x: (L.pois.pier.ax + L.pois.pier.bx) / 2, z: (L.pois.pier.az + L.pois.pier.bz) / 2 };
  Jogador.x = p.x; Jogador.z = p.z;
  Jogador.y = World.deckY(p.x, p.z);
  Jogador.grupo.position.set(p.x, Jogador.y, p.z);
  Jogador.grupo.userData.baseY = Jogador.y;
  if (ponto === 'píer') {
    const dx = L.pois.pier.bx - L.pois.pier.ax, dz = L.pois.pier.bz - L.pois.pier.az;
    const n = Math.hypot(dx, dz) || 1;
    Jogador.x = L.pois.pier.ax + (dx / n) * 4;
    Jogador.z = L.pois.pier.az + (dz / n) * 4;
    Jogador.y = World.deckY(Jogador.x, Jogador.z);
    Jogador.grupo.position.set(Jogador.x, Jogador.y, Jogador.z);
    Jogador.grupo.userData.baseY = Jogador.y;
    Jogador.yaw = Math.atan2(-dx, -dz);
    Jogador.pitch = 0.4; Jogador.dist = 14;
  } else if (ponto === 'vila') {
    // mira no 1º prédio vindo do leste (a câmera fica sobre o piso plano da
    // vila; do sul/centro a colina do entorno tapa a vista)
    const alvoE = L.edificios[0];
    Jogador.x = alvoE.x + 18; Jogador.z = alvoE.z + 18;
    Jogador.y = World.deckY(Jogador.x, Jogador.z);
    Jogador.grupo.position.set(Jogador.x, Jogador.y, Jogador.z);
    Jogador.grupo.userData.baseY = Jogador.y;
    Jogador.yaw = Math.atan2(-(alvoE.x - Jogador.x), -(alvoE.z - Jogador.z));
    Jogador.pitch = 0.25; Jogador.dist = 24;
  } else {
    const pi = L.pois.pier;
    Jogador.yaw = Math.atan2(-(pi.x - Jogador.x), -(pi.z - Jogador.z));
    Jogador.pitch = 0.35; Jogador.dist = 13;
  }
  Jogador._camPos = null;
};

const run = async () => {
  fs.mkdirSync(SHOTS, { recursive: true });
  const { spart, exe } = await prepararChromium();
  const srv = await servidor();
  const browser = await chromium.launch({
    executablePath: exe,
    headless: true,
    args: [...(spart.args || []), '--enable-unsafe-swiftshader', '--no-sandbox',
      '--disable-gpu-sandbox', '--autoplay-policy=no-user-gesture-required'],
  });

  try {
    for (const seed of SEEDS) {
      const ctx = await browser.newContext({ viewport: { width: 800, height: 360 }, deviceScaleFactor: 1 });
      const page = await ctx.newPage();
      page.on('pageerror', (e) => erros.push(`seed ${seed}: pageerror → ${String(e.message).split('\n')[0]}`));
      await page.goto(`http://127.0.0.1:${PORT}/`, { waitUntil: 'domcontentloaded' });
      await page.waitForSelector('#tela-menu:not(.oculta)', { timeout: 30000 });

      // seed determinístico: congela Date.now/Math.random SÓ durante o novoJogo
      await page.evaluate((s) => {
        const app = window.App;
        const orig = app.novoJogo.bind(app);
        app.novoJogo = () => {
          const _n = Date.now, _r = Math.random;
          Date.now = () => s; Math.random = () => 0;
          try { orig(); } finally { Date.now = _n; Math.random = _r; }
        };
      }, seed);
      await page.click('#btn-novo');
      await page.waitForFunction((s) => {
        const m = window.__mundo;
        return m && m.App.estado === 'jogo' && m.World.layout && m.World.layout.seed === s;
      }, seed, { timeout: 60000 });

      // missão adiantada p/ não poluir as fotos com aviso
      await page.evaluate(() => { window.__mundo.Jogo.missao.etapa = Math.max(window.__mundo.Jogo.missao.etapa, 1); });

      const rep = await page.evaluate(TESTE);
      for (const f of rep.falhas) erros.push(`seed ${seed}: ${f}`);
      console.log(`  seed ${seed}: ${rep.andaveis} pontos andáveis · ${rep.edificios} edifícios · ${rep.falhas.length} falha(s)`);

      // screenshots 800×360: spawn · vila · píer
      for (const ponto of ['spawn', 'vila', 'píer']) {
        await page.evaluate(TIRAR, ponto);
        await page.waitForTimeout(1100);
        const arquivo = `mundo-s${seed}-${ponto}.png`;
        await page.screenshot({ path: path.join(SHOTS, arquivo) });
        console.log(`    ✓ ${arquivo}`);
      }
      await ctx.close();
    }
  } finally {
    await browser.close().catch(() => {});
    srv.kill();
  }

  if (erros.length) {
    console.log('\nFALHAS DO MUNDO:');
    for (const e of erros) console.log('  ✗ ' + e);
    console.log(`RESULTADO: mundo FRÁGIL — ${erros.length} falha(s) ✗`);
    process.exit(1);
  }
  console.log(`RESULTADO: mundo íntegro ✓ (3 seeds · raios, respawn, construções e estático · screenshots em tests/screenshots/)`);
};

run().catch((e) => { console.error(e); process.exit(1); });
