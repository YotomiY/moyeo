// Où en est chaque ami dans sa journée. Mêmes règles que statutAmi dans MoyeoCore/Planning.swift.
import { hhmm, minutes } from './format.js';

export const nomAmi = ami => ami.libelle || ami.eleve || 'Ami';

/** Cours maintenus d'un ami ce jour-là, en minutes et dans l'ordre. */
const plages = (ami, jour) =>
  (ami.cours || [])
    .filter(c => !c.annule && c.debut.slice(0, 10) === jour)
    .map(c => ({ debut: minutes(c.debut), fin: minutes(c.fin) }))
    .sort((a, b) => a.debut - b.debut);

/** `maintenant` en minutes si `jour` est aujourd'hui, sinon null. */
export function statutAmi(ami, jour, maintenant = null) {
  if (ami.erreur) return { texte: 'indisponible', etat: 'inconnu' };
  const cours = plages(ami, jour);
  if (!cours.length) return { texte: 'pas de cours', etat: 'libre' };
  const debut = cours[0].debut;
  const fin = Math.max(...cours.map(c => c.fin));
  if (maintenant == null || maintenant < debut) return { texte: `${hhmm(debut)} – ${hhmm(fin)}`, etat: 'prevu' };
  if (maintenant >= fin) return { texte: 'a fini', etat: 'libre' };
  const actuel = cours.filter(c => c.debut <= maintenant && maintenant < c.fin);
  if (actuel.length) return { texte: `en cours → ${hhmm(Math.max(...actuel.map(c => c.fin)))}`, etat: 'cours' };
  return { texte: `libre → ${hhmm(cours.find(c => c.debut > maintenant).debut)}`, etat: 'libre' };
}
