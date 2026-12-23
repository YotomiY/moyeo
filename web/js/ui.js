import { visibles, vue as decrire } from './lib/vues.js';
import { esc, ico } from './lib/format.js';

let minuteurToast;
let minuteurDetail;
/** Élément à qui rendre le focus quand la fiche se ferme. */
let origine = null;

const $ = id => document.getElementById(id);

export function toast(texte) {
  const el = $('toast');
  if (!el) return;
  el.textContent = texte;
  el.classList.add('on');
  clearTimeout(minuteurToast);
  minuteurToast = setTimeout(() => el.classList.remove('on'), 4200);
}

/** Menu : barre latérale sur ordinateur, barre flottante de cinq boutons sur téléphone. */
export function rendreNav(vue, options) {
  const nav = $('nav');
  const sections = visibles(options).filter(v => !v.cachee || v.principal);
  const cle = sections.map(v => v.id).join();
  if (nav.dataset.cle !== cle) {
    nav.dataset.cle = cle;
    let groupe = '';
    nav.querySelector('.nav-liens').innerHTML = sections
      .map(v => {
        const titre = v.groupe && v.groupe !== groupe ? `<p class="nav-groupe">${esc(v.groupe)}</p>` : '';
        groupe = v.groupe ?? groupe;
        const classes = [v.principal ? 'principal' : '', v.cachee ? 'mobile' : ''].filter(Boolean).join(' ');
        return `${titre}<a href="/?vue=${v.id}" data-vue="${v.id}" class="${classes}">${ico(v.id)}<span>${esc(v.nom)}</span></a>`;
      })
      .join('');
  }
  // « Amis » s'ouvre depuis le planning : c'est lui qui reste allumé.
  const allumee = decrire(vue)?.parent || vue;
  const principale = decrire(allumee)?.principal;
  nav.querySelectorAll('[data-vue]').forEach(lien => {
    const actif = lien.dataset.vue === allumee;
    lien.classList.toggle('on', actif);
    // Sur téléphone, les sections secondaires se trouvent dans « Plus ».
    lien.classList.toggle('dedans', lien.dataset.vue === 'Plus' && !principale);
    if (actif) lien.setAttribute('aria-current', 'page');
    else lien.removeAttribute('aria-current');
  });
}

export function rendreEtat(texte, genre = 'accent') {
  const el = $('etat');
  el.className = `chip ${genre} pill`;
  el.textContent = texte;
}

export const detailOuvert = () => !$('detail').hidden && !$('detail').classList.contains('ferme');

export function ouvrirDetail({ titre, sous, icone = '', corps }) {
  const sheet = $('detail');
  const deja = detailOuvert();
  const repere = deja ? JSON.stringify({ ...document.activeElement?.dataset }) : '';
  if (!deja) origine = document.activeElement;
  clearTimeout(minuteurDetail);
  $('detail-titre').textContent = titre;
  $('detail-sous').textContent = sous;
  $('detail-icone').innerHTML = icone;
  $('detail-corps').innerHTML = corps;
  sheet.hidden = false;
  sheet.classList.remove('ferme');
  document.body.style.overflow = 'hidden';
  $('app').inert = true;
  // Même fiche redessinée : le focus reste où il était.
  const pareil = repere.length > 2 && [...sheet.querySelectorAll('button, input, select')].find(e => JSON.stringify({ ...e.dataset }) === repere && !e.disabled);
  const premier = sheet.querySelector('#detail-corps input:not([type="radio"], [type="checkbox"])');
  (pareil || (window.matchMedia('(pointer: fine)').matches && premier) || $('detail-fermer')).focus({ preventScroll: true });
}

export function fermerDetail() {
  const sheet = $('detail');
  if (!detailOuvert()) return;
  sheet.classList.add('ferme');
  $('app').inert = false;
  document.body.style.overflow = '';
  if (origine?.isConnected) origine.focus({ preventScroll: true });
  minuteurDetail = setTimeout(() => {
    sheet.hidden = true;
    sheet.classList.remove('ferme');
  }, 200);
}
