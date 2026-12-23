import { esc, f, capitalise, moisAnnee, pluriel, relatif } from '../lib/format.js';
import { besoin, classe20, moy, tri, v20 } from '../lib/grades.js';
import { grapheHtml } from '../lib/graphe.js';
import { iconeMatiere, teinte } from '../lib/matiere.js';
import { sansAccents } from '../lib/texte.js';
import { estVerrouillee } from '../lib/roulette.js';
import { aujourdhui, notesAnnee, objectifDe } from '../state.js';
import { besoinHtml, noteHtml, vide } from '../composants.js';

export function listeHtml(s) {
  const requete = sansAccents(s.rechercheNotes.trim());
  const visibles = notesAnnee()
    .map((n, index) => ({ n, index }))
    .filter(({ n }) => !requete || sansAccents(`${n.matiere} ${n.commentaire || ''}`).includes(requete))
    .sort((a, b) => String(b.n.date).localeCompare(String(a.n.date)));
  if (!visibles.length) return vide(requete ? 'Aucune note ne correspond.' : 'Aucune note pour le moment.', 'Etoile');
  const groupes = new Map();
  for (const e of visibles) {
    const cle = String(e.n.date).slice(0, 7);
    if (!groupes.has(cle)) groupes.set(cle, []);
    groupes.get(cle).push(e);
  }
  return `<p class="aide">${pluriel(visibles.length, 'note')}</p>${[...groupes]
    .map(
      ([cle, liste]) => `<section><h2>${cle ? esc(capitalise(moisAnnee(`${cle}-01`))) : 'Sans date'}</h2>
        <div class="list deux">${liste.map(({ n, index }) => noteHtml(n, index, { source: 'note-annee' })).join('')}</div></section>`,
    )
    .join('')}`;
}

function matiereHtml(s, matiere) {
  const toutes = s.notes.map((n, index) => ({ n, index })).filter(({ n }) => n.matiere === matiere);
  const points = tri(toutes.map(({ n }) => n)).filter(n => !estVerrouillee(n, s.revelees));
  const [moi, classe] = [moy(s.notes).par[matiere], moy(s.notes, classe20).par[matiere]];
  const cible = objectifDe(matiere);
  const b = besoin(s.notes, matiere, cible);
  return `<button type="button" class="btn ghost petit retour" data-action="aller" data-vue="Notes">Toutes mes notes</button>
    <div class="colonnes">
      <div class="col">
        <section class="card matiere-tete" style="--o:0">${iconeMatiere(matiere, 'geante')}
          <div class="grow"><p class="hero-note"><b>${f(moi)}</b><span>/20</span></p>
          ${moi != null && classe != null ? `<p class="hero-ecart"><span class="chip ${moi >= classe ? 'up' : 'down'}">${moi >= classe ? '▲' : '▼'} ${f(Math.abs(moi - classe))}</span> classe : ${f(classe)}</p>` : ''}
          <p class="aide">${esc(s.periode?.nom || '')}</p></div></section>
        ${
          points.length > 1
            ? `<section class="card" style="--o:2"><h2>Face à la classe</h2>${grapheHtml({
                series: [
                  { nom: 'Toi', couleur: teinte(matiere), valeurs: points.map(v20) },
                  { nom: 'Classe', couleur: 'var(--muted)', valeurs: points.map(classe20), pointilles: true },
                ],
                titres: points.map(n => relatif(n.date, aujourdhui())),
                description: `Tes notes en ${matiere} comparées à la classe. Le détail est dans la liste.`,
              })}</section>`
            : ''
        }
      </div>
      <div class="col">
        <section style="--o:1"><button type="button" class="card bandeau" data-action="aller" data-vue="Objectifs"><span class="grow"><b>Au prochain contrôle</b><small>pour avoir ${f(cible)} de moyenne</small></span>${besoinHtml(b)}</button></section>
        <section style="--o:3"><h2>Notes · ${toutes.length}</h2>${
          toutes.length
            ? `<div class="list">${toutes.sort((a, z) => z.n.date.localeCompare(a.n.date)).map(({ n, index }) => noteHtml(n, index, { avecMatiere: false })).join('')}</div>`
            : vide('Aucune note sur cette période.', 'Etoile')
        }</section>
      </div>
    </div>`;
}

export const titre = s => s.matiere;

export function rendre(s) {
  if (s.matiere) return matiereHtml(s, s.matiere);
  return `<div class="filtre"><input id="recherche-notes" type="search" placeholder="Rechercher une matière ou un contrôle" value="${esc(s.rechercheNotes)}" autocomplete="off" aria-label="Rechercher dans mes notes"></div>
    <div id="notes-liste">${listeHtml(s)}</div>`;
}
