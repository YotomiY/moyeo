import { esc, dateCourte } from '../lib/format.js';

const vide = (texte, icone) => `<div class="vide">
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${icone}</svg>
  <p>${esc(texte)}</p>
</div>`;

const ICONE_ABSENCE =
  '<path d="M12 8v5l3 2"/><circle cx="12" cy="12" r="8.5"/>';
const ICONE_RETARD =
  '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 1.5"/>';
const ICONE_PUNITION =
  '<path d="M12 3.5 20 7v6c0 4.2-3.2 6.8-8 7.5-4.8-.7-8-3.3-8-7.5V7z"/>';

function absenceHtml(a) {
  const jours = a.jours > 0 ? `${a.jours} jour${a.jours > 1 ? 's' : ''}` : a.heures ? `${a.heures} h` : '';
  return `<div class="item">
    <div class="grow">
      <div class="meta">
        <b>${esc(dateCourte(a.debut.slice(0, 10)))}</b>
        <span class="chip ${a.justifiee ? '' : 'warn'}">${a.justifiee ? 'justifiée' : 'à justifier'}</span>
        ${jours ? `<span class="chip">${esc(jours)}</span>` : ''}
      </div>
      <p>${a.motifs.length ? a.motifs.map(esc).join(' · ') : 'Aucun motif indiqué.'}</p>
    </div>
  </div>`;
}

function retardHtml(r) {
  return `<div class="item">
    <div class="grow">
      <div class="meta">
        <b>${esc(dateCourte(r.date.slice(0, 10)))}</b>
        <span class="chip ${r.justifie ? '' : 'warn'}">${r.justifie ? 'justifié' : 'à justifier'}</span>
        <span class="chip">${r.minutes} min</span>
      </div>
      <p>${r.motifs.length ? r.motifs.map(esc).join(' · ') : 'Aucun motif indiqué.'}</p>
    </div>
  </div>`;
}

function punitionHtml(p) {
  return `<div class="item">
    <div class="grow">
      <div class="meta">
        <b>${p.date ? esc(dateCourte(p.date.slice(0, 10))) : 'Punition'}</b>
        <span class="chip ${p.fait ? '' : 'warn'}">${p.fait ? 'purgée' : 'à faire'}</span>
      </div>
      <p>${p.motifs.length ? p.motifs.map(esc).join(' · ') : 'Aucun motif indiqué.'}</p>
    </div>
  </div>`;
}

export function rendre(s) {
  const donnees = s.absences || { absences: [], retards: [], punitions: [] };
  const absences = donnees.absences || [];
  const retards = donnees.retards || [];
  const punitions = donnees.punitions || [];
  const nonJustifiees = absences.filter(a => !a.justifiee).length;
  const minutes = retards.reduce((total, r) => total + (r.minutes || 0), 0);

  return `<section style="--i:0">
      <h2>Vie scolaire</h2>
      <div class="tiles">
        <div class="tile"><span>Absences</span><b>${absences.length}</b><small>${nonJustifiees ? `${nonJustifiees} à justifier` : 'toutes justifiées'}</small></div>
        <div class="tile"><span>Retards</span><b>${retards.length}</b><small>${minutes ? `${minutes} min cumulées` : 'aucun retard'}</small></div>
        <div class="tile"><span>Punitions</span><b>${punitions.length}</b><small>${punitions.filter(p => !p.fait).length} en attente</small></div>
      </div>
    </section>
    <section style="--i:1">
      <h2>Absences</h2>
      ${absences.length ? `<div class="list">${absences.map(absenceHtml).join('')}</div>` : vide('Aucune absence sur la période.', ICONE_ABSENCE)}
    </section>
    <section style="--i:2">
      <h2>Retards</h2>
      ${retards.length ? `<div class="list">${retards.map(retardHtml).join('')}</div>` : vide('Aucun retard sur la période.', ICONE_RETARD)}
    </section>
    <section style="--i:3">
      <h2>Punitions</h2>
      ${punitions.length ? `<div class="list">${punitions.map(punitionHtml).join('')}</div>` : vide('Aucune punition sur la période.', ICONE_PUNITION)}
    </section>`;
}
