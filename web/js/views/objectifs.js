import { esc, f } from '../lib/format.js';
import { besoin, besoinGeneral, moy } from '../lib/grades.js';
import { iconeMatiere } from '../lib/matiere.js';
import { objectif, objectifDe } from '../state.js';
import { besoinHtml, ligneReglage, pas, segments, vide } from '../composants.js';

export function rendre(s) {
  const { generale, nombre, coef } = s.viser;
  const { par } = moy(s.notes);
  const noms = Object.keys(par);
  if (!noms.length) return vide("Il faut au moins une note pour calculer ce qu'il te faut.", 'Objectifs');
  return `<div class="colonnes inverse"><div class="col"><section style="--o:0">
      ${segments({ nom: 'Objectif visé', action: 'viser', choix: [['', 'Par matière'], ['1', 'Moyenne générale']], actif: generale ? '1' : '' })}
      <div class="card groupe">
        ${ligneReglage('Contrôles à venir', pas({ nom: 'Contrôles à venir', valeur: nombre, action: 'viser-nombre', min: nombre <= 1, max: nombre >= 6 }))}
        ${ligneReglage('Coefficient de chacun', `<input class="court" inputmode="decimal" data-change="viser-coef" value="${f(coef).replace(/,?0+$/, '')}" aria-label="Coefficient de chacun">`)}
      </div>
      <p class="aide">${
        generale
          ? `Pour ${f(objectif())}/20 de moyenne générale, en ne comptant que sur une seule matière.`
          : 'Clique sur une matière pour changer son objectif.'
      }</p>
      <button type="button" class="btn ghost petit" data-action="objectif-general">Objectif général : ${f(objectif())}</button>
    </section></div>
    <div class="col"><section style="--o:1"><h2>${nombre > 1 ? 'Il te faut, à chacun' : 'Il te faut'}</h2><div class="list">${noms
      .map(m => {
        const cible = generale ? objectif() : objectifDe(m);
        const b = (generale ? besoinGeneral : besoin)(s.notes, m, cible, { coef, nombre });
        const corps = `${iconeMatiere(m)}<span class="grow"><b>${esc(m)}</b><small>Moyenne ${f(par[m])} · objectif ${f(cible)}</small></span>${besoinHtml(b)}`;
        return generale ? `<div class="item fixe">${corps}</div>` : `<button type="button" class="item" data-action="objectif-matiere" data-matiere="${esc(m)}">${corps}</button>`;
      })
      .join('')}</div></section></div></div>`;
}

export const formulaire = (valeur, matiere = '') => `<form id="form-objectif" data-matiere="${esc(matiere)}">
    <label class="field"><span>Objectif, entre 0,5 et 20</span><input name="objectif" inputmode="decimal" value="${f(valeur)}" required></label>
    <button class="btn large" type="submit">Enregistrer</button>
    ${matiere ? `<button class="btn ghost large" type="button" data-action="objectif-effacer" data-matiere="${esc(matiere)}">Reprendre l'objectif général</button>` : ''}
  </form>`;
