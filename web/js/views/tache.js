import { esc } from '../lib/format.js';

/** Formulaire d'un devoir ou contrôle ajouté par l'élève. */
export const formulaire = (t, matieres) => `<form id="form-tache" data-id="${esc(t.id || '')}">
    <div class="segments" role="radiogroup" aria-label="Type">
      ${[['', 'Devoir'], ['1', 'Contrôle']].map(([v, nom]) => `<label><input class="cache" type="radio" name="controle" value="${v}" ${Boolean(v) === Boolean(t.controle) ? 'checked' : ''}><span>${nom}</span></label>`).join('')}
    </div>
    <label class="field"><span>Matière</span><input name="matiere" list="matieres-connues" maxlength="120" autocomplete="off" value="${esc(t.matiere || '')}" required></label>
    <datalist id="matieres-connues">${matieres.map(m => `<option value="${esc(m)}">`).join('')}</datalist>
    <label class="field"><span>Quoi ?</span><textarea name="texte" rows="3" maxlength="2000" placeholder="Exercices, chapitre à réviser…">${esc(t.texte || '')}</textarea></label>
    <label class="field"><span>Pour le</span><input name="date" type="date" value="${t.date}" required></label>
    <p class="aide">Gardé dans Moyeo : rien n'est ajouté dans PRONOTE. Les rappels et les révisions en tiennent compte.</p>
    <button class="btn large" type="submit">Enregistrer</button>
  </form>`;
