import { signature } from './lib/roulette.js';

const CLE = 'moyeo-cache-v2';
const CLE_REVELEES = 'moyeo-revelees-v1';

export function lireRevelees(eleve) {
  try {
    const brut = localStorage.getItem(CLE_REVELEES);
    if (!brut) return null;
    const donnees = JSON.parse(brut);
    const liste = donnees?.[eleve];
    return Array.isArray(liste) ? liste : null;
  } catch {
    return null;
  }
}

export function ecrireRevelees(eleve, liste) {
  try {
    const brut = localStorage.getItem(CLE_REVELEES);
    const donnees = brut ? JSON.parse(brut) : {};
    donnees[eleve] = liste;
    localStorage.setItem(CLE_REVELEES, JSON.stringify(donnees));
  } catch {
    /* quota dépassé ou stockage désactivé */
  }
}

/**
 * Notes déjà révélées pour cet élève. Au premier passage, toutes les notes
 * existantes sont considérées comme vues : seules les suivantes passent par la
 * roulette.
 */
export function reveleesInitiales(eleve, notes) {
  const connu = lireRevelees(eleve);
  if (connu) return connu;
  const liste = notes.filter(note => note.note != null).map(signature);
  ecrireRevelees(eleve, liste);
  return liste;
}

export function sauver(state) {
  try {
    localStorage.setItem(
      CLE,
      JSON.stringify({
        le: Date.now(),
        eleve: state.eleve,
        periode: state.periode,
        notes: state.notes,
        devoirsPronote: state.devoirsPronote,
        cours: state.cours,
        joursConnus: [...state.joursConnus],
        conges: state.conges,
        carnet: state.carnet,
        prefs: state.prefs,
        faits: state.faits,
      }),
    );
  } catch {
    /* quota dépassé ou stockage désactivé */
  }
}

export function restaurer() {
  try {
    const brut = localStorage.getItem(CLE);
    if (!brut) return null;
    const donnees = JSON.parse(brut);
    if (!donnees || !Array.isArray(donnees.notes)) return null;
    return donnees;
  } catch {
    return null;
  }
}
