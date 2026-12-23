import { api } from './api.js';
import { state, aujourdhui, objectif, objectifDe } from './state.js';
import { ajouterJours, esc, f, hhmm, lireNombre, lundi, minutes, pluriel } from './lib/format.js';
import { besoin, cle } from './lib/grades.js';
import { ecrireReglage } from './lib/appareil.js';
import { cleExamen, joursDeRevision, repartir, seancesConseillees } from './lib/revisions.js';
import { iconeMatiere } from './lib/matiere.js';
import { modifierCarnet } from './carnet.js';
import { clicsGuide } from './guide.js';
import { toast, ouvrirDetail, fermerDetail } from './ui.js';
import * as planning from './views/planning.js';
import * as orientation from './views/orientation.js';
import * as revisions from './views/revisions.js';
import * as objectifs from './views/objectifs.js';
import * as bac from './views/bac.js';
import * as tache from './views/tache.js';
import { listeHtml } from './views/notes.js';

const $ = id => document.getElementById(id);
const borner = (v, min, max) => Math.min(max, Math.max(min, v));

export function installerActions(deps) {
  const { aller, changerJour, rendre, chargerAmis, chargerVue, ouvrirFiche } = deps;

  /** Change le carnet, puis l'affichage. L'envoi au serveur suit. */
  const changer = modification => {
    modifierCarnet(modification);
    rendre();
  };

  /** Exécute un appel au serveur et dit clairement s'il échoue. */
  const tenter = async (echec, action) => {
    try {
      await action();
      return true;
    } catch (erreur) {
      toast(`${echec} : ${erreur.message}`);
      return false;
    }
  };

  /* ---------- formulaires du carnet ---------- */

  const ouvrirTache = t =>
    ouvrirDetail({
      titre: t.id ? 'Modifier' : 'Ajouter un devoir ou un contrôle',
      sous: 'Mon carnet',
      corps: tache.formulaire(
        t,
        [...new Set([...state.notes, ...state.cours, ...state.devoirs].map(x => x.matiere))].sort((a, b) => a.localeCompare(b, 'fr')),
      ),
    });

  /** Plan en cours de préparation dans la fiche ouverte. */
  let brouillon = null;
  const memePlan = d => p => cleExamen(p.matiere, p.date) === cleExamen(d.matiere, d.date);

  const montrerPlan = () =>
    ouvrirDetail({
      titre: brouillon.matiere,
      sous: 'Planifier mes révisions',
      icone: iconeMatiere(brouillon.matiere),
      corps: revisions.formulaire(brouillon),
    });

  const enregistrerPlan = plan => m => {
    m.plans = [...m.plans.filter(p => !memePlan(plan)(p)), plan];
  };

  const ouvrirObjectif = matiere =>
    ouvrirDetail({
      titre: matiere || 'Objectif général',
      sous: 'Moyenne à atteindre',
      icone: matiere ? iconeMatiere(matiere) : '',
      corps: objectifs.formulaire(matiere ? objectifDe(matiere) : objectif(), matiere),
    });

  /** Note essayée dans la fiche ouverte. */
  let essai = null;
  const montrerEssai = () =>
    ouvrirDetail({
      titre: essai.matiere,
      sous: 'Au prochain contrôle',
      icone: iconeMatiere(essai.matiere),
      corps: objectifs.fiche(state, essai),
    });

  /* ---------- clics ---------- */

  const { envoyer: envoyerBac, ...guides } = clicsGuide(rendre);

  const CLICS = {
    ...guides,
    aller: d => aller(d.vue),
    matiere: d => {
      fermerDetail();
      aller('Notes', { matiere: d.matiere });
    },
    reessayer: () => chargerVue(true),

    jour: d => {
      const vueJour = state.modePlanning === 'semaine' && d.ouvrir;
      if (vueJour) state.modePlanning = 'jour';
      if (vueJour) rendre();
      return changerJour(d.jour, Boolean(vueJour));
    },
    'jour-rel': d => changerJour(ajouterJours(state.jour, Number(d.delta) * (state.modePlanning === 'semaine' ? 7 : 1))),
    aujourdhui: () => changerJour(aujourdhui()),
    'vue-planning': d => {
      state.modePlanning = d.valeur;
      rendre();
      return changerJour(state.jour, true);
    },
    ami: d => {
      const affiches = state.amisAffiches.includes(d.id) ? state.amisAffiches.filter(id => id !== d.id) : [...state.amisAffiches, d.id];
      state.amisAffiches = affiches;
      ecrireReglage('amis-affiches', affiches);
      planning.glisser(rendre);
    },
    'libre-qui': async d => {
      const [debut, fin] = [Number(d.debut), Number(d.fin)];
      const gens = planning.quiEstLibre(state, state.jour, debut, fin);
      const plage = x => `${hhmm(x.debut)} – ${hhmm(x.fin)}`;
      const statut = g => {
        if (g.erreur) return esc(g.erreur);
        if (g.libre) return 'libre';
        if (g.creneaux.length) return `libre ${g.creneaux.map(plage).join(', ')}`;
        const cours = g.occupations[0];
        return `en cours${cours ? ` · ${esc(cours.titre)} ${plage(cours)}` : ''}`;
      };
      const disponibles = gens.filter(g => g.creneaux.length).length;
      ouvrirDetail({
        titre: 'Qui est libre ?',
        sous: `Temps libre · ${plage({ debut, fin })}`,
        corps: gens.length
          ? `<p>${disponibles} sur ${gens.length} ${disponibles > 1 ? 'sont disponibles' : 'est disponible'}.</p><div class="libre-liste">${gens
              .map(g => `<div class="libre-ligne"><b>${esc(g.nom)}</b><span class="chip${g.libre ? ' accent' : ''}">${statut(g)}</span></div>`)
              .join('')}</div>`
          : '<p>Aucun ami enregistré. Ajoute-en un avec le bouton + du planning.</p>',
      });
    },

    'tache-nouvelle': d => ouvrirTache({ date: ajouterJours(aujourdhui(), 1), controle: Boolean(d.controle) }),
    'tache-modifier': d => ouvrirTache(state.carnet.taches.find(t => t.id === d.id)),
    'tache-supprimer': d => {
      changer(m => {
        m.taches = m.taches.filter(t => t.id !== d.id);
      });
      fermerDetail();
      toast('Supprimé de ton carnet');
    },

    planifier: d => {
      const ancien = state.carnet.plans.find(memePlan(d));
      const faites = ancien?.seances.filter(s => s.faite) ?? [];
      brouillon = {
        matiere: d.matiere,
        date: d.date,
        texte: ancien?.texte ?? d.texte ?? '',
        minutes: ancien?.minutes ?? 30,
        heure: ancien?.heure ?? 18 * 60,
        faites,
      };
      const reste = ancien ? ancien.seances.length - faites.length : seancesConseillees(aujourdhui(), d.date);
      brouillon.nombre = borner(reste, 1, revisions.maximumPlan(brouillon));
      montrerPlan();
    },
    'plan-nombre': d => {
      brouillon.nombre = borner(brouillon.nombre + Number(d.delta), 1, revisions.maximumPlan(brouillon));
      montrerPlan();
    },
    'plan-supprimer': d => {
      changer(m => {
        m.plans = m.plans.filter(p => !memePlan(d)(p));
      });
      toast('Plan supprimé');
    },
    'plan-rattraper': d =>
      changer(m => {
        const plan = m.plans.find(memePlan(d));
        if (plan) plan.seances = repartir(plan.seances, aujourdhui(), plan.date);
      }),

    viser: d => {
      state.viser.generale = Boolean(d.valeur);
      rendre();
    },
    'viser-nombre': d => {
      state.viser.nombre = borner(state.viser.nombre + Number(d.delta), 1, 6);
      rendre();
    },
    'objectif-general': () => ouvrirObjectif(''),
    simuler: d => {
      const { coef } = state.viser;
      const b = besoin([...state.notes, ...state.sim], d.matiere, objectifDe(d.matiere), { coef });
      // Le curseur part de la note qui suffit.
      const depart = b?.etat === 'note' ? Math.ceil(b.note * 2 - 1e-6) / 2 : b?.etat === 'impossible' ? 20 : 10;
      essai = { matiere: d.matiere, note: depart, coef };
      montrerEssai();
    },
    'essai-coef': d => {
      essai.coef = borner(essai.coef + Number(d.delta), 0.5, 10);
      montrerEssai();
    },
    'essai-garder': () => {
      state.sim.push({ matiere: essai.matiere, note: essai.note, sur: 20, coef: essai.coef });
      fermerDetail();
      rendre();
      toast(`${f(essai.note)} en ${essai.matiere} ajouté à la simulation`);
    },
    'objectif-effacer': d => {
      changer(m => {
        delete m.objectifs[d.matiere];
      });
      fermerDetail();
    },

    bac: d =>
      changer(m => {
        m.bac[d.champ] = d.valeur;
      }),
    'bac-options': d =>
      changer(m => {
        m.bac.options = borner(m.bac.options + Number(d.delta), 0, 4);
      }),
    'bac-epreuve': d =>
      ouvrirDetail({
        titre: bac.calculer(state).r.lignes.find(l => l.epreuve.id === d.id).epreuve.nom,
        sous: 'Bac',
        corps: bac.formulaire(state, d.id),
      }),
    'bac-matiere': d => {
      changer(m => {
        delete m.bac.notes[d.id];
        m.bac.matieres[d.id] = d.matiere;
      });
      fermerDetail();
    },

    'reveil-pas': d =>
      changer(m => {
        m.reveil[d.champ] = borner(m.reveil[d.champ] + Number(d.delta), 0, 180);
      }),
    'semaine-menus': d => {
      if (state.demo && d.jour !== lundi(aujourdhui())) return toast('La démo ne contient que cette semaine.');
      state.semaineMenus = d.jour;
      return state.demo ? rendre() : chargerVue(true);
    },
    information: d => deps.ouvrirInformation(Number(d.index)),

    theme: d => {
      const racine = document.documentElement;
      if (d.valeur === 'auto') delete racine.dataset.theme;
      else racine.dataset.theme = d.valeur;
      try {
        localStorage.setItem('moyeo-theme', d.valeur);
      } catch {
        /* stockage désactivé */
      }
      if (state.vue === 'Reglages') rendre();
    },
    alertes: () => deps.demanderNotifications(),
    'alertes-test': () => deps.testerNotifications(),
    installer: () => deps.afficherInstall(true),
    admin: () => aller('Admin'),
    quitter: async () => {
      if (!state.demo) await api.deconnexion().catch(() => {});
      location.assign('/');
    },
    'supprimer-compte': async () => {
      if (!confirm('Supprimer ton compte et toutes tes données Moyeo ? Cette action est définitive.')) return;
      if (await tenter('Suppression impossible', api.supprimerCompte)) location.assign('/');
    },

    'ami-supprimer': d =>
      tenter('Retrait impossible', async () => {
        await api.supprimerAmi(d.id);
        state.amis = await api.amis();
        state.amisCours = [];
        state.amisLundi = '';
        rendre();
        toast('Ami retiré');
      }),
    'ami-notes': d =>
      tenter('Modification impossible', async () => {
        await api.modifierAmi(d.id, { notes: d.notes === '1' });
        state.amis = await api.amis();
        rendre();
      }),
    'partage-copier': async d => {
      try {
        await navigator.clipboard.writeText(d.code);
        toast('Code copié');
      } catch {
        toast('Copie impossible, note le code à la main');
      }
    },
    'partage-duree': d => {
      state.dureePartage = Number(d.jours) || 7;
      rendre();
    },
    'partage-nouveau': () => {
      if (state.demo) return toast('Le partage nécessite une vraie connexion PRONOTE');
      return tenter('Création impossible', async () => {
        const cree = await api.creerPartage({
          libelle: '',
          jours: state.dureePartage || 7,
          notes: Boolean($('partage-notes')?.checked),
        });
        state.code = cree.code;
        state.partages = await api.partages();
        rendre();
        toast(`Code ${cree.code} créé`);
      });
    },
    'partage-revoquer': d =>
      tenter('Révocation impossible', async () => {
        await api.revoquerPartage(d.id);
        state.partages = await api.partages();
        state.code = '';
        rendre();
        toast('Code révoqué');
      }),

    'admin-rafraichir': () => chargerVue(true),
    'admin-deconnexion': async () => {
      await api.adminDeconnexion().catch(() => {});
      state.admin = false;
      state.adminComptes = null;
      aller('Reglages');
    },
    'admin-supprimer': d => {
      if (!confirm(`Supprimer ${d.nom || 'ce compte'} et toutes ses données ? Cette action est définitive.`)) return;
      return tenter('Suppression impossible', async () => {
        await api.adminSupprimer(d.id);
        state.adminComptes = await api.adminComptes();
        rendre();
        toast('Compte supprimé');
      });
    },

    'sim-vider': () => {
      state.sim = [];
      rendre();
    },
    'sim-retirer': d => {
      state.sim.splice(Number(d.index), 1);
      rendre();
    },
  };

  /* ---------- changements ---------- */

  const CHANGEMENTS = {
    periode: (d, champ) => deps.chargerPeriode(champ.value),
    devoir: async (d, champ) => {
      const devoir = state.devoirs[Number(d.index)];
      if (!devoir) return;
      if (devoir.tache) {
        const coche = champ.checked;
        changer(m => {
          const t = m.taches.find(x => x.id === devoir.tache);
          if (t) t.fait = coche;
        });
        return;
      }
      state.faits[cle(devoir)] = champ.checked;
      const coche = champ.checked;
      rendre();
      if (state.demo) return;
      await api.devoirFait(cle(devoir), coche).catch(() => toast('Coché pour cette session seulement.'));
    },
    seance: (d, champ) => {
      const faite = champ.checked;
      changer(m => {
        const seance = m.plans.find(memePlan(d))?.seances.find(s => s.jour === d.jour);
        if (seance) seance.faite = faite;
      });
    },
    'plan-minutes': (d, champ) => {
      brouillon.minutes = Number(champ.value);
    },
    'plan-heure': (d, champ) => {
      if (champ.value) brouillon.heure = minutes(champ.value);
    },
    option: (d, champ) => {
      state.options[d.option] = champ.checked;
      ecrireReglage(d.option, champ.checked);
      rendre();
    },
    'viser-coef': (d, champ) => {
      const coef = lireNombre(champ.value);
      if (coef > 0) state.viser.coef = coef;
      else toast('Indique un coefficient positif.');
      rendre();
    },
    reveil: (d, champ) => {
      const actif = champ.checked;
      changer(m => {
        m.reveil[d.champ] = actif;
      });
    },
    'reveil-jour': (d, champ) => {
      const actif = champ.checked;
      changer(m => {
        m.reveil.sautes = m.reveil.sautes.filter(j => j !== d.jour);
        if (!actif) m.reveil.sautes.push(d.jour);
      });
    },
    rappel: (d, champ) => {
      const actif = champ.checked;
      changer(m => {
        m.rappel.actif = actif;
      });
    },
    'rappel-heure': (d, champ) => {
      const h = Number(champ.value);
      changer(m => {
        m.rappel.heure = h;
      });
    },
  };

  /* ---------- envois ---------- */

  const ENVOIS = {
    'form-bac-premiere': envoyerBac,
    'form-tache': form => {
      const champs = new FormData(form);
      const id = form.dataset.id || Array.from(crypto.getRandomValues(new Uint8Array(12)), o => o.toString(16).padStart(2, '0')).join('');
      const texte = String(champs.get('texte')).trim();
      const neuve = {
        id,
        matiere: String(champs.get('matiere')).trim(),
        texte,
        date: champs.get('date'),
        controle: Boolean(champs.get('controle')),
      };
      if (!neuve.matiere) return toast('Indique une matière.');
      const ancienne = state.carnet.taches.find(t => t.id === id);
      changer(m => {
        const t = m.taches.find(x => x.id === id);
        if (t) Object.assign(t, neuve);
        else m.taches.push({ ...neuve, fait: false });
        // Le plan de révision suit le contrôle s'il change de matière ou de jour.
        const plan = ancienne && m.plans.find(memePlan(ancienne));
        if (plan) {
          const seances = repartir(plan.seances, aujourdhui(), neuve.date).filter(s => s.faite || s.jour < neuve.date);
          Object.assign(plan, { matiere: neuve.matiere, date: neuve.date, texte, seances });
        }
      });
      fermerDetail();
      toast(neuve.controle ? 'Contrôle enregistré' : 'Devoir enregistré');
    },
    'form-plan': () => {
      const { faites, nombre, matiere, date, texte, minutes: duree, heure } = brouillon;
      const jours = joursDeRevision(revisions.debutPlan(brouillon), date, nombre);
      const seances = [...faites, ...jours.map(jour => ({ jour, faite: false }))].sort((a, b) => a.jour.localeCompare(b.jour));
      changer(enregistrerPlan({ matiere, date, texte, minutes: duree, heure, seances }));
      fermerDetail();
      toast(`${pluriel(jours.length, 'séance')} de ${matiere} au programme`);
    },
    'form-objectif': async form => {
      const valeur = lireNombre(new FormData(form).get('objectif'));
      if (!(valeur >= 0.5 && valeur <= 20)) return toast('Indique un nombre entre 0,5 et 20.');
      const { matiere } = form.dataset;
      if (matiere) {
        changer(m => {
          m.objectifs[matiere] = valeur;
        });
      } else {
        state.prefs.objectif = valeur;
        rendre();
        if (!state.demo) api.prefs({ objectif: valeur }).catch(() => toast('Objectif gardé pour cette session seulement.'));
      }
      fermerDetail();
    },
    'form-bac': form => {
      const valeur = lireNombre(new FormData(form).get('note'));
      if (!(valeur >= 0 && valeur <= 20)) return toast('Indique une note entre 0 et 20.');
      const { id } = form.dataset;
      changer(m => {
        m.bac.notes[id] = valeur;
      });
      fermerDetail();
    },
    'form-admin': async () => {
      try {
        await api.adminConnexion($('admin-mdp').value);
      } catch (erreur) {
        return toast(erreur.status === 401 ? 'Mot de passe incorrect' : `Connexion impossible : ${erreur.message}`);
      }
      await chargerVue(true);
    },
    'form-ami': () => {
      if (state.demo) return toast('Les amis nécessitent une vraie connexion PRONOTE');
      return tenter('Ajout impossible', async () => {
        const ami = await api.ajouterAmi({ code: $('ami-code').value.trim(), notes: $('ami-notes').checked });
        state.amis = await api.amis();
        state.amisCours = [];
        state.amisLundi = '';
        rendre();
        toast(`${ami.libelle} ajouté`);
      });
    },
    'form-orientation': () => orientation.chercher(),
  };

  /* ---------- écouteurs ---------- */

  const surClic = evenement => {
    if (evenement.target.closest('[data-stop]')) return;
    const el = evenement.target.closest('[data-detail], [data-action]');
    if (!el || el.disabled) return;
    if (el.dataset.detail) ouvrirFiche(el.dataset.detail, Number(el.dataset.index));
    else CLICS[el.dataset.action]?.(el.dataset);
  };

  for (const zone of [$('vue'), $('detail')]) {
    zone.addEventListener('click', surClic);
    zone.addEventListener('keydown', evenement => {
      if (evenement.key !== 'Enter' && evenement.key !== ' ') return;
      // Les vrais boutons, champs et liens réagissent déjà au clavier.
      if (!evenement.target.matches('[role="button"]')) return;
      evenement.preventDefault();
      surClic(evenement);
    });
    zone.addEventListener('submit', evenement => {
      evenement.preventDefault();
      ENVOIS[evenement.target.id]?.(evenement.target);
    });
    zone.addEventListener('change', evenement => {
      const champ = evenement.target;
      if (champ.dataset.change) CHANGEMENTS[champ.dataset.change]?.(champ.dataset, champ);
      else if (champ.id === 'plan-date' && champ.value) changerJour(champ.value);
      else if (champ.id === 'partage-notes') state.notesPartage = champ.checked;
    });
  }

  $('vue').addEventListener('input', evenement => {
    if (evenement.target.id === 'filtre-matiere') {
      state.filtreMatiere = evenement.target.value;
      deps.appliquerFiltre();
    } else if (evenement.target.id === 'recherche-notes') {
      state.rechercheNotes = evenement.target.value;
      $('notes-liste').innerHTML = listeHtml(state);
    }
  });

  $('detail').addEventListener('input', evenement => {
    if (evenement.target.id !== 'essai-note') return;
    essai.note = Number(evenement.target.value);
    $('essai-valeur').textContent = f(essai.note).replace(/,?0+$/, '');
    $('essai-effet').innerHTML = objectifs.effet(state, essai);
  });

  $('nav').addEventListener('click', evenement => {
    const lien = evenement.target.closest('[data-vue]');
    if (!lien) return;
    evenement.preventDefault();
    aller(lien.dataset.vue);
  });

  $('rafraichir').addEventListener('click', async () => {
    $('rafraichir').classList.add('tourne');
    await deps.rafraichir(true);
    $('rafraichir').classList.remove('tourne');
  });
  $('theme').addEventListener('click', () => {
    const choisi = document.documentElement.dataset.theme;
    const sombre = choisi ? choisi === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches;
    CLICS.theme({ valeur: sombre ? 'light' : 'dark' });
  });
  $('detail').addEventListener('click', evenement => {
    if (evenement.target === $('detail') || evenement.target.closest('#detail-fermer')) fermerDetail();
  });
  document.addEventListener('keydown', evenement => {
    if (evenement.key === 'Escape') fermerDetail();
  });
}
