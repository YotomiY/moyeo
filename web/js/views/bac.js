import { esc, f, ico, pluriel } from '../lib/format.js';
import { moy } from '../lib/grades.js';
import { mention, notesDePremiere, resultat } from '../lib/bac.js';
import { notesAnnee } from '../state.js';
import { besoinHtml, jauge, ligneReglage, pas, segments } from '../composants.js';

export const calculer = s => {
  const moyennes = moy(notesAnnee()).par;
  return { moyennes, r: resultat(s.carnet.bac, moyennes) };
};

const verdict = x => (x <= 0 ? { etat: 'atteint' } : x > 20 ? { etat: 'impossible' } : { etat: 'note', note: x });

const lignes = (titre, liste) => `<section style="--o:3"><h2>${titre} · coef. ${liste.reduce((s, l) => s + l.epreuve.coef, 0)}</h2><div class="list">${liste
    .map(
      l => `<button type="button" class="item" data-action="bac-epreuve" data-id="${esc(l.epreuve.id)}"><span class="grow"><b>${esc(l.epreuve.nom)}</b><small>Coef. ${l.epreuve.coef}${
        l.saisie ? ' · ta note' : l.matiere ? ` · moyenne de ${esc(l.matiere)}` : ''
      }</small></span><b class="note-valeur${l.saisie ? ' accent' : ''}">${f(l.valeur)}</b></button>`,
    )
    .join('')}</div></section>`;

export function rendre(s) {
  const { r } = calculer(s);
  const b = s.carnet.bac;
  const m = r.moyenne;
  return `<div class="colonnes inverse"><div class="col">
      <section class="card centre" style="--o:0"><p class="hero-note"><b>${f(m)}</b><span>/20</span></p>
        ${m == null ? '' : `<span class="chip pill ${m >= 12 ? 'up' : m >= 10 ? 'accent' : 'warn'}">${mention(m)}</span>`}
        ${jauge(r.remplis / Math.max(1, r.total))}
        <p class="aide">${m == null ? 'Clique sur une épreuve pour mettre une note.' : `Estimé sur ${r.remplis} coefficients sur ${r.total}`}</p></section>
      ${
        b.classe === 'terminale' && notesDePremiere.every(e => b.notes[e.id] == null)
          ? `<div class="card bandeau" style="--o:1"><span class="tuile-ico" style="--k:var(--c-brun)">${ico('Bac')}</span><div class="grow"><b>Tes notes de première</b><small>Français, maths et spécialité arrêtée</small></div><button type="button" class="btn petit" data-action="bac-premiere">Ajouter</button></div>`
          : ''
      }
      <section style="--o:1"><div class="card groupe">
        ${ligneReglage('Voie', segments({ nom: 'Voie', action: 'bac', donnees: 'data-champ="voie"', choix: [['generale', 'Générale'], ['technologique', 'Techno']], actif: b.voie }))}
        ${ligneReglage('Ma classe', segments({ nom: 'Ma classe', action: 'bac', donnees: 'data-champ="classe"', choix: [['premiere', 'Première'], ['terminale', 'Terminale']], actif: b.classe }))}
        ${ligneReglage('Options', pas({ nom: 'Options', valeur: b.options, action: 'bac-options', min: b.options <= 0, max: b.options >= 4 }))}
      </div></section>
      ${
        r.total > r.remplis && r.remplis
          ? `<section style="--o:2"><h2>Moyenne qu'il te faut sur le reste</h2><div class="card groupe">${[10, 12, 14, 16]
              .map(seuil => ligneReglage(seuil === 10 ? 'Avoir le bac' : mention(seuil), besoinHtml(verdict(r.necessaire(seuil)))))
              .join('')}</div><p class="aide">Sur les ${pluriel(r.total - r.remplis, 'coefficient')} encore vides.</p></section>`
          : ''
      }
      <p class="aide" style="--o:4">Coefficients de la session 2027. C'est une estimation : tes moyennes actuelles remplacent les notes que tu n'as pas encore. Le jury et la commission d'harmonisation peuvent changer le résultat.</p>
    </div><div class="col">
      ${lignes('Épreuves finales', r.lignes.filter(l => !l.epreuve.continu))}
      ${lignes('Contrôle continu', r.lignes.filter(l => l.epreuve.continu))}
    </div></div>`;
}

export function formulaire(s, id) {
  const { moyennes, r } = calculer(s);
  const ligne = r.lignes.find(l => l.epreuve.id === id);
  const choix = (nom, matiere) => {
    const actif = !ligne.saisie && (ligne.matiere || '') === matiere;
    return `<button type="button" class="item" data-action="bac-matiere" data-id="${esc(id)}" data-matiere="${esc(matiere)}" aria-pressed="${actif}"><b class="grow">${esc(nom)}</b><span class="muet">${matiere ? f(moyennes[matiere]) : ''}</span>${actif ? '<span class="chip accent">choisie</span>' : ''}</button>`;
  };
  return `<form id="form-bac" data-id="${esc(id)}"><label class="field"><span>Ma note sur 20</span><input name="note" inputmode="decimal" placeholder="14" value="${ligne.saisie ? f(ligne.valeur) : ''}" required></label>
    <button class="btn large" type="submit">Enregistrer la note</button></form>
    <h2>Ou d'après une moyenne</h2><div class="list">${choix('Aucune', '')}${Object.keys(moyennes).sort((a, z) => a.localeCompare(z, 'fr')).map(m => choix(m, m)).join('')}</div>`;
}
