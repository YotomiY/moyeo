// Chargé avant la page, sans module, pour ne pas afficher un éclair du mauvais thème.
try {
  const theme = localStorage.getItem('moyeo-theme');
  if (theme === 'dark' || theme === 'light') document.documentElement.dataset.theme = theme;
} catch {
  /* stockage désactivé */
}
