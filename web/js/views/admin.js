import { esc, dateCourte } from '../lib/format.js';

const ligne = compte => `<tr>
    <td>
      <div class="admin-eleve">
        <span class="p-avatar" aria-hidden="true">${esc((compte.eleve || '?').slice(0, 1).toUpperCase())}</span>
        <div><b>${esc(compte.eleve || 'Sans nom')}</b><small>${esc(compte.identifiant)}</small></div>
      </div>
    </td>
    <td class="admin-hote">${esc(compte.hote)}</td>
    <td class="admin-num">${compte.partages}</td>
    <td class="admin-num">${compte.amis}</td>
    <td class="admin-num">${compte.abonnes}</td>
    <td class="admin-date">${esc(dateCourte(compte.maj.slice(0, 10)))}</td>
    <td><button class="btn ghost petit danger" type="button" data-action="admin-supprimer" data-id="${esc(compte.id)}" data-nom="${esc(compte.eleve || compte.identifiant)}">Supprimer</button></td>
  </tr>`;

export function rendre(s) {
  if (!s.admin) {
    return `<section class="admin" style="--i:0">
      <div class="partage-tete">
        <h2>Administration</h2>
        <p>Réservé au propriétaire du serveur. Le mot de passe se trouve dans <code>data/admin.key</code> sur le Raspberry Pi.</p>
      </div>
      <form id="form-admin" class="card pcard">
        <label class="field"><span>Mot de passe administrateur</span>
          <input id="admin-mdp" type="password" autocomplete="current-password" placeholder="••••••••" required>
        </label>
        <div class="row"><button class="btn" type="submit">Entrer</button></div>
      </form>
    </section>`;
  }

  const donnees = s.adminComptes;
  if (!donnees) {
    return `<section class="admin" style="--i:0"><p class="empty">Chargement des comptes…</p></section>`;
  }

  const comptes = donnees.comptes || [];
  return `<section class="admin" style="--i:0">
      <div class="partage-tete">
        <h2>Administration</h2>
        <p>${donnees.total} compte${donnees.total > 1 ? 's' : ''} sur cette instance.</p>
      </div>

      <div class="tiles admin-tuiles">
        <div class="card tile"><span>Utilisateurs</span><b>${donnees.total}</b><small>comptes PRONOTE</small></div>
        <div class="card tile"><span>Codes actifs</span><b>${donnees.partages}</b><small>partages en cours</small></div>
        <div class="card tile"><span>Amis</span><b>${donnees.amis}</b><small>liens enregistrés</small></div>
        <div class="card tile"><span>Appareils</span><b>${donnees.abonnes}</b><small>abonnements push</small></div>
      </div>

      <div class="card pcard">
        <div class="pcard-haut">
          <span class="pcard-icone" aria-hidden="true">
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3"/><path d="M3.5 19a5.5 5.5 0 0 1 11 0"/><path d="M16 5.5a3 3 0 0 1 0 5.5"/></svg>
          </span>
          <div class="grow"><b>Comptes</b><small>nom, établissement et activité</small></div>
          <button class="btn ghost petit" type="button" data-action="admin-rafraichir">Rafraîchir</button>
        </div>
        ${
          comptes.length
            ? `<div class="admin-tableau"><table>
          <thead><tr><th>Élève</th><th>Établissement</th><th>Codes</th><th>Amis</th><th>Appareils</th><th>Vu le</th><th></th></tr></thead>
          <tbody>${comptes.map(ligne).join('')}</tbody>
        </table></div>`
            : '<p class="empty">Aucun compte enregistré.</p>'
        }
      </div>

      <div class="row">
        <button class="btn ghost" type="button" data-action="admin-deconnexion">Quitter l'administration</button>
      </div>
    </section>`;
}
