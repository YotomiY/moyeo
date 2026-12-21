import { esc, f, teinte, capitalise, dateCourte, ajouterJours } from '../lib/format.js';
import { moy, tri, v20, ecartType, progression } from '../lib/grades.js';
import { objectif, fait, aujourdhui } from '../state.js';
import { grouper, rang, urgence, etiquette, joursRestants } from '../lib/priorite.js';
import { controle } from '../lib/grades.js';
import { chev, lienFichier as lien, labelJour } from '../lib/dom.js';
import { estVerrouillee } from '../lib/roulette.js';

function evaluations(s, base) {
  const fin = ajouterJours(base, 7);
  const liste = [];
  s.devoirs.forEach((d, index) => {
    if (controle(d) && d.date >= base && d.date <= fin) {
      liste.push({ type: 'devoir', index, matiere: d.matiere, date: d.date, texte: d.texte });
    }
  });
  s.cours.forEach((c, index) => {
    const date = c.debut.slice(0, 10);
    if (c.controle && date >= base && date <= fin) {
      liste.push({ type: 'cours', index, matiere: c.matiere, date, texte: 'Contrôle en cours' });
    }
  });
  return liste.sort((a, b) => a.date.localeCompare(b.date) || rang(a.matiere) - rang(b.matiere));
}

const evalHtml = (e, i) => {
  const jour = Number(e.date.slice(8, 10));
  const mois = new Date(`${e.date}T12:00:00`).toLocaleDateString('fr-FR', { month: 'short' }).replace('.', '');
  const reste = joursRestants(e.date, aujourdhui());
  const quand = reste === 0 ? "aujourd'hui" : reste === 1 ? 'demain' : `dans ${reste} jours`;
  return `<button class="eval" type="button" data-detail="${e.type}" data-index="${e.index}" style="--k:${teinte(e.matiere)};--i:${i}">
    <span class="eval-jour"><b>${jour}</b><small>${esc(mois)}</small></span>
    <span class="grow"><b>${esc(e.matiere)}</b><small>${esc(e.texte || 'Évaluation')} · ${quand}</small></span>
    <span class="chip ${reste <= 2 ? 'warn' : ''}">J-${Math.max(0, reste)}</span>
  </button>`;
};

const tacheHtml = (entree, base) => {
  const d = entree.devoir;
  const p = rang(d.matiere);
  const u = urgence(d.date, base);
  const urgent = u.reste <= 2;
  return `<div class="task p${p} ${urgent ? 'urgent' : ''}" data-detail="devoir" data-index="${entree.index}" role="button" tabindex="0" style="--k:${teinte(d.matiere)}">
    <label class="coche" data-stop="1" aria-label="Marquer « ${esc(d.texte)} » comme fait">
      <input type="checkbox" data-devoir="${entree.index}" ${fait(d) ? 'checked' : ''}>
      <span class="box" aria-hidden="true"></span>
    </label>
    <div class="grow">
      <div class="meta"><b>${esc(d.matiere)}</b><span class="prio">${etiquette(d.matiere)}</span><span class="chip">${esc(u.texte)}</span></div>
      <p>${esc(d.texte)}</p>
    </div>
    ${chev}
  </div>`;
};

const courbe = pts => {
  if (!pts.length) return '<p class="empty">Pas encore de note pour tracer la courbe.</p>';
  const W = 300, H = 90, pad = 7;
  const xs = i => (pts.length < 2 ? W / 2 : pad + (i * (W - 2 * pad)) / (pts.length - 1));
  const ys = y => H - pad - (y / 20) * (H - 2 * pad);
  const ligne = pts.map((y, i) => `${xs(i).toFixed(1)},${ys(y).toFixed(1)}`).join(' ');
  const aire = `${pad},${H - pad} ${ligne} ${xs(pts.length - 1).toFixed(1)},${H - pad}`;
  return `<svg class="spark" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" aria-hidden="true">
    <defs>
      <linearGradient id="ga" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="var(--accent)" stop-opacity=".12"/><stop offset="1" stop-color="var(--accent)" stop-opacity="0"/></linearGradient>
    </defs>
    <line class="grid" x1="0" y1="${ys(20)}" x2="${W}" y2="${ys(20)}"/>
    <line class="grid" x1="0" y1="${ys(10)}" x2="${W}" y2="${ys(10)}"/>
    <polygon class="area" points="${aire}"/>
    <polyline class="line" points="${ligne}"/>
    <circle class="dot" cx="${xs(pts.length - 1).toFixed(1)}" cy="${ys(pts.at(-1)).toFixed(1)}" r="3.4"/>
  </svg>`;
};

const anneau = (valeur, cible) => {
  const r = 33;
  const circonference = 2 * Math.PI * r;
  const part = Math.max(0, Math.min(1, (valeur ?? 0) / (cible || 14)));
  return `<svg class="anneau" viewBox="0 0 80 80" aria-hidden="true">
    <circle class="anneau-fond" cx="40" cy="40" r="${r}"/>
    <circle class="anneau-valeur" cx="40" cy="40" r="${r}" stroke-dasharray="${(part * circonference).toFixed(1)} ${circonference.toFixed(1)}"/>
  </svg>`;
};

export function rendre(s) {
  const base = aujourdhui();
  const m = moy(s.notes);
  const classe = moy(s.notes, n => (n.classe == null ? null : (n.classe / n.sur) * 20)).gen;
  const ordonnees = tri(s.notes);
  const objectifValeur = objectif();

  const semaine = ordonnees.filter(n => Date.now() - new Date(n.date) < 7 * 864e5);
  const valeurs = ordonnees.map(v20);
  const regularite = ecartType(valeurs);

  const parJour = {};
  ordonnees.forEach(n => {
    const jour = new Date(n.date).toLocaleDateString('fr-FR', { weekday: 'long' });
    (parJour[jour] ??= []).push(v20(n));
  });
  const meilleurJour = Object.entries(parJour)
    .map(([jour, liste]) => [jour, liste.reduce((a, x) => a + x, 0) / liste.length])
    .sort((a, b) => b[1] - a[1])[0];

  const sujets = Object.entries(m.par)
    .map(([matiere, valeur]) => {
      const liste = ordonnees.filter(n => n.matiere === matiere);
      const delta = liste.length > 1 ? v20(liste.at(-1)) - v20(liste[0]) : null;
      const pied =
        delta == null
          ? `<span class="chip">${liste.length} note${liste.length > 1 ? 's' : ''}</span>`
          : `<span class="chip ${delta >= 0 ? 'up' : 'down'}">${delta >= 0 ? '▲' : '▼'} ${f(Math.abs(delta))}</span> depuis la 1re note`;
      return `<article class="subject" data-matiere="${esc(matiere)}" style="--k:${teinte(matiere)}">
        <div class="subject-top"><span class="dot"></span><h3>${esc(matiere)}</h3><b>${f(valeur)}</b></div>
        <progress max="20" value="${valeur}"></progress>
        <p class="subject-foot">${pied}</p>
      </article>`;
    })
    .join('');

  const ecart =
    classe != null && m.gen != null
      ? `<span class="chip ${m.gen >= classe ? 'up' : 'down'}">${m.gen >= classe ? '▲' : '▼'} ${f(Math.abs(m.gen - classe))}</span> <span class="empty">par rapport à la classe (${f(classe)})</span>`
      : '<span class="empty">Pas de moyenne de classe disponible.</span>';

  const evals = evaluations(s, base);
  const evalsHtml = evals.length
    ? `<div class="evals">${evals.slice(0, 6).map(evalHtml).join('')}</div>`
    : `<div class="vide">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 4.5h14v15H5z"/><path d="M8.5 9h7M8.5 13h4.5"/></svg>
        <p>Aucune évaluation prévue dans les 7 prochains jours.</p>
      </div>`;

  const groupes = grouper(s.devoirs, base, ajouterJours(base, 7)).slice(0, 3);
  const devoirsHtml = groupes.length
    ? `<div class="journees">${groupes
        .map(
          groupe => `<div class="journee">
            <div class="journee-tete"><b>${esc(labelJour(groupe.jour, base))}</b><span>${groupe.devoirs.length} devoir${groupe.devoirs.length > 1 ? 's' : ''}</span></div>
            <div class="list">${groupe.devoirs.slice(0, 3).map(e => tacheHtml(e, base)).join('')}</div>
          </div>`,
        )
        .join('')}</div>
      <p class="plus"><button class="chip" type="button" data-action="aller" data-vue="Devoirs">Voir tous les devoirs</button></p>`
    : `<div class="vide">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 5.5A1.5 1.5 0 0 1 5.5 4H19v16H5.5A1.5 1.5 0 0 1 4 18.5z"/><path d="M8 9h7M8 13h5"/></svg>
        <p>Rien à rendre cette semaine.</p>
      </div>`;

  const recentes = s.notes
    .map((n, index) => ({ n, index }))
    .filter(({ n }) => n.note != null && n.sur && !n.bonus && n.date >= ajouterJours(base, -3))
    .sort((a, b) => String(b.n.date).localeCompare(String(a.n.date)));
  const notesHtml = recentes.length
    ? `<div class="list">${recentes
        .map(({ n, index }, i) => {
          if (estVerrouillee(n, s.revelees)) {
            return `<div class="item verrou" data-detail="note" data-index="${index}" role="button" tabindex="0" style="--k:${teinte(n.matiere)};--i:${i}">
            <div class="grow">
              <div class="meta"><b>${esc(n.matiere)}</b><span class="chip accent">Nouvelle</span></div>
              <p>Appuie pour lancer la roulette et découvrir ta note.</p>
            </div>
            <b class="note-valeur verrou-valeur">?<small>/20</small></b>
            ${chev}
          </div>`;
          }
          return `<div class="item" data-detail="note" data-index="${index}" role="button" tabindex="0" style="--k:${teinte(n.matiere)};--i:${i}">
            <div class="grow">
              <div class="meta"><b>${esc(n.matiere)}</b><span class="chip">${dateCourte(n.date)}</span></div>
              <p>${n.commentaire ? esc(n.commentaire) : 'Note publiée sur PRONOTE.'}</p>
            </div>
            <b class="note-valeur">${f(v20(n))}<small>/20</small></b>
            ${chev}
          </div>`;
        })
        .join('')}</div>`
    : `<div class="vide">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3.5 14.6 9l6 .9-4.3 4.2 1 6-5.3-2.8-5.3 2.8 1-6L3.4 9.9l6-.9z"/></svg>
        <p>Aucune nouvelle note ces 3 derniers jours.</p>
      </div>`;

  const periodes = s.periodes || [];
  const periodesHtml =
    periodes.length > 1
      ? `<label class="periode">Période
          <select id="periode-select">${periodes
            .map(
              p =>
                `<option value="${esc(p.nom)}"${p.nom === (s.periode?.nom || '') ? ' selected' : ''}>${esc(p.nom)}</option>`,
            )
            .join('')}</select>
        </label>`
      : '';

  return `<section style="--i:0">
      <h2>Évaluations à venir</h2>
      ${evalsHtml}
    </section>
    <section class="hero2" style="--i:1">
      <div class="hero2-gauche">
        <p class="eyebrow">Moyenne générale${s.periode ? ` · ${esc(s.periode.nom)}` : ''}</p>
        <p class="hero2-note"><b>${f(m.gen)}</b><span>/20</span></p>
        <div class="hero2-ecart">${ecart}</div>
        <label class="obj">Objectif <input id="obj" type="number" min="0" max="20" step=".5" value="${objectifValeur}" inputmode="decimal"> /20</label>
        <div class="hero2-outils">
          ${periodesHtml}
          <a class="chip" href="/api/v1/notes.csv" download>Exporter en CSV</a>
        </div>
      </div>
      <div class="hero2-droite">
        <div class="hero2-anneau">
          ${anneau(m.gen, objectifValeur)}
          <span class="hero2-anneau-txt"><b>${Math.round(Math.max(0, Math.min(1, (m.gen ?? 0) / (objectifValeur || 14))) * 100)}%</b><small>de l'objectif</small></span>
        </div>
        ${courbe(progression(s.notes))}
      </div>
    </section>
    <section style="--i:2">
      <h2>Devoirs à venir</h2>
      ${devoirsHtml}
    </section>
    <section style="--i:3">
      <h2>Dernières notes</h2>
      ${notesHtml}
    </section>
    <section style="--i:4">
      <h2>Progression par matière</h2>
      ${
        sujets
          ? `<div class="filtre">
        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/></svg>
        <input id="filtre-matiere" type="search" placeholder="Rechercher une matière" value="${esc(s.filtreMatiere || '')}" autocomplete="off" aria-label="Rechercher une matière">
        <span class="chip" id="filtre-compte">${Object.keys(m.par).length} matières</span>
      </div>
      <div class="grid" id="matieres-grid">${sujets}</div>
      <p class="empty" id="filtre-vide" hidden>Aucune matière ne correspond.</p>`
          : '<p class="empty">Rien pour le moment.</p>'
      }
    </section>
    <section style="--i:5">
      <h2>Statistiques</h2>
      ${
        ordonnees.length
          ? `<div class="tiles">
        <div class="tile"><span>Meilleure note</span><b>${f(Math.max(...valeurs))}</b><small>sur 20</small></div>
        <div class="tile"><span>Régularité</span><b>${f(regularite)}</b><small>écart-type, plus bas = plus régulier</small></div>
        <div class="tile"><span>Meilleur jour</span><b style="font-size:1rem">${capitalise(meilleurJour[0])}</b><small>selon la date des notes</small></div>
      </div>`
          : '<p class="empty">Rien pour le moment.</p>'
      }
    </section>
    <section style="--i:6">
      <h2>Bilan de la semaine</h2>
      <div class="bilan">
        <div><b>${semaine.length}</b>note(s) cette semaine</div>
        <div><b>${f(moy(semaine).gen)}</b>moyenne de la semaine</div>
        <div><b>${s.devoirs.filter(d => !fait(d)).length}</b>devoir(s) à faire</div>
      </div>
    </section>`;
}
