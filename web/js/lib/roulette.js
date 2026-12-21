// Roulette de notes : fonctions pures, testées par tests/roulette.test.mjs.

const arrondi = valeur => Math.round(valeur * 2) / 2;

/** Identifiant stable d'une note, pour savoir si elle a déjà été révélée. */
export const signature = note =>
  [note.matiere, note.date, note.note, note.sur, note.coef ?? 1].join('|');

/** Une note reçue reste verrouillée tant que sa signature n'est pas révélée. */
export const estVerrouillee = (note, revelees = []) =>
  Boolean(note) && note.note != null && !revelees.includes(signature(note));

export const valeurSur20 = note =>
  Math.max(0, Math.min(20, arrondi(((note.note ?? 0) / (note.sur || 20)) * 20)));

const hasard = graine => {
  let etat = graine >>> 0;
  return () => {
    etat = (etat + 0x6d2b79f5) >>> 0;
    let t = etat;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
};

/**
 * Bande de la roulette : des notes plausibles autour de la vraie valeur, avec
 * la vraie note placée à l'index cible (quelques cartes restent après elle).
 */
export function valeursRoulette(note, { graine = 1, taille = 26 } = {}) {
  const cible = valeurSur20(note);
  const index = Math.max(0, taille - 5);
  const pool = [];
  for (let ecart = -3; ecart <= 3; ecart += 0.5) {
    const valeur = arrondi(cible + ecart);
    if (ecart !== 0 && valeur >= 0 && valeur <= 20) pool.push(valeur);
  }
  const tirage = hasard(graine);
  const valeurs = [];
  for (let i = 0; i < taille; i += 1) {
    if (i === index) {
      valeurs.push(cible);
      continue;
    }
    valeurs.push(pool[Math.floor(tirage() * pool.length)] ?? cible);
  }
  return { valeurs, cible, index };
}

/** Décalage horizontal qui amène la carte `index` sous l'indicateur central. */
export const positionCible = ({ index, pas, fenetre, jitter: decalage = 0 }) =>
  fenetre / 2 - (index * pas + pas / 2) + decalage;

/** Léger décalage aléatoire pour que la carte ne soit jamais parfaitement centrée. */
export const jitter = (graine, pas) => (hasard(graine)() - 0.5) * pas * 0.14;
