import { esc, f, capitalise, ajouterJours, dateLongue, ecart, heure, hhmm, ico, pluriel, relatif } from '../lib/format.js';
import { moy, tri, v20, classe20, ecartType, meilleurJour, progression } from '../lib/grades.js';
import { grouper, evaluations } from '../lib/priorite.js';
import { matinees, prochainCours } from '../lib/journee.js';
import { grapheHtml } from '../lib/graphe.js';
import { iconeMatiere, teinte } from '../lib/matiere.js';
import { chev } from '../lib/dom.js';
import { objectif, fait, aujourdhui, maintenant, enVacances, compteARebours } from '../state.js';
import { evalHtml, journeeHtml, jauge, noteHtml, seanceHtml, vacancesHtml, vide } from '../composants.js';

const anneau = part => {
  const tour = 2 * Math.PI * 42;
  return `<svg class="anneau" viewBox="0 0 100 100" aria-hidden="true">
    <circle class="anneau-fond" cx="50" cy="50" r="42"/>
    <circle class="anneau-valeur" cx="50" cy="50" r="42" stroke-dasharray="${(part * tour).toFixed(1)} ${tour.toFixed(1)}"/>
  </svg>`;
};

function hero(s) {
  const m = moy(s.notes);
  const classe = moy(s.notes, classe20).gen;
  const cible = objectif();
  const part = Math.max(0, Math.min(1, (m.gen ?? 0) / cible));
  const points = progression(s.notes);
  const periodes = s.periodes || [];
  return `<section class="card hero" style="--o:0">
    <div class="hero-tete">
      <div class="grow">
        <p class="eyebrow">Moyenne générale${s.periode ? ` · ${esc(s.periode.nom)}` : ''}</p>
        <p class="hero-note"><b>${f(m.gen)}</b><span>/20</span></p>
        <p class="hero-ecart">${
          classe != null && m.gen != null
            ? `<span class="chip ${m.gen >= classe ? 'up' : 'down'}">${m.gen >= classe ? '▲' : '▼'} ${f(Math.abs(m.gen - classe))}</span> classe : ${f(classe)}`
            : 'Pas de moyenne de classe disponible.'
        }</p>
      </div>
      <button type="button" class="hero-anneau" data-action="objectif-general" aria-label="Objectif ${f(cible)} sur 20, atteint à ${Math.round(part * 100)} %. Modifier">
        <span>${anneau(part)}<b>${Math.round(part * 100)} %</b></span><small>Objectif ${f(cible)}</small>
      </button>
    </div>
    ${
      points.length > 1
        ? grapheHtml({
            series: [{ nom: 'moyenne', couleur: 'var(--accent)', valeurs: points }],
            titres: points.map((_, i) => `Après ${pluriel(i + 1, 'note')}`),
            description: `Évolution de la moyenne générale, de ${f(points[0])} à ${f(points.at(-1))}`,
            aire: true,
          })
        : ''
    }
    <div class="hero-outils">
      ${
        periodes.length > 1
          ? `<label class="periode"><span class="cache">Période</span><select id="periode-select" data-change="periode">${periodes
              .map(p => `<option value="${esc(p.nom)}"${p.nom === s.periode?.nom ? ' selected' : ''}>${esc(p.nom)}</option>`)
              .join('')}</select></label>`
          : ''
      }
      <button type="button" class="btn ghost petit" data-action="aller" data-vue="Notes">Toutes mes notes</button>
      ${s.demo ? '' : '<a class="btn ghost petit" href="/api/v1/notes.csv" download>Exporter en CSV</a>'}
    </div>
  </section>`;
}

const delai = m => (m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, '0')}`);

function maintenantHtml(s, base) {
  const p = prochainCours(s.cours, base, maintenant());
  if (!p) return enVacances(base) ? `<section style="--o:1">${vacancesHtml(base)}</section>` : '';
  const c = p.cours;
  return `<section style="--o:1"><button type="button" class="card bandeau" data-detail="cours" data-index="${s.cours.indexOf(c)}">
    ${iconeMatiere(c.matiere, 'grande')}
    <span class="grow"><small>${p.part == null ? 'Prochain cours' : 'En ce moment'}</small><b>${esc(c.matiere)}</b><small>${heure(c.debut)} – ${heure(c.fin)}${c.salle ? ` · ${esc(c.salle)}` : ''}</small></span>
    <span class="chip accent">${p.part == null ? 'dans' : 'reste'} ${delai(p.reste)}</span>
    ${p.part == null ? '' : jauge(p.part, teinte(c.matiere))}
  </button></section>`;
}

function matin(s, base) {
  const r = s.carnet.reveil;
  if (!r.actif) return '';
  const m = matinees(s.cours, base, r).find(
    x => !r.sautes.includes(x.jour) && (x.jour > base || x.depart > maintenant()),
  );
  if (!m) return '';
  return `<section style="--o:2"><button type="button" class="card bandeau" data-action="aller" data-vue="Reveil">
    <span class="tuile-ico" style="--k:var(--c-indigo)">${ico('Reveil')}</span>
    <span class="grow"><small>${esc(relatif(m.jour, base))}</small><b>Réveil à ${hhmm(m.reveil)}</b><small>Départ ${hhmm(m.depart)} · ${esc(m.cours.matiere)} à ${heure(m.cours.debut)}</small></span>
    ${chev}
  </button></section>`;
}

function rebours(base) {
  const d = compteARebours(base);
  if (d?.type !== 'vacances') return '';
  const jours = ecart(base, d.jour);
  return `<section style="--o:3"><div class="card bandeau">
    <span class="tuile-ico nombre" style="--k:var(--c-orange)"><b>${jours}</b><small>${jours > 1 ? 'jours' : 'jour'}</small></span>
    <div class="grow"><small>Avant les vacances</small><h3>${esc(d.nom || 'Bientôt les vacances')}</h3><small>À partir du ${esc(dateLongue(d.jour))}</small></div>
  </div></section>`;
}

function revisions(s, base) {
  const jour = s.carnet.plans
    .filter(p => p.date > base)
    .flatMap(p => p.seances.filter(x => x.jour === base).map(x => seanceHtml(p, x, true)));
  return jour.length ? `<section style="--o:4"><h2>À réviser aujourd'hui</h2><div class="list">${jour.join('')}</div></section>` : '';
}

function matieres(s) {
  const m = moy(s.notes);
  const ordonnees = tri(s.notes);
  const noms = Object.keys(m.par);
  if (!noms.length) return vide('Rien pour le moment.', 'Classement');
  const cartes = noms.map(matiere => {
    const liste = ordonnees.filter(n => n.matiere === matiere);
    const delta = liste.length > 1 ? v20(liste.at(-1)) - v20(liste[0]) : null;
    return `<button type="button" class="card subject" data-action="matiere" data-matiere="${esc(matiere)}">
      <span class="subject-top">${iconeMatiere(matiere)}<b class="grow">${esc(matiere)}</b><b class="note-valeur">${f(m.par[matiere])}</b></span>
      ${jauge(m.par[matiere] / 20, teinte(matiere))}
      <small>${
        delta == null
          ? pluriel(liste.length, 'note')
          : `<span class="chip ${delta >= 0 ? 'up' : 'down'}">${delta >= 0 ? '▲' : '▼'} ${f(Math.abs(delta))}</span> depuis la 1re note`
      }</small>
    </button>`;
  });
  return `${
    noms.length > 5
      ? `<div class="filtre"><input id="filtre-matiere" type="search" placeholder="Rechercher une matière" value="${esc(s.filtreMatiere)}" autocomplete="off" aria-label="Rechercher une matière"><span class="chip" id="filtre-compte"></span></div>`
      : ''
  }<div class="grid" id="matieres-grid">${cartes.join('')}</div><p class="empty" id="filtre-vide" hidden>Aucune matière ne correspond.</p>`;
}

export function rendre(s) {
  const base = aujourdhui();
  const evals = evaluations(s.devoirs, s.cours, base).slice(0, 6);
  const jours = grouper(s.devoirs, base).slice(0, 3);
  const indexees = s.notes.map((n, index) => ({ n, index })).sort((a, b) => b.n.date.localeCompare(a.n.date));
  const recentes = indexees.slice(0, Math.max(5, indexees.filter(({ n }) => n.date >= ajouterJours(base, -3)).length));
  const valeurs = tri(s.notes).map(v20);
  const semaine = tri(s.notes).filter(n => n.date >= ajouterJours(base, -6));

  return `<div class="colonnes">
    <div class="col">
      ${hero(s)}
      <section style="--o:6"><h2>Devoirs à venir</h2>${
        jours.length
          ? `<div class="journees">${jours.map(j => journeeHtml(j, false, 3)).join('')}</div><button class="btn ghost petit" type="button" data-action="aller" data-vue="Devoirs">Voir tous les devoirs</button>`
          : vide('Rien à rendre pour le moment.', 'Devoirs')
      }</section>
      <section style="--o:8"><h2>Progression par matière</h2>${matieres(s)}</section>
    </div>
    <div class="col">
      ${maintenantHtml(s, base)}${matin(s, base)}${rebours(base)}${revisions(s, base)}
      <section style="--o:5"><h2>Évaluations à venir</h2>${
        evals.length ? `<div class="list">${evals.map(evalHtml).join('')}</div>` : vide('Aucune évaluation annoncée pour le moment.', 'Devoirs')
      }</section>
      <section style="--o:7"><h2>Dernières notes</h2>${
        recentes.length
          ? `<div class="list">${recentes.map(({ n, index }) => noteHtml(n, index)).join('')}</div>`
          : vide('Aucune note sur cette période.', 'Etoile')
      }</section>
    </div>
  </div>
  <section><h2>En chiffres</h2><div class="tiles">
    ${
      valeurs.length
        ? `<div class="card tile"><span>Meilleure note</span><b>${f(Math.max(...valeurs))}</b><small>sur 20</small></div>
    <div class="card tile"><span>Régularité</span><b>${f(ecartType(valeurs))}</b><small>écart-type, plus bas = plus régulier</small></div>
    <div class="card tile"><span>Meilleur jour</span><b>${esc(capitalise(meilleurJour(s.notes)?.jour ?? '–'))}</b><small>selon la date des notes</small></div>`
        : ''
    }
    <div class="card tile"><span>Cette semaine</span><b>${f(moy(semaine).gen)}</b><small>${pluriel(semaine.length, 'note')}</small></div>
    <div class="card tile"><span>Devoirs</span><b>${s.devoirs.filter(d => !fait(d)).length}</b><small>à faire</small></div>
  </div></section>`;
}
