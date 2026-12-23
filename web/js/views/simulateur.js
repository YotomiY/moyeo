import { esc, f } from '../lib/format.js';
import { moy, noteCible } from '../lib/grades.js';
import { objectif } from '../state.js';

export function rendre(s) {
  const noms = Object.keys(moy(s.notes).par);
  const avant = moy(s.notes);
  const apres = moy([...s.notes, ...s.sim]);

  return `<div class="colonnes egales"><div class="col"><section class="card" style="--o:0">
      <h2>Ajouter une note imaginaire</h2>
      <div class="row">
        <label class="field"><span>Matière</span><select id="sm">${noms.map(n => `<option>${esc(n)}</option>`).join('')}</select></label>
        <label class="field"><span>Note /20</span><input id="sn" type="number" min="0" max="20" step=".5" placeholder="15" inputmode="decimal"></label>
        <label class="field"><span>Coefficient</span><input id="sc" type="number" min=".5" step=".5" value="1" inputmode="decimal"></label>
      </div>
      <div class="row">
        <button class="btn" type="button" data-action="sim-add">Ajouter</button>
        <button class="btn ghost" type="button" data-action="sim-cible">Note à viser</button>
        <button class="btn ghost" type="button" data-action="sim-vider">Vider</button>
      </div>
      <p id="cible" class="msg"></p>
      ${
        s.sim.length
          ? `<div class="chips">${s.sim.map(x => `<span class="chip">${esc(x.matiere)} · ${f(x.note)}/20 · coef ${f(x.coef)}</span>`).join('')}</div>`
          : ''
      }
    </section></div>
    <div class="col"><section style="--o:1">
      <h2>Avant → après</h2>
      <div class="card groupe">
        <div class="compare-row total"><span class="name">Générale</span><span class="before">${f(avant.gen)}</span><span class="arrow">→</span><span class="after">${f(apres.gen)}</span></div>
        ${noms
          .map(
            n =>
              `<div class="compare-row"><span class="name">${esc(n)}</span><span class="before">${f(avant.par[n])}</span><span class="arrow">→</span><span class="after">${f(apres.par[n])}</span></div>`,
          )
          .join('')}
      </div>
    </section></div></div>`;
}

export function cible(s) {
  const matiere = document.getElementById('sm')?.value;
  const coef = Number(document.getElementById('sc')?.value);
  const sortie = document.getElementById('cible');
  if (!matiere || !(coef > 0) || !sortie) return;
  const note = noteCible([...s.notes, ...s.sim], matiere, coef, objectif());
  sortie.textContent =
    note == null
      ? 'Objectif impossible avec une seule note de ce coefficient.'
      : note > 20
        ? 'Objectif impossible avec une seule note de ce coefficient.'
        : `Il te faut au moins ${f(Math.max(0, note))}/20 en ${matiere}.`;
}
