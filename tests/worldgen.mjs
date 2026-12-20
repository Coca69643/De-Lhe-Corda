// ═══════════════════════════════════════════════════════
// TESTE DO MUNDO GERADO — pure node (sem browser).
// Varre 20 seeds: determinismo · estrutura · alcançabilidade.
// Verdes = contrato do gerador. Falha = regenerar e revalidar.
// ═══════════════════════════════════════════════════════
import {
  gerarLayout, bloqueado, noPier, profundidade, alturaEm,
  WG_VERSAO, LIM_RASO, CEL,
} from '../www/js/world/gerador.js';

const SEEDS = [1, 5, 13, 42, 77, 99, 100, 500, 777, 999, 1000, 1234, 7890, 12345, 2026, 31337, 65432, 99999, 20251220, 314159];
let ok = 0, falhas = [];
const check = (cond, msg) => { if (cond) ok++; else falhas.push(msg); };

const t0 = Date.now();
const hashes = new Map();

for (const seed of SEEDS) {
  const t1 = Date.now();
  const l = gerarLayout(seed);
  const S = `seed${seed}:`;

  // ── estrutura básica ──
  check(l.versao === WG_VERSAO, `${S} versão`);
  check(l.seed === seed, `${S} seed preservada`);
  check(l.spawn && Number.isFinite(l.spawn.x) && Number.isFinite(l.spawn.z), `${S} spawn`);
  check(l.pois.pier, `${S} píer existe`);
  check(l.pois.vila, `${S} vila existe`);
  check(l.pois.torre, `${S} torre existe`);
  check(l.stats.guardianes >= 4, `${S} guardiões ≥4 (=${l.stats.guardianes})`);
  check(l.stats.caminhos >= 5, `${S} caminhos ≥5 (=${l.stats.caminhos})`);
  check(l.stats.edificios >= 3, `${S} edifícios ≥3 (=${l.stats.edificios})`);
  check(l.stats.arvores >= 60, `${S} árvores ≥60 (=${l.stats.arvores})`);
  check(l.stats.pedras >= 40, `${S} pedras ≥40 (=${l.stats.pedras})`);
  check(l.stats.colinaMain >= 300, `${S} nós de colina ≥300 (=${l.stats.colinaMain})`);
  check(l.stats.arbustos >= 40, `${S} arbustos ≥40 (=${l.stats.arbustos})`);
  check(l.stats.cogumelos >= 5, `${S} cogumelos ≥5 (=${l.stats.cogumelos})`);
  check(l.stats.juncos >= 20, `${S} juncos ≥20 (=${l.stats.juncos})`);

  // ── spawn: seco, livre de colisão, perto de recurso ──
  const sp = l.spawn;
  check(alturaEm(l, sp.x, sp.z) > 0.05, `${S} spawn seco (y=${alturaEm(l, sp.x, sp.z).toFixed(2)})`);
  check(!bloqueado(l, sp.x, sp.z, 0.7), `${S} spawn livre`);
  check(Math.abs(sp.x - l.lado / 2) < l.lado / 2 && Math.abs(sp.z - l.lado / 2) < l.lado / 2, `${S} spawn no mapa`);

  // ── píer: pontas secas + deck caminhável ──
  const p = l.pois.pier;
  check(alturaEm(l, p.ax, p.az) > -0.05, `${S} ponta do píer na areia`);
  check(noPier(l, (p.ax + p.bx) / 2, (p.az + p.bz) / 2), `${S} deck = noPier`);
  let deckLivre = true;
  for (let t = 0; t <= 1; t += 0.1) {
    const x = p.ax + (p.bx - p.ax) * t, z = p.az + (p.bz - p.az) * t;
    if (bloqueado(l, x, z, 0.4)) deckLivre = false;
  }
  check(deckLivre, `${S} deck livre`);

  // ── marcos ──
  check(l.marcos.trunk, `${S} toco existe`);
  check(l.marcos.crate, `${S} caixa existe`);
  if (l.marcos.trunk) {
    const t2 = l.marcos.trunk;
    check(alturaEm(l, t2.x, t2.z) > 0.05, `${S} toco na terra`);
    check(!bloqueado(l, t2.x, t2.z, 0.6), `${S} toco livre`);
  }
  if (l.marcos.crate) {
    const c = l.marcos.crate;
    const pr = profundidade(l, c.x, c.z);
    check(pr > 0.05 && pr < LIM_RASO, `${S} caixa em água rasa (p=${pr.toFixed(2)})`);
  }

  // ── props: dentro do mapa e fora da água ──
  for (const [nome, lista] of Object.entries(l.props)) {
    check(lista.length > 0, `${S} props ${nome} não vazias`);
    for (const q of lista) {
      if (q.x < 4 || q.x > l.lado - 4 || q.z < 4 || q.z > l.lado - 4) {
        check(false, `${S} ${nome} fora do mapa (${q.x.toFixed(0)},${q.z.toFixed(0)})`);
        break;
      }
      if (profundidade(l, q.x, q.z) > 0.06 && nome !== 'juncos') {
        check(false, `${S} ${nome} na água (p=${profundidade(l, q.x, q.z).toFixed(2)})`);
        break;
      }
    }
  }

  // ── determinismo: mesmo seed = mesmo layout; seeds distintos = hashes distintos ──
  const l2 = gerarLayout(seed);
  check(JSON.stringify(l.spawn) === JSON.stringify(l2.spawn), `${S} spawn determinístico`);
  check(l.stats.arvores === l2.stats.arvores && l.stats.edificios === l2.stats.edificios, `${S} stats determinísticos`);
  check(!!l.pois.pier === !!l2.pois.pier && (!l.pois.pier || (l.pois.pier.ax === l2.pois.pier.ax && l.pois.pier.bz === l2.pois.pier.bz)), `${S} píer determinístico`);
  const h = hashOf(l);
  if (hashes.has(h)) check(false, `${S} colisão de hash com seed ${hashes.get(h)}`);
  hashes.set(h, seed);

  // ── alcançabilidade: BFS do spawn (só !bloqueado, deck = exceção, sem água funda) ──
  const N = Math.round(l.lado / CEL) + 1;
  const passo = 2;
  const GN = Math.round(l.lado / passo);
  const livre = (i, j) => {
    if (i < 0 || j < 0 || i >= GN || j >= GN) return false;
    const x = i * passo, z = j * passo;
    if (noPier(l, x, z)) return true;                    // deck é exceção (passarela)
    if (profundidade(l, x, z) > LIM_RASO) return false;  // sem atravessar água funda
    if (bloqueado(l, x, z, 0.35)) return false;
    return true;
  };
  let si = clampi(Math.round(sp.x / passo), 0, GN - 1);
  let sj = clampi(Math.round(sp.z / passo), 0, GN - 1);
  if (!livre(si, sj)) {                       // célula livre mais próxima do spawn
    let melhor = null, md = 1e9;
    for (let dj = -5; dj <= 5; dj++) for (let di = -5; di <= 5; di++) {
      const ni = si + di, nj = sj + dj;
      if (livre(ni, nj) && di * di + dj * dj < md) { md = di * di + dj * dj; melhor = [ni, nj]; }
    }
    if (melhor) { si = melhor[0]; sj = melhor[1]; }
  }
  const visto = new Uint8Array(GN * GN);
  const fila = [sj * GN + si];          // codificação j*GN+i (mesma do decode)
  visto[sj * GN + si] = 1;
  let nVistos = 0;
  while (fila.length) {
    const k = fila.pop(); nVistos++;
    const i = k % GN, j = (k / GN) | 0;
    for (const [di, dj] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const ni = i + di, nj = j + dj;
      if (ni < 0 || nj < 0 || ni >= GN || nj >= GN) continue;
      const nk = nj * GN + ni;
      if (!visto[nk] && livre(ni, nj)) { visto[nk] = 1; fila.push(nk); }
    }
  }
  check(nVistos > 500, `${S} varredura razoável (=${nVistos} células)`);

  // POIs alcançáveis (pertoVisto 4.5 m) — landmarks têm colisão própria
  const pertoVisto = (x, z, r = 4.5) => {
    const ci = clampi(Math.round(x / passo), 0, GN - 1);
    const cj = clampi(Math.round(z / passo), 0, GN - 1);
    const raio = Math.ceil(r / passo);
    for (let dj = -raio; dj <= raio; dj++)
      for (let di = -raio; di <= raio; di++) {
        const ni = ci + di, nj = cj + dj;
        if (ni < 0 || nj < 0 || ni >= GN || nj >= GN) continue;
        if (visto[nj * GN + ni]) return true;
      }
    return false;
  };
  check(pertoVisto(p.ax, p.az), `${S} píer alcançável`);
  check(pertoVisto(l.pois.vila.x, l.pois.vila.z), `${S} vila alcançável`);
  check(pertoVisto(l.pois.torre.x, l.pois.torre.z), `${S} torre alcançável`);
  if (l.pois.naufragio) check(pertoVisto(l.pois.naufragio.x, l.pois.naufragio.z, 7), `${S} naufrágio alcançável`);
  for (const g of l.pois.guardianes) check(pertoVisto(g.x, g.z, 7), `${S} guardião-${g.bioma} alcançável`);
  if (l.marcos.trunk) check(pertoVisto(l.marcos.trunk.x, l.marcos.trunk.z, 7), `${S} toco alcançável`);
  if (l.marcos.crate) check(pertoVisto(l.marcos.crate.x, l.marcos.crate.z, 7), `${S} caixa alcançável`);

  // caminhos: pontas secas (deck ou terra) + dentro do mapa
  for (const c of l.caminhos) {
    const a = c.pts[0], b = c.pts[c.pts.length - 1];
    check(c.pts.length > 1, `${S} caminho ${c.de} com pts`);
    check(noPier(l, a[0], a[1]) || profundidade(l, a[0], a[1]) <= LIM_RASO, `${S} caminho ${c.de} ponta1 seca`);
    check(noPier(l, b[0], b[1]) || profundidade(l, b[0], b[1]) <= LIM_RASO, `${S} caminho ${c.de} ponta2 seca`);
    check(a[0] >= 0 && a[0] <= l.lado && b[0] >= 0 && b[0] <= l.lado, `${S} caminho ${c.de} no mapa`);
  }

  // stats completos
  for (const k of ['arvores', 'pedras', 'arbustos', 'cogumelos', 'flores', 'juncos', 'edificios', 'guardianes', 'caminhos', 'colinaMain', 'edifTent', 'edifOk']) {
    check(Number.isFinite(l.stats[k]), `${S} stats.${k}`);
  }

  process.stdout.write(`  seed ${String(seed).padEnd(6)} ${String(Date.now() - t1).padStart(4)}ms ✓\n`);
}

function clampi(v, a, b) { return v < a ? a : v > b ? b : v; }
function hashOf(l) {
  let h = 0x811c9dc5;
  const mix = (v) => { const s = String(v); for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; } };
  mix(l.versao); mix(l.seed);
  for (let i = 0; i < l.h.length; i += 97) mix(l.h[i].toFixed(3));
  mix(l.spawn.x.toFixed(2)); mix(l.stats.arvores); mix(l.stats.edificios);
  return (h >>> 0).toString(16);
}

console.log(`\n${'─'.repeat(50)}`);
if (falhas.length) {
  console.log(`FALHAS (${falhas.length}) — ${ok} verdes:`);
  for (const f of falhas.slice(0, 40)) console.log('  ✗', f);
  if (falhas.length > 40) console.log(`  … +${falhas.length - 40}`);
  process.exit(1);
} else {
  console.log(`worldgen: ${ok} verdes em ${SEEDS.length} seeds (${Date.now() - t0}ms) ✓`);
}
