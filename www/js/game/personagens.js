// ═══════════════════════════════════════════════════════
// PERSONAGENS — catálogo do elenco (dados puros).
// Nada fora deste arquivo assume qual personagem está
// ativo: systems/hud/screens/main leem por id.
// ═══════════════════════════════════════════════════════
import { criarRelogio } from '../art/characters.js';

// moeda do jogo — definida em um lugar só
export const MOEDA = { id: 'moeda', nome: 'Moeda' };

export const PERSONAGENS = [
  {
    id: 'relogio',
    nome: 'O Relógio',
    lore: 'Um relógio de bolso náufrago — o último que ainda anda. A tempestade parou os ponteiros de todos os outros; os dele ainda marcam o tempo que sobrou na ilha.',
    modelo: criarRelogio,
    perks: [],
  },
];

export function personagemPorId(id) {
  return PERSONAGENS.find((p) => p.id === id) || PERSONAGENS[0];
}
