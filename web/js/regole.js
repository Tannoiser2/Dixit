// Dati fissi condivisi con il tabellone (scripts/regole.gd): mazzi e colori dei conigli.
export const MAZZI = [
  ['base', 'Dixit', 148], ['odyssey', 'Odyssey', 84], ['journey', 'Journey', 84], ['quest', 'Quest', 84],
  ['origins', 'Origins', 84], ['daydreams', 'Daydreams', 84], ['memories', 'Memories', 84],
  ['revelations', 'Revelations', 84], ['harmonies', 'Harmonies', 84], ['mirrors', 'Mirrors', 84],
  ['anniversary', '10° Anniversario', 84], ['mnk', 'Museo di Cracovia', 84], ['ceremonie', 'Cérémonie', 84],
  ['disney', 'Disney', 90], ['stella', 'Stella', 84], ['kids', 'Dixit Kids', 84],
];
export const COLORI = ['#d8403a', '#3b6fd6', '#f2c230', '#4aa556', '#f08fb8', '#8a5bc7', '#f08a2e', '#f4f1ea'];
export const NOMI_COLORI = ['rosso', 'blu', 'giallo', 'verde', 'rosa', 'viola', 'arancio', 'bianco'];

export function fileCarta(id) {
  let t = 0;
  for (const [m, , n] of MAZZI) {
    if (id < t + n) return `carte/${m}/${String(id - t).padStart(3, '0')}.webp`;
    t += n;
  }
  return 'carte/dorso.webp';
}
