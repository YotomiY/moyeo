import { aujourdhui } from './state.js';

export const VUES = [
  'Accueil',
  'Planning',
  'Devoirs',
  'Classement',
  'Simulateur',
  'Orientation',
  'Partage',
  'Admin',
];

const DATE = /^\d{4}-\d{2}-\d{2}$/;

export function lireUrl() {
  const params = new URLSearchParams(location.search);
  const vue = params.get('vue');
  const jour = params.get('jour');
  return {
    vue: VUES.includes(vue) ? vue : 'Accueil',
    jour: DATE.test(jour || '') ? jour : null,
  };
}

export function ecrireUrl({ vue, jour }, remplacer = false) {
  const params = new URLSearchParams();
  if (vue && vue !== 'Accueil') params.set('vue', vue);
  if (vue === 'Planning' && jour && jour !== aujourdhui()) params.set('jour', jour);
  const requete = params.toString();
  const url = requete ? `/?${requete}` : '/';
  const etat = { vue, jour };
  if (remplacer) history.replaceState(etat, '', url);
  else history.pushState(etat, '', url);
}

export function installerRouteur(aller) {
  window.addEventListener('popstate', () => {
    const { vue, jour } = lireUrl();
    aller(vue, { jour, remplacer: true, historique: false });
  });
}
