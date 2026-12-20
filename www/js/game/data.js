// ═══════════════════════════════════════════════════════
// DADOS PUROS do jogo — itens, receitas, espécies, balance
// Sem DOM/three: testável em Node puro.
// ═══════════════════════════════════════════════════════

export const VERSAO = '1.4.0';
// ── identidade: nome + slogan do jogo (fonte única) ──
export const JOGO = { nome: 'Dê-lhe Corda', slogan: 'Sobreviva. Dê corda ao tempo.' };

export const CFG = {
  MUNDO: 640,              // lado do mundo (unidades ≈ metros)
  DIA_S: 480,              // duração do dia
  NOITE_S: 240,            // duração da noite
  VEL_ANDAR: 6.2,
  VEL_CORRER: 9.4,
  VIDA_MAX: 100,
  FOME_MAX: 100,
  SEDE_MAX: 100,
  VIGOR_MAX: 100,
  DRA_FOME_S: 100 / 675,   // fome zera em ~11 min (ritmo gentil — Regra 8)
  DRA_SEDE_S: 100 / 500,   // sede zera em ~8,3 min
  // Regra 8: Tranquilo/Normal/Difícil — drenagem de vitais e dano recebido
  DIFIC: {
    tranquilo: { dano: 0.6, drenagem: 0.6 },
    normal: { dano: 1, drenagem: 1 },
    dificil: { dano: 1.5, drenagem: 1.4 },
  },
  DRA_VIGOR_CORRIDA: 16,   // por segundo
  REGEN_VIGOR: 12,         // por segundo parado/andando
  REGEN_VIDA_FOME: 0.9,    // vida regen com fome+sede ok
  DANO_FOME: 1.6,          // dano/s com fome ou sede em 0
  QNT_SLOTS: 24,
  QNT_HOTBAR: 6,
  RAIO_INTERACAO: 3.4,
  RAIO_ATAQUE: 3.0,
  NOITE_ESCURO: 0.94,
  XP_BASE: 55,             // xp do nível 1→2 = XP_BASE + lvl*MULT
  XP_MULT: 40,
  PONTOS_POR_NIVEL: 1,
  AUTOSAVE_S: 20,
  SPAWN_RAIO: 150,         // raio de spawn em volta do jogador
  DESPAWN_RAIO: 175,
  LIMITE_CRIATURAS: 13,
};

// ─────────────── ITENS ───────────────
export const ITENS = {
  // recursos
  madeira:   { nome: 'Madeira',          icone: '🪵', stack: 64, tipo: 'recurso', desc: 'Troncos úteis para quase tudo.' },
  fibra:     { nome: 'Fibra',            icone: '🌾', stack: 64, tipo: 'recurso', desc: 'Fios resistentes colhidos de arbustos.' },
  pedra:     { nome: 'Pedra',            icone: '🪨', stack: 64, tipo: 'recurso', desc: 'Base de qualquer ferramenta séria.' },
  ferro:     { nome: 'Minério de Ferro', icone: '🧲', stack: 64, tipo: 'recurso', desc: 'Brilha nas pedras escuras da ilha.' },
  ouro:      { nome: 'Pepita de Ouro',   icone: '🪙', stack: 64, tipo: 'recurso', desc: 'Raro. A tempestade parou o tempo — e ouro some junto.' },
  fruta:     { nome: 'Fruta da Ilha',    icone: '🍒', stack: 32, tipo: 'comida',   desc: 'Suculenta. Restaura um pouco de fome e sede.', fome: 10, sede: 6 },
  carne_crua:{ nome: 'Carne Crua',      icone: '🥩', stack: 16, tipo: 'comida',   desc: 'Comível, mas melhor assada na fogueira.', fome: 14, sede: 0, risco: true },
  carne_assada:{ nome: 'Carne Assada',   icone: '🍗', stack: 16, tipo: 'comida',   desc: 'Churrasco de náufrago. Restaura bem.', fome: 38, sede: 0 },
  couro:     { nome: 'Couro',            icone: '🟫', stack: 32, tipo: 'recurso', desc: 'Pele curtida — para bolsas e selos de caso.' },
  soro:      { nome: 'Soro do Sono',     icone: '🧪', stack: 16, tipo: 'recurso', desc: 'Extraído dos cogumelos do pântano. Adormece bichos.' },
  bala:      { nome: 'Balas',            icone: '🔴', stack: 48, tipo: 'municao', desc: 'Munição do revólver. Uso com parcimônia.' },
  cantil:    { nome: 'Cantil',           icone: '🥤', stack: 1,  tipo: 'utilitario', desc: 'Guarda 3 goles d\'água. Reabasteça em qualquer lagoa.', usos: 3 },

  // ferramentas — madeira
  machado_madeira:   { nome: 'Machado de Galho',    icone: '🪓', stack: 1, tipo: 'ferramenta', dano: 7,  torpor: 4,  dur: 70,  colher: 'madeira', forca: 1.0, desc: 'Corta árvores e serve de arma improvisada.' },
  picareta_madeira:  { nome: 'Picareta de Galho',   icone: '⛏️', stack: 1, tipo: 'ferramenta', dano: 6,  torpor: 4,  dur: 70,  colher: 'pedra',  forca: 1.0, desc: 'Extrai pedra das rochas da praia.' },
  // ferramentas — pedra
  machado_pedra:     { nome: 'Machado de Pedra',    icone: '🪓', stack: 1, tipo: 'ferramenta', dano: 11, torpor: 6,  dur: 150, colher: 'madeira', forca: 1.6, desc: 'Corte firme para quem tem pressa.' },
  picareta_pedra:    { nome: 'Picareta de Pedra',   icone: '⛏️', stack: 1, tipo: 'ferramenta', dano: 10, torpor: 6,  dur: 150, colher: 'pedra',  forca: 1.6, desc: 'Quebra rocha e minério rústico.' },
  // ferramentas — ferro
  machado_ferro:     { nome: 'Machado de Ferro',    icone: '🪓', stack: 1, tipo: 'ferramenta', dano: 16, torpor: 8,  dur: 340, colher: 'madeira', forca: 2.4, desc: 'Padrão ouro (quase) da carpintaria.' },
  picareta_ferro:    { nome: 'Picareta de Ferro',   icone: '⛏️', stack: 1, tipo: 'ferramenta', dano: 15, torpor: 8,  dur: 340, colher: 'pedra',  forca: 2.4, desc: 'Arranca ferro e até pepitas.' },

  // combate / utilitários
  porrete:      { nome: 'Porrete Soporífero', icone: '🏏', stack: 1, tipo: 'ferramenta', dano: 5,  torpor: 16, dur: 90,  desc: 'Nocauteia bichos sem matá-los. Essencial para domar.' },
  lanco_ferro:  { nome: 'Lança de Ferro',     icone: '🔱', stack: 1, tipo: 'ferramenta', dano: 22, torpor: 2,  dur: 200, desc: 'Alcance e dano para defesa séria.' },
  estilingue:   { nome: 'Estilingue',         icone: '🥏', stack: 1, tipo: 'ferramenta', dano: 6,  torpor: 10, dur: 120, ranged: 'pedra', desc: 'Atira pedrinhas. Boa para incomodar de longe.' },
  revolvel:     { nome: 'Revólver .38',       icone: '🔫', stack: 1, tipo: 'ferramenta', dano: 26, torpor: 3,  dur: 400, ranged: 'bala', desc: 'Da antiga polícia. Disparo com bala.' },
  bola:         { nome: 'Bola de Pescoço',    icone: '🪢', stack: 4, tipo: 'ferramenta', dano: 2,  torpor: 0,  dur: 1, ranged: 'bola', desc: 'Prende o alvo por 9 segundos. Clássico.' },
  dardo_soro:   { nome: 'Dardo Soporífero',   icone: '💉', stack: 8, tipo: 'ferramenta', dano: 4,  torpor: 45, dur: 1,  ranged: 'dardo', desc: 'Sonífero confiável. Precisa de Soro do Sono.' },
};

// ─────────────── RECEITAS ───────────────
// est: null | 'fogueira' | 'bancada'  (estação exigida)
// nv: nível mínimo · pts: pontos de engrama · place: entra em modo construção
export const RECEITAS = [
  // básicas (bancada não exigida)
  { id: 'machado_madeira',   out: ['machado_madeira', 1],  custo: [['madeira', 6], ['fibra', 4]],        nv: 1,  pts: 1, est: null },
  { id: 'picareta_madeira',  out: ['picareta_madeira', 1], custo: [['madeira', 6], ['fibra', 4]],        nv: 1,  pts: 1, est: null },
  { id: 'porrete',           out: ['porrete', 1],          custo: [['madeira', 8]],                      nv: 2,  pts: 1, est: null },
  { id: 'estilingue',        out: ['estilingue', 1],       custo: [['madeira', 5], ['fibra', 8], ['couro', 2]], nv: 3, pts: 1, est: null },
  { id: 'cantil',            out: ['cantil', 1],           custo: [['couro', 4], ['fibra', 6]],          nv: 3,  pts: 1, est: null },
  { id: 'carne_assada',      out: ['carne_assada', 1],     custo: [['carne_crua', 1]],                   nv: 1,  pts: 0, est: 'fogueira', repete: true },
  { id: 'fogueira',          out: ['__fogueira', 1],       custo: [['madeira', 10], ['pedra', 6]],       nv: 2,  pts: 1, est: null, place: true, nome: 'Fogueira' },

  // meio de jogo
  { id: 'machado_pedra',     out: ['machado_pedra', 1],    custo: [['madeira', 4], ['pedra', 8], ['fibra', 6]],  nv: 4, pts: 2, est: null },
  { id: 'picareta_pedra',    out: ['picareta_pedra', 1],   custo: [['madeira', 4], ['pedra', 8], ['fibra', 6]],  nv: 4, pts: 2, est: null },
  { id: 'bancada',           out: ['__bancada', 1],        custo: [['madeira', 14], ['pedra', 8]],        nv: 5,  pts: 1, est: null, place: true, nome: 'Bancada de Trabalho' },
  { id: 'cabana',            out: ['__cabana', 1],         custo: [['madeira', 30], ['fibra', 20], ['couro', 6]], nv: 6, pts: 2, est: null, place: true, nome: 'Cabana' },
  { id: 'bola',              out: ['bola', 2],             custo: [['fibra', 10], ['pedra', 4]],         nv: 6,  pts: 1, est: null, repete: true },
  { id: 'machado_ferro',     out: ['machado_ferro', 1],    custo: [['madeira', 4], ['ferro', 10], ['couro', 4]], nv: 9, pts: 3, est: 'bancada' },
  { id: 'picareta_ferro',    out: ['picareta_ferro', 1],   custo: [['madeira', 4], ['ferro', 10], ['couro', 4]], nv: 9, pts: 3, est: 'bancada' },
  { id: 'lanco_ferro',       out: ['lanco_ferro', 1],      custo: [['madeira', 6], ['ferro', 8]],         nv: 10, pts: 2, est: 'bancada' },
  { id: 'dardo_soro',        out: ['dardo_soro', 4],       custo: [['soro', 1], ['fibra', 4], ['ferro', 2]], nv: 11, pts: 2, est: 'bancada', repete: true },
  { id: 'bala',              out: ['bala', 6],             custo: [['ferro', 3]],                        nv: 12, pts: 1, est: 'bancada', repete: true },
  { id: 'revolvel',          out: ['revolvel', 1],         custo: [['ferro', 14], ['ouro', 4], ['couro', 6]], nv: 14, pts: 4, est: 'bancada' },
];

// ─────────────── ESPÉCIES ───────────────
// tam: raio de colisão · hostil: 'nunca'|'sempre'|'noturno'
export const ESPECIES = {
  peru: {
    nome: 'Peru-Corredor', hp: 42, dano: 3, vel: 6.8, torporMax: 34, xp: 24,
    tam: 0.85, hostil: 'nunca', alimento: 'fruta', fuga: true,
    cor: '#9a968e', cor2: '#6f6a62',
    drops: [['carne_crua', 2], ['couro', 1]],
    desc: 'Pavo nervoso das ruas. Vira-se de costas e some.'
  },
  capivara: {
    nome: 'Capivara Chique', hp: 78, dano: 5, vel: 6.0, torporMax: 55, xp: 36,
    tam: 1.15, hostil: 'nunca', alimento: 'fruta', fuga: false,
    cor: '#b3ab9c', cor2: '#877f70',
    drops: [['carne_crua', 3], ['couro', 2]],
    desc: 'Herbívora pacífica. Excelente fonte de couro.'
  },
  tatu: {
    nome: 'Tatu-Bola', hp: 66, dano: 4, vel: 5.2, torporMax: 60, xp: 34,
    tam: 0.95, hostil: 'nunca', alimento: 'fruta', fuga: true, agacha: true,
    cor: '#a19a8d', cor2: '#6b655b',
    drops: [['carne_crua', 2], ['couro', 2], ['ferro', 2]],
    desc: 'Fecha em bola — dano recebido cai pela metade enquanto agachado.'
  },
  lobo: {
    nome: 'Lobo-Guará Rabugento', hp: 95, dano: 14, vel: 7.6, torporMax: 70, xp: 65,
    tam: 1.1, hostil: 'noturno', alimento: 'carne_crua', fuga: false,
    cor: '#8f8b86', cor2: '#4a453f',
    drops: [['carne_crua', 3], ['couro', 2]],
    desc: 'Caça ao anoitecer. Domá-lo exige paciência e carne.'
  },
  jacare: {
    nome: 'Jacaré-do-Swat', hp: 120, dano: 17, vel: 4.6, torporMax: 95, xp: 80,
    tam: 1.45, hostil: 'sempre', alimento: 'carne_crua', fuga: false, agua: true,
    cor: '#7d847a', cor2: '#575d54',
    drops: [['carne_crua', 4], ['couro', 3]],
    desc: 'Rei da lagoa. Fica nas margens esperando um tolo.'
  },
  gato_sombrio: {
    nome: 'Gato das Meia-Noites', hp: 340, dano: 24, vel: 8.4, torporMax: 0, xp: 320,
    tam: 1.9, hostil: 'sempre', alimento: null, fuga: false, boss: true,
    cor: '#17131d', cor2: '#0c0a10',
    drops: [],
    desc: 'A sombra que engoliu as horas. Só aparece na noite, na praça.'
  },
};

export const DIAS_SEMANA = ['Domingo', 'Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado'];

// XP necessário do nível `lvl` para o próximo
export function xpProximo(lvl) { return CFG.XP_BASE + lvl * CFG.XP_MULT; }

// valida dados (usado em testes)
export function validarDados() {
  const erros = [];
  for (const [id, it] of Object.entries(ITENS))
    if (!it.nome || !it.icone) erros.push(`item inválido: ${id}`);
  for (const r of RECEITAS) {
    if (!ITENS[r.out[0]] && !String(r.out[0]).startsWith('__')) erros.push(`receita ${r.id} produz item inexistente`);
    for (const [id] of r.custo) if (!ITENS[id]) erros.push(`receita ${r.id} consome item inexistente: ${id}`);
    if (r.nv < 1) erros.push(`receita ${r.id} nível inválido`);
  }
  for (const [id, e] of Object.entries(ESPECIES)) {
    if (!(e.hp > 0 && e.vel > 0)) erros.push(`espécie inválida: ${id}`);
    if (e.alimento && !ITENS[e.alimento]) erros.push(`espécie ${id} alimento inexistente`);
  }
  return erros;
}
