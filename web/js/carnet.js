// Carnet de l'élève : devoirs et contrôles ajoutés, révisions, objectifs, réveil, bac.
// Gardé par le serveur, séparé de PRONOTE. Chaque modification est une fonction,
// rejouée sur la version du serveur si une autre fenêtre a écrit entre-temps.
import { api } from './api.js';
import { state, aujourdhui, carnetVide } from './state.js';
import { ajouterJours } from './lib/format.js';
import { toast } from './ui.js';

let base = carnetVide();
let version = 0;
let attente = [];
let envoi = null;

const appliquer = (carnet, modifications) => {
  const copie = structuredClone(carnet);
  modifications.forEach(m => m(copie));
  const jour = aujourdhui();
  copie.taches = copie.taches.filter(t => t.date >= ajouterJours(jour, -90));
  copie.plans = copie.plans.filter(p => p.date >= ajouterJours(jour, -30));
  copie.reveil.sautes = copie.reveil.sautes.filter(j => j >= jour);
  return copie;
};

/** À venir, ou en retard de moins d'une semaine et pas encore faite. */
const actuelle = (t, jour) => t.date >= jour || (!t.fait && t.date >= ajouterJours(jour, -7));

/** Réunit les devoirs de PRONOTE et ceux de l'élève. */
export function assembler() {
  const jour = aujourdhui();
  state.devoirs = [
    ...state.devoirsPronote,
    ...state.carnet.taches
      .filter(t => actuelle(t, jour))
      .map(t => ({ ...t, tache: t.id, fichiers: [] })),
  ];
}

export function poser(carnet, numero = 0) {
  base = { ...carnetVide(), ...carnet };
  version = numero;
  attente = [];
  state.carnet = appliquer(base, []);
  assembler();
}

export async function lireCarnet() {
  const recu = await api.carnet();
  base = recu.carnet;
  version = recu.version;
  state.carnet = appliquer(base, attente);
  assembler();
}

async function envoyer() {
  let conflits = 0;
  while (attente.length) {
    const n = attente.length;
    const carnet = appliquer(base, attente);
    try {
      ({ version } = await api.ecrireCarnet(version, carnet));
      base = carnet;
      attente.splice(0, n);
    } catch (erreur) {
      if (erreur.status !== 409 || (conflits += 1) > 5) throw erreur;
      ({ version, carnet: base } = await api.carnet());
      state.carnet = appliquer(base, attente);
      assembler();
    }
  }
}

/** Envoie ce qui n'a pas encore pu l'être. */
export function synchroniser() {
  if (state.demo || !attente.length) return Promise.resolve();
  envoi ??= envoyer()
    .catch(erreur => toast(`Pas encore enregistré : ${erreur.message}. Garde cette page ouverte, Moyeo réessaiera.`))
    .finally(() => {
      envoi = null;
    });
  return envoi;
}

/** `modification` reçoit une copie du carnet et la change sur place. */
export function modifierCarnet(modification) {
  if (state.demo) base = appliquer(base, [modification]);
  else attente.push(modification);
  state.carnet = appliquer(base, attente);
  assembler();
  // Une écriture déjà partie reprend d'elle-même ce qui vient d'arriver.
  return synchroniser();
}

window.addEventListener('beforeunload', evenement => {
  if (attente.length) evenement.preventDefault();
});
