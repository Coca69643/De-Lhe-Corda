// ═══════════════════════════════════════════════════════════════
// TESTE DE LAYOUT — Regra 1 "cabe em qualquer tela"
// Playwright + Chromium embutido no npm (@sparticuz/chromium),
// sem download externo. Viewports: 640x360 · 800x360 · 915x412.
//
// · em contextos SEM rolagem (menu, cabeçalhos, rodapés, abas,
//   telas de morte/final): botão inteiramente DENTRO do viewport;
// · em contextos com rolagem (corpo de config/sobre/mochila):
//   o cartão cabe na tela e o rodapé fica fixo/visível;
// · TODO botão visível mede >= 44x44;
// · screenshots em tests/screenshots/ (800x360 + menu por viewport).
// ═══════════════════════════════════════════════════════════════
import fs from 'node:fs';
import path from 'node:path';
import net from 'node:net';
import zlib from 'node:zlib';
import { spawn, execSync } from 'node:child_process';
import { pipeline } from 'node:stream/promises';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const SHOTS = path.join(ROOT, 'tests', 'screenshots');
const PORT = 8098;
const VPS = [[640, 360], [800, 360], [915, 412]];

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

// ── medição ──
const erros = [];
const checks = [];
function medir(nome, bb, vp, { conter = true, min = 44 } = {}) {
  if (!bb) { erros.push(`${nome}: sem boundingBox`); return; }
  const [vw, vh] = vp;
  if (min && (bb.width < min - 0.5 || bb.height < min - 0.5))
    erros.push(`${nome}: ${bb.width.toFixed(0)}x${bb.height.toFixed(0)} < ${min}x${min}`);
  if (conter) {
    if (bb.x < -1 || bb.y < -1 || bb.x + bb.width > vw + 1 || bb.y + bb.height > vh + 1)
      erros.push(`${nome}: fora da tela (${bb.x.toFixed(0)},${bb.y.toFixed(0)} ${bb.width.toFixed(0)}x${bb.height.toFixed(0)} em ${vw}x${vh})`);
  }
  checks.push(nome);
}

async function caixa(page, sel) {
  const el = page.locator(sel).first();
  if (!(await el.isVisible().catch(() => false))) return null;
  return el.boundingBox();
}

// Regra 5: nenhum texto visível abaixo de 12px
async function checarFontes(page, contexto, erros) {
  const pequenos = await page.evaluate(() => {
    const out = [];
    document.querySelectorAll('*').forEach(el => {
      if (!el.offsetParent) return;
      const temTexto = [...el.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
      if (!temTexto) return;
      const fs = parseFloat(getComputedStyle(el).fontSize);
      if (fs < 12) out.push((el.id ? '#' + el.id : (typeof el.className === 'string' && el.className) || el.tagName) + '=' + fs);
    });
    return out;
  });
  if (pequenos.length) erros.push(`${contexto}: texto <12px → ${pequenos.join(', ')}`);
}

async function medirTodosBotoes(page, vp, contexto) {
  const bts = page.locator('button:visible');
  const n = await bts.count();
  for (let i = 0; i < n; i++) {
    const bb = await bts.nth(i).boundingBox();
    if (!bb || bb.width === 0) continue;
    const rotulo = await bts.nth(i).evaluate(el => (el.id ? '#' + el.id : el.className || el.textContent.trim().slice(0, 18))).catch(() => '?');
    // corpo rolável: só tamanho (posição é resolvida pelo scroll)
    const emRolagem = await bts.nth(i).evaluate(
      el => !!el.closest('.config-lista, .sobre-texto, .corpo-aba')).catch(() => false);
    medir(`${contexto} <${rotulo}>`, bb, vp, { conter: !emRolagem });
  }
}

async function foto(page, nome) {
  // o jogo renderiza em SwiftShader o tempo todo; esconder o canvas e
  // desligar animações evita disputa na captura do compositor
  await page.evaluate(() => {
    const c = document.querySelector('#palco3d canvas');
    if (c) c.style.visibility = 'hidden';
  }).catch(() => {});
  await page.screenshot({
    path: path.join(SHOTS, nome),
    animations: 'disabled',
    timeout: 60000,
  });
}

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
    for (const [vw, vh] of VPS) {
      const vp = [vw, vh];
      const ctx = await browser.newContext({ viewport: { width: vw, height: vh }, deviceScaleFactor: 1 });
      const page = await ctx.newPage();
      await page.goto(`http://127.0.0.1:${PORT}/`, { waitUntil: 'domcontentloaded' });
      await page.waitForSelector('#tela-menu:not(.oculta)', { timeout: 30000 });

      // ── MENU ──
      for (const sel of ['#btn-novo', '#btn-continuar', '#btn-config', '#btn-sobre'])
        medir(`menu ${vw}x${vh} ${sel}`, await caixa(page, sel), vp);
      await medirTodosBotoes(page, vp, `menu ${vw}x${vh}`);
      await checarFontes(page, `menu ${vw}x${vh}`, erros);
      await foto(page, `regra1-menu-${vw}x${vh}.png`);

      // ── CONFIGURAÇÕES ──
      await page.click('#btn-config');
      await page.waitForSelector('#modal-config:not(.oculta)');
      medir(`config ${vw}x${vh} cartão`, await caixa(page, '#modal-config .modal-cartao'), vp);
      medir(`config ${vw}x${vh} btn-x`, await caixa(page, '#modal-config .btn-x'), vp);
      medir(`config ${vw}x${vh} PRONTO`, await caixa(page, '#modal-config .modal-pe .btn-deco'), vp);
      await medirTodosBotoes(page, vp, `config ${vw}x${vh}`);
      if (vw === 800) await foto(page, 'regra1-config-800x360.png');
      await page.click('#modal-config .modal-pe .btn-deco');
      await page.waitForFunction(() => document.getElementById('modal-config').classList.contains('oculta'));

      // ── SOBRE ──
      await page.click('#btn-sobre');
      await page.waitForSelector('#modal-sobre:not(.oculta)');
      medir(`sobre ${vw}x${vh} cartão`, await caixa(page, '#modal-sobre .modal-cartao'), vp);
      medir(`sobre ${vw}x${vh} btn-x`, await caixa(page, '#modal-sobre .btn-x'), vp);
      medir(`sobre ${vw}x${vh} FECHAR`, await caixa(page, '#modal-sobre .modal-pe .btn-deco'), vp);
      await medirTodosBotoes(page, vp, `sobre ${vw}x${vh}`);
      if (vw === 800) await foto(page, 'regra1-sobre-800x360.png');
      await page.click('#modal-sobre .modal-pe .btn-deco');
      await page.waitForFunction(() => document.getElementById('modal-sobre').classList.contains('oculta'));

      // ── MOCHILA / DOSSIÊ ──
      await page.evaluate(() => document.getElementById('modal-inv').classList.remove('oculta'));
      medir(`mochila ${vw}x${vh} cartão`, await caixa(page, '#modal-inv .modal-cartao'), vp);
      medir(`mochila ${vw}x${vh} btn-x`, await caixa(page, '#modal-inv .btn-x'), vp);
      for (const aba of await page.locator('#modal-inv .aba').all())
        medir(`mochila ${vw}x${vh} aba`, await aba.boundingBox(), vp);
      await medirTodosBotoes(page, vp, `mochila ${vw}x${vh}`);
      if (vw === 800) await foto(page, 'regra1-mochila-800x360.png');
      await page.evaluate(() => document.getElementById('modal-inv').classList.add('oculta'));

      // ── MORTE / FINAL ──
      await page.evaluate(() => document.getElementById('tela-morte').classList.remove('oculta'));
      medir(`morte ${vw}x${vh} botão`, await caixa(page, '#btn-recomecar'), vp);
      await medirTodosBotoes(page, vp, `morte ${vw}x${vh}`);
      if (vw === 800) await foto(page, 'regra1-morte-800x360.png');
      await page.evaluate(() => document.getElementById('tela-morte').classList.add('oculta'));

      await page.evaluate(() => document.getElementById('tela-final').classList.remove('oculta'));
      medir(`final ${vw}x${vh} botão`, await caixa(page, '#btn-final-menu'), vp);
      await medirTodosBotoes(page, vp, `final ${vw}x${vh}`);
      if (vw === 800) await foto(page, 'regra1-final-800x360.png');
      await page.evaluate(() => document.getElementById('tela-final').classList.add('oculta'));

      // ── HUD EM JOGO (Regra 3 — tela limpa, 1 ação principal) ──
      await page.evaluate(() => {
        document.getElementById('tela-menu').classList.add('oculta');
        document.getElementById('tela-jogo').classList.remove('oculta');
        document.getElementById('hud').classList.remove('oculta');
      });
      for (const [rot, sel] of [
        ['chip', '#chip-missao'], ['acao', '#btn-acao'], ['mochila', '#btn-mochila'],
        ['pause', '#btn-pause'], ['joia', '#joystick-base'], ['slot', '#hud-hotbar .slot'],
      ]) medir(`hud ${vw}x${vh} ${rot}`, await caixa(page, sel), vp);
      const nB = await page.locator('#hud button:visible').count();
      if (nB > 4) erros.push(`hud ${vw}x${vh}: ${nB} botões visíveis no HUD (esperado <= 4: chip, mochila, ação, pausa)`);
      if (await page.locator('#btn-interagir, #btn-atacar').count())
        erros.push('hud: botões antigos (#btn-interagir/#btn-atacar) ainda existem no DOM');
      // repouso some com a classe, acorda com qualquer toque
      await page.evaluate(() => document.getElementById('hud').classList.add('repouso'));
      await page.waitForFunction(
        () => parseFloat(getComputedStyle(document.getElementById('hud-hotbar')).opacity) < 0.5,
        null, { timeout: 4000 }).catch(() => erros.push(`hud ${vw}x${vh}: repouso não escondeu a hotbar`));
      await page.evaluate(() => window.dispatchEvent(new PointerEvent('pointerdown')));
      await page.waitForFunction(
        () => parseFloat(getComputedStyle(document.getElementById('hud-hotbar')).opacity) > 0.99,
        null, { timeout: 4000 }).catch(() => erros.push(`hud ${vw}x${vh}: toque não acordou o HUD`));
      // cliques novos: chip da missão e MOCHILA abrem o dossiê
      await page.click('#chip-missao');
      await page.waitForFunction(() => !document.getElementById('modal-inv').classList.contains('oculta'));
      if (!await page.locator('.aba[data-aba="missao"].ativa').count().catch(() => 0))
        erros.push(`hud ${vw}x${vh}: chip não abriu na aba missão`);
      await page.click('#modal-inv .btn-x');
      await page.waitForFunction(() => document.getElementById('modal-inv').classList.contains('oculta'));
      await page.click('#btn-mochila');
      await page.waitForFunction(() => !document.getElementById('modal-inv').classList.contains('oculta'));
      await page.click('#modal-inv .btn-x');
      await page.waitForFunction(() => document.getElementById('modal-inv').classList.contains('oculta'));
      // — Regra 2: alvos no alcance do polegar —
      const bbMoch = await caixa(page, '#btn-mochila');
      if (bbMoch && !(bbMoch.y < vh * 0.3 && bbMoch.x > vw * 0.5))
        erros.push(`hud ${vw}x${vh}: MOCHILA fora do topo-direito (${bbMoch.x.toFixed(0)},${bbMoch.y.toFixed(0)})`);
      const bbSlot = await caixa(page, '#hud-hotbar .slot');
      if (bbSlot && !(bbSlot.x < vw * 0.5 && bbSlot.y > vh * 0.55))
        erros.push(`hud ${vw}x${vh}: hotbar fora do canto inferior-esquerdo (${bbSlot.x.toFixed(0)},${bbSlot.y.toFixed(0)})`);
      const bbAca2 = await caixa(page, '#btn-acao');
      if (bbAca2 && !(bbAca2.x > vw * 0.6 && bbAca2.y > vh * 0.5))
        erros.push(`hud ${vw}x${vh}: ATAQUE fora do canto inferior-direito (${bbAca2.x.toFixed(0)},${bbAca2.y.toFixed(0)})`);
      // gap entre slots >= 8
      const s0 = await caixa(page, '#hud-hotbar .slot:nth-child(1)');
      const s1 = await caixa(page, '#hud-hotbar .slot:nth-child(2)');
      if (s0 && s1 && (s1.x - (s0.x + s0.width)) < 7.5)
        erros.push(`hud ${vw}x${vh}: gap dos slots = ${(s1.x - (s0.x + s0.width)).toFixed(1)} (< 8)`);
      // joystick flutuante: nasce onde o dedo toca e some ao soltar
      await page.mouse.move(Math.round(vw * 0.18), Math.round(vh * 0.47));
      await page.mouse.down();
      await page.waitForTimeout(150);
      const bbJoy = await caixa(page, '#joystick-base');
      if (bbJoy) {
        const cx = bbJoy.x + bbJoy.width / 2, cy = bbJoy.y + bbJoy.height / 2;
        if (Math.abs(cx - vw * 0.18) > 8 || Math.abs(cy - vh * 0.47) > 8)
          erros.push(`hud ${vw}x${vh}: joystick não nasceu no toque (base em ${cx.toFixed(0)},${cy.toFixed(0)})`);
      } else erros.push(`hud ${vw}x${vh}: base do joystick invisível durante o toque`);
      await page.mouse.up();
      await page.waitForTimeout(300);
      const opJoy = await page.evaluate(() => getComputedStyle(document.getElementById('joystick-base')).opacity);
      if (parseFloat(opJoy) > 0.1)
        erros.push(`hud ${vw}x${vh}: joystick flutuante não sumiu ao soltar (opacity ${opJoy})`);

      // Regra 7: escala GRANDE não estoura a tela; texto GRANDE mantém modal
      await page.evaluate(() => { document.body.classList.add('hud-grande', 'texto-grande'); });
      for (const [rot, sel] of [
        ['g-chip', '#chip-missao'], ['g-acao', '#btn-acao'], ['g-mochila', '#btn-mochila'],
        ['g-pause', '#btn-pause'], ['g-joia', '#joystick-base'], ['g-slot', '#hud-hotbar .slot'],
      ]) medir(`hud-grande ${vw}x${vh} ${rot}`, await caixa(page, sel), vp);
      await page.click('#btn-pause');
      await page.waitForFunction(() => !document.getElementById('modal-config').classList.contains('oculta'));
      medir(`texto-grande ${vw}x${vh} cartão`, await caixa(page, '#modal-config .modal-cartao'), vp);
      medir(`texto-grande ${vw}x${vh} PRONTO`, await caixa(page, '#modal-config .modal-pe .btn-deco'), vp);
      await page.click('#modal-config .modal-pe .btn-deco');
      await page.waitForFunction(() => document.getElementById('modal-config').classList.contains('oculta'));
      await page.evaluate(() => { document.body.classList.remove('hud-grande', 'texto-grande'); });
      await checarFontes(page, `hud ${vw}x${vh}`, erros);
      if (vw === 800) await foto(page, 'regra3-hud-800x360.png');

      console.log(`  ✓ ${vw}x${vh}: ${checks.length} verificações parciais`);
      await ctx.close();
    }

    // ── Regra 6: ≤10 s de DAR CORDA ao jogar + retomar após interrupção ──
    const ctx6 = await browser.newContext({ viewport: { width: 800, height: 360 }, deviceScaleFactor: 1 });
    const p6 = await ctx6.newPage();
    await p6.goto(`http://127.0.0.1:${PORT}/`, { waitUntil: 'domcontentloaded' });
    await p6.waitForSelector('#tela-menu:not(.oculta)', { timeout: 30000 });
    const t0 = Date.now();
    await p6.click('#btn-novo');
    await p6.waitForFunction(async () => {
      const { App } = await import('/js/main.js');
      return App.estado === 'jogo' && !document.getElementById('tela-jogo').classList.contains('oculta');
    }, null, { timeout: 15000 });
    const dtStart = Date.now() - t0;
    console.log(`  ✓ começar rápido: DAR CORDA → jogando em ${(dtStart / 1000).toFixed(1)} s`);
    if (dtStart > 10000) erros.push(`começar rápido: ${(dtStart / 1000).toFixed(1)} s > 10 s`);
    // interrupção (app em segundo plano) salva a partida; retorno não quebra
    await p6.evaluate(() => {
      Object.defineProperty(document, 'hidden', { value: true, configurable: true });
      document.dispatchEvent(new Event('visibilitychange'));
    });
    const temSave = await p6.evaluate(() => !!localStorage.getItem('delhecorda_save_v1'));
    if (!temSave) erros.push('retomar: visibilitychange (hidden) não salvou a partida');
    await p6.evaluate(() => {
      Object.defineProperty(document, 'hidden', { value: false, configurable: true });
      document.dispatchEvent(new Event('visibilitychange'));
    });
    await p6.waitForTimeout(300);
    const vivo = await p6.evaluate(async () => {
      const { App } = await import('/js/main.js');
      return App.estado === 'jogo';
    });
    if (!vivo) erros.push('retomar: jogo não continuou depois da interrupção');
    await ctx6.close();
  } finally {
    await browser.close().catch(() => {});
    srv.kill();
  }

  if (erros.length) {
    console.log('\nFALHAS DE LAYOUT:');
    for (const e of erros) console.log('  ✗ ' + e);
    console.log(`RESULTADO: layout FRÁGIL — ${erros.length} falha(s) ✗`);
    process.exit(1);
  }
  console.log(`RESULTADO: layout íntegro ✓ (${checks.length} verificações, 3 viewports, screenshots em tests/screenshots/)`);
};

run().catch(e => { console.error(e); process.exit(1); });
