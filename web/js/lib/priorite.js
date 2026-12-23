// Priorités et regroupement des devoirs : fonctions pures, testées par tests/priorite.test.mjs.
import { controle } from './grades.js';

const REGLES = [
  { rang: 0, motif: /math/i },
  { rang: 1, motif: /physi|chimie/i },
  { rang: 2, motif: /philo/i },
];

export const LIBELLES = ['Priorité 1', 'Priorité 2', 'Priorité 3', 'Autre'];

export const rang = matiere => {
  const nom = String(matiere ?? '');
  const regle = REGLES.find(r => r.motif.test(nom));
  return regle ? regle.rang : 3;
};

export const etiquette = matiere => LIBELLES[rang(matiere)];

export const joursRestants = (date, aujourdhui) =>
  Math.round((new Date(`${date}T12:00:00`) - new Date(`${aujourdhui}T12:00:00`)) / 864e5);

export function urgence(date, aujourdhui) {
  const reste = joursRestants(date, aujourdhui);
  if (reste < 0) return { niveau: 'passe', texte: 'échéance passée', reste };
  if (reste === 0) return { niveau: 'jour', texte: "aujourd'hui", reste };
  if (reste === 1) return { niveau: 'demain', texte: 'demain', reste };
  return { niveau: reste <= 3 ? 'proche' : 'loin', texte: `dans ${reste} jours`, reste };
}

/** Regroupe les devoirs par jour, dans l'ordre chronologique puis par priorité. */
export function grouper(devoirs, aujourdhui, limite = null) {
  const liste = devoirs
    .map((devoir, index) => ({ devoir, index }))
    .filter(({ devoir }) => (limite ? devoir.date <= limite : true))
    .sort(
      (a, b) =>
        a.devoir.date.localeCompare(b.devoir.date) ||
        rang(a.devoir.matiere) - rang(b.devoir.matiere) ||
        String(a.devoir.texte).localeCompare(String(b.devoir.texte), 'fr'),
    );

  const jours = [];
  for (const entree of liste) {
    const dernier = jours.at(-1);
    if (dernier && dernier.jour === entree.devoir.date) dernier.devoirs.push(entree);
    else jours.push({ jour: entree.devoir.date, devoirs: [entree] });
  }
  return jours;
}

/** Contrôles annoncés dans les devoirs ou l'emploi du temps, du plus proche au plus lointain. */
export function evaluations(devoirs, cours, debut, fin = '9999') {
  const liste = [];
  devoirs.forEach((d, index) => {
    if (controle(d) && d.date >= debut && d.date <= fin)
      liste.push({ type: 'devoir', index, matiere: d.matiere, date: d.date, texte: d.texte });
  });
  cours.forEach((c, index) => {
    const date = c.debut.slice(0, 10);
    if (c.controle && !c.annule && date >= debut && date <= fin)
      liste.push({ type: 'cours', index, matiere: c.matiere, date, texte: 'Contrôle en cours' });
  });
  return liste.sort((a, b) => a.date.localeCompare(b.date) || rang(a.matiere) - rang(b.matiere));
}
