// Jeu de données fictif du bouton « Essayer la démo ».
import { state, aujourdhui, carnetVide } from './state.js';
import { ajouterJours, lundi } from './lib/format.js';
import { signature } from './lib/roulette.js';
import { poser } from './carnet.js';

export const TEXTE_INFORMATION =
  'Les portes du lycée ouvrent samedi de 9 h à 16 h. Des volontaires sont recherchés pour guider les visiteurs.';

export function installerDemo() {
  const jour = n => ajouterJours(aujourdhui(), n);
  const note = (matiere, valeur, classe, decalage) => ({
    matiere,
    note: valeur,
    classe,
    sur: 20,
    coef: 1,
    date: jour(decalage),
  });
  state.demo = true;
  state.eleve = 'Démo';
  state.periode = { nom: 'Trimestre 1', debut: jour(-60), fin: jour(30) };
  state.notes = [
    note('Maths', 11, 12, -20),
    note('Anglais', 15, 13, -10),
    note('Maths', 16, 12, -2),
    note('Histoire', 13, 12, -5),
    note('Physique', 16, 11, 0),
  ];
  state.revelees = state.notes.slice(0, -1).map(signature);
  state.devoirsPronote = [
    { matiere: 'Maths', texte: 'Contrôle sur les fonctions', date: jour(2), fait: false, fichiers: [] },
    { matiere: 'Anglais', texte: 'Lire le chapitre 4', date: jour(1), fait: false, fichiers: [] },
    { matiere: 'Physique', texte: 'Exercices 12 à 18 page 74', date: jour(1), fait: false, fichiers: [] },
    { matiere: 'Philosophie', texte: 'Lire le texte de Kant', date: jour(3), fait: false, fichiers: [] },
    { matiere: 'Histoire', texte: 'Contrôle sur la guerre froide', date: jour(12), fait: false, fichiers: [] },
  ];
  state.cours = [
    { matiere: 'Anglais', debut: `${jour(0)}T09:00`, fin: `${jour(0)}T10:00`, salle: 'B12', annule: false, controle: false, prof: 'Mme Durand' },
    { matiere: 'Maths', debut: `${jour(0)}T10:15`, fin: `${jour(0)}T11:15`, salle: 'A04', annule: false, controle: true, prof: 'M. Petit' },
    { matiere: 'Histoire', debut: `${jour(0)}T14:00`, fin: `${jour(0)}T15:00`, salle: 'C21', annule: true, controle: false, prof: '' },
    { matiere: 'Maths', debut: `${jour(1)}T08:00`, fin: `${jour(1)}T09:00`, salle: 'A04', annule: false, controle: false, prof: 'M. Petit' },
    { matiere: 'SVT', debut: `${jour(2)}T11:30`, fin: `${jour(2)}T12:30`, salle: 'Labo', annule: false, controle: false, prof: '' },
    { matiere: 'Français', debut: `${jour(3)}T09:00`, fin: `${jour(3)}T10:00`, salle: 'D02', annule: false, controle: false, prof: '' },
  ];
  state.prefs = { objectif: 14, modeAmis: 'clic' };
  state.faits = {};
  poser(carnetVide());
  state.sim = [];
  state.jour = aujourdhui();
  state.partages = [];
  state.code = '';
  state.dureePartage = 7;
  state.notesPartage = false;
  state.admin = false;
  state.adminComptes = null;
  state.absences = {
    absences: [
      { debut: `${jour(-6)}T08:00`, fin: `${jour(-6)}T12:00`, justifiee: true, heures: '4', jours: 0, motifs: ['Maladie'] },
    ],
    retards: [{ date: `${jour(-3)}T08:05`, minutes: 5, justifie: false, motifs: ['Transport'] }],
    punitions: [],
  };
  state.amis = [
    { id: 'demo-lea', libelle: 'Léa', url: '', code: '482913', notes: true, cree: '', maj: '' },
    { id: 'demo-tom', libelle: 'Tom', url: '', code: '715204', notes: false, cree: '', maj: '' },
  ];
  state.amisCours = [
    {
      id: 'demo-lea',
      libelle: 'Léa',
      eleve: 'Léa',
      erreur: '',
      cours: [
        { matiere: 'Maths', debut: `${jour(0)}T09:00`, fin: `${jour(0)}T11:00`, salle: 'A04', prof: 'M. Petit', classe: '2nde B', annule: false, controle: false, absent: false },
        { matiere: 'SVT', debut: `${jour(0)}T14:00`, fin: `${jour(0)}T16:00`, salle: 'Labo', prof: 'Mme Roux', classe: '2nde B', annule: false, controle: false, absent: false },
      ],
    },
    {
      id: 'demo-tom',
      libelle: 'Tom',
      eleve: 'Tom',
      erreur: '',
      cours: [
        { matiere: 'Français', debut: `${jour(0)}T10:00`, fin: `${jour(0)}T12:00`, salle: 'D02', prof: 'M. Blanc', classe: '2nde A', annule: false, controle: false, absent: false },
        { matiere: 'Anglais', debut: `${jour(0)}T15:00`, fin: `${jour(0)}T16:00`, salle: 'B12', prof: 'Mme Durand', classe: '2nde A', annule: false, controle: false, absent: false },
      ],
    },
  ];
  state.classement = {
    matieres: [
      { matiere: 'Anglais', rangs: [{ nom: 'Léa', moyenne: 16.5, moi: false }, { nom: 'Démo', moyenne: 15, moi: true }, { nom: 'Tom', moyenne: 11, moi: false }] },
      { matiere: 'Maths', rangs: [{ nom: 'Léa', moyenne: 17, moi: false }, { nom: 'Démo', moyenne: 13.5, moi: true }, { nom: 'Tom', moyenne: 9.5, moi: false }] },
    ],
    ignores: [],
  };
  state.conges = [{ nom: 'Vacances de printemps', debut: jour(20), fin: jour(34) }];
  state.semaineMenus = lundi(jour(0));
  state.menus = [
    [['Carottes râpées'], ['Poulet rôti', 'Omelette'], ['Riz'], ['Compote']],
    [['Taboulé'], ['Poisson pané'], ['Épinards'], ['Yaourt']],
    [['Soupe de légumes'], ['Lasagnes'], ['Salade'], ['Fruit']],
    [['Betteraves'], ['Curry de lentilles'], ['Semoule'], ['Crème dessert']],
    [['Œuf mayonnaise'], ['Hachis parmentier'], ['Salade'], ['Fruit']],
  ].map((plats, i) => ({ date: ajouterJours(state.semaineMenus, i), soir: false, plats }));
  state.informations = [
    { id: 'demo-1', titre: 'Journée portes ouvertes', auteur: 'La direction', date: jour(-1), lue: false, sondage: false },
    { id: 'demo-2', titre: 'Choix des spécialités', auteur: 'Vie scolaire', date: jour(-6), lue: true, sondage: true },
  ];
}
