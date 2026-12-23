import { pluriel } from '../lib/format.js';
import { fait, aujourdhui } from '../state.js';
import { evaluations, grouper } from '../lib/priorite.js';
import { evalHtml, journeeHtml, vide } from '../composants.js';

export function rendre(s) {
  const base = aujourdhui();
  const controles = evaluations(s.devoirs, s.cours, base);
  const groupes = grouper(s.devoirs, base);
  const restants = s.devoirs.filter(d => !fait(d)).length;
  const faits = s.devoirs.length - restants;
  return `<div class="barre"><div class="resume"><span class="chip accent">${restants} à faire</span><span class="chip">${pluriel(faits, 'fait')}</span></div>
      <button class="btn" type="button" data-action="tache-nouvelle">Ajouter un devoir ou un contrôle</button></div>
    <div class="colonnes">
      <div class="col"><section style="--o:1"><h2>Jour par jour</h2>${
        groupes.length ? `<div class="journees">${groupes.map(g => journeeHtml(g, true)).join('')}</div>` : vide('Rien à faire pour le moment.', 'Devoirs')
      }</section></div>
      <div class="col"><section style="--o:0"><h2>Contrôles repérés</h2>${
        controles.length ? `<div class="list">${controles.map(evalHtml).join('')}</div>` : vide('Aucun contrôle repéré pour le moment.', 'Devoirs')
      }</section></div>
    </div>`;
}
