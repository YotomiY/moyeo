import { aujourdhui } from './state.js';
import { vue as decrire } from './lib/vues.js';

/** Anciennes adresses. */
const ALIAS = { Simulateur: 'Objectifs' };
const DATE = /^\d{4}-\d{2}-\d{2}$/;

export function lireUrl() {
  const params = new URLSearchParams(location.search);
  const demandee = params.get('vue');
  const vue = ALIAS[demandee] || demandee;
  const jour = params.get('jour');
  return {
    vue: decrire(vue) ? vue : 'Accueil',
    matiere: vue === 'Notes' ? params.get('matiere') || '' : '',
    jour: DATE.test(jour || '') ? jour : null,
  };
}

export function ecrireUrl({ vue, jour, matiere }, remplacer = false) {
  const params = new URLSearchParams();
  if (vue && vue !== 'Accueil') params.set('vue', vue);
  if (vue === 'Planning' && jour && jour !== aujourdhui()) params.set('jour', jour);
  if (vue === 'Notes' && matiere) params.set('matiere', matiere);
  const requete = params.toString();
  const url = requete ? `/?${requete}` : '/';
  const etat = { vue, jour, matiere };
  if (remplacer) history.replaceState(etat, '', url);
  else history.pushState(etat, '', url);
}

export function installerRouteur(aller) {
  window.addEventListener('popstate', () => {
    const { vue, jour, matiere } = lireUrl();
    aller(vue, { jour, matiere, remplacer: true, historique: false });
  });
}
