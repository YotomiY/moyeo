// Calculs de notes : fonctions pures, sans dépendance, testées par tests/grades.test.mjs.

export const valides = notes => notes.filter(n => n.note != null && n.sur && !n.bonus);

export const v20 = n => (n.note / n.sur) * 20;

export function moy(notes, val = v20) {
  const cumul = {};
  for (const n of valides(notes)) {
    const v = val(n);
    if (v == null || Number.isNaN(v)) continue;
    const ligne = (cumul[n.matiere] ??= [0, 0]);
    const coef = n.coef ?? 1;
    ligne[0] += v * coef;
    ligne[1] += coef;
  }
  const par = {};
  for (const matiere in cumul) {
    if (cumul[matiere][1]) par[matiere] = cumul[matiere][0] / cumul[matiere][1];
  }
  const valeurs = Object.values(par);
  return {
    par,
    gen: valeurs.length ? valeurs.reduce((s, x) => s + x, 0) / valeurs.length : null,
  };
}

export const tri = notes => valides(notes).slice().sort((a, b) => String(a.date).localeCompare(String(b.date)));

export const controle = d => /contr[ôo]le|[ée]valuation|interro|\bDS\b/i.test(d.texte || '');

export const cle = d => `${d.matiere}${d.date}${d.texte}`;

export function ecartType(valeurs) {
  if (!valeurs.length) return null;
  const moyenne = valeurs.reduce((s, x) => s + x, 0) / valeurs.length;
  return Math.sqrt(valeurs.reduce((s, x) => s + (x - moyenne) ** 2, 0) / valeurs.length);
}

/** Note à obtenir dans `matiere` pour atteindre `objectif` de moyenne générale. */
export function noteCible(notes, matiere, coef, objectif) {
  const avec = x => moy([...notes, { matiere, note: x, sur: 20, coef }]).gen;
  const bas = avec(0);
  const haut = avec(20);
  if (bas == null || haut == null || Math.abs(haut - bas) < 1e-9) return null;
  return ((objectif - bas) / (haut - bas)) * 20;
}

/** Moyenne cumulée après chaque note, pour la courbe d'accueil. */
export function progression(notes) {
  const ordonnees = tri(notes);
  return ordonnees
    .map((_, i) => moy(ordonnees.slice(0, i + 1)).gen)
    .filter(v => v != null);
}
