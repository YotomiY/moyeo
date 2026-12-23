import { api } from './api.js';
import { state, aujourdhui, fait } from './state.js';
import { ajouterJours, esc, f, capitalise, dateCourte, dateLongue, heure, lundi, pluriel } from './lib/format.js';
import { controle, fusionner, v20 } from './lib/grades.js';
import { etiquette, urgence } from './lib/priorite.js';
import { pauseProche } from './lib/vacances.js';
import { cleExamen } from './lib/revisions.js';
import { fichiersHtml } from './lib/dom.js';
import { sansAccents } from './lib/texte.js';
import { iconeMatiere } from './lib/matiere.js';
import { installerGraphes } from './lib/graphe.js';
import { vue as decrire } from './lib/vues.js';
import { toast, rendreNav, rendreEtat, ouvrirDetail, detailOuvert } from './ui.js';
import { installerActions } from './actions.js';
import { lireUrl, ecrireUrl, installerRouteur } from './router.js';
import { sauver, restaurer, reveleesInitiales, ecrireRevelees } from './cache.js';
import { signature, estVerrouillee } from './lib/roulette.js';
import { assembler, lireCarnet, poser, synchroniser } from './carnet.js';
import { installerDemo, TEXTE_INFORMATION } from './demo.js';
import { proposerGuide } from './guide.js';
import { ouvrirRoulette } from './views/roulette.js';
import { vide } from './composants.js';
import * as accueil from './views/accueil.js';
import * as notes from './views/notes.js';
import * as revisions from './views/revisions.js';
import * as objectifs from './views/objectifs.js';
import * as bac from './views/bac.js';
import * as reveil from './views/reveil.js';
import { cantine, informations } from './views/etablissement.js';
import * as plus from './views/plus.js';
import * as reglages from './views/reglages.js';
import * as devoirs from './views/devoirs.js';
import * as planning from './views/planning.js';
import * as partage from './views/partage.js';
import * as classement from './views/classement.js';
import * as orientation from './views/orientation.js';
import * as absences from './views/absences.js';
import * as admin from './views/admin.js';

const $ = id => document.getElementById(id);
const vues = {
  Accueil: accueil,
  Notes: notes,
  Revisions: revisions,
  Objectifs: objectifs,
  Bac: bac,
  Reveil: reveil,
  Cantine: cantine,
  Informations: informations,
  Plus: plus,
  Reglages: reglages,
  Devoirs: devoirs,
  Planning: planning,
  Partage: partage,
  Classement: classement,
  Orientation: orientation,
  Absences: absences,
  Admin: admin,
};
/** Semaines d'emploi du temps lues depuis le dernier rafraîchissement. */
const semainesLues = new Set();
/** Heure du dernier chargement réussi de chaque section. */
const chargeLe = new Map();
let minuteur;
let minuteurEntree;

/* ---------- affichage ---------- */

function montrer(id) {
  for (const partie of ['accueil', 'login', 'app']) $(partie).hidden = partie !== id;
}

function ouvrirLogin() {
  montrer('login');
  $('msg').textContent = '';
  $('msg').classList.remove('bad');
  $('identifiant').focus({ preventScroll: true });
}

$('accueil').addEventListener('click', evenement => {
  if (evenement.target.closest('[data-action="connexion"]')) ouvrirLogin();
});

$('login').addEventListener('click', evenement => {
  if (evenement.target.closest('[data-action="retour"]')) montrer('accueil');
  const bouton = evenement.target.closest('[data-action="autre-url"]');
  if (bouton) {
    $('url-bloc').hidden = false;
    bouton.hidden = true;
    $('url').focus({ preventScroll: true });
  }
});

function appliquerFiltre() {
  const champ = $('filtre-matiere');
  const grille = $('matieres-grid');
  if (!champ || !grille) return;
  const requete = sansAccents(champ.value.trim());
  let visibles = 0;
  grille.querySelectorAll('.subject').forEach(carte => {
    const correspond = !requete || sansAccents(carte.dataset.matiere).includes(requete);
    carte.hidden = !correspond;
    if (correspond) visibles += 1;
  });
  $('filtre-compte').textContent = pluriel(visibles, 'matière');
  $('filtre-vide').hidden = visibles > 0;
}

const squelette = () => `<section class="squelette" aria-label="Chargement">
    <span class="sk sk-bloc"></span><span class="sk sk-ligne"></span><span class="sk sk-ligne court"></span><span class="sk sk-bloc"></span>
  </section>`;

/** Retrouve après un nouveau rendu l'élément qui avait le focus. */
function repereFocus() {
  const el = document.activeElement;
  if (!el || !$('vue').contains(el)) return () => {};
  const cle = JSON.stringify([el.id, { ...el.dataset }]);
  return () => {
    const pareil = [...$('vue').querySelectorAll('button, input, select, [tabindex]')].find(
      x => JSON.stringify([x.id, { ...x.dataset }]) === cle && !x.disabled,
    );
    pareil?.focus({ preventScroll: true });
  };
}

function rendre() {
  const vue = vues[state.vue];
  const titre = vue.titre?.(state) || decrire(state.vue).nom;
  rendreNav(state.vue, state.options);
  $('titre').textContent = state.vue === 'Accueil' ? capitalise(dateLongue(aujourdhui())) : titre;
  document.title = state.vue === 'Accueil' ? 'Moyeo' : `${titre} · Moyeo`;
  const refocaliser = repereFocus();
  $('vue').innerHTML = state.enCours
    ? squelette()
    : state.erreurVue
      ? `${vide(state.erreurVue, 'Alerte')}<p class="centre"><button class="btn ghost" type="button" data-action="reessayer">Réessayer</button></p>`
      : vue.rendre(state);
  refocaliser();
  appliquerFiltre();
  if (!state.demo) sauver(state);
}

/** Vrai si un nouveau rendu effacerait ce que l'élève est en train d'écrire. */
const enSaisie = () =>
  detailOuvert() || ($('vue').contains(document.activeElement) && /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement.tagName));

/** Rendu décidé par la page, pas par l'élève : jamais au milieu d'une saisie. */
const rendreDiscret = () => {
  if (!enSaisie() && !state.enCours) rendre();
};

/* ---------- chargement des sections ---------- */

/** Lit deux semaines d'emplois du temps des amis, si elles ne sont pas déjà là. */
async function chargerAmis() {
  const debut = lundi(state.jour);
  if (state.demo || state.amisLundi === debut) return;
  try {
    const { amis } = await api.emploisAmis(debut, ajouterJours(debut, 13));
    // L'élève a pu changer de semaine pendant l'attente.
    if (lundi(state.jour) !== debut) return;
    state.amisCours = amis || [];
    state.amisLundi = debut;
  } catch (erreur) {
    toast(`Emplois des amis indisponibles : ${erreur.message}`);
  }
}

/** Les notes d'avant la période en cours sont déjà connues : pas de roulette pour elles. */
function considererVues(liste) {
  const debut = state.periodes.find(p => p.courante)?.debut;
  const courantes = new Set(state.notesCourantes.map(signature));
  const vues = new Set(state.revelees);
  const avant = vues.size;
  for (const n of liste) {
    if (n.note != null && (debut ? n.date < debut : !courantes.has(signature(n)))) vues.add(signature(n));
  }
  if (vues.size === avant) return;
  state.revelees = [...vues];
  ecrireRevelees(state.eleve, state.revelees);
}

async function chargerToutesNotes() {
  if (!state.periodes.length) state.periodes = (await api.periodes()).periodes;
  const listes = [];
  let echec = null;
  // Même les périodes à venir : un professeur peut y ranger une note en avance.
  for (const p of state.periodes) {
    try {
      listes.push((await api.notesPeriode(p.nom)).notes);
    } catch (erreur) {
      if (erreur.status === 401) throw erreur;
      echec = erreur;
    }
  }
  if (!listes.length && echec) throw echec;
  if (echec) toast("Certaines périodes n'ont pas pu être lues.");
  considererVues(listes.flat());
  state.toutesNotes = fusionner(listes);
}

const CHARGEMENTS = {
  Notes: chargerToutesNotes,
  Bac: chargerToutesNotes,
  Partage: async () => {
    [state.partages, state.amis] = await Promise.all([api.partages(), api.amis()]);
  },
  Classement: async () => {
    state.classement = await api.classement(aujourdhui(), ajouterJours(aujourdhui(), 14));
  },
  Absences: async () => {
    state.absences = await api.absences();
  },
  Cantine: async () => {
    state.semaineMenus ||= lundi(aujourdhui());
    state.menus = await api.menus(state.semaineMenus);
  },
  Informations: async () => {
    state.informations = await api.informations();
  },
  Admin: async () => {
    state.admin = Boolean((await api.adminSession()).connecte);
    state.adminComptes = state.admin ? await api.adminComptes() : null;
  },
};

/** Lit les données de la section affichée si elles manquent ou datent de plus de 5 minutes. */
async function chargerVue(force = false) {
  const { vue } = state;
  const charger = CHARGEMENTS[vue];
  state.erreurVue = '';
  state.enCours = false;
  if (!charger || (state.demo && vue !== 'Admin')) return;
  if (!force && Date.now() - (chargeLe.get(vue) ?? 0) < 3e5) return;
  state.enCours = true;
  rendre();
  let message = '';
  try {
    await charger();
    chargeLe.set(vue, Date.now());
  } catch (erreur) {
    message = erreur.status === 401 ? 'Session PRONOTE expirée, reconnecte-toi.' : erreur.message;
  }
  // L'élève a pu changer de section pendant l'attente.
  if (state.vue !== vue) return;
  state.enCours = false;
  state.erreurVue = message;
  rendre();
}

async function chargerPeriode(nom) {
  if (state.demo) return;
  try {
    const donnees = await api.notesPeriode(nom || '');
    considererVues(donnees.notes);
    state.notes = donnees.notes;
    state.periode = donnees.periode;
    state.periodeChoisie = nom || '';
    rendre();
  } catch (erreur) {
    toast(`Période indisponible : ${erreur.message}`);
  }
}

async function aller(vue, options = {}) {
  if (!vues[vue]) return;
  const matiere = vue === 'Notes' ? options.matiere || '' : '';
  if (vue === state.vue && matiere === state.matiere && !options.force) return;
  state.vue = vue;
  state.matiere = matiere;
  if (options.jour) state.jour = options.jour;
  if (options.historique !== false) ecrireUrl({ vue, jour: state.jour, matiere }, Boolean(options.remplacer));
  // Les cartes n'entrent en scène qu'en changeant de section, pas à chaque mise à jour.
  $('vue').classList.add('entree');
  clearTimeout(minuteurEntree);
  minuteurEntree = setTimeout(() => $('vue').classList.remove('entree'), 900);
  if (window.scrollY > 0) window.scrollTo({ top: 0, behavior: 'instant' });
  // Une matière se lit dans la période affichée : rien à charger.
  const chargement = matiere ? ((state.enCours = false), (state.erreurVue = ''), Promise.resolve()) : chargerVue();
  if (!state.enCours) {
    rendre();
  }
  await chargement;
  if (vue === 'Planning') await changerJour(state.jour, true);
  if (state.vue === vue && !state.enCours) proposerGuide(vue);
}

/* ---------- emploi du temps ---------- */

/** Lit la semaine de `jour` et la suivante, en remplaçant ce qui était connu. */
async function assurerCours(jour) {
  const debut = lundi(jour);
  if (state.demo || semainesLues.has(debut)) return;
  const fin = ajouterJours(debut, 13);
  const liste = await api.cours(debut, fin);
  state.cours = [
    ...state.cours.filter(c => c.debut.slice(0, 10) < debut || c.debut.slice(0, 10) > fin),
    ...liste,
  ];
  for (let i = 0; i < 14; i += 1) state.joursConnus.add(ajouterJours(debut, i));
  semainesLues.add(debut);
}

/** Les semaines à venir, et trois de plus si des vacances approchent : les contrôles de la rentrée doivent se voir. */
async function assurerAvenir() {
  const base = aujourdhui();
  await assurerCours(base);
  await assurerCours(ajouterJours(base, 14));
  if (pauseProche(state.cours, base)) await assurerCours(ajouterJours(base, 28));
}

async function changerJour(jour, force = false) {
  if (!jour || (jour === state.jour && !force)) return;
  state.jour = jour;
  try {
    await assurerCours(jour);
  } catch (erreur) {
    toast(`Emploi du temps indisponible : ${erreur.message}`);
  }
  if (state.vue !== 'Planning' || state.jour !== jour) return;
  ecrireUrl({ vue: state.vue, jour }, true);
  planning.rendreJour($('vue'), state);
  if (state.demo || state.amisLundi === lundi(jour)) return;
  await chargerAmis();
  if (state.vue === 'Planning' && state.jour === jour) planning.rendreJour($('vue'), state);
}

/* ---------- fiches de détail ---------- */

const lignes = paires =>
  `<div class="detail-lignes">${paires
    .filter(([, valeur]) => valeur)
    .map(([nom, valeur]) => `<div class="detail-ligne"><span>${nom}</span><b>${esc(valeur)}</b></div>`)
    .join('')}</div>`;

/** Bouton vers le plan de révision d'un contrôle à venir. */
function boutonPlan(matiere, date, texte) {
  if (date <= aujourdhui()) return '';
  const existe = state.carnet.plans.some(p => cleExamen(p.matiere, p.date) === cleExamen(matiere, date));
  return `<button type="button" class="btn" data-action="planifier" data-matiere="${esc(matiere)}" data-date="${date}" data-texte="${esc(texte)}">${existe ? 'Modifier' : 'Planifier'} mes révisions</button>`;
}

function detailDevoir(d) {
  const estControle = controle(d);
  ouvrirDetail({
    titre: d.matiere,
    sous: `${estControle ? 'Contrôle' : 'Devoir'} · ${dateCourte(d.date)}`,
    icone: iconeMatiere(d.matiere),
    corps: `<p class="texte">${esc(d.texte || (d.tache ? 'Aucun détail.' : 'Aucun détail fourni par PRONOTE.'))}</p>${fichiersHtml(d)}
      ${lignes([
        ['Échéance', capitalise(dateCourte(d.date))],
        ['Délai', urgence(d.date, aujourdhui()).texte],
        ['Priorité', etiquette(d.matiere)],
        ['État', fait(d) ? 'Fait' : 'À faire'],
      ])}
      <div class="row">${estControle ? boutonPlan(d.matiere, d.date, d.texte) : ''}
      ${d.tache ? `<button type="button" class="btn ghost" data-action="tache-modifier" data-id="${esc(d.tache)}">Modifier</button><button type="button" class="btn ghost danger" data-action="tache-supprimer" data-id="${esc(d.tache)}">Supprimer</button>` : ''}</div>`,
  });
}

function detailCours(c) {
  const date = c.debut.slice(0, 10);
  ouvrirDetail({
    titre: c.matiere,
    sous: `Cours · ${dateCourte(date)}`,
    icone: iconeMatiere(c.matiere),
    corps: `${lignes([
      ['Horaire', `${heure(c.debut)} – ${heure(c.fin)}`],
      ['Salle', c.salle],
      ['Professeur', c.prof],
      ['Contrôle', c.controle ? 'Oui' : 'Non'],
      ['Statut', c.annule ? 'Annulé' : 'Confirmé'],
    ])}<div class="row">${c.controle && !c.annule ? boutonPlan(c.matiere, date, 'Contrôle en cours') : ''}</div>`,
  });
}

function detailNote(n) {
  ouvrirDetail({
    titre: n.matiere,
    sous: `Note · ${dateCourte(n.date)}`,
    icone: iconeMatiere(n.matiere),
    corps: `<p class="hero-note"><b>${n.note == null || !n.sur ? '–' : f(v20(n))}</b><span>/20</span></p>
      ${n.commentaire ? `<p class="texte">${esc(n.commentaire)}</p>` : ''}
      ${lignes([
        ['Note brute', `${f(n.note)} / ${f(n.sur)}`],
        ['Coefficient', f(n.coef ?? 1)],
        ['Moyenne de classe', n.classe == null ? '' : `${f(n.classe)} / ${f(n.sur)}`],
        ['Date', capitalise(dateCourte(n.date))],
      ])}
      ${state.notes.some(x => x.matiere === n.matiere) ? `<div class="row"><button type="button" class="btn ghost" data-action="matiere" data-matiere="${esc(n.matiere)}">Toutes mes notes de ${esc(n.matiere)}</button></div>` : ''}`,
  });
}

function revelerNote(note) {
  ouvrirRoulette(note, {
    onFin: () => {
      const marque = signature(note);
      state.revelees = [...state.revelees, marque];
      if (!state.demo) {
        ecrireRevelees(state.eleve, state.revelees);
        api.revelerNotes([marque]).catch(() => {});
      }
      rendre();
      toast(`Note de ${note.matiere} révélée`);
    },
  });
}

function ouvrirFiche(type, index) {
  const element = {
    devoir: state.devoirs,
    cours: state.cours,
    note: state.notes,
    'note-annee': state.toutesNotes ?? state.notes,
  }[type]?.[index];
  if (!element) return;
  if (type === 'devoir') detailDevoir(element);
  else if (type === 'cours') detailCours(element);
  else if (estVerrouillee(element, state.revelees)) revelerNote(element);
  else detailNote(element);
}

async function ouvrirInformation(index) {
  const info = state.informations[index];
  const fiche = corps =>
    ouvrirDetail({ titre: info.titre || 'Information', sous: [info.auteur, info.date && dateCourte(info.date)].filter(Boolean).join(' · '), corps });
  fiche('<p class="muet">Chargement…</p>');
  let texte;
  try {
    texte = state.demo ? TEXTE_INFORMATION : (await api.texteInformation(info.id)).texte;
  } catch (erreur) {
    texte = `Lecture impossible : ${erreur.message}`;
  }
  // La fiche a pu être fermée, ou une autre ouverte, pendant l'attente.
  if (!detailOuvert() || $('detail-titre').textContent !== (info.titre || 'Information')) return;
  fiche(`<p class="texte">${esc(texte || 'Aucun texte.')}</p>${info.sondage ? '<p class="aide">Réponds à ce sondage dans PRONOTE.</p>' : ''}`);
}

/* ---------- données ---------- */

function appliquerCache(cache) {
  state.eleve = cache.eleve || state.eleve;
  state.periode = cache.periode || null;
  state.notes = cache.notes;
  state.notesCourantes = cache.notes;
  state.revelees = reveleesInitiales(state.eleve, state.notes);
  state.devoirsPronote = Array.isArray(cache.devoirsPronote) ? cache.devoirsPronote : [];
  state.cours = Array.isArray(cache.cours) ? cache.cours : [];
  state.joursConnus = new Set(cache.joursConnus || []);
  state.conges = cache.conges || [];
  state.prefs = { objectif: 14, ...(cache.prefs || {}) };
  state.faits = cache.faits || {};
  poser(cache.carnet || {});
  state.horsLigne = true;
}

const lireDevoirs = () => api.devoirs(ajouterJours(aujourdhui(), -7), ajouterJours(aujourdhui(), 45));

/** Devoirs à venir, et ceux d'une semaine passée qui restent à faire. */
const garderDevoirs = liste => liste.filter(d => d.date >= aujourdhui() || !fait(d));

async function chargerDonnees() {
  const [donnees, listeDevoirs, etat, periodes, conges] = await Promise.all([
    api.notes(),
    lireDevoirs(),
    api.etat(),
    api.periodes().catch(() => ({ periodes: [] })),
    api.conges().catch(() => []),
  ]);
  state.notes = donnees.notes;
  state.notesCourantes = donnees.notes;
  state.periode = donnees.periode;
  state.periodes = periodes.periodes || [];
  state.conges = conges;
  state.revelees = reveleesInitiales(state.eleve, state.notes);
  try {
    const distantes = await api.notesRevelees();
    state.revelees = [...new Set([...state.revelees, ...(distantes.signatures || [])])];
    ecrireRevelees(state.eleve, state.revelees);
  } catch {
    /* hors ligne : on garde les révélations locales */
  }
  state.prefs = { objectif: 14, ...etat.prefs };
  state.faits = etat.devoirs_faits;
  state.devoirsPronote = garderDevoirs(listeDevoirs);
  state.abonnes = etat.abonnes ?? 0;
  state.veille = Boolean(etat.veille);
  await lireCarnet();
  state.horsLigne = false;
}

async function notifier(texte) {
  toast(texte);
  if (!('Notification' in window) || Notification.permission !== 'granted' || !document.hidden) return;
  try {
    const enregistrement = await navigator.serviceWorker?.getRegistration();
    await enregistrement?.showNotification('Moyeo', {
      body: texte,
      icon: '/icons/icon-192.png',
      badge: '/icons/icon-192.png',
      tag: 'moyeo',
    });
  } catch {
    /* notification refusée par le système */
  }
}

const empreinteDonnees = () => JSON.stringify([state.notes, state.devoirs, state.cours, state.amisCours]);

async function rafraichir(manuel = false) {
  if (state.demo || $('app').hidden) return;
  try {
    const avant = empreinteDonnees();
    const anciennes = new Set(state.notes.map(signature));
    const periode = state.periodeChoisie;
    const [donnees, listeDevoirs] = await Promise.all([api.notesPeriode(periode), lireDevoirs()]);
    if (periode === state.periodeChoisie) {
      state.notes = donnees.notes;
      state.periode = donnees.periode;
      if (!periode) state.notesCourantes = donnees.notes;
      if (donnees.notes.some(n => n.note != null && !anciennes.has(signature(n)))) notifier('Du nouveau dans tes notes');
    }
    state.devoirsPronote = garderDevoirs(listeDevoirs);
    semainesLues.clear();
    state.amisLundi = '';
    chargeLe.clear();
    await assurerAvenir();
    if (state.vue === 'Planning') {
      await assurerCours(state.jour);
      await chargerAmis();
    }
    await synchroniser();
    await lireCarnet();
    if (manuel && CHARGEMENTS[state.vue] && !state.matiere) await chargerVue(true);
    else if (avant !== empreinteDonnees() || manuel) rendreDiscret();
    state.enLigne = true;
    state.horsLigne = false;
    rendreEtat('à jour', 'accent');
    if (manuel) toast('Données à jour');
  } catch (erreur) {
    if (erreur.status === 401) {
      rendreEtat('session expirée', 'warn');
      toast('Session PRONOTE expirée, reconnecte-toi.');
      clearInterval(minuteur);
      return;
    }
    if (state.enLigne || manuel) {
      state.enLigne = false;
      rendreEtat('hors ligne', 'warn');
      toast(`Rafraîchissement impossible : ${erreur.message}`);
    }
  }
}

function ouvrirApplication(eleve) {
  montrer('app');
  $('eleve').textContent = eleve;
  $('nav').hidden = false;
}

/** Affiche la section demandée par l'adresse, une fois les données là. */
async function premiereVue() {
  const { vue, jour, matiere } = lireUrl();
  await aller(vue, { jour, matiere, force: true, remplacer: true });
}

async function demarrer() {
  const session = await api.session();
  state.eleve = session.eleve;
  ouvrirApplication(session.eleve);
  $('vue').innerHTML = squelette();
  try {
    await chargerDonnees();
    rendreEtat('à jour', 'accent');
  } catch (erreur) {
    const cache = restaurer();
    if (!cache || cache.eleve !== session.eleve) throw erreur;
    appliquerCache(cache);
    rendreEtat('hors ligne', 'warn');
  }
  assembler();
  await assurerAvenir().catch(erreur => toast(`Emploi du temps indisponible : ${erreur.message}`));
  await premiereVue();
  clearInterval(minuteur);
  minuteur = setInterval(rafraichir, 9e5);
  verifierAbonnement();
}

/* ---------- installation et notifications ---------- */

let invite = null;

function afficherInstall(force = false) {
  if (reglages.installee() || (!invite && !force)) return;
  $('install-aide').textContent = invite
    ? 'Sa propre fenêtre, démarrage rapide, notifications.'
    : "Menu du navigateur, puis « Installer » ou « Ajouter à l'écran d'accueil ».";
  $('install-action').hidden = !invite;
  $('install').hidden = false;
}

window.addEventListener('beforeinstallprompt', evenement => {
  evenement.preventDefault();
  invite = evenement;
  if (!localStorage.getItem('install-vu')) afficherInstall();
});

$('install-action').addEventListener('click', async () => {
  invite?.prompt();
  await invite?.userChoice.catch(() => {});
  invite = null;
  $('install').hidden = true;
});

$('install-fermer').addEventListener('click', () => {
  $('install').hidden = true;
  localStorage.setItem('install-vu', '1');
});

async function verifierAbonnement() {
  try {
    const enregistrement = await navigator.serviceWorker?.getRegistration();
    state.abonneIci = Boolean(await enregistrement?.pushManager?.getSubscription()) && state.abonnes > 0;
  } catch {
    state.abonneIci = false;
  }
  if (['Reveil', 'Reglages'].includes(state.vue)) rendreDiscret();
}

async function demanderNotifications() {
  if ((await Notification.requestPermission()) !== 'granted') {
    toast('Notifications refusées.');
    return rendre();
  }
  try {
    await abonnerPush();
    state.abonneIci = true;
    toast('Notifications activées sur cet appareil.');
  } catch (erreur) {
    toast(`Abonnement impossible : ${erreur.message}`);
  }
  rendre();
}

const base64Url = texte => {
  const normalise = (texte + '='.repeat((4 - (texte.length % 4)) % 4)).replace(/-/g, '+').replace(/_/g, '/');
  return Uint8Array.from(atob(normalise), c => c.charCodeAt(0));
};

async function abonnerPush() {
  const enregistrement = await navigator.serviceWorker.ready;
  const { cle } = await api.clePush();
  const abonnement =
    (await enregistrement.pushManager.getSubscription()) ||
    (await enregistrement.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: base64Url(cle) }));
  const { abonnes } = await api.abonner({ ...abonnement.toJSON(), appareil: navigator.userAgent.slice(0, 110) });
  state.abonnes = abonnes ?? 1;
}

async function testerNotifications() {
  try {
    const { envoyes } = await api.testerPush();
    toast(envoyes ? `Notification envoyée à ${pluriel(envoyes, 'appareil')}.` : "L'envoi a échoué : désactive puis réactive les notifications.");
  } catch (erreur) {
    toast(`Envoi impossible : ${erreur.message}`);
  }
}

/* ---------- démarrage ---------- */

installerActions({
  aller,
  changerJour,
  rendre,
  chargerAmis,
  chargerVue,
  ouvrirFiche,
  ouvrirInformation,
  appliquerFiltre,
  rafraichir,
  chargerPeriode,
  demanderNotifications,
  testerNotifications,
  afficherInstall,
});
installerGraphes($('vue'));
installerRouteur((vue, options) => {
  if (!$('app').hidden) aller(vue, options);
});

document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible') rafraichir();
});
window.addEventListener('online', () => rafraichir(true));
// Le cours du moment et les heures restantes avancent avec l'horloge.
setInterval(() => {
  if (!$('app').hidden && !document.hidden && state.vue === 'Accueil') rendreDiscret();
}, 6e4);

$('login').addEventListener('submit', async evenement => {
  evenement.preventDefault();
  const message = $('msg');
  message.classList.remove('bad');
  message.textContent = 'Connexion...';
  try {
    await api.connexion({ url: $('url').value, identifiant: $('identifiant').value, mdp: $('mdp').value });
    $('mdp').value = '';
    await demarrer();
  } catch (erreur) {
    montrer('login');
    message.classList.add('bad');
    message.textContent =
      erreur.status === 401 ? 'Identifiants refusés par PRONOTE.' : `Connexion impossible : ${erreur.message}`;
  }
});

$('demo').addEventListener('click', () => {
  installerDemo();
  ouvrirApplication('Mode démo : données fictives');
  rendreEtat('démo', 'accent');
  premiereVue();
});

(async () => {
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});
  try {
    await demarrer();
  } catch (erreur) {
    const cache = restaurer();
    if (erreur.status === 0 && cache) {
      appliquerCache(cache);
      ouvrirApplication(cache.eleve || 'Hors ligne');
      rendreEtat('hors ligne', 'warn');
      await premiereVue();
      return;
    }
    montrer('accueil');
    if (erreur.status !== 401) {
      $('accueil-msg').textContent = `Serveur injoignable : ${erreur.message}`;
      $('accueil-msg').classList.add('bad');
    }
  }
})();
