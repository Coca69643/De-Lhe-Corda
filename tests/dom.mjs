// Teste de integração DOM — carrega o index.html real num jsdom,
// inicializa HUD/Screens/Input e garante que TODO id usado existe.
// Rode com: node tests/dom.mjs

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { JSDOM } from 'jsdom';

const raiz = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const html = fs.readFileSync(path.join(raiz, 'www/index.html'), 'utf8');

let falhas = 0;
const ok = (cond, msg) => {
  if (cond) console.log('  ✓', msg);
  else { console.error('  ✗ FALHOU:', msg); falhas++; }
};

// ── jsdom ──
const dom = new JSDOM(html, { pretendToBeVisual: true, url: 'https://localhost/' });
const { window } = dom;
const defGlobal = (nome, valor) => {
  try {
    Object.defineProperty(globalThis, nome, { value: valor, configurable: true, writable: true });
  } catch (e) { /* segue com o global do Node */ }
};
defGlobal('window', window);
defGlobal('document', window.document);
defGlobal('navigator', window.navigator);
defGlobal('HTMLElement', window.HTMLElement);
defGlobal('Event', window.Event);
defGlobal('CustomEvent', window.CustomEvent);
defGlobal('getComputedStyle', window.getComputedStyle.bind(window));
defGlobal('requestAnimationFrame', window.requestAnimationFrame.bind(window));
defGlobal('cancelAnimationFrame', window.cancelAnimationFrame.bind(window));

// ── varre ids referenciados no código ──
const fontes = [];
(function coleta(dir) {
  for (const f of fs.readdirSync(dir)) {
    const p = path.join(dir, f);
    if (fs.statSync(p).isDirectory()) coleta(p);
    else if (f.endsWith('.js')) fontes.push(fs.readFileSync(p, 'utf8'));
  }
})(path.join(raiz, 'www/js'));

const idsUsados = new Set();
for (const src of fontes) {
  for (const m of src.matchAll(/getElementById\(['"]([^'"]+)['"]\)/g)) idsUsados.add(m[1]);
  for (const m of src.matchAll(/\$\(['"]([^'"]+)['"]\)/g)) idsUsados.add(m[1]);
  for (const m of src.matchAll(/querySelector\(['"]#([A-Za-z0-9_-]+)/g)) idsUsados.add(m[1]);
  for (const m of src.matchAll(/querySelectorAll\(['"]#([A-Za-z0-9_-]+)/g)) idsUsados.add(m[1]);
}

console.log('— ids no HTML —');
const faltando = [...idsUsados].filter(id => !document.getElementById(id));
ok(faltando.length === 0, `todos os ${idsUsados.size} ids referenciados existem${faltando.length ? ' — FALTANDO: ' + faltando.join(', ') : ''}`);

// ── imports com globals de DOM ──
const { Jogo } = await import('../www/js/game/systems.js');
const { HUD } = await import('../www/js/ui/hud.js');
const { Screens } = await import('../www/js/ui/screens.js');
const { Input } = await import('../www/js/core/input.js');
const { Config } = await import('../www/js/core/save.js');
const { CFG } = await import('../www/js/game/data.js');
const { Ciclo } = await import('../www/js/world/daynight.js');

console.log('— inicialização da UI —');
Jogo.init(); Jogo.reset();
Config.carregar();
let falhou = false, erro = null;
try { HUD.init(); } catch (e) { falhou = true; erro = e; }
ok(!falhou, `HUD.init() sem erro${erro ? ' — ' + erro.message : ''}`);

try { Screens.init(); } catch (e) { falhou = true; erro = e; }
ok(!falhou, `Screens.init() sem erro${erro ? ' — ' + erro.message : ''}`);

const canvasFake = window.document.createElement('canvas');
try { Input.init(canvasFake); } catch (e) { falhou = true; erro = e; }
ok(!falhou, `Input.init() sem erro${erro ? ' — ' + erro.message : ''}`);

console.log('— hotbar —');
const slots = document.querySelectorAll('#hud-hotbar .slot');
ok(slots.length === 6, `hotbar com 6 slots (achou ${slots.length})`);
Jogo.add('machado_madeira', 1);
HUD.renderHotbar();
ok(slots[0].querySelector('.ico').textContent === '🪓', 'ícone do machado renderizado na barra');
Jogo.equipar(0);
ok(slots[0].classList.contains('ativo'), 'slot ativo destacado');

console.log('— dossiê —');
try { Screens.abrir('modal-inv'); } catch (e) { falhou = true; erro = e; }
ok(!falhou, `abrir modal-inv${erro ? ' — ' + erro.message : ''}`);
ok(!document.getElementById('modal-inv').classList.contains('oculta'), 'modal visível');
Screens.abrirAba('mochila');
ok(document.querySelectorAll('#inv-grid .inv-slot').length === 24, 'grade com 24 slots');
Screens.abrirAba('receitas');
ok(document.querySelectorAll('#receitas-lista .receita').length >= 15, 'lista de receitas populada');
Screens.abrirAba('construir');
ok(document.querySelectorAll('#construir-lista .receita').length >= 3, 'estruturas listadas');
Screens.abrirAba('missao');
ok(document.getElementById('missao-pagina').innerHTML.includes('DÊ-LHE CORDA'), 'página de missão ok');
Screens.fechar('modal-inv');
ok(document.getElementById('modal-inv').classList.contains('oculta'), 'modal fecha');

console.log('— HUD update —');
let erroUpd = null;
try {
  HUD.update(0.016, { px: 0, pz: 172, yaw: 0, emJogo: true, labelInteracao: () => null });
} catch (e) { erroUpd = e; }
ok(!erroUpd, `HUD.update() sem erro${erroUpd ? ' — ' + erroUpd.message : ''}`);
ok((document.getElementById('chip-missao')?.getAttribute('aria-label') || '').length > 0, 'chip da missão com rótulo');
ok(document.getElementById('relogio-hora').textContent.includes(':'), 'relógio formatado');

console.log('— notificações / dicas —');
HUD.notificar('Teste de aviso', 'bom');
ok(document.querySelectorAll('#hud-notificacoes .notificacao').length >= 1, 'notificação inserida');
HUD.mostrarDica('Dica de teste');
ok(!document.getElementById('hud-dica').classList.contains('oculta'), 'dica visível');

console.log('— ritmo / dificuldade (Regra 8) —');
ok(CFG.DIFIC.tranquilo.drenagem < 1 && CFG.DIFIC.dificil.drenagem > 1, 'dificuldade tem extremos de drenagem');
ok(CFG.DIFIC.tranquilo.dano < 1 && CFG.DIFIC.dificil.dano > 1, 'dificuldade tem extremos de dano');
ok(CFG.DRA_FOME_S < 100 / 540 && CFG.DRA_SEDE_S < 100 / 400, 'ritmo gentil: fome/sede mais lentos que 9/6,6 min');
document.querySelector('#cfg-dific button[data-valor="dificil"]').click();
ok(Config.dados.dific === 'dificil', 'segmento Ritmo aplica DIFÍCIL');
document.querySelector('#cfg-dific button[data-valor="normal"]').click();
ok(Config.dados.dific === 'normal', 'segmento Ritmo volta ao NORMAL');

console.log('— config —');
const seg = document.querySelectorAll('#cfg-qualidade button');
ok(seg.length === 3, 'segmento de qualidade com 3 opções');
seg[2].dispatchEvent(new window.Event('click', { bubbles: true }));
ok(Config.dados.qualidade === 'baixa', 'troca de qualidade aplicada');

console.log('— interação (teclado) —');
let teclaI = 0;
Input.onAbrirMochila = () => { teclaI++; };
// Regra 4: toque curto e firme no mundo dispara onToqueMundo; arrasto não
let toques = 0;
Input.onToqueMundo = () => { toques++; };
const pev = (tipo, x, y, id) => {
  const e = new Event(tipo, { bubbles: true });
  Object.defineProperty(e, 'pointerId', { value: id });
  Object.defineProperty(e, 'clientX', { value: x });
  Object.defineProperty(e, 'clientY', { value: y });
  return e;
};
// clique nos botões novos do HUD (p regressão: handler sem import quebrava)
document.getElementById('chip-missao').click();
ok(!document.getElementById('modal-inv').classList.contains('oculta'), 'chip da missão abre o dossiê');
document.querySelector('#modal-inv .btn-x').click();
document.getElementById('btn-mochila').click();
ok(!document.getElementById('modal-inv').classList.contains('oculta'), 'MOCHILA abre o dossiê');
document.querySelector('#modal-inv .btn-x').click();

canvasFake.dispatchEvent(pev('pointerdown', 10, 10, 7));
canvasFake.dispatchEvent(pev('pointerup', 12, 11, 7));
ok(toques === 1, 'toque curto chama onToqueMundo');
canvasFake.dispatchEvent(pev('pointerdown', 30, 30, 8));
canvasFake.dispatchEvent(pev('pointerup', 80, 60, 8));
ok(toques === 1, 'arrasto de câmera NÃO chama onToqueMundo');
window.dispatchEvent(new window.KeyboardEvent('keydown', { code: 'KeyI', bubbles: true }));
ok(teclaI === 1, 'tecla I dispara abrir-mochila');
let teclaEsc = 0;
Input.onEsc = () => { teclaEsc++; };
window.dispatchEvent(new window.KeyboardEvent('keydown', { code: 'Escape', bubbles: true }));
ok(teclaEsc === 1, 'Esc dispara pausa');
window.dispatchEvent(new window.KeyboardEvent('keydown', { code: 'Digit3', bubbles: true }));
ok(Input.hotbarSel === 2, 'tecla 3 equipa slot da hotbar');

console.log('');
if (falhas) { console.error(`RESULTADO: ${falhas} falha(s)`); process.exit(1); }
console.log('RESULTADO: DOM íntegro ✓');
