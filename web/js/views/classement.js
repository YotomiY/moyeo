import { esc, f } from '../lib/format.js';
import { iconeMatiere } from '../lib/matiere.js';
import { vide } from '../composants.js';

const matiereHtml = entree => {
  const rangs = entree.rangs
    .map(
      (ligne, i) => `<div class="rang${ligne.moi ? ' moi' : ''}">
        <span class="rang-place">${i + 1}</span>
        <span class="rang-nom">${esc(ligne.nom)}${ligne.moi ? ' <em>(toi)</em>' : ''}</span>
        <b class="rang-note">${f(ligne.moyenne)}</b>
      </div>`,
    )
    .join('');
  return `<div class="card rang-carte">
    <div class="ligne">${iconeMatiere(entree.matiere)}<h3>${esc(entree.matiere)}</h3></div>
    ${rangs}
  </div>`;
};

export function rendre(s) {
  const classement = s.classement || { matieres: [], ignores: [] };
  const matieres = classement.matieres || [];
  const ignores = classement.ignores || [];
  return `<section style="--i:0">
      <p class="aide">Moyennes par matière, de toi et des amis qui partagent leurs notes. Rien n'est partagé sans ton accord : coche « Partager mes moyennes » dans Planning → Amis.</p>
      ${
        matieres.length
          ? `<div class="rangs">${matieres.map(matiereHtml).join('')}</div>`
          : vide('Aucune moyenne à classer pour le moment.', 'Classement')
      }
      ${
        ignores.length
          ? `<p class="msg">Sans partage de notes : ${esc(ignores.join(', '))}.</p>`
          : ''
      }
    </section>`;
}
