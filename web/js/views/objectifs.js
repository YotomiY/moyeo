// Objectifs et simulateur réunis : les notes imaginaires changent aussitôt ce qu'il faut viser.
import { esc, f } from '../lib/format.js';
import { besoin, besoinGeneral, moy } from '../lib/grades.js';
import { iconeMatiere } from '../lib/matiere.js';
import { objectif, objectifDe } from '../state.js';
import { aide, besoinHtml, ligneReglage, pas, segments, vide } from '../composants.js';

const change = (avant, apres) =>
  Math.abs(apres - avant) < 0.005 ? f(avant) : `${f(avant)} <span aria-label="devient">→</span> <b class="${apres > avant ? 'hausse' : 'baisse'}">${f(apres)}</b>`;

const coefHtml = coef => f(coef).replace(/,?0+$/, '');

function bilanHtml(s, avant, apres) {
  const ecart = apres - avant;
  return `<div class="card bilan">
      <div class="grow"><span class="muet">${s.sim.length ? 'Moyenne simulée' : 'Moyenne générale'}</span>
        <p class="hero-note"><b>${f(apres)}</b><span>/20</span></p>
        ${s.sim.length ? `<p class="hero-ecart"><span class="chip ${ecart >= 0 ? 'up' : 'down'}">${ecart >= 0 ? '▲' : '▼'} ${f(Math.abs(ecart))}</span> au lieu de ${f(avant)}</p>` : '<p class="hero-ecart">Imagine une note pour voir ce qu\'elle change.</p>'}
      </div>
      <button type="button" class="btn ghost petit" data-action="objectif-general">Objectif ${f(objectif())}</button>
    </div>`;
}

const imaginairesHtml = s =>
  !s.sim.length
    ? ''
    : `<section style="--o:1"><div class="barre"><h2>Notes imaginaires</h2><button class="btn ghost petit" type="button" data-action="sim-vider">Tout effacer</button></div><div class="list">${s.sim
        .map(
          (x, i) => `<div class="item fixe">${iconeMatiere(x.matiere)}<span class="grow"><b>${esc(x.matiere)}</b><small>coef. ${coefHtml(x.coef)}</small></span><b class="note-valeur">${f(x.note)}<small>/20</small></b>
          <button type="button" class="btn ghost petit" data-action="sim-retirer" data-index="${i}" aria-label="Retirer ${f(x.note)} en ${esc(x.matiere)}">Retirer</button></div>`,
        )
        .join('')}</div></section>`;

export function rendre(s) {
  const { generale, nombre, coef } = s.viser;
  const avant = moy(s.notes);
  const toutes = [...s.notes, ...s.sim];
  const apres = moy(toutes);
  const noms = Object.keys(avant.par);
  if (!noms.length) return vide("Il faut au moins une note pour calculer ce qu'il te faut.", 'Objectifs');
  return `<div class="colonnes inverse"><div class="col">
      <section style="--o:0">${bilanHtml(s, avant.gen, apres.gen)}</section>
      ${imaginairesHtml(s)}
      <section style="--o:3"><h2>Prochains contrôles</h2><div class="card groupe">
        ${ligneReglage('Contrôles à venir', pas({ nom: 'Contrôles à venir', valeur: nombre, action: 'viser-nombre', min: nombre <= 1, max: nombre >= 6 }))}
        ${ligneReglage('Coefficient de chacun', `<input class="court" inputmode="decimal" data-change="viser-coef" value="${coefHtml(coef)}" aria-label="Coefficient de chacun">`)}
      </div></section>
    </div>
    <div class="col"><section style="--o:2">
      <div class="barre"><h2>${nombre > 1 ? 'Il te faut, à chacun' : 'Il te faut'}</h2>${segments({ nom: 'Objectif visé', action: 'viser', choix: [['', 'Par matière'], ['1', 'Moyenne générale']], actif: generale ? '1' : '' })}</div>
      <div class="list">${noms
        .map(m => {
          const cible = generale ? objectif() : objectifDe(m);
          const b = (generale ? besoinGeneral : besoin)(toutes, m, cible, { coef, nombre });
          return `<button type="button" class="item" data-action="simuler" data-matiere="${esc(m)}">${iconeMatiere(m)}<span class="grow"><b>${esc(m)}</b><small>Moyenne ${change(avant.par[m], apres.par[m])} · objectif ${f(cible)}</small></span>${besoinHtml(b)}</button>`;
        })
        .join('')}</div>
      <p class="aide">${
        generale
          ? `Pour ${f(objectif())}/20 de moyenne générale, en ne comptant que sur une seule matière.`
          : 'Clique sur une matière pour essayer une note ou changer son objectif.'
      }</p>
      ${aide('objectifs')}
    </section></div></div>`;
}

/** Ce que donnerait `note`, en plus des notes imaginaires déjà posées. */
export function effet(s, { matiere, note, coef }) {
  const base = [...s.notes, ...s.sim];
  const avant = moy(base);
  const apres = moy([...base, { matiere, note, sur: 20, coef }]);
  const cible = objectifDe(matiere);
  const atteint = apres.par[matiere] >= cible - 1e-9;
  return `<div class="essai-ligne"><span>${esc(matiere)}</span><span>${change(avant.par[matiere], apres.par[matiere])}</span></div>
    <div class="essai-ligne"><span>Moyenne générale</span><span>${change(avant.gen, apres.gen)}</span></div>
    <span class="chip ${atteint ? 'up' : 'warn'}">${atteint ? `Objectif de ${f(cible)} atteint` : `Sous ton objectif de ${f(cible)}`}</span>`;
}

/** Fiche d'une matière : un curseur pour la prochaine note, puis l'objectif. */
export const fiche = (s, essai) => `<div class="essai" data-matiere="${esc(essai.matiere)}">
    <label class="essai-note" for="essai-note"><span>Si j'ai</span><b id="essai-valeur">${f(essai.note).replace(/,?0+$/, '')}</b><span>/20</span></label>
    <input id="essai-note" type="range" min="0" max="20" step="0.5" value="${essai.note}">
    ${ligneReglage('Coefficient', pas({ nom: 'Coefficient', valeur: coefHtml(essai.coef), action: 'essai-coef', delta: 0.5, min: essai.coef <= 0.5, max: essai.coef >= 10 }))}
    <div id="essai-effet" class="essai-effet" aria-live="polite">${effet(s, essai)}</div>
    <button type="button" class="btn large" data-action="essai-garder">Garder cette note imaginaire</button>
  </div>
  ${formulaire(objectifDe(essai.matiere), essai.matiere, s.carnet.objectifs[essai.matiere] != null)}`;

export const formulaire = (valeur, matiere = '', propre = false) => `<form id="form-objectif" data-matiere="${esc(matiere)}">
    <label class="field"><span>Objectif${matiere ? ` en ${esc(matiere)}` : ''}, entre 0,5 et 20</span><input name="objectif" inputmode="decimal" value="${f(valeur)}" required></label>
    <button class="btn ${matiere ? 'ghost ' : ''}large" type="submit">Enregistrer l'objectif</button>
    ${propre ? `<button class="btn ghost large" type="button" data-action="objectif-effacer" data-matiere="${esc(matiere)}">Reprendre l'objectif général</button>` : ''}
  </form>`;
