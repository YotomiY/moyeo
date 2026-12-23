// Toutes les sections du site : une seule liste pour le menu, les liens et la page « Plus ».

/**
 * `principal` : présente dans la barre du téléphone. `option` : masquée tant que
 * l'élève ne l'active pas dans Réglages. `cachee` : ouverte depuis une autre section.
 */
export const VUES = [
  { id: 'Accueil', nom: 'Accueil', groupe: '', principal: true },
  { id: 'Planning', nom: 'Planning', groupe: '', principal: true },
  { id: 'Devoirs', nom: 'Devoirs', groupe: '', principal: true },
  { id: 'Objectifs', nom: 'Objectifs', groupe: '', detail: 'Viser et simuler une note', couleur: 'rouge', principal: true },
  { id: 'Notes', nom: 'Mes notes', groupe: '', detail: "Toute l'année", couleur: 'indigo' },
  { id: 'Revisions', nom: 'Révisions', groupe: 'Réussir', detail: 'Avant chaque contrôle', couleur: 'menthe' },
  { id: 'Bac', nom: 'Bac', groupe: 'Réussir', detail: 'Note et mention estimées', couleur: 'brun' },
  { id: 'Reveil', nom: 'Réveil', groupe: 'Au lycée', detail: 'Selon ton premier cours', couleur: 'cyan' },
  { id: 'Cantine', nom: 'Cantine', groupe: 'Au lycée', detail: 'Menus de la semaine', couleur: 'vert', option: 'cantine' },
  { id: 'Informations', nom: 'Informations', groupe: 'Au lycée', detail: 'De ton établissement', couleur: 'sarcelle' },
  { id: 'Absences', nom: 'Absences', groupe: 'Au lycée', detail: 'Retards et punitions', couleur: 'rose' },
  { id: 'Classement', nom: 'Classement', groupe: 'Et aussi', detail: 'Entre amis', couleur: 'orange' },
  { id: 'Orientation', nom: 'Orientation', groupe: 'Et aussi', detail: 'Formations Parcoursup', couleur: 'violet' },
  { id: 'Reglages', nom: 'Réglages', groupe: 'Et aussi', detail: 'Thème, alertes, compte', couleur: 'gris' },
  { id: 'Plus', nom: 'Plus', cachee: true, principal: true },
  { id: 'Partage', nom: 'Amis', cachee: true, parent: 'Planning' },
  { id: 'Admin', nom: 'Administration', cachee: true },
];

export const vue = id => VUES.find(v => v.id === id);

/** Sections proposées dans les menus. `options` : celles que l'élève a activées. */
export const visibles = options => VUES.filter(v => !v.option || options[v.option]);
