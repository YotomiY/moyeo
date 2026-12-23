// Vacances, reprise et compte à rebours : fonctions pures, testées par tests/organisation.test.mjs.
// Même logique que l'application iOS (Vacances.swift et Conges.swift).
import { ajouterJours, ecart, lundi } from './format.js';

/** Vrai si aucun cours n'a lieu ce jour-là. Un cours annulé ne compte pas. */
export const sansCours = (cours, jour) => !cours.some(c => !c.annule && c.debut.slice(0, 10) === jour);

/**
 * Premier jour de cours après `jour`. S'arrête au premier jour inconnu, plutôt
 * que d'annoncer une date de reprise fausse.
 */
export function reprise(cours, jour, connu) {
  const jours = new Set(cours.filter(c => !c.annule).map(c => c.debut.slice(0, 10)));
  for (let i = 1; i <= 90; i += 1) {
    const j = ajouterJours(jour, i);
    if (jours.has(j)) return j;
    if (!connu(j)) return null;
  }
  return null;
}

/** Vrai si les deux semaines à partir de `base` ont cinq jours de suite sans cours. */
export function pauseProche(cours, base) {
  let suite = 0;
  for (let i = 0; i < 14; i += 1) {
    suite = sansCours(cours, ajouterJours(base, i)) ? suite + 1 : 0;
    if (suite >= 5) return true;
  }
  return false;
}

const finDeSemaine = jour => ecart(lundi(jour), jour) >= 5;

/**
 * Jours avant les vacances, ou avant la reprise : { type: 'vacances', nom, jour }
 * ou { type: 'reprise', jour }. PRONOTE donne le calendrier de l'établissement ;
 * à défaut, on le déduit de l'emploi du temps.
 */
export function decompte({ conges, cours, base, connu }) {
  // Un pont ou un jour férié ne fait pas des vacances.
  const vacances = conges
    .filter(c => ecart(c.debut, c.fin) >= 4)
    .sort((a, b) => a.debut.localeCompare(b.debut));
  // Le week-end qui précède en fait partie, sauf s'il y a cours.
  const debut = c => {
    let j = c.debut;
    for (let v = ajouterJours(j, -1); finDeSemaine(v) && sansCours(cours, v); v = ajouterJours(j, -1)) j = v;
    return j;
  };
  // Premier jour de classe ensuite : lu dans l'emploi du temps s'il est connu.
  const rentree = c => {
    const lu = reprise(cours, ajouterJours(c.fin, -1), connu);
    if (lu && ecart(c.fin, lu) <= 7) return lu;
    let j = ajouterJours(c.fin, 1);
    while (finDeSemaine(j)) j = ajouterJours(j, 1);
    return j;
  };
  if (sansCours(cours, base)) {
    const c = vacances.filter(v => debut(v) <= base).at(-1);
    if (c && base < rentree(c)) return { type: 'reprise', jour: rentree(c) };
    const retour = connu(base) ? reprise(cours, base, connu) : null;
    if (retour) {
      // Sans calendrier : au moins cinq jours de suite sans cours.
      let veille = ajouterJours(base, -1);
      while (connu(veille) && sansCours(cours, veille) && ecart(veille, base) < 7) veille = ajouterJours(veille, -1);
      if (ecart(veille, retour) > 5) return { type: 'reprise', jour: retour };
    }
  }
  const prochaines = vacances.find(v => debut(v) > base);
  if (prochaines) return { type: 'vacances', nom: prochaines.nom || null, jour: debut(prochaines) };
  let suite = 0;
  for (let i = 1; i <= 35; i += 1) {
    const j = ajouterJours(base, i);
    if (!connu(j)) return null;
    suite = sansCours(cours, j) ? suite + 1 : 0;
    if (suite === 5 && suite < i) return { type: 'vacances', nom: null, jour: ajouterJours(j, -4) };
  }
  return null;
}
