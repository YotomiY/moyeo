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

export const teinte = () => 'var(--accent)';

const ICONES = {
  Accueil: '<path d="M3 10.5 12 3l9 7.5"/><path d="M5.5 9.5V21h13V9.5"/>',
  Simulateur: '<path d="M4 7h10M18 7h2M4 17h4M12 17h8"/><circle cx="16" cy="7" r="2.2"/><circle cx="10" cy="17" r="2.2"/>',
  Devoirs: '<path d="M4 5.5A1.5 1.5 0 0 1 5.5 4H19v16H5.5A1.5 1.5 0 0 1 4 18.5z"/><path d="M8 9h7M8 13h5"/>',
  Planning: '<rect x="3.5" y="5" width="17" height="15.5" rx="2.5"/><path d="M3.5 10h17M8 3.5v3M16 3.5v3"/>',
  Orientation: '<circle cx="12" cy="12" r="8.5"/><path d="m15.2 8.8-1.7 4.7-4.7 1.7 1.7-4.7z"/>',
  Partage: '<circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c0-3 2.5-5 5.5-5s5.5 2 5.5 5"/><path d="M16 8.5h4.5M18.2 6.3v4.4"/>',
  Classement: '<path d="M5 20V11M12 20V4M19 20v-6"/><path d="M3 20h18"/>',
  Admin: '<path d="M12 3.5 20 7v6c0 4.2-3.2 6.8-8 7.5-4.8-.7-8-3.3-8-7.5V7z"/><path d="m9 12 2 2 4-4"/>',
  Absences: '<path d="M12 8v5l3 2"/><circle cx="12" cy="12" r="8.5"/>',
  Notifications: '<path d="M6 9a6 6 0 1 1 12 0c0 4 1.5 5.5 1.5 5.5h-15S6 13 6 9z"/><path d="M10 18a2 2 0 0 0 4 0"/>',
  Quitter: '<path d="M14 4H6.5A1.5 1.5 0 0 0 5 5.5v13A1.5 1.5 0 0 0 6.5 20H14"/><path d="M17 8.5 20.5 12 17 15.5M10 12h10"/>',
};

export const ico = nom =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONES[nom] || ''}</svg>`;

export const VUES = [
  'Accueil',
  'Planning',
  'Devoirs',
  'Classement',
  'Simulateur',
  'Orientation',
  'Absences',
  'Partage',
];
