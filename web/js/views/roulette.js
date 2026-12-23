import { esc, f } from '../lib/format.js';
import { iconeMatiere } from '../lib/matiere.js';
import { jitter, positionCible, valeurSur20, valeursRoulette } from '../lib/roulette.js';

const DUREE = 13000;
const TAILLE = 64;
/** Part parcourue : départ vif, puis de plus en plus lent jusqu'à l'arrêt. */
const elan = t => 1 - (1 - t) ** 2.8;
const PAS_DEFAUT = 92;

let hote = null;
let minuteurs = [];
let surEchap = null;

const affichage = valeur =>
  Number.isInteger(valeur) ? String(valeur) : valeur.toFixed(1).replace('.', ',');

function nettoyer() {
  minuteurs.forEach(clearTimeout);
  minuteurs = [];
  if (surEchap) document.removeEventListener('keydown', surEchap);
  surEchap = null;
  if (hote) hote.remove();
  hote = null;
  document.body.style.overflow = '';
}

/** Ouvre la roulette d'une note et appelle `onFin` une fois la note révélée. */
export function ouvrirRoulette(note, { onFin } = {}) {
  nettoyer();
  const graine = Math.floor(Math.random() * 1e9);
  const { valeurs, index } = valeursRoulette(note, { graine, taille: TAILLE });

  hote = document.createElement('div');
  hote.className = 'roulette';
  hote.id = 'roulette';
  hote.setAttribute('role', 'dialog');
  hote.setAttribute('aria-modal', 'true');
  hote.setAttribute('aria-labelledby', 'roulette-titre');
  hote.innerHTML = `
    <div class="roulette-voile" data-roulette="fermer"></div>
    <div class="roulette-panneau">
      ${iconeMatiere(note.matiere, 'geante')}
      <p class="eyebrow">Nouvelle note</p>
      <h3 id="roulette-titre">${esc(note.matiere)}</h3>
      <p class="roulette-sous" id="roulette-sous">Une note vient d'arriver. Lance la roulette pour la découvrir.</p>
      <div class="roulette-scene">
        <div class="roulette-fenetre">
          <div class="roulette-bande" id="roulette-bande">${valeurs
            .map(
              (valeur, i) =>
                `<span class="roulette-carte"${i === index ? ' data-cible="1"' : ''} style="--i:${i}"><b>${affichage(valeur)}</b></span>`,
            )
            .join('')}</div>
          <span class="roulette-axe" aria-hidden="true"></span>
        </div>
      </div>
      <p class="roulette-resultat" id="roulette-resultat" aria-live="polite"></p>
      <div class="roulette-pied">
        <button class="btn" type="button" id="roulette-lancer">Lancer la roulette</button>
        <button class="btn ghost" type="button" data-roulette="fermer">Plus tard</button>
      </div>
    </div>`;
  document.body.appendChild(hote);
  document.body.style.overflow = 'hidden';

  const bande = hote.querySelector('#roulette-bande');
  const fenetre = hote.querySelector('.roulette-fenetre');
  const lancer = hote.querySelector('#roulette-lancer');
  const resultat = hote.querySelector('#roulette-resultat');
  const sous = hote.querySelector('#roulette-sous');

  hote.querySelectorAll('[data-roulette="fermer"]').forEach(element => {
    element.addEventListener('click', nettoyer);
  });
  surEchap = evenement => {
    if (evenement.key !== 'Escape') return;
    evenement.preventDefault();
    nettoyer();
  };
  document.addEventListener('keydown', surEchap);
  lancer.focus({ preventScroll: true });

  let parti = false;
  let arrive = false;

  const confettis = () => {
    const scene = hote?.querySelector('.roulette-scene');
    if (!scene) return;
    for (let i = 0; i < 24; i += 1) {
      const bout = document.createElement('i');
      bout.className = 'roulette-confetti';
      bout.style.setProperty('--x', `${Math.round(Math.random() * 100)}%`);
      bout.style.setProperty('--dx', `${Math.round((Math.random() - 0.5) * 240)}px`);
      bout.style.setProperty('--r', `${Math.round(Math.random() * 360)}deg`);
      bout.style.setProperty('--d', `${(Math.random() * 0.45).toFixed(2)}s`);
      bout.style.setProperty('--t', `${(0.8 + Math.random() * 0.7).toFixed(2)}s`);
      scene.appendChild(bout);
    }
  };

  const atterrir = () => {
    if (arrive || !hote) return;
    arrive = true;
    bande.querySelector('[data-cible="1"]')?.classList.add('cible');
    hote.classList.add('gagne');
    lancer.hidden = true;
    const fermer = hote.querySelector('button[data-roulette="fermer"]');
    if (fermer) {
      fermer.disabled = false;
      fermer.textContent = 'Fermer';
    }
    resultat.innerHTML = `<b>${f(valeurSur20(note))}</b><small>/20</small>`;
    sous.textContent = `${note.matiere} · note révélée`;
    confettis();
    minuteurs.push(
      setTimeout(() => {
        nettoyer();
        onFin?.();
      }, 1800),
    );
  };

  const mesurer = () => {
    const carte = bande.firstElementChild;
    if (!carte) return PAS_DEFAUT;
    const style = getComputedStyle(bande);
    const ecart = parseFloat(style.columnGap || style.gap) || 0;
    const largeur = carte.getBoundingClientRect().width;
    return largeur > 0 ? largeur + ecart : PAS_DEFAUT;
  };

  lancer.addEventListener('click', () => {
    if (parti) return;
    parti = true;
    lancer.disabled = true;
    hote.querySelectorAll('[data-roulette="fermer"]').forEach(bouton => {
      bouton.disabled = true;
    });
    sous.textContent = 'La roulette tourne…';
    const pas = mesurer();
    const x = positionCible({
      index,
      pas,
      fenetre: fenetre.clientWidth,
      jitter: jitter(graine, pas),
    });
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      bande.style.transform = `translate3d(${x}px,0,0)`;
      atterrir();
      return;
    }
    const depart = performance.now();
    const avancer = instant => {
      if (!hote) return;
      const t = Math.min(1, (instant - depart) / DUREE);
      bande.style.transform = `translate3d(${x * elan(Math.max(0, t))}px,0,0)`;
      if (t < 1) requestAnimationFrame(avancer);
    };
    requestAnimationFrame(avancer);
    // Une minuterie, pas l'animation : elle s'arrête quand l'onglet est caché.
    minuteurs.push(setTimeout(() => {
      bande.style.transform = `translate3d(${x}px,0,0)`;
      atterrir();
    }, DUREE + 100));
  });
}
