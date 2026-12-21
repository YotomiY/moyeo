import { VUES, ico } from './lib/format.js';

let minuteurToast;
let minuteurSheet;
let minuteurDetail;

export function toast(texte) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = texte;
  el.classList.add('on');
  clearTimeout(minuteurToast);
  minuteurToast = setTimeout(() => el.classList.remove('on'), 4200);
}

export function rendreNav(vue) {
  const nav = document.getElementById('nav');
  if (!nav) return;
  const actuel = nav.querySelector('button.on')?.dataset.vue;
  if (actuel === vue && nav.querySelectorAll('button[data-vue]').length === VUES.length) return;
  nav.innerHTML = VUES.map(
    nom =>
      `<button type="button" data-vue="${nom}" class="${nom === vue ? 'on' : ''}"${
        nom === vue ? ' aria-current="page"' : ''
      }>${ico(nom)}<span>${nom}</span></button>`,
  ).join('');
  requestAnimationFrame(() => nav.classList.add('pret'));
}

export function placerLueur() {
  /* L'ancien halo animé a été retiré : l'onglet actif est signalé par un trait. */
}

export function rendreEtat(texte, genre = 'accent') {
  const el = document.getElementById('etat');
  if (!el) return;
  el.className = `chip ${genre} pill`;
  el.textContent = texte;
}

const overlays = () =>
  ['sheet', 'detail'].filter(id => {
    const el = document.getElementById(id);
    return el && !el.hidden;
  }).length;

const majScroll = () => {
  document.body.style.overflow = overlays() ? 'hidden' : '';
};

export function ouvrirSheet(ouvert) {
  const sheet = document.getElementById('sheet');
  const bouton = document.getElementById('menu');
  if (!sheet) return;
  clearTimeout(minuteurSheet);
  if (ouvert) {
    sheet.hidden = false;
    sheet.classList.remove('ferme');
    bouton?.setAttribute('aria-expanded', 'true');
  } else if (!sheet.hidden) {
    sheet.classList.add('ferme');
    minuteurSheet = setTimeout(() => {
      sheet.hidden = true;
      sheet.classList.remove('ferme');
    }, 160);
    bouton?.setAttribute('aria-expanded', 'false');
  }
  majScroll();
}

export function ouvrirDetail({ titre, sous, teinte, corps }) {
  const sheet = document.getElementById('detail');
  if (!sheet) return;
  clearTimeout(minuteurDetail);
  document.getElementById('detail-titre').textContent = titre;
  document.getElementById('detail-sous').textContent = sous;
  document.getElementById('detail-dot').style.setProperty('--k', teinte || 'var(--accent)');
  document.getElementById('detail-corps').innerHTML = corps;
  sheet.hidden = false;
  sheet.classList.remove('ferme');
  majScroll();
  document.getElementById('detail-fermer')?.focus({ preventScroll: true });
}

export function fermerDetail() {
  const sheet = document.getElementById('detail');
  if (!sheet || sheet.hidden) return;
  sheet.classList.add('ferme');
  clearTimeout(minuteurDetail);
  minuteurDetail = setTimeout(() => {
    sheet.hidden = true;
    sheet.classList.remove('ferme');
    majScroll();
  }, 160);
}

export function majNotifEtat(texte) {
  const el = document.getElementById('notif-etat');
  if (el) el.textContent = texte;
}
