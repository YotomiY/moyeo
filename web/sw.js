const CACHE = 'moyeo-v19';
const COQUILLE = [
  '/',
  '/styles.css',
  '/manifest.webmanifest',
  '/js/main.js',
  '/js/api.js',
  '/js/state.js',
  '/js/ui.js',
  '/js/router.js',
  '/js/cache.js',
  '/js/actions.js',
  '/js/lib/format.js',
  '/js/lib/grades.js',
  '/js/lib/priorite.js',
  '/js/lib/roulette.js',
  '/js/lib/dom.js',
  '/js/views/accueil.js',
  '/js/views/simulateur.js',
  '/js/views/devoirs.js',
  '/js/views/planning.js',
  '/js/views/partage.js',
  '/js/views/classement.js',
  '/js/views/orientation.js',
  '/js/views/roulette.js',
  '/js/views/absences.js',
  '/js/views/admin.js',
  '/icons/icon-192.png',
  '/icons/logo.png',
  '/icons/icon-512.png',
];

self.addEventListener('install', evenement => {
  evenement.waitUntil(
    caches.open(CACHE).then(cache => cache.addAll(COQUILLE)).then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', evenement => {
  evenement.waitUntil(
    caches
      .keys()
      .then(cles => Promise.all(cles.filter(cle => cle !== CACHE).map(cle => caches.delete(cle))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', evenement => {
  const requete = evenement.request;
  if (requete.method !== 'GET') return;

  const url = new URL(requete.url);
  if (url.origin !== self.location.origin) return;
  if (url.pathname.startsWith('/api/')) return;
  if (url.pathname.startsWith('/partage')) return;

  evenement.respondWith(
    fetch(requete)
      .then(reponse => {
        if (reponse.ok) {
          const clone = reponse.clone();
          caches.open(CACHE).then(cache => cache.put(requete, clone));
        }
        return reponse;
      })
      .catch(() => caches.match(requete).then(copie => copie || caches.match('/'))),
  );
});

self.addEventListener('push', evenement => {
  let charge = { titre: 'Moyeo', corps: 'Nouvelle information.', url: '/', tag: 'moyeo' };
  try {
    if (evenement.data) charge = { ...charge, ...evenement.data.json() };
  } catch {
    if (evenement.data) charge.corps = evenement.data.text();
  }
  evenement.waitUntil(
    self.registration.showNotification(charge.titre, {
      body: charge.corps,
      icon: '/icons/icon-192.png',
      badge: '/icons/icon-192.png',
      tag: charge.tag,
      data: { url: charge.url },
      lang: 'fr',
    }),
  );
});

self.addEventListener('notificationclick', evenement => {
  evenement.notification.close();
  const cible = evenement.notification.data?.url || '/';
  evenement.waitUntil(
    self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(fenetres => {
      for (const fenetre of fenetres) {
        if ('focus' in fenetre) {
          fenetre.navigate(cible).catch(() => {});
          return fenetre.focus();
        }
      }
      return self.clients.openWindow(cible);
    }),
  );
});
