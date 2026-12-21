import { esc } from '../lib/format.js';
import { api } from '../api.js';

export function rendre() {
  return `<section style="--i:0">
      <h2>Formations Parcoursup</h2>
      <form class="recherche" id="form-orientation" role="search">
        <label class="field"><span>Recherche</span><input id="q" name="q" placeholder="Formation, métier, ville" enterkeyhint="search" autocomplete="off" minlength="2" maxlength="80"></label>
        <button class="btn" type="submit">Chercher</button>
      </form>
      <div id="res" class="results" aria-live="polite"></div>
    </section>`;
}

const squelette = () =>
  Array.from({ length: 3 }, (_, i) => `<div class="squelette" style="--i:${i}" aria-hidden="true"></div>`).join('');

const nombre = valeur => (valeur == null ? '–' : String(Math.round(valeur)));

export async function chercher() {
  const zone = document.getElementById('res');
  const champ = document.getElementById('q');
  if (!zone || !champ) return;
  const requete = champ.value.trim();
  if (requete.length < 2) {
    zone.innerHTML = '<p class="empty">Indique au moins deux caractères.</p>';
    champ.focus();
    return;
  }
  zone.innerHTML = squelette();
  try {
    const { resultats } = await api.orientation(requete);
    zone.innerHTML = resultats.length
      ? resultats
          .map(
            (x, i) => `<div class="result" style="--i:${i}">
        <b>${esc(x.formation || 'Formation')}</b>
        <p class="sub">${esc(x.etablissement || 'Établissement inconnu')}${x.ville ? `, ${esc(x.ville)}` : ''}</p>
        <div class="stats">
          <span class="chip accent">Taux d'accès ${nombre(x.taux_acces)} %</span>
          <span class="chip">Mention bien ${nombre(x.mention_bien)} %</span>
          <span class="chip">Très bien ${nombre(x.mention_tres_bien)} %</span>
          ${x.session ? `<span class="chip">Session ${esc(x.session)}</span>` : ''}
        </div>
      </div>`,
          )
          .join('')
      : `<div class="vide">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4 4"/></svg>
          <p>Aucune formation ne correspond à « ${esc(requete)} ».</p>
        </div>`;
  } catch (erreur) {
    zone.innerHTML = `<div class="vide">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 4.5 21 20H3z"/><path d="M12 10v4M12 17h.01"/></svg>
      <p>${esc(erreur.message || 'Recherche indisponible pour le moment.')}</p>
    </div>`;
  }
}
