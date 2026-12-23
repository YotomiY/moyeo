// Guides de prise en main : une visite à la première ouverture, puis un guide propre
// aux amis et aux objectifs. Chacun ne s'ouvre seul qu'une fois par navigateur.
import { state } from './state.js';
import { esc, f, ico, lireNombre } from './lib/format.js';
import { notesDePremiere } from './lib/bac.js';
import { iconeMatiere } from './lib/matiere.js';
import { ecrireReglage, lireReglage } from './lib/appareil.js';
import { ligneReglage, segments } from './composants.js';
import { modifierCarnet } from './carnet.js';
import { detailOuvert, fermerDetail, ouvrirDetail, toast } from './ui.js';

const ligne = (icone, titre, detail, fin = '') =>
  `<div class="item fixe">${icone}<span class="grow"><b>${titre}</b><small>${detail}</small></span>${fin}</div>`;
const tuile = (nom, couleur) => `<span class="tuile-ico" style="--k:var(--c-${couleur})">${ico(nom)}</span>`;
const bloc = (heures, matiere, k) => `<span class="guide-bloc" style="--k:var(--c-${k})"><small>${heures}</small><b>${matiere}</b></span>`;
const chiffres = code => `<p class="code-geant">${code}</p>`;

const COMPARER = `<div class="guide-colonnes"><div><b>Moi</b>${bloc('9 h – 10 h', 'Anglais', 'rose')}${bloc('10 h – 11 h', 'Maths', 'bleu')}</div><div><b>Léa</b>${bloc('9 h – 11 h', 'SVT', 'vert')}</div></div>`;

const GUIDES = {
  decouverte: [
    {
      titre: 'Ta journée en un coup d\'œil',
      texte: 'L\'accueil réunit ton prochain cours, tes devoirs et tes contrôles à venir.',
      image: `<div class="list">${ligne(tuile('Planning', 'bleu'), 'Maths à 9 h', 'Prochain cours, salle A04')}${ligne(tuile('Devoirs', 'vert'), 'Français', 'À rendre demain')}${ligne(tuile('Alerte', 'orange'), 'Anglais', 'Contrôle dans 3 jours')}</div>`,
    },
    {
      titre: 'Découvre tes notes',
      texte: 'Une nouvelle note reste cachée. Clique dessus : la roulette tourne, puis la révèle.',
      image: `<div class="list">${ligne(iconeMatiere('Maths'), 'Maths <span class="chip accent">Nouvelle</span>', 'Clique pour lancer la roulette.', '<b class="note-valeur">?<small>/20</small></b>')}</div>`,
    },
    {
      titre: 'Ton planning, et celui de tes amis',
      texte: 'En haut du planning, clique sur un ami pour voir ses cours à côté des tiens. Le bouton + sert à en ajouter.',
      image: COMPARER,
    },
    {
      titre: 'Et pour aller plus loin',
      texte: 'Tout est dans le menu. Tu peux revoir ce guide depuis Réglages.',
      image: `<div class="list">${ligne(tuile('Objectifs', 'rouge'), 'Objectifs', 'La note qu\'il te faut au prochain contrôle')}${ligne(tuile('Revisions', 'menthe'), 'Révisions', 'Des séances avant chaque contrôle')}${ligne(tuile('Bac', 'brun'), 'Bac', 'Ta moyenne et ta mention estimées')}</div>`,
    },
  ],
  amis: [
    {
      titre: 'Donne ton code',
      texte: 'Clique sur « Créer un code » et envoie les 6 chiffres à ton ami. Un seul code suffit pour vous deux.',
      image: chiffres('482 913'),
    },
    {
      titre: 'Ou saisis le sien',
      texte: 'Si ton ami t\'a donné son code, écris-le dans « Ajouter un ami ». Vous êtes aussitôt ajoutés l\'un chez l\'autre.',
      image: `<div class="guide-saisie"><span>715 204</span><span class="chip accent">Ajouter</span></div>`,
    },
    {
      titre: 'Comparez vos horaires',
      texte: 'Ton ami apparaît en haut du planning : un clic affiche ses cours, un autre les cache. Tes moyennes restent privées, sauf si tu choisis de les partager.',
      image: COMPARER,
    },
  ],
  objectifs: [
    {
      titre: 'Choisis ton objectif',
      texte: 'C\'est la moyenne que tu vises. Règle-la avec le bouton « Objectif », ou matière par matière.',
      image: `<div class="list">${ligne(iconeMatiere('Maths'), 'Maths', 'Moyenne 13,50', '<span class="chip accent">Objectif 14</span>')}</div>`,
    },
    {
      titre: 'Vois la note qu\'il te faut',
      texte: 'Le nombre à droite est la note à avoir au prochain contrôle pour atteindre ton objectif.',
      image: `<div class="list">${ligne(iconeMatiere('Maths'), 'Maths', 'Moyenne 13,50 · objectif 14,00', '<b class="besoin">15,00</b>')}${ligne(iconeMatiere('Anglais'), 'Anglais', 'Objectif déjà assuré', '<span class="chip up">atteint</span>')}</div>`,
    },
    {
      titre: 'Essaie une note',
      texte: 'Clique sur une matière et bouge le curseur : tes moyennes changent en direct. Ces notes sont imaginaires, tes vraies notes ne bougent pas.',
      image: `<div class="card guide-essai"><p class="essai-note"><span>Si j'ai</span><b>15</b><span>/20</span></p><div class="guide-curseur"><i></i></div><div class="essai-ligne"><span>Maths</span><span>13,50 → <b class="hausse">14,00</b></span></div></div>`,
    },
  ],
};

const SOUS = { decouverte: 'Découvrir Moyeo', amis: 'Ajouter un ami', objectifs: 'Comprendre les objectifs' };

/** Guide ouvert : `bac` ajoute l'étape des notes déjà passées. */
let guide = null;

const vus = () => [].concat(lireReglage('guides', []));
const marquer = (...noms) => ecrireReglage('guides', [...new Set([...vus(), ...noms])]);

/* ---------- notes du bac déjà passées ---------- */

const brouillonBac = classe => ({ classe, voie: state.carnet.bac.voie, notes: {} });

const champsBac = b => `${ligneReglage('Voie', segments({ nom: 'Voie', action: 'guide-voie', choix: [['generale', 'Générale'], ['technologique', 'Techno']], actif: b.voie }))}
  ${notesDePremiere
    .map(e => {
      const connue = state.carnet.bac.notes[e.id];
      const valeur = b.notes[e.id] ?? (connue == null ? '' : f(connue).replace(/,?0+$/, ''));
      return `<label class="guide-note"><span class="grow"><b>${esc(e.nom)}</b><small>Coef. ${e.coef}</small></span><input class="court" name="${e.id}" inputmode="decimal" placeholder="–" value="${esc(valeur)}"><span class="muet">/20</span></label>`;
    })
    .join('')}`;

const formulaireBac = (b, avecClasse) => `<form id="form-bac-premiere">
    ${avecClasse ? segments({ nom: 'Ma classe', action: 'guide-classe', choix: [['autre', 'Avant la 1re'], ['premiere', 'Première'], ['terminale', 'Terminale']], actif: b.classe }) : ''}
    ${
      b.classe === 'terminale'
        ? `<div class="card groupe">${champsBac(b)}</div><p class="aide">Laisse vide ce que tu n'as pas. Pour la spécialité arrêtée, mets ta moyenne de l'année de première.</p>`
        : b.classe === 'premiere'
          ? '<p class="aide">Tu passes le français et les maths en fin d\'année. Tu pourras ajouter tes notes dans la page Bac dès que tu les auras.</p>'
          : b.classe === 'autre'
            ? '<p class="aide">Rien à remplir pour l\'instant. La page Bac t\'attendra.</p>'
            : ''
    }
    <button class="btn large" type="submit" ${b.classe ? '' : 'disabled'}>${b.classe === 'terminale' ? 'Enregistrer' : 'Terminer'}</button>
  </form>`;

/** Garde ce qui est déjà écrit quand la fiche se redessine. */
function retenir() {
  document.querySelectorAll('#form-bac-premiere input').forEach(i => {
    guide.b.notes[i.name] = i.value;
  });
}

function enregistrerBac() {
  retenir();
  const { classe, voie, notes } = guide.b;
  const lues = {};
  if (classe === 'terminale') {
    for (const { id, nom } of notesDePremiere) {
      const texte = (notes[id] ?? '').trim();
      const v = texte ? lireNombre(texte) : null;
      if (v !== null && !(v >= 0 && v <= 20)) return toast(`${nom} : indique une note entre 0 et 20.`);
      lues[id] = v;
    }
  }
  if (classe !== 'autre') {
    modifierCarnet(m => {
      m.bac.classe = classe;
      if (classe !== 'terminale') return;
      m.bac.voie = voie;
      for (const [id, v] of Object.entries(lues)) {
        if (v === null) delete m.bac.notes[id];
        else m.bac.notes[id] = v;
      }
    });
  }
  fermerDetail();
  if (Object.values(lues).some(v => v !== null)) toast('Notes ajoutées à la page Bac');
  return true;
}

/* ---------- affichage ---------- */

function montrer() {
  const { nom, pages, i, bac } = guide;
  const total = pages.length + (bac ? 1 : 0);
  if (i >= pages.length) {
    return ouvrirDetail({
      titre: 'Tes notes du bac',
      sous: pages.length ? 'Dernière étape' : 'Première',
      corps: `<p class="guide-texte">${pages.length ? 'As-tu déjà passé des épreuves ? Moyeo s\'en sert pour estimer ta moyenne et ta mention.' : 'Les notes que tu as déjà obtenues.'}</p>${formulaireBac(guide.b, pages.length > 0)}${pages.length ? '<button type="button" class="btn ghost large" data-action="guide-fermer">Plus tard</button>' : ''}`,
    });
  }
  const p = pages[i];
  const dernier = i === total - 1;
  return ouvrirDetail({
    titre: p.titre,
    sous: SOUS[nom],
    corps: `<div class="guide-image" aria-hidden="true">${p.image}</div><p class="guide-texte">${p.texte}</p>
      <p class="guide-points" aria-label="Étape ${i + 1} sur ${total}" role="img">${Array.from({ length: total }, (_, n) => `<i class="${n === i ? 'on' : ''}"></i>`).join('')}</p>
      <div class="guide-actions"><button type="button" class="btn ghost" data-action="${i ? 'guide-pas' : 'guide-passer'}" data-delta="-1">${i ? 'Retour' : 'Passer'}</button>
      <button type="button" class="btn" data-action="guide-pas" data-delta="1">${dernier ? 'C\'est compris' : 'Suivant'}</button></div>`,
  });
}

export function ouvrirGuide(nom) {
  const premiere = nom === 'decouverte';
  const bac = premiere && !vus().includes('bac') && !Object.keys(state.carnet.bac.notes).length;
  guide = { nom, pages: GUIDES[nom], i: 0, bac, b: brouillonBac('') };
  marquer(nom, ...(bac && !state.demo ? ['bac'] : []));
  montrer();
}

/** La visite d'abord, puis le guide de la section la première fois qu'on l'ouvre. */
export function proposerGuide(vue) {
  if (detailOuvert()) return;
  const lus = vus();
  const nom = !lus.includes('decouverte') ? 'decouverte' : { Partage: 'amis', Objectifs: 'objectifs' }[vue];
  if (nom && !lus.includes(nom)) return ouvrirGuide(nom);
  // Visite faite dans la démo : il reste à demander les notes du bac de l'élève.
  if (!lus.includes('bac') && !state.demo) {
    marquer('bac');
    if (Object.keys(state.carnet.bac.notes).length) return;
    guide = { nom: 'decouverte', pages: GUIDES.decouverte, i: GUIDES.decouverte.length, bac: true, b: brouillonBac('') };
    montrer();
  }
}

export const clicsGuide = rendre => ({
  guide: d => ouvrirGuide(d.nom),
  /** Tous les guides se représentent, comme au premier jour. */
  'guide-revoir': () => {
    ecrireReglage('guides', []);
    ouvrirGuide('decouverte');
  },
  'guide-pas': d => {
    guide.i += Number(d.delta);
    if (guide.i >= guide.pages.length + (guide.bac ? 1 : 0)) return fermerDetail();
    montrer();
  },
  'guide-passer': () => {
    if (!guide.bac) return fermerDetail();
    guide.i = guide.pages.length;
    montrer();
  },
  'guide-fermer': () => fermerDetail(),
  'guide-classe': d => {
    retenir();
    guide.b.classe = d.valeur;
    montrer();
  },
  'guide-voie': d => {
    retenir();
    guide.b.voie = d.valeur;
    montrer();
  },
  'bac-premiere': () => {
    guide = { nom: 'bac', pages: [], i: 0, bac: true, b: brouillonBac('terminale') };
    montrer();
  },
  envoyer: () => enregistrerBac() && rendre(),
});
