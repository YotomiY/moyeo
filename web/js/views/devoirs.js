import { esc, teinte, ajouterJours } from '../lib/format.js';
import { controle } from '../lib/grades.js';
import { fait, aujourdhui } from '../state.js';
import { grouper, rang, urgence, etiquette, joursRestants } from '../lib/priorite.js';
import { chev, lienFichier as lien, labelJour } from '../lib/dom.js';

export function rendre(s) {
  const base = aujourdhui();
  const limite = ajouterJours(base, 14);

  const controles = [];
  s.devoirs.forEach((d, index) => {
    if (controle(d) && d.date >= base) {
      controles.push({ type: 'devoir', index, matiere: d.matiere, date: d.date, texte: d.texte });
    }
  });
  s.cours.forEach((c, index) => {
    const date = c.debut.slice(0, 10);
    if (c.controle && date >= base) {
      controles.push({ type: 'cours', index, matiere: c.matiere, date, texte: 'Contrôle en cours' });
    }
  });
  controles.sort((a, b) => a.date.localeCompare(b.date) || rang(a.matiere) - rang(b.matiere));

  const controlesHtml = controles.length
    ? `<div class="evals">${controles
        .map((c, i) => {
          const jour = Number(c.date.slice(8, 10));
          const mois = new Date(`${c.date}T12:00:00`).toLocaleDateString('fr-FR', { month: 'short' }).replace('.', '');
          const reste = joursRestants(c.date, base);
          return `<button class="eval" type="button" data-detail="${c.type}" data-index="${c.index}" style="--k:${teinte(c.matiere)};--i:${i}">
            <span class="eval-jour"><b>${jour}</b><small>${esc(mois)}</small></span>
            <span class="grow"><b>${esc(c.matiere)}</b><small>${esc(c.texte || 'Évaluation')}</small></span>
            <span class="chip ${reste <= 2 ? 'warn' : ''}">J-${Math.max(0, reste)}</span>
          </button>`;
        })
        .join('')}</div>`
    : `<div class="vide">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 4.5h14v15H5z"/><path d="M8.5 9h7M8.5 13h4.5"/></svg>
        <p>Aucun contrôle repéré pour le moment.</p>
      </div>`;

  const groupes = grouper(s.devoirs, base, limite);
  const total = groupes.reduce((somme, g) => somme + g.devoirs.length, 0);
  const restants = groupes.reduce((somme, g) => somme + g.devoirs.filter(e => !fait(e.devoir)).length, 0);

  const listeHtml = groupes.length
    ? `<div class="journees">${groupes
        .map(groupe => {
          const urgent = groupe.devoirs.filter(e => urgence(e.devoir.date, base).reste <= 2).length;
          return `<div class="journee">
            <div class="journee-tete">
              <b>${esc(labelJour(groupe.jour, base))}</b>
              <span>${groupe.devoirs.length} devoir${groupe.devoirs.length > 1 ? 's' : ''}</span>
              ${urgent ? `<span class="chip warn">${urgent} urgent${urgent > 1 ? 's' : ''}</span>` : ''}
            </div>
            <div class="list">${groupe.devoirs
              .map(entree => {
                const d = entree.devoir;
                const p = rang(d.matiere);
                const u = urgence(d.date, base);
                return `<div class="task p${p} ${u.reste <= 2 ? 'urgent' : ''}" data-detail="devoir" data-index="${entree.index}" role="button" tabindex="0" style="--k:${teinte(d.matiere)}">
                  <label class="coche" data-stop="1" aria-label="Marquer « ${esc(d.texte)} » comme fait">
                    <input type="checkbox" data-devoir="${entree.index}" ${fait(d) ? 'checked' : ''}>
                    <span class="box" aria-hidden="true"></span>
                  </label>
                  <div class="grow">
                    <div class="meta"><b>${esc(d.matiere)}</b><span class="prio">${etiquette(d.matiere)}</span><span class="chip">${esc(u.texte)}</span></div>
                    <p>${esc(d.texte)}</p>
                    ${(d.fichiers || []).length ? `<span class="files">${d.fichiers.map(lien).join('')}</span>` : ''}
                  </div>
                  ${chev}
                </div>`;
              })
              .join('')}</div>
          </div>`;
        })
        .join('')}</div>`
    : `<div class="vide">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 5.5A1.5 1.5 0 0 1 5.5 4H19v16H5.5A1.5 1.5 0 0 1 4 18.5z"/><path d="M8 9h7M8 13h5"/></svg>
        <p>Rien à faire sur les deux prochaines semaines.</p>
      </div>`;

  return `<section style="--i:0">
      <h2>Contrôles repérés</h2>
      ${controlesHtml}
    </section>
    <section style="--i:1">
      <h2>À faire, jour par jour</h2>
      <div class="resume">
        <span class="chip accent">${restants} à faire</span>
        <span class="chip">${total - restants} fait${total - restants > 1 ? 's' : ''}</span>
        <span class="chip">${groupes.length} jour${groupes.length > 1 ? 's' : ''}</span>
      </div>
      ${listeHtml}
    </section>`;
}
