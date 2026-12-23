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

export const controle = d =>
  d.controle ?? /contr[ôo]le|[ée]valuation|interro|\bDS\b/i.test(d.texte || '');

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

export const classe20 = n => (n.classe == null || !n.sur ? null : (n.classe / n.sur) * 20);

const verdict = x =>
  x <= 0 ? { etat: 'atteint' } : x > 20 + 1e-9 ? { etat: 'impossible' } : { etat: 'note', note: Math.min(20, x) };

/**
 * Note à obtenir à chacun des `nombre` prochains contrôles de `matiere` pour
 * que la moyenne de cette matière atteigne `objectif`.
 */
export function besoin(notes, matiere, objectif, { coef = 1, nombre = 1 } = {}) {
  const poids = coef * nombre;
  if (!(poids > 0)) return null;
  let coefs = 0;
  let points = 0;
  for (const n of valides(notes)) {
    if (n.matiere !== matiere) continue;
    coefs += n.coef ?? 1;
    points += v20(n) * (n.coef ?? 1);
  }
  return verdict((objectif * (coefs + poids) - points) / poids);
}

/** Même question pour la moyenne générale. */
export function besoinGeneral(notes, matiere, objectif, { coef = 1, nombre = 1 } = {}) {
  if (!(coef * nombre > 0)) return null;
  const x = noteCible(notes, matiere, coef * nombre, objectif);
  return x == null ? null : verdict(x);
}

const empreinte = n => [n.matiere, n.date, n.note, n.sur, n.coef ?? 1].join('|');

/**
 * Réunit les notes de plusieurs périodes, de la plus récente à la plus
 * ancienne. Trimestres et année se recoupent : une note présente dans
 * plusieurs périodes n'est gardée qu'une fois, mais deux notes identiques
 * d'une même période restent deux.
 */
export function fusionner(periodes) {
  const gardees = new Map();
  const sortie = [];
  for (const notes of periodes) {
    const vues = new Map();
    for (const n of notes) {
      const s = empreinte(n);
      vues.set(s, (vues.get(s) ?? 0) + 1);
      if (vues.get(s) <= (gardees.get(s) ?? 0)) continue;
      gardees.set(s, vues.get(s));
      sortie.push(n);
    }
  }
  return sortie.sort((a, b) => String(b.date).localeCompare(String(a.date)));
}

export function meilleurJour(notes) {
  const jours = {};
  for (const n of tri(notes)) {
    const jour = new Date(`${n.date}T12:00:00`).toLocaleDateString('fr-FR', { weekday: 'long' });
    (jours[jour] ??= []).push(v20(n));
  }
  const moyenne = liste => liste.reduce((a, x) => a + x, 0) / liste.length;
  return Object.entries(jours)
    .map(([jour, liste]) => ({ jour, moyenne: moyenne(liste) }))
    .sort((a, b) => b.moyenne - a.moyenne)[0];
}
