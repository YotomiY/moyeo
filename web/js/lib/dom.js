import { esc } from './format.js';

export const svg = (trace, epaisseur = 1.8) =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${epaisseur}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${trace}</svg>`;

export const chev = `<span class="chev" aria-hidden="true">${svg('<path d="m9.5 6 6 6-6 6"/>', 2)}</span>`;

const TROMBONE = svg('<path d="m19 11-7.5 7.5a4.2 4.2 0 0 1-6-6L13 5a2.8 2.8 0 0 1 4 4l-7.4 7.4a1.4 1.4 0 0 1-2-2L14 8"/>');
const LIEN = svg('<path d="M10 14a4 4 0 0 0 6 .4l3-3a4 4 0 0 0-5.7-5.7L12 7"/><path d="M14 10a4 4 0 0 0-6-.4l-3 3a4 4 0 0 0 5.7 5.7L12 17"/>');

/**
 * Pièce jointe d'un devoir. L'adresse d'un fichier déposé dans PRONOTE ne vaut
 * que pour la session du serveur : c'est lui qui le télécharge.
 */
export function lienFichier(fichier) {
  let adresse = '';
  if (/^\/api\/v1\/devoirs\/fichier\?/.test(fichier.telechargement || '')) adresse = fichier.telechargement;
  else if (/^www\./i.test(fichier.url || '')) adresse = `https://${fichier.url}`;
  else if (/^https?:\/\//i.test(fichier.url || '') && !/\/FichiersExternes\//i.test(fichier.url)) adresse = fichier.url;
  if (!adresse) return '';
  const icone = adresse === fichier.telechargement ? TROMBONE : LIEN;
  return `<a class="fichier" href="${esc(adresse)}" target="_blank" rel="noopener noreferrer" data-stop="1">${icone}<span>${esc(fichier.nom || 'Pièce jointe')}</span></a>`;
}

export const fichiersHtml = devoir => {
  const liens = (devoir.fichiers || []).map(lienFichier).join('');
  return liens ? `<div class="files">${liens}</div>` : '';
};
