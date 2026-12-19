// Persistência: configurações + save de partida (localStorage).

const K_SAVE = 'patosonho_save_v1';
const K_CFG = 'patosonho_cfg_v1';

export const DEFAULT_CFG = {
  som: 80, musica: 70, camera: 80,
  qualidade: 'auto', vibracao: 1, fps: 0, mao: 'direita',
};

export const Config = {
  dados: { ...DEFAULT_CFG },
  carregar() {
    try {
      const raw = localStorage.getItem(K_CFG);
      if (raw) Object.assign(this.dados, JSON.parse(raw));
    } catch (e) { /* silencioso */ }
    return this.dados;
  },
  salvar() {
    try { localStorage.setItem(K_CFG, JSON.stringify(this.dados)); } catch (e) {}
  },
  set(chave, valor) { this.dados[chave] = valor; this.salvar(); },
};

export function salvarPartida(estado) {
  try {
    localStorage.setItem(K_SAVE, JSON.stringify({ t: Date.now(), v: 1, ...estado }));
    return true;
  } catch (e) { console.warn('save falhou', e); return false; }
}

export function carregarPartida() {
  try {
    const raw = localStorage.getItem(K_SAVE);
    if (!raw) return null;
    const d = JSON.parse(raw);
    return d && d.v === 1 ? d : null;
  } catch (e) { return null; }
}

export function temPartida() { return !!carregarPartida(); }
export function apagarPartida() { try { localStorage.removeItem(K_SAVE); } catch (e) {} }
