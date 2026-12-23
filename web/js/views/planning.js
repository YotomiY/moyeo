import { esc, dateLongue, heure, hhmm, lundi as lundiDe, minutes, ajouterJours } from '../lib/format.js';
import { teinte } from '../lib/matiere.js';
import { nomAmi, statutAmi } from '../lib/amis.js';
import { coursDuJour, aujourdhui, enVacances, maintenant as heureActuelle } from '../state.js';
import { segments, vacancesHtml } from '../composants.js';

const PX = 1.25;
const MIN_COURT = 38;
const OUVERTURE = 9 * 60;
const FERMETURE = 18 * 60;
const LIMITE = 19 * 60;

function disposer(blocs) {
  const tri = blocs.slice().sort((a, b) => a.debut - b.debut || b.fin - a.fin);
  const pistes = [];
  const groupes = [];
  for (const bloc of tri) {
    let piste = pistes.findIndex(x => x.fin <= bloc.debut);
    if (piste === -1) {
      piste = pistes.length;
      pistes.push({ fin: bloc.fin });
    } else {
      pistes[piste].fin = bloc.fin;
    }
    bloc.col = piste;
    let groupe = groupes.at(-1);
    if (!groupe || bloc.debut >= groupe.fin) {
      groupe = { blocs: [], fin: bloc.fin, cols: 0 };
      groupes.push(groupe);
    }
    groupe.blocs.push(bloc);
    groupe.fin = Math.max(groupe.fin, bloc.fin);
    groupe.cols = Math.max(groupe.cols, piste + 1);
  }
  for (const groupe of groupes) for (const bloc of groupe.blocs) bloc.cols = groupe.cols;
  return tri;
}

/**
 * Construit la journée : uniquement les cours PRONOTE et le temps libre entre
 * 09:00 et 18:00 (19:00 au plus tard si des cours débordent), sans chevauchement
 * (les blocs simultanés passent en colonnes).
 */
export function construireJournee({ cours = [], jour, maintenant = null }) {
  const duJour = cours.filter(c => c.debut.slice(0, 10) === jour);
  const blocs = duJour
    .filter(c => !c.annule)
    .map(c => {
      const debut = minutes(c.debut);
      return {
        type: 'cours',
        debut,
        fin: Math.max(minutes(c.fin), debut + 15),
        titre: c.matiere,
        sous: [c.salle, c.prof, c.classe].filter(Boolean).join(' · '),
        teinte: teinte(c.matiere),
        annule: false,
        controle: Boolean(c.controle),
        absent: Boolean(c.absent),
      };
    });

  const annules = duJour
    .filter(c => c.annule)
    .map(c => {
      const debut = minutes(c.debut);
      return {
        type: 'libre',
        debut,
        fin: Math.max(minutes(c.fin), debut + 15),
        titre: 'Temps libre',
        sous: `${c.matiere} annulé`,
        teinte: teinte(c.matiere),
        annule: false,
        controle: false,
        absent: false,
      };
    });

  const tousLesBlocs = [...blocs, ...annules];
  const premier = tousLesBlocs.length ? Math.min(...tousLesBlocs.map(b => b.debut)) : OUVERTURE;
  const dernier = tousLesBlocs.length ? Math.max(...tousLesBlocs.map(b => b.fin)) : FERMETURE;
  const debut = Math.min(OUVERTURE, Math.floor(premier / 60) * 60);
  const fin = Math.max(FERMETURE, dernier, Math.min(LIMITE, Math.ceil(dernier / 60) * 60));

  const occupes = tousLesBlocs.slice().sort((a, b) => a.debut - b.debut);
  const trous = [];
  let curseur = debut;
  for (const bloc of occupes) {
    if (bloc.debut - curseur >= 25) trous.push({ type: 'libre', debut: curseur, fin: bloc.debut, titre: 'Temps libre' });
    curseur = Math.max(curseur, bloc.fin);
  }
  if (fin - curseur >= 25) {
    trous.push({ type: 'libre', debut: curseur, fin, titre: 'Temps libre' });
  }

  const tous = disposer([...tousLesBlocs, ...trous]);
  const maintenantMinutes = maintenant == null ? null : minutes(`2000-01-01T${maintenant}`);

  return {
    debut,
    fin,
    blocs: tous,
    hauteur: (fin - debut) * PX,
    pas: 60 * PX,
    maintenant:
      maintenantMinutes != null && maintenantMinutes >= debut && maintenantMinutes <= fin
        ? (maintenantMinutes - debut) * PX
        : null,
  };
}

const navHtml = jour => `<div class="daynav card">
    <button class="nav-btn" type="button" data-action="jour-rel" data-delta="-1" aria-label="Jour précédent">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14.5 6 8.5 12l6 6"/></svg>
    </button>
    <div class="jour-courant">
      <b id="plan-titre">${esc(dateLongue(jour))}</b>
      <span id="plan-sous">${sousTitre(jour)}</span>
    </div>
    <input type="date" id="plan-date" value="${jour}" aria-label="Choisir une date">
    <button class="nav-btn" type="button" data-action="jour-rel" data-delta="1" aria-label="Jour suivant">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9.5 6 6 6-6 6"/></svg>
    </button>
  </div>`;

function sousTitre(jour) {
  const nombre = coursDuJour(jour).length;
  const texte = nombre ? `${nombre} cours` : 'pas de cours';
  return jour === aujourdhui()
    ? `${texte} · aujourd'hui`
    : `${texte} · <button class="chip" type="button" data-action="aujourdhui">revenir à aujourd'hui</button>`;
}

const stripHtml = jour => {
  const lundi = lundiDe(jour);
  return Array.from({ length: 7 }, (_, i) => {
    const courant = ajouterJours(lundi, i);
    const [annee, mois, numero] = courant.split('-').map(Number);
    const nom = new Date(annee, mois - 1, numero)
      .toLocaleDateString('fr-FR', { weekday: 'short' })
      .replace('.', '');
    const classes = [
      courant === jour ? 'on' : '',
      coursDuJour(courant).length ? 'avec' : '',
      courant === aujourdhui() ? 'aujourdhui' : '',
    ]
      .filter(Boolean)
      .join(' ');
    return `<button type="button" data-action="jour" data-jour="${courant}" class="${classes}" aria-label="${esc(dateLongue(courant))}" aria-pressed="${courant === jour}">
      <span>${esc(nom)}</span><b>${numero}</b><i></i>
    </button>`;
  }).join('');
};

const resumeHtml = journee => {
  const total = journee.blocs
    .filter(b => b.type === 'cours' && !b.annule)
    .reduce((somme, b) => somme + (b.fin - b.debut), 0);
  const libreMin = journee.blocs
    .filter(b => b.type === 'libre')
    .reduce((somme, b) => somme + (b.fin - b.debut), 0);
  const controles = journee.blocs.filter(b => b.type === 'cours' && b.controle).length;
  return `<div class="resume">
    <span class="chip accent">${Math.floor(total / 60)} h ${String(total % 60).padStart(2, '0')}</span>
    <span class="chip">${Math.floor(libreMin / 60)} h ${String(libreMin % 60).padStart(2, '0')} libres</span>
    ${controles ? `<span class="chip warn">${controles} contrôle${controles > 1 ? 's' : ''}</span>` : ''}
  </div>`;
};

const blocHtml = (bloc, index, origine, cliquable = false) => {
  const hauteur = Math.max((bloc.fin - bloc.debut) * PX, 20);
  const court = bloc.fin - bloc.debut < MIN_COURT;
  const classes = [bloc.type, bloc.annule ? 'off' : '', court ? 'court' : '', cliquable ? 'cliquable' : '']
    .filter(Boolean)
    .join(' ');
  const marques = [bloc.annule ? 'annulé' : '', bloc.absent ? 'absent' : ''].filter(Boolean).join(' · ');
  const attrs = cliquable
    ? ` data-action="libre-qui" data-debut="${bloc.debut}" data-fin="${bloc.fin}" role="button" tabindex="0"`
    : '';
  return `<div class="tl-bloc ${classes}"${attrs} style="--col:${bloc.col};--cols:${bloc.cols};top:${(bloc.debut - origine) * PX}px;height:${hauteur}px;--k:${bloc.teinte || 'var(--accent)'};--i:${index}">
    <div class="tl-carte">
      <time>${hhmm(bloc.debut)} – ${hhmm(bloc.fin)}</time>
      <b>${esc(bloc.titre)}${marques ? ` · ${marques}` : ''}</b>
      ${bloc.sous ? `<small>${esc(bloc.sous)}</small>` : ''}
    </div>
  </div>`;
};

const blocsDe = (cours, jour) =>
  cours
    .filter(c => c.debut.slice(0, 10) === jour)
    .map(c => {
      const debut = minutes(c.debut);
      return {
        type: 'cours',
        debut,
        fin: Math.max(minutes(c.fin), debut + 15),
        titre: c.matiere,
        sous: [c.salle, c.prof, c.classe].filter(Boolean).join(' · '),
        teinte: teinte(c.matiere),
        annule: Boolean(c.annule),
        controle: Boolean(c.controle),
        absent: Boolean(c.absent),
      };
    });

const creneauxLibres = (blocs, debut, fin) => {
  const occupes = blocs
    .filter(b => b.debut < fin && debut < b.fin)
    .sort((a, b) => a.debut - b.debut);
  const libres = [];
  let curseur = debut;
  for (const bloc of occupes) {
    if (bloc.debut > curseur) libres.push({ debut: curseur, fin: Math.min(bloc.debut, fin) });
    curseur = Math.max(curseur, bloc.fin);
  }
  if (curseur < fin) libres.push({ debut: curseur, fin });
  return libres.filter(creneau => creneau.fin - creneau.debut >= 5);
};

/**
 * Disponibilité de chaque ami sur un créneau : un ami peut n'être libre qu'une
 * partie du temps libre, on renvoie donc ses plages réellement libres.
 */
export function quiEstLibre(s, jour, debut, fin) {
  return (s.amisCours || []).map(ami => {
    const blocs = blocsDe(ami.cours || [], jour).filter(b => !b.annule);
    const occupations = blocs.filter(b => b.debut < fin && debut < b.fin);
    const creneaux = creneauxLibres(blocs, debut, fin);
    return {
      nom: nomAmi(ami),
      libre: creneaux.length === 1 && creneaux[0].debut <= debut && creneaux[0].fin >= fin,
      creneaux,
      occupations,
      erreur: ami.erreur || '',
    };
  });
}

const affiches = s => (s.amisCours || []).filter(ami => s.amisAffiches.includes(ami.id));

/** Mes amis, au-dessus du planning : un clic affiche ou retire leur emploi du temps. */
function amisHtml(s, jour) {
  const ajout = `<button type="button" class="ami ajout" data-action="aller" data-vue="Partage"><span class="ami-rond" aria-hidden="true">+</span><span class="ami-texte"><b>${s.amisCours.length ? 'Gérer' : 'Ajouter un ami'}</b><small>${s.amisCours.length ? 'mes amis' : 'pour comparer vos horaires'}</small></span></button>`;
  const heure = jour === aujourdhui() ? heureActuelle() : null;
  return `<div class="amis-bande" id="plan-amis" role="group" aria-label="Amis affichés">${s.amisCours
    .map(ami => {
      const { texte, etat } = statutAmi(ami, jour, heure);
      const choisi = s.amisAffiches.includes(ami.id);
      return `<button type="button" class="ami${choisi ? ' on' : ''}" data-action="ami" data-id="${esc(ami.id)}" aria-pressed="${choisi}">
        <span class="ami-rond" style="--k:${teinteAmi(ami)}" aria-hidden="true">${esc(nomAmi(ami).slice(0, 1).toUpperCase())}<i class="${etat}"></i></span>
        <span class="ami-texte"><b>${esc(nomAmi(ami))}</b><small>${esc(texte)}</small></span></button>`;
    })
    .join('')}${ajout}</div>`;
}

const TEINTES = ['violet', 'sarcelle', 'rose', 'orange', 'indigo', 'vert', 'cyan', 'brun'];
/** Toujours la même couleur pour un même ami. */
const teinteAmi = ami => `var(--c-${TEINTES[[...String(ami.id)].reduce((n, x) => n + x.codePointAt(0), 0) % TEINTES.length]})`;

/** Change l'affichage en douceur : les colonnes glissent là où le navigateur le permet. */
export function glisser(rendre) {
  if (!document.startViewTransition || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return rendre();
  document.documentElement.classList.add('glisse');
  document.startViewTransition(rendre).finished.finally(() => document.documentElement.classList.remove('glisse'));
}

export function jourHtml(s, jour) {
  const journee = construireJournee({
    cours: s.cours,
    jour,
    maintenant: jour === aujourdhui() ? new Date().toTimeString().slice(0, 5) : null,
  });
  const amis = affiches(s).map(ami => ({ ...ami, blocs: ami.erreur ? [] : disposer(blocsDe(ami.cours || [], jour)) }));
  const repos = enVacances(jour);
  if (repos && !amis.length) return vacancesHtml(jour);
  // Un ami peut commencer avant ou finir après : l'échelle suit tout le monde.
  const tous = amis.flatMap(ami => ami.blocs);
  const debut = Math.min(journee.debut, ...tous.map(b => Math.floor(b.debut / 60) * 60));
  const fin = Math.max(journee.fin, ...tous.map(b => b.fin));
  const hauteur = (fin - debut) * PX;
  const heures = [];
  for (let h = Math.ceil(debut / 60) * 60; h <= fin; h += 60) heures.push(h);
  const entetes = amis.length
    ? `<span></span><p class="amis-nom moi">Moi</p>${amis.map((ami, i) => `<p class="amis-nom" style="--vt:nom-${i}">${esc(nomAmi(ami))}</p>`).join('')}`
    : '';
  const corpsAmis = amis
    .map(
      ami => `<div class="amis-corps" style="height:${hauteur}px;--vt:ami-${s.amisCours.findIndex(x => x.id === ami.id)}">${
        ami.erreur
          ? `<p class="msg bad">${esc(ami.erreur)}</p>`
          : ami.blocs.map((bloc, i) => blocHtml(bloc, i, debut)).join('') || '<p class="semaine-vide">Pas de cours</p>'
      }</div>`,
    )
    .join('');
  const cliquable = s.amisCours.length > 0;
  return `${repos ? vacancesHtml(jour) : resumeHtml(journee)}
  <div class="timeline-cadre">
    <div class="timeline${amis.length ? ' avec-amis' : ''}" style="--cols:${1 + amis.length}">
      ${entetes}
      <div class="tl-heures">${heures
        .map(h => `<span class="tl-heure" style="top:${(h - debut) * PX}px">${hhmm(h)}</span>`)
        .join('')}</div>
      <div class="tl-corps" style="height:${hauteur}px;--pas:${journee.pas}px">
        ${journee.blocs.map((bloc, i) => blocHtml(bloc, i, debut, cliquable && bloc.type === 'libre')).join('')}
        ${journee.maintenant != null ? `<div class="tl-maintenant" style="top:${journee.maintenant + (journee.debut - debut) * PX}px"><span>maintenant</span></div>` : ''}
      </div>
      ${corpsAmis}
    </div>
  </div>`;
}

/** Horaires de mes amis affichés, sous les miens. */
const amisDuJour = (s, jour) =>
  affiches(s)
    .map(ami => `<p class="semaine-ami"><span class="ami-rond" style="--k:${teinteAmi(ami)}" aria-hidden="true">${esc(nomAmi(ami).slice(0, 1).toUpperCase())}</span><span><b>${esc(nomAmi(ami))}</b><small>${esc(statutAmi(ami, jour).texte)}</small></span></p>`)
    .join('');

const nomCourt = iso => {
  const [annee, mois, numero] = iso.split('-').map(Number);
  return new Date(annee, mois - 1, numero)
    .toLocaleDateString('fr-FR', { weekday: 'short' })
    .replace('.', '');
};

export function semaineHtml(s, jour) {
  const lundi = lundiDe(jour);
  const jours = Array.from({ length: 7 }, (_, i) => ajouterJours(lundi, i));
  return `<div class="semaine">${jours
    .map(courant => {
      const entrees = s.cours
        .map((c, index) => ({ c, index }))
        .filter(({ c }) => c.debut.slice(0, 10) === courant)
        .sort((a, b) => a.c.debut.localeCompare(b.c.debut));
      const classes = [
        courant === aujourdhui() ? 'aujourdhui' : '',
        courant === jour ? 'on' : '',
      ]
        .filter(Boolean)
        .join(' ');
      return `<div class="semaine-col ${classes}">
        <button class="semaine-tete" type="button" data-action="jour" data-ouvrir="1" data-jour="${courant}" aria-label="${esc(dateLongue(courant))}">
          <span>${esc(nomCourt(courant))}</span><b>${Number(courant.slice(8, 10))}</b>
        </button>
        <div class="semaine-cours">
          ${
            entrees.length
              ? entrees
                  .map(
                    ({ c, index }) => `<button class="semaine-bloc ${c.annule ? 'off' : ''} ${c.controle ? 'controle' : ''}" type="button" data-detail="cours" data-index="${index}" style="--k:${teinte(c.matiere)}">
                      <time>${heure(c.debut)}</time>
                      <b>${esc(c.matiere)}</b>
                      ${c.salle ? `<small>${esc(c.salle)}</small>` : ''}
                    </button>`,
                  )
                  .join('')
              : `<p class="semaine-vide">${enVacances(courant) ? 'Vacances' : '—'}</p>`
          }
          ${amisDuJour(s, courant)}
        </div>
      </div>`;
    })
    .join('')}</div>`;
}

export function rendre(s) {
  const mode = s.modePlanning === 'semaine' ? 'semaine' : 'jour';
  return `<section style="--i:0">
      ${navHtml(s.jour)}
      <div class="daystrip" id="plan-strip">${stripHtml(s.jour)}</div>
      <div class="plan-reglages">
        ${segments({ nom: 'Période affichée', action: 'vue-planning', choix: [['jour', 'Jour'], ['semaine', 'Semaine']], actif: mode })}
        ${s.demo ? '' : `<a class="btn ghost petit" href="/api/v1/cours.ics?debut=${aujourdhui()}&fin=${ajouterJours(aujourdhui(), 28)}" download>Exporter vers mon agenda</a>`}
      </div>
      ${amisHtml(s, s.jour)}
      <div id="plan-jour">${mode === 'semaine' ? semaineHtml(s, s.jour) : jourHtml(s, s.jour)}</div>
    </section>`;
}

export function rendreJour(racine, s) {
  const strip = racine.querySelector('#plan-strip');
  const contenu = racine.querySelector('#plan-jour');
  const titre = racine.querySelector('#plan-titre');
  const sous = racine.querySelector('#plan-sous');
  const champ = racine.querySelector('#plan-date');
  const amis = racine.querySelector('#plan-amis');
  if (strip) strip.innerHTML = stripHtml(s.jour);
  if (contenu)
    contenu.innerHTML =
      s.modePlanning === 'semaine' ? semaineHtml(s, s.jour) : jourHtml(s, s.jour);
  if (titre) titre.textContent = dateLongue(s.jour);
  if (sous) sous.innerHTML = sousTitre(s.jour);
  if (champ) champ.value = s.jour;
  if (amis) amis.outerHTML = amisHtml(s, s.jour);
}
