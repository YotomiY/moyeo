// Lever, départ et cours du moment : fonctions pures, testées par tests/organisation.test.mjs.
import { ajouterJours, minutes } from './format.js';

export function matinees(cours, base, reglages, jours = 7) {
  const fin = ajouterJours(base, jours - 1);
  const premiers = new Map();
  for (const c of cours) {
    const jour = c.debut.slice(0, 10);
    if (c.annule || jour < base || jour > fin) continue;
    if (!premiers.has(jour) || c.debut < premiers.get(jour).debut) premiers.set(jour, c);
  }
  return [...premiers]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([jour, c]) => {
      const depart = Math.max(0, minutes(c.debut) - reglages.trajet);
      return { jour, cours: c, depart, reveil: Math.max(0, depart - reglages.preparation) };
    });
}

/** Cours en train d'avoir lieu, ou prochain de la journée. `maintenant` en minutes. */
export function prochainCours(cours, jour, maintenant) {
  const c = cours
    .filter(x => !x.annule && x.debut.slice(0, 10) === jour && minutes(x.fin) > maintenant)
    .sort((a, b) => a.debut.localeCompare(b.debut))[0];
  if (!c) return null;
  const [debut, fin] = [minutes(c.debut), minutes(c.fin)];
  return debut > maintenant
    ? { cours: c, part: null, reste: debut - maintenant }
    : { cours: c, part: (maintenant - debut) / Math.max(1, fin - debut), reste: fin - maintenant };
}
