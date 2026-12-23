// Toutes les sections du site : une seule liste pour le menu, les liens et la page « Plus ».

/** `principal` : présente dans la barre du téléphone. */
export const VUES = [
  { id: 'Accueil', nom: 'Accueil', groupe: '', principal: true },
  { id: 'Planning', nom: 'Planning', groupe: '', principal: true },
  { id: 'Devoirs', nom: 'Devoirs', groupe: '', principal: true },
  { id: 'Notes', nom: 'Mes notes', groupe: '', detail: "Toute l'année", couleur: 'indigo' },
  { id: 'Revisions', nom: 'Révisions', groupe: 'Réussir', detail: 'Avant chaque contrôle', couleur: 'menthe' },
  { id: 'Objectifs', nom: 'Objectifs', groupe: 'Réussir', detail: 'Quelle note viser ?', couleur: 'rouge' },
  { id: 'Simulateur', nom: 'Simulateur', groupe: 'Réussir', detail: "Et si j'avais 15 ?", couleur: 'bleu' },
  { id: 'Bac', nom: 'Bac', groupe: 'Réussir', detail: 'Note et mention estimées', couleur: 'brun' },
  { id: 'Reveil', nom: 'Réveil', groupe: 'Au lycée', detail: 'Selon ton premier cours', couleur: 'cyan' },
  { id: 'Cantine', nom: 'Cantine', groupe: 'Au lycée', detail: 'Menus de la semaine', couleur: 'vert' },
  { id: 'Informations', nom: 'Informations', groupe: 'Au lycée', detail: 'De ton établissement', couleur: 'sarcelle' },
  { id: 'Absences', nom: 'Absences', groupe: 'Au lycée', detail: 'Retards et punitions', couleur: 'rose' },
  { id: 'Partage', nom: 'Amis', groupe: 'Et aussi', detail: 'Emplois du temps partagés', couleur: 'violet', principal: true },
  { id: 'Classement', nom: 'Classement', groupe: 'Et aussi', detail: 'Entre amis', couleur: 'orange' },
  { id: 'Orientation', nom: 'Orientation', groupe: 'Et aussi', detail: 'Formations Parcoursup', couleur: 'violet' },
  { id: 'Reglages', nom: 'Réglages', groupe: 'Et aussi', detail: 'Thème, alertes, compte', couleur: 'gris' },
  { id: 'Plus', nom: 'Plus', cachee: true, principal: true },
  { id: 'Admin', nom: 'Administration', cachee: true },
];

export const vue = id => VUES.find(v => v.id === id);
