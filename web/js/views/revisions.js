import { esc, ajouterJours, capitalise, dateCourte, ecart, hhmm, pluriel, relatif } from '../lib/format.js';
import { evaluations, urgence } from '../lib/priorite.js';
import { cleExamen, faites, joursDeRevision, manquees } from '../lib/revisions.js';
import { iconeMatiere, teinte } from '../lib/matiere.js';
import { aujourdhui } from '../state.js';
import { jauge, ligneReglage, pas, seanceHtml, vide } from '../composants.js';

const planHtml = plan => {
  const base = aujourdhui();
  const donnees = `data-matiere="${esc(plan.matiere)}" data-date="${plan.date}"`;
  const enRetard = manquees(plan, base);
  return `<article class="card plan">
    <div class="ligne">${iconeMatiere(plan.matiere)}<div class="grow"><h3>${esc(plan.matiere)}</h3><small>Contrôle ${esc(urgence(plan.date, base).texte)} · ${faites(plan)}/${pluriel(plan.seances.length, 'séance')}</small></div></div>
    ${jauge(faites(plan) / Math.max(1, plan.seances.length), teinte(plan.matiere))}
    <div class="seances">${plan.seances.map(x => seanceHtml(plan, x)).join('')}</div>
    <div class="row">
      ${enRetard && plan.date > base ? `<button type="button" class="btn petit" data-action="plan-rattraper" ${donnees}>Rattraper ${pluriel(enRetard, 'séance')}</button>` : ''}
      <button type="button" class="btn ghost petit" data-action="planifier" ${donnees}>Modifier</button>
      <button type="button" class="btn ghost petit danger" data-action="plan-supprimer" ${donnees}>Supprimer</button>
    </div>
  </article>`;
};

export function rendre(s) {
  const base = aujourdhui();
  const plans = s.carnet.plans.filter(p => p.date >= base).sort((a, b) => a.date.localeCompare(b.date));
  const cles = new Set(plans.map(p => cleExamen(p.matiere, p.date)));
  const sansPlan = evaluations(s.devoirs, s.cours, ajouterJours(base, 1)).filter(e => !cles.has(cleExamen(e.matiere, e.date)));
  return `${plans.length ? `<section><h2>Mes plans</h2><div class="grid large">${plans.map(planHtml).join('')}</div></section>` : ''}
    <section><h2>Contrôles à préparer</h2>${
      sansPlan.length
        ? `<div class="list">${sansPlan
            .map(
              e => `<button type="button" class="item" data-action="planifier" data-matiere="${esc(e.matiere)}" data-date="${e.date}" data-texte="${esc(e.texte)}">${iconeMatiere(e.matiere)}
              <span class="grow"><b>${esc(e.matiere)}</b><small>${esc(e.texte)} · ${esc(urgence(e.date, base).texte)}</small></span><span class="chip accent">Planifier</span></button>`,
            )
            .join('')}</div>`
        : vide(plans.length ? 'Tous tes contrôles ont un plan.' : 'Aucun contrôle annoncé. Ajoute les tiens !', 'Revisions')
    }<button class="btn ghost petit" type="button" data-action="tache-nouvelle" data-controle="1">Ajouter un contrôle</button></section>`;
}

/** Premier jour encore libre : aujourd'hui, sauf si la séance du jour est faite. */
export const debutPlan = b => (b.faites.some(s => s.jour === aujourdhui()) ? ajouterJours(aujourdhui(), 1) : aujourdhui());

export const maximumPlan = b => Math.min(10, Math.max(1, ecart(debutPlan(b), b.date)));

export function formulaire(b) {
  const base = aujourdhui();
  const maximum = maximumPlan(b);
  return `<form id="form-plan">
    <div class="card groupe">
      ${ligneReglage('Contrôle', `<span class="muet">${esc(capitalise(dateCourte(b.date)))}, ${esc(urgence(b.date, base).texte)}</span>`)}
      ${ligneReglage('Séances', pas({ nom: 'Séances', valeur: b.nombre, action: 'plan-nombre', min: b.nombre <= 1, max: b.nombre >= maximum }))}
      ${ligneReglage('Durée', `<select data-change="plan-minutes" aria-label="Durée d'une séance">${[15, 20, 30, 45, 60, 90].map(m => `<option value="${m}"${m === b.minutes ? ' selected' : ''}>${m} min</option>`).join('')}</select>`)}
      ${ligneReglage('Rappel à', `<input type="time" data-change="plan-heure" aria-label="Heure du rappel" value="${hhmm(b.heure)}" required>`)}
    </div>
    <p class="aide">Les séances s'espacent puis se rapprochent du contrôle : tu retiens mieux que si tu fais tout la veille.</p>
    <h2>${b.faites.length ? 'Prochaines séances' : 'Tes séances'}</h2>
    <div class="card groupe">${joursDeRevision(debutPlan(b), b.date, b.nombre)
      .map(j => ligneReglage(relatif(j, base), `<span class="muet">J-${ecart(j, b.date)}</span>`))
      .join('')}</div>
    <button class="btn large" type="submit">Enregistrer</button>
  </form>`;
}
