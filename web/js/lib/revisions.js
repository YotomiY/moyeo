// Révisions réparties avant un contrôle : fonctions pures, testées par tests/organisation.test.mjs.
import { ajouterJours, ecart } from './format.js';

/** Le texte n'y figure pas : le professeur peut le corriger. */
export const cleExamen = (matiere, date) => `${matiere}|${date}`;

/**
 * Jours conseillés, du premier au dernier, au plus un par jour. S'il y a le
 * temps, les séances s'espacent (J-1, J-3, J-6, J-10…) : revoir plusieurs fois
 * de loin en loin retient mieux que tout la veille. Sinon elles sont réparties.
 */
export function joursDeRevision(base, examen, nombre) {
  const dispo = ecart(base, examen);
  if (dispo <= 0 || nombre <= 0) return [];
  const n = Math.min(nombre, dispo);
  let ecarts = Array.from({ length: n }, (_, i) => ((i + 1) * (i + 2)) / 2);
  if (ecarts.at(-1) > dispo) {
    ecarts = n === 1 ? [1] : ecarts.map((_, i) => 1 + Math.round((i * (dispo - 1)) / (n - 1)));
  }
  return ecarts.reverse().map(e => ajouterJours(examen, -e));
}

/** Nombre de séances proposé selon le temps qui reste. */
export function seancesConseillees(base, examen) {
  const j = ecart(base, examen);
  return j < 1 ? 0 : j <= 2 ? 1 : j <= 5 ? 2 : j <= 9 ? 3 : j <= 14 ? 4 : 5;
}

export const faites = plan => plan.seances.filter(s => s.faite).length;

/** Séances passées sans être cochées. */
export const manquees = (plan, base) => plan.seances.filter(s => !s.faite && s.jour < base).length;

/**
 * Garde les séances faites et répartit `nombre` autres d'ici au contrôle.
 * Par défaut, celles qui restent. Trop tard pour déplacer quoi que ce soit :
 * les séances ne changent pas.
 */
export function repartir(seances, base, examen, nombre) {
  const gardees = seances.filter(s => s.faite);
  const debut = gardees.some(s => s.jour === base) ? ajouterJours(base, 1) : base;
  const jours = joursDeRevision(debut, examen, nombre ?? seances.length - gardees.length);
  if (!jours.length) return seances;
  return [...gardees, ...jours.map(jour => ({ jour, faite: false }))].sort((a, b) => a.jour.localeCompare(b.jour));
}
