import { api } from './api.js';
import { state, aujourdhui, fait } from './state.js';
import { ajouterJours, esc, f, dateCourte, teinte, heure } from './lib/format.js';
import { v20 } from './lib/grades.js';
import { etiquette, urgence } from './lib/priorite.js';
import { sansAccents } from './lib/dom.js';
import {
  toast,
  rendreNav,
  rendreEtat,
  ouvrirSheet,
  majNotifEtat,
  ouvrirDetail,
  fermerDetail,
  placerLueur,
} from './ui.js';
import { installerActions } from './actions.js';
import { lireUrl, ecrireUrl, installerRouteur } from './router.js';
import { sauver, restaurer, reveleesInitiales, ecrireRevelees } from './cache.js';
import { signature, estVerrouillee } from './lib/roulette.js';
import { ouvrirRoulette } from './views/roulette.js';
import * as accueil from './views/accueil.js';
import * as simulateur from './views/simulateur.js';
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
  Simulateur: simulateur,
  Devoirs: devoirs,
  Planning: planning,
  Partage: partage,
  Classement: classement,
  Orientation: orientation,
  Absences: absences,
  Admin: admin,
};
const chargees = new Set();
const reduit = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
let minuteur;

function montrerAccueil() {
  $('accueil').hidden = false;
  $('login').hidden = true;
  $('app').hidden = true;
}

function ouvrirLogin() {
  $('accueil').hidden = true;
  $('login').hidden = false;
  $('msg').textContent = '';
  $('msg').classList.remove('bad');
  $('identifiant').focus({ preventScroll: true });
}

$('accueil').addEventListener('click', evenement => {
  if (evenement.target.closest('[data-action="connexion"]')) ouvrirLogin();
});

$('login').addEventListener('click', evenement => {
  if (evenement.target.closest('[data-action="retour"]')) montrerAccueil();
  if (evenement.target.closest('[data-action="autre-url"]')) {
    const bloc = $('url-bloc');
    const bouton = evenement.target.closest('[data-action="autre-url"]');
    if (bloc) bloc.hidden = false;
    if (bouton) bouton.hidden = true;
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
  const compte = $('filtre-compte');
  if (compte) compte.textContent = `${visibles} matière${visibles > 1 ? 's' : ''}`;
  const vide = $('filtre-vide');
  if (vide) vide.hidden = visibles > 0;
}

function rendre() {
  rendreNav(state.vue);
  $('vue').innerHTML = vues[state.vue].rendre(state);
  placerLueur();
  appliquerFiltre();
  sauver(state);
}

async function chargerAmis() {
  if (state.demo) return;
  const debut = ajouterJours(state.jour, -3);
  const fin = ajouterJours(state.jour, 10);
  try {
    const donnees = await api.emploisAmis(debut, fin);
    state.amisCours = donnees.amis || [];
  } catch (erreur) {
    toast(`Emplois des amis indisponibles : ${erreur.message}`);
  }
}

async function chargerClassement() {
  if (state.demo) return;
  const debut = aujourdhui();
  try {
    state.classement = await api.classement(debut, ajouterJours(debut, 14));
  } catch (erreur) {
    toast(`Classement indisponible : ${erreur.message}`);
  }
}

async function chargerPeriode(nom) {
  if (state.demo) return;
  try {
    const donnees = await api.notesPeriode(nom || '');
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
  const memeVue = vue === state.vue;
  if (memeVue && !options.force) return;
  state.vue = vue;
  if (options.jour) state.jour = options.jour;
  if (!state.demo && vue === 'Partage') {
    try {
      const [partages, amis] = await Promise.all([api.partages(), api.amis()]);
      state.partages = partages;
      state.amis = amis;
    } catch (erreur) {
      toast(`Partages indisponibles : ${erreur.message}`);
    }
  }
  if (!state.demo && vue === 'Classement') await chargerClassement();
  if (!state.demo && vue === 'Absences') {
    try {
      state.absences = await api.absences();
    } catch (erreur) {
      toast(`Absences indisponibles : ${erreur.message}`);
    }
  }
  if (vue === 'Admin') {
    try {
      const etatAdmin = await api.adminSession();
      state.admin = Boolean(etatAdmin.connecte);
      state.adminComptes = state.admin ? await api.adminComptes() : null;
    } catch {
      state.admin = false;
      state.adminComptes = null;
    }
  }
  if (!state.demo && vue === 'Planning' && (state.prefs.modeAmis || 'clic') !== 'seul') {
    await chargerAmis();
  }
  if (options.historique !== false) ecrireUrl({ vue, jour: state.jour }, Boolean(options.remplacer));
  if (window.scrollY > 0) window.scrollTo({ top: 0, behavior: 'auto' });
  const changer = () => {
    rendre();
  };
  if (document.startViewTransition && !reduit) document.startViewTransition(changer);
  else {
    changer();
    const cible = $('vue');
    cible.classList.remove('entree');
    void cible.offsetWidth;
    cible.classList.add('entree');
  }
}

async function assurerCours(jour) {
  if (state.demo || chargees.has(jour)) return;
  const debut = ajouterJours(jour, -3);
  const fin = ajouterJours(jour, 10);
  const liste = await api.cours(debut, fin);
  const vus = new Set(state.cours.map(c => `${c.debut}${c.matiere}${c.salle}`));
  for (const cours of liste) {
    const signature = `${cours.debut}${cours.matiere}${cours.salle}`;
    if (vus.has(signature)) continue;
    vus.add(signature);
    state.cours.push(cours);
  }
  for (let i = 0; i <= 13; i += 1) chargees.add(ajouterJours(debut, i));
}

async function changerJour(jour) {
  if (!jour || jour === state.jour) return;
  state.jour = jour;
  try {
    await assurerCours(jour);
  } catch (erreur) {
    toast(`Emploi du temps indisponible : ${erreur.message}`);
  }
  if (state.vue === 'Planning') ecrireUrl({ vue: state.vue, jour }, true);
  planning.rendreJour($('vue'), state);
}

/* ---------- fiches de détail ---------- */

function detailDevoir(index) {
  const d = state.devoirs[index];
  if (!d) return;
  const u = urgence(d.date, aujourdhui());
  const fichiers = (d.fichiers || []).length
    ? `<div class="files">${d.fichiers
        .map(x =>
          /^https:/.test(x.url)
            ? `<a href="${esc(x.url)}" target="_blank" rel="noopener">${esc(x.nom)}</a>`
            : '',
        )
        .join('')}</div>`
    : '';
  ouvrirDetail({
    titre: d.matiere,
    sous: `Devoir · ${dateCourte(d.date)}`,
    teinte: teinte(d.matiere),
    corps: `<p>${esc(d.texte || 'Aucun détail fourni par PRONOTE.')}</p>
      <div class="detail-lignes">
        <div class="detail-ligne"><span>Échéance</span><b>${dateCourte(d.date)}</b></div>
        <div class="detail-ligne"><span>Priorité</span><b>${etiquette(d.matiere)}</b></div>
        <div class="detail-ligne"><span>État</span><b>${fait(d) ? 'Fait' : 'À faire'}</b></div>
        <div class="detail-ligne"><span>Délai</span><b>${esc(u.texte)}</b></div>
      </div>${fichiers}`,
  });
}

function detailCours(index) {
  const c = state.cours[index];
  if (!c) return;
  const date = c.debut.slice(0, 10);
  ouvrirDetail({
    titre: c.matiere,
    sous: `Cours · ${dateCourte(date)}`,
    teinte: teinte(c.matiere),
    corps: `<div class="detail-lignes">
        <div class="detail-ligne"><span>Horaire</span><b>${heure(c.debut)} – ${heure(c.fin)}</b></div>
        ${c.salle ? `<div class="detail-ligne"><span>Salle</span><b>${esc(c.salle)}</b></div>` : ''}
        ${c.prof ? `<div class="detail-ligne"><span>Professeur</span><b>${esc(c.prof)}</b></div>` : ''}
        <div class="detail-ligne"><span>Contrôle</span><b>${c.controle ? 'Oui' : 'Non'}</b></div>
        <div class="detail-ligne"><span>Statut</span><b>${c.annule ? 'Annulé' : 'Confirmé'}</b></div>
      </div>`,
  });
}

function detailNote(index) {
  const n = state.notes[index];
  if (!n) return;
  ouvrirDetail({
    titre: n.matiere,
    sous: `Note · ${dateCourte(n.date)}`,
    teinte: teinte(n.matiere),
    corps: `<div class="detail-note"><b>${f(v20(n))}</b><small>/20</small></div>
      <div class="detail-lignes">
        <div class="detail-ligne"><span>Note brute</span><b>${f(n.note)} / ${f(n.sur)}</b></div>
        <div class="detail-ligne"><span>Coefficient</span><b>${f(n.coef ?? 1)}</b></div>
        ${n.classe != null ? `<div class="detail-ligne"><span>Moyenne de classe</span><b>${f(n.classe)} / ${f(n.sur)}</b></div>` : ''}
        <div class="detail-ligne"><span>Date</span><b>${dateCourte(n.date)}</b></div>
      </div>
      ${n.commentaire ? `<p>${esc(n.commentaire)}</p>` : ''}`,
  });
}

function revelerNote(index) {
  const note = state.notes[index];
  if (!note || !estVerrouillee(note, state.revelees)) return false;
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
  return true;
}

function ouvrirFiche(type, index, extra) {
  if (type === 'note' && revelerNote(index)) return;
  if (type === 'devoir') detailDevoir(index);
  else if (type === 'cours') detailCours(index);
  else if (type === 'note') detailNote(index);
  else if (extra) ouvrirDetail(extra);
}

/* ---------- données ---------- */

function appliquerCache(cache) {
  state.eleve = cache.eleve || state.eleve;
  state.periode = cache.periode || null;
  state.notes = Array.isArray(cache.notes) ? cache.notes : [];
  state.revelees = reveleesInitiales(state.eleve, state.notes);
  state.devoirs = Array.isArray(cache.devoirs) ? cache.devoirs : [];
  state.cours = Array.isArray(cache.cours) ? cache.cours : [];
  state.prefs = { objectif: 14, modeAmis: 'clic', ...(cache.prefs || {}) };
  state.faits = cache.faits || {};
  state.horsLigne = true;
}

async function chargerDonnees() {
  const debut = aujourdhui();
  const [notes, listeDevoirs, etat, periodes] = await Promise.all([
    api.notes(),
    api.devoirs(debut, ajouterJours(debut, 14)),
    api.etat(),
    api.periodes().catch(() => ({ periodes: [] })),
  ]);
  state.notes = notes.notes;
  state.revelees = reveleesInitiales(state.eleve, state.notes);
  try {
    const distantes = await api.notesRevelees();
    const fusion = new Set([...state.revelees, ...(distantes.signatures || [])]);
    state.revelees = [...fusion];
    ecrireRevelees(state.eleve, state.revelees);
  } catch {
    /* hors ligne : on garde les révélations locales */
  }
  state.periode = notes.periode;
  state.periodes = periodes.periodes || [];
  state.devoirs = listeDevoirs;
  state.prefs = { objectif: 14, ...etat.prefs };
  state.faits = etat.devoirs_faits;
  state.abonnes = etat.abonnes ?? 0;
  state.veille = Boolean(etat.veille);
  state.horsLigne = false;
}

async function notifier(texte) {
  toast(texte);
  if (!('Notification' in window) || Notification.permission !== 'granted') return;
  try {
    const enregistrement = await navigator.serviceWorker?.getRegistration();
    if (enregistrement?.showNotification) {
      await enregistrement.showNotification('Moyeo', {
        body: texte,
        icon: '/icons/icon-192.png',
        badge: '/icons/icon-192.png',
        tag: 'moyeo',
      });
    } else {
      new Notification('Moyeo', { body: texte, icon: '/icons/icon-192.png' });
    }
  } catch {
    /* notification refusée par le système */
  }
}

async function rafraichir(manuel = false) {
  if (state.demo) return;
  try {
    const debut = aujourdhui();
    const [notes, listeDevoirs] = await Promise.all([
      api.notesPeriode(state.periodeChoisie),
      api.devoirs(debut, ajouterJours(debut, 14)),
    ]);
    const signature = liste => JSON.stringify(liste.map(x => [x.matiere, x.date, x.note, x.texte]));
    const notesChangees = signature(notes.notes) !== signature(state.notes);
    const devoirsChanges = signature(listeDevoirs) !== signature(state.devoirs);
    state.notes = notes.notes;
    state.periode = notes.periode;
    state.devoirs = listeDevoirs;
    if (notesChangees) notifier('Du nouveau dans tes notes');
    if (notesChangees || devoirsChanges || manuel) rendre();
    if (!state.enLigne || state.horsLigne) {
      state.enLigne = true;
      state.horsLigne = false;
      rendreEtat('à jour', 'accent');
    }
    if (manuel) toast('Données à jour');
  } catch (erreur) {
    if (erreur.status === 401) {
      rendreEtat('session expirée', 'warn');
      toast('Session PRONOTE expirée, reconnecte-toi.');
      clearInterval(minuteur);
      return;
    }
    if (state.enLigne) {
      state.enLigne = false;
      rendreEtat('hors ligne', 'warn');
      toast(`Rafraîchissement impossible : ${erreur.message}`);
    }
  }
}

function demarrerPolling() {
  clearInterval(minuteur);
  minuteur = setInterval(() => rafraichir(false), 9e5);
}

function squelette() {
  return `<section class="squelette" aria-hidden="true">
    <span class="sk sk-titre"></span>
    <span class="sk sk-bloc"></span>
    <span class="sk sk-ligne"></span>
    <span class="sk sk-ligne court"></span>
    <span class="sk sk-bloc"></span>
  </section>`;
}

async function demarrer() {
  const session = await api.session();
  state.eleve = session.eleve;
  $('accueil').hidden = true;
  $('login').hidden = true;
  $('app').hidden = false;
  $('eleve').textContent = session.eleve;
  $('vue').innerHTML = squelette();
  try {
    await chargerDonnees();
  } catch (erreur) {
    const cache = restaurer();
    if (!cache) throw erreur;
    appliquerCache(cache);
    rendreEtat('hors ligne', 'warn');
  }
  await assurerCours(state.jour).catch(() => {});
  try {
    const etatAdmin = await api.adminSession();
    state.admin = Boolean(etatAdmin.connecte);
  } catch {
    state.admin = false;
  }
  const { vue, jour } = lireUrl();
  if (jour) state.jour = jour;
  state.vue = vue;
  if (vue === 'Planning' && (state.prefs.modeAmis || 'clic') !== 'seul') await chargerAmis();
  rendre();
  demarrerPolling();
}

/* ---------- installation et notifications ---------- */

const estIOS = () =>
  /iphone|ipad|ipod/i.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

const installee = () =>
  window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

let invite = null;

function afficherInstall(force = false) {
  const bandeau = $('install');
  const aide = $('install-aide');
  const action = $('install-action');
  if (installee()) {
    bandeau.hidden = true;
    return;
  }
  if (estIOS()) {
    aide.textContent = "Dans Safari : bouton Partager, puis « Sur l'écran d'accueil ».";
    action.hidden = true;
  } else if (invite) {
    aide.textContent = 'Plein écran, démarrage rapide, notifications.';
    action.hidden = false;
  } else if (!force) {
    return;
  } else {
    aide.textContent = "Menu du navigateur, puis « Installer l'application ».";
    action.hidden = true;
  }
  bandeau.hidden = false;
}

window.addEventListener('beforeinstallprompt', evenement => {
  evenement.preventDefault();
  invite = evenement;
  if (!localStorage.getItem('install-vu')) afficherInstall();
});

$('install-action').addEventListener('click', async () => {
  if (!invite) return;
  invite.prompt();
  await invite.userChoice.catch(() => {});
  invite = null;
  $('install').hidden = true;
});

$('install-fermer').addEventListener('click', () => {
  $('install').hidden = true;
  localStorage.setItem('install-vu', '1');
});

function majNotifications() {
  if (!('Notification' in window)) return majNotifEtat('non prises en charge ici');
  if (Notification.permission === 'granted') {
    return majNotifEtat(state.abonnes ? `activées · ${state.abonnes} appareil(s)` : 'activées');
  }
  if (Notification.permission === 'denied') return majNotifEtat('refusées dans les réglages');
  majNotifEtat(
    estIOS() && !installee() ? "après installation sur l'écran d'accueil" : 'toucher pour activer',
  );
}

async function demanderNotifications() {
  if (!('Notification' in window)) return toast('Notifications non prises en charge ici.');
  if (!window.isSecureContext) return toast('Les notifications demandent HTTPS.');
  const permission = await Notification.requestPermission();
  if (permission !== 'granted') {
    majNotifications();
    return toast('Notifications refusées.');
  }
  try {
    await abonnerPush();
    majNotifications();
    toast('Notifications activées : tu seras prévenu à chaque nouvelle note.');
  } catch (erreur) {
    majNotifications();
    toast(`Abonnement impossible : ${erreur.message}`);
  }
}

const base64Url = texte => {
  const normalise = (texte + '='.repeat((4 - (texte.length % 4)) % 4))
    .replace(/-/g, '+')
    .replace(/_/g, '/');
  const binaire = atob(normalise);
  return Uint8Array.from(binaire, c => c.charCodeAt(0));
};

async function abonnerPush() {
  if (!('serviceWorker' in navigator) || !('PushManager' in window)) {
    throw new Error('Push non pris en charge sur cet appareil');
  }
  const enregistrement = await navigator.serviceWorker.ready;
  const { cle } = await api.clePush();
  const existant = await enregistrement.pushManager.getSubscription();
  const abonnement =
    existant ||
    (await enregistrement.pushManager.subscribe({
      userVisibleOnly: true,
      applicationServerKey: base64Url(cle),
    }));
  await api.abonner({ ...abonnement.toJSON(), appareil: navigator.userAgent.slice(0, 110) });
  return abonnement;
}

async function testerNotifications() {
  try {
    const resultat = await api.testerPush();
    toast(
      resultat.envoyes
        ? `Notification de test envoyée à ${resultat.envoyes} appareil(s).`
        : "Aucun appareil abonné : active d'abord les notifications.",
    );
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
  ouvrirFiche,
  appliquerFiltre,
  rafraichir,
  chargerPeriode,
  demanderNotifications,
  testerNotifications,
  afficherInstall,
});

installerRouteur(aller);

window.addEventListener('resize', placerLueur);
$('nav').addEventListener('scroll', placerLueur, { passive: true });
window.addEventListener(
  'scroll',
  () => $('nav')?.classList.toggle('defile', window.scrollY > 8),
  { passive: true },
);

document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible' && !state.demo) rafraichir(false);
});
window.addEventListener('online', () => {
  if (!state.demo) rafraichir(true);
});

$('login').addEventListener('submit', async evenement => {
  evenement.preventDefault();
  const message = $('msg');
  message.classList.remove('bad');
  message.textContent = 'Connexion...';
  try {
    await api.connexion({
      url: $('url').value,
      identifiant: $('identifiant').value,
      mdp: $('mdp').value,
    });
    $('mdp').value = '';
    await demarrer();
  } catch (erreur) {
    message.classList.add('bad');
    message.textContent =
      erreur.status === 401
        ? 'Identifiants refusés par PRONOTE.'
        : `Connexion impossible : ${erreur.message}`;
  }
});

$('demo').addEventListener('click', () => {
  const jour = n => ajouterJours(aujourdhui(), n);
  const note = (matiere, valeur, classe, decalage) => ({
    matiere,
    note: valeur,
    classe,
    sur: 20,
    coef: 1,
    date: jour(decalage),
  });
  state.demo = true;
  state.eleve = 'Démo';
  state.periode = { nom: 'Trimestre 1', debut: jour(-60), fin: jour(30) };
  state.notes = [
    note('Maths', 11, 12, -20),
    note('Anglais', 15, 13, -10),
    note('Maths', 16, 12, -2),
    note('Histoire', 13, 12, -5),
    note('Physique', 16, 11, 0),
  ];
  state.revelees = state.notes.slice(0, -1).map(signature);
  state.devoirs = [
    { matiere: 'Maths', texte: 'Contrôle sur les fonctions', date: jour(2), fait: false, fichiers: [] },
    { matiere: 'Anglais', texte: 'Lire le chapitre 4', date: jour(1), fait: false, fichiers: [] },
    { matiere: 'Physique', texte: 'Exercices 12 à 18 page 74', date: jour(1), fait: false, fichiers: [] },
    { matiere: 'Philosophie', texte: 'Lire le texte de Kant', date: jour(3), fait: false, fichiers: [] },
  ];
  state.cours = [
    { matiere: 'Anglais', debut: `${jour(0)}T09:00`, fin: `${jour(0)}T10:00`, salle: 'B12', annule: false, controle: false, prof: 'Mme Durand' },
    { matiere: 'Maths', debut: `${jour(0)}T10:15`, fin: `${jour(0)}T11:15`, salle: 'A04', annule: false, controle: true, prof: 'M. Petit' },
    { matiere: 'Histoire', debut: `${jour(0)}T14:00`, fin: `${jour(0)}T15:00`, salle: 'C21', annule: true, controle: false, prof: '' },
    { matiere: 'Maths', debut: `${jour(1)}T08:00`, fin: `${jour(1)}T09:00`, salle: 'A04', annule: false, controle: false, prof: 'M. Petit' },
    { matiere: 'SVT', debut: `${jour(2)}T11:30`, fin: `${jour(2)}T12:30`, salle: 'Labo', annule: false, controle: false, prof: '' },
    { matiere: 'Français', debut: `${jour(3)}T09:00`, fin: `${jour(3)}T10:00`, salle: 'D02', annule: false, controle: false, prof: '' },
  ];
  state.prefs = { objectif: 14, modeAmis: 'clic' };
  state.faits = {};
  state.sim = [];
  state.jour = aujourdhui();
  state.partages = [];
  state.code = '';
  state.dureePartage = 7;
  state.notesPartage = false;
  state.admin = false;
  state.adminComptes = null;
  state.absences = {
    absences: [
      { debut: `${jour(-6)}T08:00`, fin: `${jour(-6)}T12:00`, justifiee: true, heures: '4', jours: 0, motifs: ['Maladie'] },
    ],
    retards: [{ date: `${jour(-3)}T08:05`, minutes: 5, justifie: false, motifs: ['Transport'] }],
    punitions: [],
  };
  state.amis = [
    { id: 'demo-lea', libelle: 'Léa', url: '', code: '482913', notes: true, cree: '', maj: '' },
    { id: 'demo-tom', libelle: 'Tom', url: '', code: '715204', notes: false, cree: '', maj: '' },
  ];
  state.amisCours = [
    {
      id: 'demo-lea',
      libelle: 'Léa',
      eleve: 'Léa',
      erreur: '',
      cours: [
        { matiere: 'Maths', debut: `${jour(0)}T09:00`, fin: `${jour(0)}T11:00`, salle: 'A04', prof: 'M. Petit', classe: '2nde B', annule: false, controle: false, absent: false },
        { matiere: 'SVT', debut: `${jour(0)}T14:00`, fin: `${jour(0)}T16:00`, salle: 'Labo', prof: 'Mme Roux', classe: '2nde B', annule: false, controle: false, absent: false },
      ],
    },
    {
      id: 'demo-tom',
      libelle: 'Tom',
      eleve: 'Tom',
      erreur: '',
      cours: [
        { matiere: 'Français', debut: `${jour(0)}T10:00`, fin: `${jour(0)}T12:00`, salle: 'D02', prof: 'M. Blanc', classe: '2nde A', annule: false, controle: false, absent: false },
        { matiere: 'Anglais', debut: `${jour(0)}T15:00`, fin: `${jour(0)}T16:00`, salle: 'B12', prof: 'Mme Durand', classe: '2nde A', annule: false, controle: false, absent: false },
      ],
    },
  ];
  state.classement = {
    matieres: [
      { matiere: 'Anglais', rangs: [{ nom: 'Léa', moyenne: 16.5, moi: false }, { nom: 'Démo', moyenne: 15, moi: true }, { nom: 'Tom', moyenne: 11, moi: false }] },
      { matiere: 'Maths', rangs: [{ nom: 'Léa', moyenne: 17, moi: false }, { nom: 'Démo', moyenne: 13.5, moi: true }, { nom: 'Tom', moyenne: 9.5, moi: false }] },
    ],
    ignores: [],
  };
  $('accueil').hidden = true;
  $('login').hidden = true;
  $('app').hidden = false;
  $('eleve').textContent = 'Démo';
  rendre();
});

(async () => {
  const theme = localStorage.getItem('moyeo-theme');
  if (theme === 'dark' || theme === 'light') document.documentElement.dataset.theme = theme;
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('/sw.js').catch(() => {});
  }
  majNotifications();
  if (!localStorage.getItem('install-vu')) setTimeout(() => afficherInstall(), 1200);
  try {
    await demarrer();
  } catch (erreur) {
    const cache = restaurer();
    if (erreur.status === 0 && cache) {
      appliquerCache(cache);
      $('accueil').hidden = true;
      $('login').hidden = true;
      $('app').hidden = false;
      $('eleve').textContent = cache.eleve || 'Hors ligne';
      rendreEtat('hors ligne', 'warn');
      rendre();
      return;
    }
    montrerAccueil();
    if (erreur.status !== 401) {
      $('accueil-msg').textContent = `Serveur injoignable : ${erreur.message}`;
      $('accueil-msg').classList.add('bad');
    }
  }
})();
