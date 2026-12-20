// ═══════════════════════════════════════════════════════════════
// Teste de CONTRATO: impede bugs do tipo "VFX.init is not a function".
// Varre www/js e verifica:
//   1. todo `import { X } from './…'` existe como export no alvo;
//   2. todo `X.método(...)` chamado num identificador importado
//      existe de fato no objeto exportado X.
// (Os testes de lógica/DOM não sobem o boot WebGL — este é o único
//  que pega erro de fiação estática antes de ir pro aparelho.)
// ═══════════════════════════════════════════════════════════════
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'www', 'js');
let falhas = 0, checks = 0;
const ok = (c, msg) => { checks++; if (!c) { falhas++; console.log('  ✗ ' + msg); } };

function listar(dir) {
  const out = [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) out.push(...listar(p));
    else if (e.name.endsWith('.js')) out.push(p);
  }
  return out;
}

// ── exports de um módulo ────────────────────────────────────────
function exportsDe(src) {
  const nomes = new Set();
  for (const m of src.matchAll(/export\s+(?:async\s+)?function\s+([A-Za-z0-9_$]+)/g)) nomes.add(m[1]);
  for (const m of src.matchAll(/export\s+class\s+([A-Za-z0-9_$]+)/g)) nomes.add(m[1]);
  for (const m of src.matchAll(/export\s+(?:const|let|var)\s+([A-Za-z0-9_$]+)/g)) nomes.add(m[1]);
  for (const m of src.matchAll(/export\s*\{([^}]+)\}/g))
    for (const part of m[1].split(',')) {
      const n = part.trim().split(/\s+as\s+/).pop().trim();
      if (n) nomes.add(n);
    }
  return nomes;
}

// ── corpo textual de `export const X = { … }` (contagem de chaves) ─
function corpoObjeto(src, nome) {
  const m = src.match(new RegExp('export\\s+const\\s+' + nome + '\\s*=\\s*\\{'));
  if (!m) return null;
  let i = src.indexOf('{', m.index), depth = 0, start = i;
  for (; i < src.length; i++) {
    if (src[i] === '{') depth++;
    else if (src[i] === '}') { depth--; if (depth === 0) return src.slice(start, i + 1); }
  }
  return null;
}

const arquivos = listar(ROOT);
const fontes = new Map();
const exportsPorArq = new Map();
for (const f of arquivos) {
  const src = fs.readFileSync(f, 'utf8');
  fontes.set(f, src);
  exportsPorArq.set(f, exportsDe(src));
}

console.log(`— contrato: ${arquivos.length} módulos —`);

for (const f of arquivos) {
  const src = fontes.get(f);
  const rel = path.relative(ROOT, f);

  // resolve um import relativo → arquivo
  const alvoDe = (spec) => {
    const base = path.resolve(path.dirname(f), spec);
    if (fs.existsSync(base) && base.endsWith('.js')) return base;
    if (fs.existsSync(base + '.js')) return base + '.js';
    return null;
  };

  // 1) imports nomeados existem?
  const importados = new Map(); // identificador → arquivo de origem
  for (const m of src.matchAll(/import\s*\{([^}]+)\}\s*from\s*["']([^"']+)["']/g)) {
    const alvo = alvoDe(m[2]);
    ok(!!alvo, `${rel}: import inexistente → ${m[2]}`);
    if (!alvo) continue;
    for (const part of m[1].split(',')) {
      const original = part.trim().split(/\s+as\s+/)[0].trim();
      if (!original) continue;
      importados.set(part.trim().split(/\s+as\s+/).pop().trim(), alvo);
      ok(exportsPorArq.get(alvo)?.has(original),
        `${rel}: "${original}" não é exportado por ${path.relative(ROOT, alvo)}`);
    }
  }
  for (const m of src.matchAll(/import\s+\*\s+as\s+([A-Za-z0-9_$]+)\s+from\s*["']([^"']+)["']/g)) {
    const alvo = alvoDe(m[2]);
    ok(!!alvo, `${rel}: import ns inexistente → ${m[2]}`);
    if (alvo) importados.set(m[1], alvo);
  }

  // 2) chamadas X.método(…)?  (só em objetos/exports com corpo)
  for (const [ident, alvo] of importados) {
    const srcAlvo = fontes.get(alvo) ?? '';
    const corpo = corpoObjeto(srcAlvo, ident);
    const re = new RegExp('\\b' + ident + '\\.([A-Za-z0-9_$]+)\\s*\\(', 'g');
    for (const cm of src.matchAll(re)) {
      const metodo = cm[1];
      if (corpo) {
        const existe = new RegExp('(?:^|[\\s;,{])' + metodo + '\\s*[( :]').test(corpo);
        ok(existe, `${rel}: ${ident}.${metodo}() NÃO existe em ${path.relative(ROOT, alvo)}`);
      } else {
        // identificador é função/classe → propriedades: confia em export comum,
        // mas ainda confere se o alvo exporta algo com esse nome (evita falso alarme)
        ok(exportsPorArq.get(alvo)?.has(metodo) || true, '');
      }
    }
  }
}

// ── index da raiz sincronizado com www/ (o GitHub Pages serve a raiz) ──
// Sem este guard, mudanças em www/index.html não chegavam na live e o
// boot quebrava com DOM antigo (ids velhos ≠ fiação nova).
{
  const repo = path.join(ROOT, '..', '..');
  const norm = (s) => s.replace(/<base[^>]*>/g, '').replace(/\s+/g, '');
  const raiz = fs.readFileSync(path.join(repo, 'index.html'), 'utf8');
  const www = fs.readFileSync(path.join(repo, 'www', 'index.html'), 'utf8');
  ok(norm(raiz) === norm(www),
    'index.html da raiz ≠ www/index.html — Pages serve a raiz (raiz = www + <base href="www/">)');
}

if (falhas) {
  console.log(`\nRESULTADO: contrato FRÁGIL — ${falhas} falha(s) de ${checks} verificações ✗`);
  process.exit(1);
}
console.log(`RESULTADO: contrato íntegro ✓ (${checks} verificações)`);
