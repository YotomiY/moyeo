export class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
  }
}

const detail = donnees => {
  if (!donnees) return null;
  if (typeof donnees.detail === 'string') return donnees.detail;
  if (Array.isArray(donnees.detail)) return donnees.detail[0]?.msg ?? null;
  return null;
};

async function appel(chemin, { method = 'GET', corps } = {}) {
  const options = { method, credentials: 'same-origin', headers: {} };
  if (corps !== undefined) {
    options.headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(corps);
  }
  let reponse;
  try {
    reponse = await fetch(chemin, options);
  } catch {
    throw new ApiError('Serveur injoignable', 0);
  }
  if (reponse.status === 204) return null;
  const donnees = await reponse.json().catch(() => null);
  if (!reponse.ok) throw new ApiError(detail(donnees) || `Erreur ${reponse.status}`, reponse.status);
  return donnees;
}

export const api = {
  session: () => appel('/api/v1/session'),
  connexion: identifiants => appel('/api/v1/session', { method: 'POST', corps: identifiants }),
  deconnexion: () => appel('/api/v1/session', { method: 'DELETE' }),
  supprimerCompte: () => appel('/api/v1/compte', { method: 'DELETE' }),
  notes: () => appel('/api/v1/notes'),
  notesPeriode: periode =>
    appel(`/api/v1/notes${periode ? `?periode=${encodeURIComponent(periode)}` : ''}`),
  periodes: () => appel('/api/v1/periodes'),
  absences: () => appel('/api/v1/absences'),
  devoirs: (debut, fin) => appel(`/api/v1/devoirs?debut=${debut}&fin=${fin}`),
  cours: (debut, fin) => appel(`/api/v1/cours?debut=${debut}&fin=${fin}`),
  etat: () => appel('/api/v1/etat'),
  prefs: prefs => appel('/api/v1/etat/prefs', { method: 'PUT', corps: prefs }),
  devoirFait: (cle, fait) => appel('/api/v1/etat/devoirs', { method: 'PUT', corps: { cle, fait } }),
  conges: () => appel('/api/v1/conges'),
  menus: jour => appel(`/api/v1/menus?jour=${jour}`),
  informations: () => appel('/api/v1/informations'),
  texteInformation: id => appel(`/api/v1/informations/texte?id=${encodeURIComponent(id)}`),
  carnet: () => appel('/api/v1/etat/carnet'),
  ecrireCarnet: (version, carnet) =>
    appel('/api/v1/etat/carnet', { method: 'PUT', corps: { version, carnet } }),
  notesRevelees: () => appel('/api/v1/notes/revelees'),
  revelerNotes: signatures =>
    appel('/api/v1/notes/revelees', { method: 'PUT', corps: { signatures } }),
  clePush: () => appel('/api/v1/push/cle'),
  abonner: abonnement => appel('/api/v1/push/abonnement', { method: 'POST', corps: abonnement }),
  desabonner: endpoint =>
    appel(`/api/v1/push/abonnement?endpoint=${encodeURIComponent(endpoint)}`, { method: 'DELETE' }),
  testerPush: () => appel('/api/v1/push/test', { method: 'POST' }),
  orientation: q => appel(`/api/v1/orientation?q=${encodeURIComponent(q)}`),
  partages: () => appel('/api/v1/partages'),
  creerPartage: demande => appel('/api/v1/partages', { method: 'POST', corps: demande }),
  revoquerPartage: id => appel(`/api/v1/partages/${encodeURIComponent(id)}`, { method: 'DELETE' }),
  partage: (jeton, debut, fin) =>
    appel(`/api/v1/partage/${encodeURIComponent(jeton)}?debut=${debut}&fin=${fin}`),
  amis: () => appel('/api/v1/amis'),
  ajouterAmi: demande => appel('/api/v1/amis', { method: 'POST', corps: demande }),
  modifierAmi: (id, demande) =>
    appel(`/api/v1/amis/${encodeURIComponent(id)}`, { method: 'PUT', corps: demande }),
  supprimerAmi: id => appel(`/api/v1/amis/${encodeURIComponent(id)}`, { method: 'DELETE' }),
  emploisAmis: (debut, fin) => appel(`/api/v1/amis/emplois?debut=${debut}&fin=${fin}`),
  classement: (debut, fin) => appel(`/api/v1/amis/classement?debut=${debut}&fin=${fin}`),
  adminSession: () => appel('/api/v1/admin/session'),
  adminConnexion: motdepasse =>
    appel('/api/v1/admin/session', { method: 'POST', corps: { motdepasse } }),
  adminDeconnexion: () => appel('/api/v1/admin/session', { method: 'DELETE' }),
  adminComptes: () => appel('/api/v1/admin/comptes'),
  adminSupprimer: id => appel(`/api/v1/admin/comptes/${encodeURIComponent(id)}`, { method: 'DELETE' }),
  sante: () => appel('/api/v1/sante'),
};
