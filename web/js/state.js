import { isoJour, minutes } from './lib/format.js';
import { cle } from './lib/grades.js';
import { lireReglage } from './lib/appareil.js';
import { decompte, reprise, sansCours } from './lib/vacances.js';

/** Ce que l'élève ajoute lui-même. Mêmes champs que le serveur (models.Carnet). */
export const carnetVide = () => ({
  taches: [],
  plans: [],
  objectifs: {},
  reveil: { actif: false, preparation: 45, trajet: 20, depart: true, sautes: [] },
  bac: { voie: 'generale', classe: 'terminale', options: 0, notes: {}, matieres: {} },
  rappel: { actif: false, heure: 18 },
});

export const state = {
  eleve: '',
  periode: null,
  periodes: [],
  notes: [],
  notesCourantes: [],
  toutesNotes: null,
  revelees: [],
  /** Devoirs de PRONOTE, puis ceux de l'élève : voir `assembler`. */
  devoirs: [],
  devoirsPronote: [],
  cours: [],
  /** Jours dont l'emploi du temps a été lu, même vides. */
  joursConnus: new Set(),
  conges: [],
  carnet: carnetVide(),
  menus: null,
  semaineMenus: '',
  informations: null,
  absences: null,
  prefs: { objectif: 14 },
  /** Sections facultatives affichées dans ce navigateur. */
  options: { cantine: lireReglage('cantine', false) === true },
  faits: {},
  sim: [],
  jour: isoJour(new Date()),
  vue: 'Accueil',
  matiere: '',
  enCours: false,
  erreurVue: '',
  rechercheNotes: '',
  viser: { generale: false, nombre: 1, coef: 1 },
  modePlanning: window.matchMedia('(min-width: 861px)').matches ? 'semaine' : 'jour',
  periodeChoisie: '',
  demo: false,
  enLigne: true,
  horsLigne: false,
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
  /** Lundi de la semaine lue pour `amisCours`. */
  amisLundi: '',
  /** Amis affichés à côté de mon emploi du temps. */
  amisAffiches: [].concat(lireReglage('amis-affiches', [])),
  classement: { matieres: [], ignores: [] },
};

export const aujourdhui = () => isoJour(new Date());

export const maintenant = () => minutes(new Date().toTimeString().slice(0, 5));

export const objectif = () => {
  const valeur = Number(state.prefs.objectif);
  return Number.isFinite(valeur) && valeur > 0 ? valeur : 14;
};

export const objectifDe = matiere => state.carnet.objectifs[matiere] ?? objectif();

export const fait = devoir => (devoir.tache ? devoir.fait : (state.faits[cle(devoir)] ?? devoir.fait));

export const coursDuJour = jour => state.cours.filter(c => c.debut.slice(0, 10) === jour);

/** Toutes les notes connues : l'année si elle a été lue, sinon la période affichée. */
export const notesAnnee = () => state.toutesNotes ?? state.notes;

/** Vrai si l'on sait qu'il n'y a pas cours, et non qu'il reste à charger. */
export const connu = jour => state.demo || state.joursConnus.has(jour) || coursDuJour(jour).length > 0;

export const enVacances = jour => connu(jour) && sansCours(state.cours, jour);

export const compteARebours = jour => decompte({ conges: state.conges, cours: state.cours, base: jour, connu });

export const prochaineReprise = jour => {
  const d = compteARebours(jour);
  return d?.type === 'reprise' ? d.jour : reprise(state.cours, jour, connu);
};
