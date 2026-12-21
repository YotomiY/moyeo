import { isoJour } from './lib/format.js';

export const state = {
  eleve: '',
  periode: null,
  periodes: [],
  notes: [],
  revelees: [],
  devoirs: [],
  cours: [],
  prefs: { objectif: 14, modeAmis: 'clic' },
  faits: {},
  sim: [],
  jour: isoJour(new Date()),
  vue: 'Accueil',
  modePlanning: 'jour',
  periodeChoisie: '',
  demo: false,
  enLigne: true,
  horsLigne: false,
  chargement: false,
  abonnes: 0,
  veille: false,
  partages: [],
  code: '',
  dureePartage: 7,
  notesPartage: false,
  filtreMatiere: '',
  admin: false,
  adminComptes: null,
  amis: [],
  amisCours: [],
  classement: { matieres: [], ignores: [] },
};

export const aujourdhui = () => isoJour(new Date());

export const objectif = () => {
  const valeur = Number(state.prefs.objectif);
  return Number.isFinite(valeur) && valeur > 0 ? valeur : 14;
};

export const fait = devoir => state.faits[`${devoir.matiere}${devoir.date}${devoir.texte}`] ?? devoir.fait;

export const coursDuJour = jour => state.cours.filter(c => c.debut.slice(0, 10) === jour);
