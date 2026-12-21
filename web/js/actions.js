import { api } from './api.js';
import { state, aujourdhui } from './state.js';
import { ajouterJours, esc } from './lib/format.js';
import { toast, ouvrirSheet, fermerDetail } from './ui.js';
import * as planning from './views/planning.js';
import * as simulateur from './views/simulateur.js';
import * as orientation from './views/orientation.js';

const $ = id => document.getElementById(id);

export function installerActions(deps) {
  const { aller, changerJour, rendre, chargerAmis, ouvrirFiche, appliquerFiltre, rafraichir, chargerPeriode } =
    deps;

  $('vue').addEventListener('click', async evenement => {
    if (evenement.target.closest('[data-stop]')) return;

    const fiche = evenement.target.closest('[data-detail]');
    if (fiche) {
      ouvrirFiche(fiche.dataset.detail, Number(fiche.dataset.index));
      return;
    }

    const bouton = evenement.target.closest('[data-action]');
    if (!bouton) return;
    const action = bouton.dataset.action;

    if (action === 'jour') await changerJour(bouton.dataset.jour);
    else if (action === 'jour-rel')
      await changerJour(ajouterJours(state.jour, Number(bouton.dataset.delta)));
    else if (action === 'aujourdhui') await changerJour(aujourdhui());
    else if (action === 'aller') aller(bouton.dataset.vue);
    else if (action === 'vue-planning') {
      state.modePlanning = bouton.dataset.mode === 'semaine' ? 'semaine' : 'jour';
      rendre();
    } else if (action === 'mode-amis') {
      const mode = bouton.dataset.mode;
      state.prefs = { ...state.prefs, modeAmis: mode };
      if (mode !== 'seul') await chargerAmis();
      if (!state.demo) {
        api.prefs({ objectif: state.prefs.objectif, modeAmis: mode }).catch(() => {});
      }
      rendre();
    } else if (action === 'libre-qui') {
      const debut = Number(bouton.dataset.debut);
      const fin = Number(bouton.dataset.fin);
      const heure = m =>
        `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
      if (!state.demo && !(state.amisCours || []).length) await chargerAmis();
      const gens = planning.quiEstLibre(state, state.jour, debut, fin);
      const lignes = gens
        .map(g => {
          const plages = g.creneaux.map(c => `${heure(c.debut)} – ${heure(c.fin)}`).join(', ');
          const occupe = g.occupations[0];
          const statut = g.erreur
            ? esc(g.erreur)
            : g.libre
              ? 'libre'
              : g.creneaux.length
                ? `libre ${plages}`
                : `en cours${occupe ? ` · ${esc(occupe.titre)} ${heure(occupe.debut)} – ${heure(occupe.fin)}` : ''}`;
          return `<div class="libre-ligne"><b>${esc(g.nom)}</b><span class="chip${g.libre ? ' accent' : ''}">${statut}</span></div>`;
        })
        .join('');
      const disponibles = gens.filter(g => g.creneaux.length).length;
      const corps = gens.length
        ? `<p>${disponibles} personne${disponibles > 1 ? 's' : ''} disponible${disponibles > 1 ? 's' : ''} sur ${gens.length}.</p><div class="libre-liste">${lignes}</div>`
        : `<p>Aucun ami enregistré. Ajoute un code de partage dans l'onglet Partage.</p>`;
      ouvrirFiche('libre', 0, {
        titre: 'Qui est libre ?',
        sous: `Temps libre · ${heure(debut)} – ${heure(fin)}`,
        corps,
      });
    } else if (action === 'ami-supprimer') {
      try {
        await api.supprimerAmi(bouton.dataset.id);
        state.amis = await api.amis();
        state.amisCours = [];
        rendre();
        toast('Ami retiré');
      } catch (erreur) {
        toast(`Retrait impossible : ${erreur.message}`);
      }
    } else if (action === 'ami-notes') {
      const ami = state.amis.find(a => a.id === bouton.dataset.id);
      if (!ami) return;
      try {
        await api.modifierAmi(ami.id, { notes: bouton.dataset.notes === '1' });
        state.amis = await api.amis();
        rendre();
      } catch (erreur) {
        toast(`Modification impossible : ${erreur.message}`);
      }
    } else if (action === 'partage-copier') {
      try {
        await navigator.clipboard.writeText(bouton.dataset.code);
        toast('Code copié');
      } catch {
        toast('Copie impossible, note le code à la main');
      }
    } else if (action === 'partage-duree') {
      state.dureePartage = Number(bouton.dataset.jours) || 7;
      rendre();
    } else if (action === 'partage-nouveau') {
      if (state.demo) {
        toast('Le partage nécessite une vraie connexion PRONOTE');
        return;
      }
      try {
        const cree = await api.creerPartage({
          libelle: '',
          jours: state.dureePartage || 7,
          notes: Boolean($('partage-notes')?.checked),
        });
        state.code = cree.code;
        state.partages = await api.partages();
        rendre();
        toast(`Code ${cree.code} créé`);
      } catch (erreur) {
        toast(`Création impossible : ${erreur.message}`);
      }
    } else if (action === 'partage-revoquer') {
      try {
        await api.revoquerPartage(bouton.dataset.id);
        state.partages = await api.partages();
        state.code = '';
        rendre();
        toast('Code révoqué');
      } catch (erreur) {
        toast(`Révocation impossible : ${erreur.message}`);
      }
    } else if (action === 'admin-rafraichir') {
      try {
        state.adminComptes = await api.adminComptes();
        rendre();
      } catch (erreur) {
        toast(`Rafraîchissement impossible : ${erreur.message}`);
      }
    } else if (action === 'admin-deconnexion') {
      try {
        await api.adminDeconnexion();
      } catch {
        /* session déjà fermée */
      }
      state.admin = false;
      state.adminComptes = null;
      aller('Accueil');
    } else if (action === 'admin-supprimer') {
      const nom = bouton.dataset.nom || 'ce compte';
      if (!confirm(`Supprimer ${nom} et toutes ses données ? Cette action est définitive.`)) return;
      try {
        await api.adminSupprimer(bouton.dataset.id);
        state.adminComptes = await api.adminComptes();
        rendre();
        toast('Compte supprimé');
      } catch (erreur) {
        toast(`Suppression impossible : ${erreur.message}`);
      }
    } else if (action === 'sim-vider') {
      state.sim = [];
      rendre();
    } else if (action === 'sim-cible') simulateur.cible(state);
    else if (action === 'sim-add') {
      const matiere = $('sm')?.value;
      const note = Number($('sn')?.value);
      const coef = Number($('sc')?.value);
      if (!matiere || !(coef > 0) || !Number.isFinite(note) || note < 0 || note > 20) return;
      state.sim.push({ matiere, note, sur: 20, coef });
      rendre();
    }
  });

  $('vue').addEventListener('keydown', evenement => {
    if (evenement.key !== 'Enter' && evenement.key !== ' ') return;
    const fiche = evenement.target.closest('[data-detail]');
    if (fiche) {
      evenement.preventDefault();
      ouvrirFiche(fiche.dataset.detail, Number(fiche.dataset.index));
      return;
    }
    const libre = evenement.target.closest('[data-action="libre-qui"]');
    if (libre) {
      evenement.preventDefault();
      libre.click();
    }
  });

  $('vue').addEventListener('submit', async evenement => {
    if (evenement.target.id === 'form-admin') {
      evenement.preventDefault();
      const motdepasse = $('admin-mdp')?.value ?? '';
      try {
        await api.adminConnexion(motdepasse);
        state.admin = true;
        state.adminComptes = await api.adminComptes();
        rendre();
        toast('Administration ouverte');
      } catch (erreur) {
        toast(
          erreur.status === 401 ? 'Mot de passe incorrect' : `Connexion impossible : ${erreur.message}`,
        );
      }
      return;
    }
    if (evenement.target.id === 'form-ami') {
      evenement.preventDefault();
      if (state.demo) {
        toast('Les amis nécessitent une vraie connexion PRONOTE');
        return;
      }
      const code = $('ami-code')?.value?.trim() ?? '';
      const notes = Boolean($('ami-notes')?.checked);
      try {
        const ami = await api.ajouterAmi({ code, notes });
        state.amis = await api.amis();
        state.amisCours = [];
        rendre();
        toast(`${ami.libelle} ajouté`);
      } catch (erreur) {
        toast(`Ajout impossible : ${erreur.message}`);
      }
      return;
    }
    if (evenement.target.id !== 'form-orientation') return;
    evenement.preventDefault();
    await orientation.chercher();
  });

  $('vue').addEventListener('change', async evenement => {
    const cible = evenement.target;

    if (cible.id === 'plan-date' && cible.value) {
      await changerJour(cible.value);
      return;
    }

    if (cible.id === 'periode-select') {
      await chargerPeriode(cible.value);
      return;
    }

    if (cible.id === 'partage-notes') {
      state.notesPartage = cible.checked;
      return;
    }

    if (cible.id === 'obj') {
      const valeur = Math.min(20, Math.max(0, Number(cible.value) || 0));
      state.prefs.objectif = valeur;
      const barre = $('obj-bar');
      if (barre) barre.max = valeur || 14;
      try {
        await api.prefs({ objectif: valeur });
      } catch {
        toast('Objectif gardé pour cette session seulement.');
      }
      return;
    }

    if (cible.dataset.devoir != null) {
      const devoir = state.devoirs[Number(cible.dataset.devoir)];
      if (!devoir) return;
      const signature = `${devoir.matiere}${devoir.date}${devoir.texte}`;
      state.faits[signature] = cible.checked;
      try {
        await api.devoirFait(signature, cible.checked);
      } catch {
        toast('Coché pour cette session seulement.');
      }
    }
  });

  $('vue').addEventListener('input', evenement => {
    if (evenement.target.id !== 'filtre-matiere') return;
    state.filtreMatiere = evenement.target.value;
    appliquerFiltre();
  });

  $('nav').addEventListener('click', evenement => {
    const bouton = evenement.target.closest('[data-vue]');
    if (bouton) aller(bouton.dataset.vue);
  });

  $('rafraichir')?.addEventListener('click', () => rafraichir(true));

  $('theme')?.addEventListener('click', () => {
    const racine = document.documentElement;
    const sombre = racine.dataset.theme
      ? racine.dataset.theme === 'dark'
      : window.matchMedia('(prefers-color-scheme: dark)').matches;
    const suivant = sombre ? 'light' : 'dark';
    racine.dataset.theme = suivant;
    try {
      localStorage.setItem('moyeo-theme', suivant);
    } catch {
      /* stockage désactivé */
    }
  });

  $('menu').addEventListener('click', () => ouvrirSheet($('sheet').hidden));
  $('sheet').addEventListener('click', evenement => {
    if (evenement.target === $('sheet')) ouvrirSheet(false);
  });
  $('sheet').addEventListener('click', async evenement => {
    const item = evenement.target.closest('[data-sheet]');
    if (!item) return;
    const action = item.dataset.sheet;
    ouvrirSheet(false);
    if (action === 'notifications') await deps.demanderNotifications();
    else if (action === 'tester') await deps.testerNotifications();
    else if (action === 'installer') deps.afficherInstall(true);
    else if (action === 'admin') aller('Admin');
    else if (action === 'supprimer') {
      if (!confirm('Supprimer ton compte et toutes tes données Moyeo ? Cette action est définitive.')) return;
      try {
        await api.supprimerCompte();
        location.reload();
      } catch (erreur) {
        toast(`Suppression impossible : ${erreur.message}`);
      }
    } else if (action === 'quitter') {
      try {
        await api.deconnexion();
      } catch {
        /* session déjà fermée */
      }
      location.reload();
    }
  });

  $('detail').addEventListener('click', evenement => {
    if (evenement.target === $('detail') || evenement.target.closest('#detail-fermer')) fermerDetail();
  });

  document.addEventListener('keydown', evenement => {
    if (evenement.key !== 'Escape') return;
    ouvrirSheet(false);
    fermerDetail();
  });
}
