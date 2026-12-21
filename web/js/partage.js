import { esc, f, dateLongue, ajouterJours, isoJour } from './lib/format.js';
import { jourHtml } from './views/planning.js';

const $ = id => document.getElementById(id);
const params = new URLSearchParams(location.search);
const code = (params.get('c') || '').trim();
const jeton = params.get('t') || '';

const etat = { jour: isoJour(new Date()), cours: [], moyennes: [], libelle: '', expire: '', eleve: '', charge: false };

function toast(texte) {
  const el = $('toast');
  if (!el) return;
  el.textContent = texte;
  el.classList.add('on');
  setTimeout(() => el.classList.remove('on'), 4200);
}

const lundiDe = iso => {
  const [annee, mois, jour] = iso.split('-').map(Number);
  const decalage = (new Date(annee, mois - 1, jour).getDay() + 6) % 7;
  return ajouterJours(iso, -decalage);
};

const stripHtml = jour => {
  const lundi = lundiDe(jour);
  return Array.from({ length: 7 }, (_, i) => {
    const courant = ajouterJours(lundi, i);
    const [annee, mois, numero] = courant.split('-').map(Number);
    const nom = new Date(annee, mois - 1, numero)
      .toLocaleDateString('fr-FR', { weekday: 'short' })
      .replace('.', '');
    const avec = etat.cours.some(c => c.debut.slice(0, 10) === courant);
    const classes = [courant === jour ? 'on' : '', avec ? 'avec' : ''].filter(Boolean).join(' ');
    return `<button type="button" data-jour="${courant}" class="${classes}" aria-label="${esc(dateLongue(courant))}" aria-pressed="${courant === jour}">
      <span>${esc(nom)}</span><b>${numero}</b><i></i>
    </button>`;
  }).join('');
};

function rendre() {
  const vue = $('partage-vue');
  if (!vue) return;
  if (!etat.charge) return;
  vue.innerHTML = `<section style="--i:0">
      <div class="daynav">
        <button class="nav-btn" type="button" data-rel="-1" aria-label="Jour précédent">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14.5 6 8.5 12l6 6"/></svg>
        </button>
        <div class="jour-courant">
          <b>${esc(dateLongue(etat.jour))}</b>
          <span>${etat.cours.filter(c => c.debut.slice(0, 10) === etat.jour).length} cours</span>
        </div>
        <input type="date" id="partage-date" value="${etat.jour}" aria-label="Choisir une date">
        <button class="nav-btn" type="button" data-rel="1" aria-label="Jour suivant">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9.5 6 6 6-6 6"/></svg>
        </button>
      </div>
      <div class="daystrip">${stripHtml(etat.jour)}</div>
      <div>${jourHtml({ cours: etat.cours }, etat.jour)}</div>
      ${
        etat.moyennes.length
          ? `<h3>Moyennes partagées</h3>
             <div class="rangs">${etat.moyennes
               .map(
                 m => `<div class="card rang-carte">
                   <p class="eyebrow">${esc(m.matiere)}</p>
                   <div class="rang"><span class="rang-nom">Moyenne</span><b class="rang-note">${f(m.moyenne)}</b></div>
                 </div>`,
               )
               .join('')}</div>`
          : ''
      }
    </section>`;
}

async function charger() {
  if (!code && !jeton) {
    $('partage-vue').innerHTML = '<div class="vide"><p>Code incomplet : il manque le code de partage.</p></div>';
    $('partage-sous').textContent = 'Code invalide';
    return;
  }
  const debut = ajouterJours(etat.jour, -7);
  const fin = ajouterJours(etat.jour, 21);
  const adresse = code
    ? `/api/v1/partage/code/${encodeURIComponent(code)}?debut=${debut}&fin=${fin}`
    : `/api/v1/partage/${encodeURIComponent(jeton)}?debut=${debut}&fin=${fin}`;
  try {
    const donnees = await fetch(adresse, {
      credentials: 'omit',
      cache: 'no-store',
    }).then(async reponse => {
      const corps = await reponse.json().catch(() => null);
      if (!reponse.ok) throw new Error(corps?.detail || `Erreur ${reponse.status}`);
      return corps;
    });
    etat.cours = donnees.cours || [];
    etat.moyennes = donnees.moyennes || [];
    etat.libelle = donnees.libelle || '';
    etat.expire = donnees.expire || '';
    etat.eleve = donnees.eleve || '';
    etat.charge = true;
    $('partage-sous').textContent = [etat.libelle || 'Emploi du temps', etat.eleve].filter(Boolean).join(' · ');
    $('partage-etat').textContent = etat.expire ? `expire le ${etat.expire.slice(0, 10)}` : 'lecture seule';
    const note = $('partage-note');
    if (note) {
      note.textContent = etat.moyennes.length
        ? 'Cours et moyennes par matière sont partagés. Aucun devoir, aucun commentaire de bulletin, aucun identifiant PRONOTE.'
        : 'Seuls les cours sont partagés : matières, salles, professeurs, classe et statut. Aucune note, aucune moyenne, aucun devoir.';
    }
    rendre();
  } catch (erreur) {
    $('partage-vue').innerHTML = `<div class="vide"><p>${esc(erreur.message)}</p></div>`;
    $('partage-sous').textContent = 'Code invalide ou expiré';
    $('partage-etat').className = 'chip warn pill';
    $('partage-etat').textContent = 'indisponible';
  }
}

document.addEventListener('click', async evenement => {
  const bouton = evenement.target.closest('[data-jour],[data-rel]');
  if (!bouton) return;
  if (bouton.dataset.jour) etat.jour = bouton.dataset.jour;
  else etat.jour = ajouterJours(etat.jour, Number(bouton.dataset.rel));
  rendre();
});

document.addEventListener('change', evenement => {
  if (evenement.target.id === 'partage-date' && evenement.target.value) {
    etat.jour = evenement.target.value;
    rendre();
  }
});

charger().catch(erreur => toast(erreur.message));
