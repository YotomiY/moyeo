import { esc, dateCourte } from '../lib/format.js';
import { aide } from '../composants.js';

const DUREES = [1, 7, 30, 60];

const codeAffiche = code => (code ? `${code.slice(0, 3)} ${code.slice(3)}` : '••• •••');

const ligneCode = partage => {
  const expire = partage.expire.slice(0, 10);
  return `<div class="p-ligne">
    <span class="p-code">${esc(partage.code || '—')}</span>
    <div class="grow">
      <b>${esc(partage.libelle || 'Sans nom')}</b>
      <small>${partage.revoque ? 'révoqué' : `expire le ${esc(dateCourte(expire))}`}${partage.notes ? ' · moyennes partagées' : ''}</small>
    </div>
    ${
      partage.revoque
        ? '<span class="chip warn">révoqué</span>'
        : `<button class="btn ghost petit" type="button" data-action="partage-revoquer" data-id="${esc(partage.id)}">Révoquer</button>`
    }
  </div>`;
};

const ligneAmi = ami => `<div class="p-ligne">
    <span class="p-avatar" aria-hidden="true">${esc((ami.libelle || '?').slice(0, 1).toUpperCase())}</span>
    <div class="grow">
      <b>${esc(ami.libelle || `Code ${ami.code}`)}</b>
      <small>${ami.code ? `code ${esc(ami.code)}` : esc(ami.url)}${ami.notes ? ' · moyennes partagées' : ''}</small>
    </div>
    <button class="btn ghost petit" type="button" data-action="ami-notes" data-id="${esc(ami.id)}" data-notes="${ami.notes ? '0' : '1'}" title="Basculer le partage des moyennes">${ami.notes ? 'Notes ✓' : 'Notes ✕'}</button>
    <button class="btn ghost petit danger" type="button" data-action="ami-supprimer" data-id="${esc(ami.id)}">Retirer</button>
  </div>`;

export function rendre(s) {
  const actifs = s.partages.filter(p => !p.revoque);
  const code = s.code || actifs[0]?.code || '';
  const duree = s.dureePartage ?? 7;
  const amis = s.amis || [];

  return `<p class="retour"><button type="button" class="btn ghost petit" data-action="aller" data-vue="Planning">‹ Planning</button></p>
    <section class="partage" style="--i:0">
      <div class="partage-tete">
        <h2>Emplois du temps partagés</h2>
        <p>Un seul code à 6 chiffres suffit : tu donnes le tien, ton ami le saisit, et vous vous ajoutez tous les deux. Aucun second code à échanger.</p>
        ${aide('amis')}
      </div>

      <div class="card pcard pcard-code">
        <div class="pcard-haut">
          <span class="pcard-num">1</span>
          <div class="grow"><b>Ton code</b><small>À donner à un ami</small></div>
        </div>
        <p class="code-geant" aria-live="polite">${codeAffiche(code)}</p>
        <div class="pcard-actions">
          <button class="btn" type="button" data-action="partage-copier" data-code="${esc(code)}" ${code ? '' : 'disabled'}>Copier</button>
          <button class="btn ghost" type="button" data-action="partage-nouveau">${code ? 'Nouveau code' : 'Créer un code'}</button>
        </div>
        <div class="durees" role="group" aria-label="Durée du code">
          ${DUREES.map(
            jours =>
              `<button type="button" class="duree${jours === duree ? ' on' : ''}" data-action="partage-duree" data-jours="${jours}" aria-pressed="${jours === duree}">${jours} j</button>`,
          ).join('')}
        </div>
        <label class="check"><input type="checkbox" id="partage-notes" ${s.notesPartage ? 'checked' : ''}> <span>Partager aussi mes moyennes</span></label>
      </div>

      <form id="form-ami" class="card pcard">
        <div class="pcard-haut">
          <span class="pcard-num">2</span>
          <div class="grow"><b>Ajouter un ami</b><small>Saisis son code : il te reçoit automatiquement en retour</small></div>
        </div>
        <div class="pcard-ligne">
          <input id="ami-code" class="code-saisie" inputmode="numeric" pattern="[0-9]{6}" maxlength="6" placeholder="123456" autocomplete="off" aria-label="Code à 6 chiffres" required>
          <button class="btn" type="submit">Ajouter</button>
        </div>
        <label class="check"><input type="checkbox" id="ami-notes"> <span>Cette personne partage ses moyennes</span></label>
      </form>

      <div class="card pcard">
        <div class="pcard-haut">
          <span class="pcard-icone" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M4 12h16M4 17h10"/></svg>
          </span>
          <div class="grow"><b>Tes codes</b><small>${actifs.length} actif${actifs.length > 1 ? 's' : ''}</small></div>
        </div>
        ${
          s.partages.length
            ? `<div class="p-liste">${s.partages.map(ligneCode).join('')}</div>`
            : '<p class="empty">Aucun code pour le moment.</p>'
        }
      </div>

      <div class="card pcard">
        <div class="pcard-haut">
          <span class="pcard-icone" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0"/><path d="M16 5.5a3 3 0 0 1 0 5.5"/></svg>
          </span>
          <div class="grow"><b>Tes amis</b><small>${amis.length} enregistré${amis.length > 1 ? 's' : ''}</small></div>
        </div>
        ${
          amis.length
            ? `<div class="p-liste">${amis.map(ligneAmi).join('')}</div>`
            : '<p class="empty">Aucun ami pour le moment.</p>'
        }
      </div>
    </section>`;
}
