// Cantine et informations de l'établissement.
import { esc, ajouterJours, capitalise, dateCourte, dateLongue, lundi } from '../lib/format.js';
import { svg, chev } from '../lib/dom.js';
import { aujourdhui } from '../state.js';
import { vide } from '../composants.js';

const repasHtml = r => {
  const ajd = r.date === aujourdhui();
  return `<article class="card repas${ajd ? ' ajd' : ''}"><div class="ligne"><h3 class="grow">${esc(capitalise(dateLongue(r.date)))}</h3>${ajd ? '<span class="chip accent">aujourd\'hui</span>' : ''}${r.soir ? '<span class="chip">dîner</span>' : ''}</div>
    <ul>${r.plats.map(p => `<li>${p.map(esc).join(' <em>ou</em> ')}</li>`).join('')}</ul></article>`;
};

export const cantine = {
  rendre(s) {
    const semaine = s.semaineMenus || lundi(aujourdhui());
    return `<div class="daynav card">
        <button class="nav-btn" type="button" data-action="semaine-menus" data-jour="${ajouterJours(semaine, -7)}" aria-label="Semaine précédente">${svg('<path d="M14.5 6 8.5 12l6 6"/>', 2)}</button>
        <div class="jour-courant"><b>Semaine du ${esc(dateCourte(semaine))}</b></div>
        <button class="nav-btn" type="button" data-action="semaine-menus" data-jour="${ajouterJours(semaine, 7)}" aria-label="Semaine suivante">${svg('<path d="m9.5 6 6 6-6 6"/>', 2)}</button>
      </div>${s.menus?.length ? `<div class="grid large">${s.menus.map(repasHtml).join('')}</div>` : vide('Aucun menu publié cette semaine.', 'Cantine')}`;
  },
};

export const informations = {
  rendre(s) {
    if (!s.informations?.length) return vide('Aucune information publiée par ton établissement.', 'Informations');
    return `<div class="list">${s.informations
      .map(
        (i, index) => `<button type="button" class="item info${i.lue ? '' : ' non-lue'}" data-action="information" data-index="${index}">
          <i class="point"${i.lue ? '' : ' role="img" aria-label="Non lue"'}></i><span class="grow"><b>${esc(i.titre || 'Information')}</b><small>${[i.auteur, i.date ? dateCourte(i.date) : ''].filter(Boolean).map(esc).join(' · ')}</small></span>${i.sondage ? '<span class="chip accent">sondage</span>' : ''}${chev}</button>`,
      )
      .join('')}</div>`;
  },
};
