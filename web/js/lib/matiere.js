// Couleur et icône de chaque matière, comme dans l'application iOS.
import { sansAccents } from './texte.js';

const TRAITS = {
  fonction: '<path d="M4 20c3 0 3-16 6-16M6 11h6"/><path d="m13 12 6 8M19 12l-6 8"/>',
  atome: '<circle cx="12" cy="12" r="1.4"/><ellipse cx="12" cy="12" rx="9" ry="3.8"/><ellipse cx="12" cy="12" rx="9" ry="3.8" transform="rotate(60 12 12)"/><ellipse cx="12" cy="12" rx="9" ry="3.8" transform="rotate(120 12 12)"/>',
  feuille: '<path d="M5 19C4 10 9 4 20 4c0 11-6 16-13 14"/><path d="M4 21c2-6 6-9 10-11"/>',
  cerveau: '<path d="M12 5a3 3 0 0 0-5.5 1.5A3.2 3.2 0 0 0 5 12a3.3 3.3 0 0 0 2 5.5A2.8 2.8 0 0 0 12 19z"/><path d="M12 5a3 3 0 0 1 5.5 1.5A3.2 3.2 0 0 1 19 12a3.3 3.3 0 0 1-2 5.5A2.8 2.8 0 0 1 12 19z"/>',
  livre: '<path d="M12 6.5C10 5 7 4.5 3.5 4.8v13C7 17.5 10 18 12 19.5c2-1.5 5-2 8.5-1.7v-13C17 4.5 14 5 12 6.5z"/><path d="M12 6.5v13"/>',
  globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c5 5 5 12 0 17M12 3.5c-5 5-5 12 0 17"/>',
  bulle: '<path d="M4 5h16v11h-8l-4.5 4v-4H4z"/><path d="M8.5 13 12 7.5l3.5 5.5M9.8 11.2h4.4"/>',
  sport: '<circle cx="15" cy="4.8" r="1.8"/><path d="m6 9 4-2 4 2-2.5 5 4 2.5-1 4.5M11.5 14 9 17H5M14 9l2.5 2.5H20"/>',
  courbe: '<path d="M4 4v16h16"/><path d="m7.5 14.5 4-4 3 2.5 5-6"/>',
  ecran: '<rect x="3.5" y="4.5" width="17" height="11.5" rx="2"/><path d="M9 20h6M12 16v4"/>',
  musique: '<circle cx="7" cy="17.5" r="2.5"/><circle cx="17" cy="15.5" r="2.5"/><path d="M9.5 17.5V6l10-2v11.5"/>',
  palette: '<path d="M12 3.5a8.5 8.5 0 1 0 0 17c2 0 2-1.5 1.3-2.6-.8-1.4.2-2.9 1.7-2.9h2.5c1.8 0 3-1.3 3-3.2 0-4.6-3.8-8.3-8.5-8.3z"/><path d="M7.5 12h.01M9.5 8h.01M14 7.5h.01"/>',
  colonnes: '<path d="M3.5 9 12 4l8.5 5zM5 20h14M7 9.5v8M12 9.5v8M17 9.5v8"/>',
};

const CONNUS = [
  [['math'], 'bleu', 'fonction'],
  [['physi', 'chimie'], 'violet', 'atome'],
  [['svt', 'vie et', 'biolog'], 'vert', 'feuille'],
  [['philo'], 'indigo', 'cerveau'],
  [['franc', 'lettres', 'litter'], 'orange', 'livre'],
  [['hist', 'geo', 'emc', 'moral'], 'brun', 'globe'],
  [['angl', 'espagn', 'allem', 'ital', 'chinois', 'langue'], 'rose', 'bulle'],
  [['econom', 'ses'], 'sarcelle', 'courbe'],
  [['nsi', 'numer', 'inform', 'techno', 'snt', 'ingenieur'], 'cyan', 'ecran'],
  [['musi'], 'menthe', 'musique'],
  [['art', 'cinema', 'theatre'], 'menthe', 'palette'],
  [['latin', 'grec'], 'brun', 'colonnes'],
];
const RESERVE = ['bleu', 'violet', 'vert', 'orange', 'rose', 'sarcelle', 'indigo', 'rouge'];

export function styleMatiere(matiere) {
  const nom = sansAccents(matiere);
  // « Éducation physique et sportive » n'est pas de la physique.
  if (nom.includes('sporti') || nom === 'eps') return { couleur: 'var(--c-rouge)', icone: 'sport' };
  const connu = CONNUS.find(([mots]) => mots.some(m => nom.startsWith(m) || nom.includes(` ${m}`)));
  if (connu) return { couleur: `var(--c-${connu[1]})`, icone: connu[2] };
  const somme = [...nom].reduce((s, c) => s + c.codePointAt(0), 0);
  return { couleur: `var(--c-${RESERVE[somme % RESERVE.length]})`, icone: 'livre' };
}

export const teinte = matiere => styleMatiere(matiere).couleur;

export const iconeMatiere = (matiere, classe = '') => {
  const { couleur, icone } = styleMatiere(matiere);
  return `<span class="ico-matiere ${classe}" style="--k:${couleur}" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">${TRAITS[icone]}</svg></span>`;
};
