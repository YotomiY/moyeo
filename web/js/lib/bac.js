// Simulateur du bac : fonctions pures, testées par tests/organisation.test.mjs.
// Coefficients de la session 2027 : épreuve anticipée de mathématiques (2), grand oral
// à 8 en voie générale et 12 en voie technologique (arrêté du 10 juin 2025).
import { sansAccents } from './texte.js';

/** `motifs` : débuts de mots qui désignent la matière dans PRONOTE. Vide : à choisir. */
export function epreuves(r) {
  const generale = r.voie === 'generale';
  const liste = [];
  const finale = (id, nom, coef, classe, motifs = []) =>
    liste.push({ id, nom, coef, classe, motifs, exclus: [], continu: false });
  const continu = (id, nom, coef, classe, motifs = [], exclus = []) =>
    liste.push({ id, nom, coef, classe, motifs, exclus, continu: true });
  // Une moitié en première, l'autre en terminale.
  const deuxAnnees = (id, nom, coef, motifs, exclus) => {
    continu(`${id}-1`, `${nom} (1re)`, coef, 'premiere', motifs, exclus);
    continu(`${id}-t`, `${nom} (terminale)`, coef, 'terminale', motifs, exclus);
  };

  finale('francais-ecrit', 'Français, écrit', 5, 'premiere', ['franc', 'lettres']);
  finale('francais-oral', 'Français, oral', 5, 'premiere', ['franc', 'lettres']);
  finale('maths', 'Mathématiques, épreuve anticipée', 2, 'premiere', ['math']);
  finale('philo', 'Philosophie', generale ? 8 : 4, 'terminale', ['philo']);
  finale('oral', 'Grand oral', generale ? 8 : 12, 'terminale');
  finale('spe-1', 'Spécialité 1', 16, 'terminale');
  finale('spe-2', 'Spécialité 2', 16, 'terminale');

  deuxAnnees('histoire', 'Histoire-géographie', 3, ['hist'], ['geopol']);
  deuxAnnees('lva', 'Langue vivante A', 3, ['angl']);
  deuxAnnees('lvb', 'Langue vivante B', 3, ['espagn', 'allem', 'ital', 'portug', 'chinois', 'arabe', 'russe', 'occitan', 'catalan']);
  if (generale) {
    deuxAnnees('scientifique', 'Enseignement scientifique', 3, ['enseignement scient', 'ens. scient', 'ens scient', 'scientifique']);
  } else {
    deuxAnnees('maths-cc', 'Mathématiques', 3, ['math']);
  }
  continu('eps', 'EPS (terminale)', 6, 'terminale', ['eps', 'e.p.s', 'education phys', 'ed. phys', 'ed.phys', 'sport']);
  deuxAnnees('emc', 'Enseignement moral et civique', 1, ['emc', 'enseignement moral', 'ens. moral', 'education civ']);
  continu('abandonnee', 'Spécialité arrêtée en 1re', 8, 'premiere');
  for (let i = 1; i <= r.options; i += 1) continu(`option-${i}`, `Option ${i}`, 2, 'terminale');
  return liste;
}

/** Ce qu'un élève de terminale a déjà : épreuves anticipées et spécialité arrêtée. */
export const notesDePremiere = epreuves({ voie: 'generale', options: 0 }).filter(e =>
  ['francais-ecrit', 'francais-oral', 'maths', 'abandonnee'].includes(e.id),
);

export function resultat(r, moyennes) {
  const lignes = epreuves(r).map(epreuve => {
    if (r.notes[epreuve.id] != null) return { epreuve, valeur: r.notes[epreuve.id], saisie: true };
    const choix = r.matieres[epreuve.id];
    if (choix != null) return { epreuve, valeur: moyennes[choix] ?? null, matiere: choix || null };
    // Les moyennes de l'année en cours ne disent rien de l'autre année.
    if (epreuve.classe !== r.classe) return { epreuve, valeur: null };
    const trouvee = Object.keys(moyennes)
      .filter(m => {
        const nom = sansAccents(m);
        const contient = motif => nom.startsWith(motif) || nom.includes(` ${motif}`);
        return epreuve.motifs.some(contient) && !epreuve.exclus.some(x => nom.includes(x));
      })
      // « Mathématiques » plutôt que « Mathématiques expertes ».
      .sort((a, b) => a.length - b.length || a.localeCompare(b))[0];
    return { epreuve, valeur: moyennes[trouvee] ?? null, matiere: trouvee ?? null };
  });
  const remplies = lignes.filter(l => l.valeur != null);
  const remplis = remplies.reduce((s, l) => s + l.epreuve.coef, 0);
  const points = remplies.reduce((s, l) => s + l.epreuve.coef * l.valeur, 0);
  const total = lignes.reduce((s, l) => s + l.epreuve.coef, 0);
  return {
    lignes,
    remplis,
    total,
    moyenne: remplis ? points / remplis : null,
    /** Moyenne à obtenir sur tout ce qui n'est pas rempli pour finir à `seuil`. */
    necessaire: seuil => (total > remplis ? (seuil * total - points) / (total - remplis) : null),
  };
}

export const mention = m =>
  m >= 18 ? 'Très bien, félicitations du jury'
  : m >= 16 ? 'Mention très bien'
  : m >= 14 ? 'Mention bien'
  : m >= 12 ? 'Mention assez bien'
  : m >= 10 ? 'Admis, sans mention'
  : m >= 8 ? 'Rattrapage'
  : 'Non admis';
