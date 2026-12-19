// Teste de fumaça — valida dados, inventário, XP, crafting e imports.
// Rode com: node tests/smoke.mjs

const _store = new Map();
globalThis.localStorage = {
  getItem: (k) => (_store.has(k) ? _store.get(k) : null),
  setItem: (k, v) => _store.set(k, String(v)),
  removeItem: (k) => _store.delete(k),
};

let falhas = 0;
const ok = (cond, msg) => {
  if (cond) console.log('  ✓', msg);
  else { console.error('  ✗ FALHOU:', msg); falhas++; }
};

console.log('— dados —');
const { validarDados, ITENS, RECEITAS, ESPECIES, xpProximo, CFG, VERSAO } = await import('../www/js/game/data.js');
const erros = validarDados();
ok(erros.length === 0, `dados válidos (${erros.length} erros)${erros.length ? ': ' + erros.join('; ') : ''}`);
ok(RECEITAS.length >= 15, `${RECEITAS.length} receitas`);
ok(Object.keys(ESPECIES).length >= 6, `${Object.keys(ESPECIES).length} espécies`);
ok(xpProximo(1) === CFG.XP_BASE + CFG.XP_MULT, 'curva de XP');
const pkgVer = JSON.parse(await import('node:fs').then(fs => fs.promises.readFile(new URL('../package.json', import.meta.url), 'utf8'))).version ?? '';
  ok(VERSAO === pkgVer, `versão ${VERSAO} bate com package.json (${pkgVer})`);

console.log('— rng determinístico —');
const { Rng } = await import('../www/js/core/rng.js');
const a = new Rng(42), b = new Rng(42);
ok(a.next() === b.next() && a.next() === b.next(), 'mesma semente = mesma sequência');

console.log('— inventário / crafting / xp —');
const { Jogo } = await import('../www/js/game/systems.js');
Jogo.init(); Jogo.reset();
ok(Jogo.slots.length === CFG.QNT_SLOTS, `${CFG.QNT_SLOTS} slots`);

ok(Jogo.add('madeira', 10), 'add madeira×10');
Jogo.add('madeira', 60);
ok(Jogo.conta('madeira') === 70, 'empilha em vários slots (70 total)');
Jogo.add('fibra', 8);
const rec = RECEITAS.find(r => r.id === 'machado_madeira');
const recBloq = RECEITAS.find(r => r.id === 'porrete'); // nível 2, pts 1
Jogo.desbloq.add('porrete'); // aprendida, mas nível insuficiente
ok(Jogo.podeCraft(recBloq).ok === false, 'sem nível suficiente bloqueia craft');
// dá nível e pontos
Jogo.nivel = 5; Jogo.pontos = 10;
Jogo.desbloq.add('machado_madeira');
ok(Jogo.podeCraft(rec).ok, 'craft liberado com material');
ok(Jogo.craft(rec) === true, 'craftou machado');
ok(Jogo.slots.some(s => s && s.id === 'machado_madeira'), 'machado no inventário');
ok(Jogo.stats.craft === 1, 'contador de craft');

// XP sobe de nível
const nv0 = Jogo.nivel;
Jogo.ganharXp(5000, 'teste');
ok(Jogo.nivel > nv0, `XP sobe de nível (${nv0} → ${Jogo.nivel})`);
ok(Jogo.pontos > 0, 'pontos de engrama ganhos');

// aprende receita com pontos
const recP = RECEITAS.find(r => r.id === 'porrete');
Jogo.desbloq.delete('porrete');
const antes = Jogo.pontos;
ok(Jogo.aprender('porrete') === true && Jogo.pontos === antes - recP.pts, 'aprender gasta pontos');

// come
Jogo.add('fruta', 3);
Jogo.fome = 40;
const iFruta = Jogo.slots.findIndex(s => s && s.id === 'fruta');
Jogo.usarItem(iFruta);
ok(Jogo.fome > 40, 'comer restaura fome');

// mala na morte
Jogo._pos = () => ({ x: 10, z: 20 });
Jogo.morrer('teste');
ok(Jogo.morto === true, 'morte registrada');
ok(Jogo.mala && Jogo.mala.x === 10, 'mala criada na posição');
ok(Jogo.slots.every(s => s === null), 'inventário vazio após morte');
Jogo.recomecar();
ok(Jogo.morto === false, 'respawn');

// serializar/restaurar roundtrip
const dump = JSON.stringify(Jogo.serializar());
const obj = JSON.parse(dump);
ok(obj.slots.length === CFG.QNT_SLOTS, 'save: slots serializados');
ok(typeof obj.missao.etapa === 'number', 'save: missão serializada');

console.log('— missões —');
Jogo.reset();
ok(Jogo.missao.etapa === 0, 'missão começa em 0');
Jogo.pegouPista('pier'); Jogo.pegouPista('trunk');
ok(Jogo.missao.etapa === 0, 'ainda faltam pistas');
Jogo.pegouPista('crate');
ok(Jogo.missao.etapa === 2, `3 pistas → próxima missão (etapa ${Jogo.missao.etapa})`);

console.log('— save/config —');
const { Config, salvarPartida, carregarPartida, temPartida } = await import('../www/js/core/save.js');
Config.carregar(); Config.set('som', 55);
ok(Config.carregar().som === 55, 'config persiste');
salvarPartida({ v: 1, seed: 999 });
ok(temPartida() && carregarPartida().seed === 999, 'save roundtrip');

console.log('— imports pesados (three, mundo, criaturas, hud, screens) —');
await import('../www/js/art/textures.js');
await import('../www/js/art/materials.js');
await import('../www/js/art/characters.js');
await import('../www/js/art/vfx.js');
await import('../www/js/world/worldgen.js');
await import('../www/js/world/daynight.js');
await import('../www/js/game/creatures.js');
await import('../www/js/game/player.js');
await import('../www/js/core/audio.js');
await import('../www/js/core/input.js');
await import('../www/js/core/events.js');
await import('../www/js/ui/hud.js');
await import('../www/js/ui/screens.js');
ok(true, 'todos os módulos importam sem erro');

console.log('— spawn de criaturas (cena fake) —');
const THREE = await import('../www/vendor/three.module.js');
const { Criaturas } = await import('../www/js/game/creatures.js');
const cena = new THREE.Scene();
Criaturas.init(cena);
const c1 = Criaturas.nova('peru', 5, 5);
ok(c1 && c1.hp === ESPECIES.peru.hp, 'criatura criada');
const antes2 = Criaturas.lista.length;
Criaturas.spawnInicial(0, 172);
ok(Criaturas.lista.length >= antes2, 'spawn inicial não falhou');
// golpe
const dir = new THREE.Vector3(0, 0, 1);
const hit = Criaturas.aplicarGolpe(new THREE.Vector3(5, 1, 3), dir, 999, 0, 8);
ok(hit && !hit.vivo, 'golpe fatal mata criatura');
Criaturas.limpar();
ok(Criaturas.lista.length === 0, 'limpar criaturas');

console.log('');
if (falhas) { console.error(`RESULTADO: ${falhas} falha(s)`); process.exit(1); }
console.log('RESULTADO: todos os testes passaram ✓');
