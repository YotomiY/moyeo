import { esc, heure, hhmm, relatif } from '../lib/format.js';
import { matinees } from '../lib/journee.js';
import { aujourdhui } from '../state.js';
import { interrupteur, ligneReglage, pas, vide } from '../composants.js';
import { alertesHtml } from './reglages.js';

export function rendre(s) {
  const base = aujourdhui();
  const r = s.carnet.reveil;
  const liste = matinees(s.cours, base, r).filter(m => m.jour > base || m.depart > new Date().getHours() * 60 + new Date().getMinutes());
  const minutes = (nom, champ, max) =>
    ligneReglage(nom, pas({ nom, valeur: `${r[champ]} min`, action: 'reveil-pas', donnees: `data-champ="${champ}"`, delta: 5, min: r[champ] <= 0, max: r[champ] >= max }));
  return `<div class="colonnes inverse"><div class="col">
      <section style="--o:0"><div class="card groupe">${ligneReglage('Me réveiller selon mes cours', interrupteur({ nom: 'Me réveiller selon mes cours', coche: r.actif, action: 'reveil', donnees: 'data-champ="actif"' }))}</div>
      <p class="aide">Un site ne peut pas sonner quand l'ordinateur est en veille : Moyeo t'envoie une notification à l'heure du lever, sur chaque appareil où les notifications sont activées. Garde un vrai réveil, ou utilise l'application iPhone.</p>
      ${r.actif ? alertesHtml(s) : ''}</section>
      <section style="--o:1"><h2>Mon matin</h2><div class="card groupe">
        ${minutes('Trajet', 'trajet', 180)}
        ${minutes('Me préparer', 'preparation', 180)}
        ${ligneReglage('Me prévenir quand il faut partir', interrupteur({ nom: 'Me prévenir quand il faut partir', coche: r.depart, action: 'reveil', donnees: 'data-champ="depart"' }))}
      </div><p class="aide">Compte le trajet de porte à porte, transports compris, avec un peu de marge.</p></section>
    </div><div class="col"><section style="--o:2"><h2>Prochains matins</h2>${
      liste.length
        ? `<div class="list">${liste
            .map(
              m => `<div class="item fixe"><b class="matin">${hhmm(m.reveil)}</b><span class="grow"><b>${esc(relatif(m.jour, base))}</b><small>Départ ${hhmm(m.depart)} · ${esc(m.cours.matiere)} à ${heure(m.cours.debut)}</small></span>${interrupteur({ nom: `Réveil du ${relatif(m.jour, base)}`, coche: r.actif && !r.sautes.includes(m.jour), action: 'reveil-jour', donnees: `data-jour="${m.jour}" ${r.actif ? '' : 'disabled'}` })}</div>`,
            )
            .join('')}</div>`
        : vide('Pas de cours dans les sept prochains jours. Dors bien !', 'Reveil')
    }</section></div></div>`;
}
