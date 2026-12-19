// Barramento de eventos simples (desacopla sistemas).

const ouvintes = new Map();

export const bus = {
  on(evt, fn) {
    if (!ouvintes.has(evt)) ouvintes.set(evt, new Set());
    ouvintes.get(evt).add(fn);
    return () => ouvintes.get(evt)?.delete(fn);
  },
  emit(evt, payload) {
    const set = ouvintes.get(evt);
    if (set) for (const fn of [...set]) { try { fn(payload); } catch (e) { console.error(`[bus:${evt}]`, e); } }
  },
  clear(evt) { if (evt) ouvintes.delete(evt); else ouvintes.clear(); },
};
