export const esc = t =>
  String(t ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);

export const f = v => (v == null || Number.isNaN(v) ? '–' : Number(v).toFixed(2).replace('.', ','));

export const capitalise = t => String(t ?? '').charAt(0).toUpperCase() + String(t ?? '').slice(1);

export const isoJour = d => {
  const jour = d instanceof Date ? d : new Date(d);
  const mois = String(jour.getMonth() + 1).padStart(2, '0');
  return `${jour.getFullYear()}-${mois}-${String(jour.getDate()).padStart(2, '0')}`;
};

export const ajouterJours = (iso, delta) => {
  const [a, m, j] = iso.split('-').map(Number);
  const jour = new Date(a, m - 1, j + delta);
  return isoJour(jour);
};

export const dateLongue = iso =>
  new Date(`${iso}T12:00:00`).toLocaleDateString('fr-FR', {
    weekday: 'long', day: 'numeric', month: 'long',
  });

export const dateCourte = iso =>
  new Date(`${iso}T12:00:00`).toLocaleDateString('fr-FR', {
    weekday: 'long', day: 'numeric', month: 'short',
  });

export const heure = iso => (iso || '').slice(11, 16);

export const hhmm = m => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;

/** Minutes depuis minuit d'une date ISO ou d'une heure « 08:30 ». */
export const minutes = t => {
  const [h, m] = (String(t).split('T').at(-1) || '').split(':').map(Number);
  return h * 60 + m;
};

export const ecart = (de, a) =>
  Math.round((new Date(`${a}T12:00:00`) - new Date(`${de}T12:00:00`)) / 864e5);

export const lundi = iso => ajouterJours(iso, -((new Date(`${iso}T12:00:00`).getDay() + 6) % 7));

export const relatif = (iso, base) =>
  ({ 0: "Aujourd'hui", 1: 'Demain', '-1': 'Hier' })[ecart(base, iso)] ?? capitalise(dateCourte(iso));

export const moisAnnee = iso =>
  new Date(`${iso}T12:00:00`).toLocaleDateString('fr-FR', { month: 'long', year: 'numeric' });

/** « 1 note », « 3 notes ». */
export const pluriel = (n, mot) => `${n} ${mot}${n > 1 ? 's' : ''}`;

/** Nombre saisi à la française, virgule ou point. NaN s'il est illisible. */
export const lireNombre = t => {
  const texte = String(t ?? '').trim().replace(',', '.');
  return texte ? Number(texte) : NaN;
};

const ICONES = {
  Accueil: '<path d="M3 10.5 12 3l9 7.5"/><path d="M5.5 9.5V21h13V9.5"/>',
  Simulateur: '<path d="M4 19c3-9 6-13 9-13 2.5 0 4 2 7 7"/><path d="M4 20h16M13 6V3"/>',
  Devoirs: '<path d="M4 5.5A1.5 1.5 0 0 1 5.5 4H19v16H5.5A1.5 1.5 0 0 1 4 18.5z"/><path d="M8 9h7M8 13h5"/>',
  Planning: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 10h17M8 3.5v3M16 3.5v3"/>',
  Orientation: '<circle cx="12" cy="12" r="8.5"/><path d="m15.2 8.8-1.7 4.7-4.7 1.7 1.7-4.7z"/>',
  Partage: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c0-3 2.5-5 5.5-5s5.5 2 5.5 5"/><path d="M16 8.5h4.5M18.2 6.3v4.4"/>',
  Classement: '<path d="M5 20V11M12 20V4M19 20v-6"/><path d="M3 20h18"/>',
  Admin: '<path d="M12 3.5 20 7v6c0 4.2-3.2 6.8-8 7.5-4.8-.7-8-3.3-8-7.5V7z"/><path d="m9 12 2 2 4-4"/>',
  Absences: '<path d="M12 8v5l3 2"/><circle cx="12" cy="12" r="8.5"/>',
  Notifications: '<path d="M6 9a6 6 0 1 1 12 0c0 4 1.5 5.5 1.5 5.5h-15S6 13 6 9z"/><path d="M10 18a2 2 0 0 0 4 0"/>',
  Notes: '<path d="M9 6.5h11M9 12h11M9 17.5h7"/><path d="M4.5 6.5h.01M4.5 12h.01M4.5 17.5h.01"/>',
  Revisions: '<path d="M12 5a3 3 0 0 0-5.5 1.5A3.2 3.2 0 0 0 5 12a3.3 3.3 0 0 0 2 5.5A2.8 2.8 0 0 0 12 19z"/><path d="M12 5a3 3 0 0 1 5.5 1.5A3.2 3.2 0 0 1 19 12a3.3 3.3 0 0 1-2 5.5A2.8 2.8 0 0 1 12 19z"/>',
  Objectifs: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="12" r="4.5"/><path d="M12 12h.01"/>',
  Bac: '<circle cx="12" cy="9" r="5.5"/><path d="m8.5 13.5-1.5 7 5-2.7 5 2.7-1.5-7"/>',
  Reveil: '<circle cx="12" cy="13" r="7"/><path d="M12 9.5V13l2.5 1.5M4 6.5 7 4M20 6.5 17 4"/>',
  Cantine: '<path d="M7 3.5v17M4.5 3.5v4.5a2.5 2.5 0 0 0 5 0V3.5M17 20.5v-7M17 13.5c-2 0-3-1.5-3-4.5s1.2-5.5 3-5.5z"/>',
  Informations: '<path d="M4 10v4h3l8 4.5v-13L7 10z"/><path d="M18.5 9.5a4 4 0 0 1 0 5M8 14.5l1 5h2l-.7-4"/>',
  Reglages: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
  Plus: '<rect x="4" y="4" width="6.5" height="6.5" rx="1.8"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="1.8"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="1.8"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1.8"/>',
  Soleil: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M4.2 4.2l1.4 1.4M18.4 18.4l1.4 1.4M2.5 12h2M19.5 12h2M4.2 19.8l1.4-1.4M18.4 5.6l1.4-1.4"/>',
  Etoile: '<path d="m12 3.5 2.6 5.5 6 .9-4.3 4.2 1 6-5.3-2.8-5.3 2.8 1-6L3.4 9.9l6-.9z"/>',
  Alerte: '<path d="M12 4.5 21 20H3z"/><path d="M12 10v4M12 17h.01"/>',
  Quitter: '<path d="M14 4H6.5A1.5 1.5 0 0 0 5 5.5v13A1.5 1.5 0 0 0 6.5 20H14"/><path d="M17 8.5 20.5 12 17 15.5M10 12h10"/>',
};

export const ico = nom =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONES[nom] || ''}</svg>`;
