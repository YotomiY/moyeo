// Morceaux d'interface partagés par plusieurs sections.
import { esc, f, capitalise, dateCourte, dateLongue, ecart, hhmm, ico, pluriel, relatif } from './lib/format.js';
import { v20 } from './lib/grades.js';
import { etiquette, rang, urgence } from './lib/priorite.js';
import { estVerrouillee } from './lib/roulette.js';
import { chev, fichiersHtml } from './lib/dom.js';
import { iconeMatiere, teinte } from './lib/matiere.js';
import { aujourdhui, fait, prochaineReprise, state } from './state.js';

export const vide = (texte, icone) => `<div class="vide">${ico(icone)}<p>${esc(texte)}</p></div>`;

export const aide = guide =>
  `<p><button type="button" class="btn ghost petit" data-action="guide" data-nom="${guide}">Comment ça marche ?</button></p>`;

export const jauge = (part, couleur = 'var(--accent)') =>
  `<div class="jauge" style="--k:${couleur};--part:${Math.max(0, Math.min(1, part))}"><i></i></div>`;

export const interrupteur = ({ nom, coche, action, donnees = '' }) =>
  `<input type="checkbox" class="switch" role="switch" data-change="${action}" ${donnees} aria-label="${esc(nom)}" ${coche ? 'checked' : ''}>`;

/** Compteur − / +. `action` reçoit data-delta. */
export const pas = ({ nom, valeur, action, donnees = '', delta = 1, min = false, max = false }) => `<div class="pas" role="group" aria-label="${esc(nom)}">
    <button type="button" data-action="${action}" ${donnees} data-delta="${-delta}" aria-label="${esc(nom)} : moins" ${min ? 'disabled' : ''}>−</button>
    <output>${esc(valeur)}</output>
    <button type="button" data-action="${action}" ${donnees} data-delta="${delta}" aria-label="${esc(nom)} : plus" ${max ? 'disabled' : ''}>+</button>
  </div>`;

export const segments = ({ nom, action, choix, actif, donnees = '' }) => `<div class="segments" role="group" aria-label="${esc(nom)}">${choix
    .map(([valeur, texte]) => `<button type="button" data-action="${action}" ${donnees} data-valeur="${esc(valeur)}" class="${valeur === actif ? 'on' : ''}" aria-pressed="${valeur === actif}">${esc(texte)}</button>`)
    .join('')}</div>`;

export const ligneReglage = (titre, controle, detail = '') =>
  `<div class="reglage"><div class="grow"><b>${esc(titre)}</b>${detail ? `<small>${esc(detail)}</small>` : ''}</div>${controle}</div>`;

export function evalHtml(e) {
  const base = aujourdhui();
  const reste = ecart(base, e.date);
  const mois = new Date(`${e.date}T12:00:00`).toLocaleDateString('fr-FR', { month: 'short' }).replace('.', '');
  return `<button class="item" type="button" data-detail="${e.type}" data-index="${e.index}" style="--k:${teinte(e.matiere)}">
    <span class="eval-jour"><b>${Number(e.date.slice(8, 10))}</b><small>${esc(mois)}</small></span>
    <span class="grow"><b>${esc(e.matiere)}</b><small>${esc(e.texte || 'Contrôle')} · ${esc(urgence(e.date, base).texte)}</small></span>
    <span class="chip ${reste <= 2 ? 'warn' : ''}">J-${Math.max(0, reste)}</span>
  </button>`;
}

export function devoirHtml({ devoir: d, index }, detaille = false) {
  const u = urgence(d.date, aujourdhui());
  const coche = fait(d);
  return `<div class="item devoir${coche ? ' fait' : ''}" data-detail="devoir" data-index="${index}" role="button" tabindex="0">
    <label class="coche" data-stop="1">
      <input type="checkbox" data-change="devoir" data-index="${index}" aria-label="Fait : ${esc(d.matiere)}, ${esc(d.texte)}" ${coche ? 'checked' : ''}>
      <span class="box" aria-hidden="true"></span>
    </label>
    ${iconeMatiere(d.matiere)}
    <div class="grow">
      <div class="meta"><b>${esc(d.matiere)}</b>${d.controle ? '<span class="chip warn">contrôle</span>' : ''}${d.tache ? '<span class="chip">ajouté par toi</span>' : ''}${rang(d.matiere) < 3 ? `<span class="chip accent">${etiquette(d.matiere)}</span>` : ''}</div>
      <p>${esc(d.texte)}</p>
      ${detaille ? fichiersHtml(d) : (d.fichiers || []).length ? `<small>${pluriel(d.fichiers.length, 'pièce')} ${d.fichiers.length > 1 ? 'jointes' : 'jointe'}</small>` : ''}
    </div>
    ${u.reste < 0 && !coche ? '<span class="chip down">en retard</span>' : ''}${chev}
  </div>`;
}

export const journeeHtml = (groupe, detaille = false, maximum = Infinity) => {
  const base = aujourdhui();
  const reste = groupe.devoirs.length - maximum;
  return `<div class="journee">
    <div class="journee-tete"><b>${esc(relatif(groupe.jour, base))}</b><span>${pluriel(groupe.devoirs.length, 'devoir')}</span></div>
    <div class="list">${groupe.devoirs.slice(0, maximum).map(e => devoirHtml(e, detaille)).join('')}</div>
    ${reste > 0 ? `<p class="aide">et ${pluriel(reste, 'autre')}</p>` : ''}
  </div>`;
};

/** `source` : 'note' pour state.notes, 'note-annee' pour toute l'année. */
export function noteHtml(n, index, { source = 'note', avecMatiere = true } = {}) {
  const cachee = estVerrouillee(n, state.revelees);
  const titre = avecMatiere ? n.matiere : relatif(n.date, aujourdhui());
  const detail = cachee
    ? 'Clique pour lancer la roulette.'
    : [avecMatiere ? capitalise(dateCourte(n.date)) : '', n.commentaire || `coef. ${f(n.coef ?? 1)}`].filter(Boolean).join(' · ');
  return `<button type="button" class="item${cachee ? ' verrou' : ''}" data-detail="${source}" data-index="${index}">
    ${avecMatiere ? iconeMatiere(n.matiere) : ''}
    <span class="grow"><span class="meta"><b>${esc(titre)}</b>${cachee ? '<span class="chip accent">Nouvelle</span>' : ''}${n.bonus ? '<span class="chip">bonus</span>' : ''}</span><small>${esc(detail)}</small></span>
    <b class="note-valeur">${cachee ? '?' : n.note == null || !n.sur ? '–' : f(v20(n))}<small>/20</small></b>
    ${chev}
  </button>`;
}

/** Note arrondie au-dessus : celle affichée suffit vraiment. */
export const besoinHtml = b =>
  !b ? '<span class="muet">–</span>'
  : b.etat === 'atteint' ? '<span class="chip up">atteint</span>'
  : b.etat === 'impossible' ? '<span class="chip down">hors de portée</span>'
  : `<b class="besoin${b.note > 16 ? ' haut' : ''}">${f(Math.ceil(b.note * 100 - 1e-6) / 100)}</b>`;

export function vacancesHtml(jour) {
  const retour = prochaineReprise(jour);
  const jours = retour ? ecart(jour, retour) : 0;
  return `<div class="card bandeau">
    <span class="tuile-ico" style="--k:var(--c-orange)">${ico('Soleil')}</span>
    <div class="grow"><h3>Vacances</h3><p>${
      retour ? `Reprise ${jours > 1 ? `dans ${jours} jours, ` : ''}${esc(dateLongue(retour))}` : 'Pas de cours. Profite du temps libre.'
    }</p></div>
  </div>`;
}

export const seanceHtml = (plan, seance, avecMatiere = false) => {
  const base = aujourdhui();
  const manquee = !seance.faite && seance.jour < base;
  return `<label class="item seance">
    <span class="coche"><input type="checkbox" data-change="seance" data-matiere="${esc(plan.matiere)}" data-date="${plan.date}" data-jour="${seance.jour}" ${seance.faite ? 'checked' : ''}><span class="box" aria-hidden="true"></span></span>
    <span class="grow"><b>${esc(avecMatiere ? plan.matiere : relatif(seance.jour, base))}</b><small>${plan.minutes} min à ${hhmm(plan.heure)}${avecMatiere ? ` · contrôle ${esc(urgence(plan.date, base).texte)}` : ''}</small></span>
    ${manquee ? '<span class="chip warn">manquée</span>' : ''}
  </label>`;
};
