import { esc, dateCourte } from './format.js';
import { joursRestants } from './priorite.js';

export const chev =
  '<span class="chev" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m9.5 6 6 6-6 6"/></svg></span>';

export const lienFichier = x =>
  /^https:/.test(x.url)
    ? `<a href="${esc(x.url)}" target="_blank" rel="noopener">${esc(x.nom)}</a>`
    : '';

export const labelJour = (jour, base) => {
  const reste = joursRestants(jour, base);
  if (reste === 0) return "Aujourd'hui";
  if (reste === 1) return 'Demain';
  return dateCourte(jour);
};

export const sansAccents = texte =>
  String(texte ?? '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
