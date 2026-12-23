import { ico } from '../lib/format.js';
import { interrupteur, ligneReglage, segments } from '../composants.js';

const estIOS = () =>
  /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

export const installee = () =>
  window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

/** 'actives', 'a-activer', ou la raison pour laquelle c'est impossible ici. */
export function etatAlertes(s) {
  if (s.demo) return 'Dans la démo, rien n\'est envoyé.';
  if (!window.isSecureContext) return 'Les notifications demandent une adresse en HTTPS.';
  if (!('Notification' in window) || !('PushManager' in window))
    return estIOS() && !installee() ? "Sur iPhone, ajoute d'abord Moyeo à l'écran d'accueil." : 'Ce navigateur ne gère pas les notifications.';
  if (Notification.permission === 'denied') return 'Notifications refusées : autorise-les dans les réglages du navigateur.';
  return Notification.permission === 'granted' && s.abonneIci ? 'actives' : 'a-activer';
}

/** Rappel affiché là où une fonction dépend des notifications. Rien si tout va bien. */
export function alertesHtml(s) {
  const etat = etatAlertes(s);
  if (etat === 'actives') return '';
  return `<div class="card bandeau avis"><span class="tuile-ico" style="--k:var(--c-orange)">${ico('Notifications')}</span><div class="grow"><b>Notifications</b><small>${etat === 'a-activer' ? "Pas encore activées sur cet appareil." : etat}</small></div>${etat === 'a-activer' ? '<button type="button" class="btn petit" data-action="alertes">Activer</button>' : ''}</div>`;
}

const bouton = (action, icone, titre, detail, danger = '') =>
  `<button type="button" class="item ${danger}" data-action="${action}"><span class="ico-ligne">${ico(icone)}</span><span class="grow"><b>${titre}</b><small>${detail}</small></span></button>`;

export function rendre(s) {
  const etat = etatAlertes(s);
  const soir = s.carnet.rappel;
  let theme = 'auto';
  try {
    theme = localStorage.getItem('moyeo-theme') || 'auto';
  } catch {
    /* stockage désactivé */
  }
  return `<div class="colonnes egales"><div class="col">
      <section style="--o:0"><h2>Apparence</h2><div class="card groupe">${ligneReglage('Thème', segments({ nom: 'Thème', action: 'theme', choix: [['auto', 'Auto'], ['light', 'Clair'], ['dark', 'Sombre']], actif: theme }))}${ligneReglage('Cantine', interrupteur({ nom: 'Afficher la cantine', coche: s.options.cantine, action: 'option', donnees: 'data-option="cantine"' }), 'Menus de la semaine dans le menu')}</div></section>
      <section style="--o:1"><h2>Alertes</h2>${alertesHtml(s)}<div class="list">
        ${etat === 'actives' ? bouton('alertes-test', 'Notifications', 'Tester les notifications', 'Activées sur cet appareil') : ''}
        ${ligneReglage('Rappel du soir', interrupteur({ nom: 'Rappel du soir', coche: soir.actif, action: 'rappel' }), 'Devoirs et contrôles du lendemain')}
        ${soir.actif ? ligneReglage('Heure du rappel', `<select data-change="rappel-heure" aria-label="Heure du rappel">${Array.from({ length: 24 }, (_, h) => `<option value="${h}"${h === soir.heure ? ' selected' : ''}>${h} h</option>`).join('')}</select>`) : ''}
      </div><p class="aide">Une fois activées : nouvelles notes, cours annulés ou déplacés, séances de révision, lever et départ. C'est ton serveur qui les envoie, même page fermée.</p></section>
    </div><div class="col">
      <section style="--o:2"><h2>Application</h2><div class="list">
        ${installee() ? '' : bouton('installer', 'Plus', "Installer l'application", 'Dans sa propre fenêtre')}
        ${bouton('guide-revoir', 'Informations', 'Revoir le guide', 'La visite, les amis et les objectifs')}
        ${bouton('admin', 'Admin', 'Administration', 'Comptes et activité du serveur')}
      </div></section>
      <section style="--o:3"><h2>Compte</h2><div class="list">
        ${bouton('quitter', 'Quitter', s.demo ? 'Quitter la démo' : 'Se déconnecter', s.demo ? "Revenir à l'accueil" : 'Ferme la session PRONOTE')}
        ${s.demo ? '' : bouton('supprimer-compte', 'Alerte', 'Supprimer mes données', 'Compte, carnet, partages, amis, notifications', 'danger')}
      </div></section>
    </div></div>`;
}
