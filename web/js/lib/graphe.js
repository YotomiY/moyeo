// Courbe interactive en SVG : survol ou toucher pour lire chaque valeur.
import { esc, f } from './format.js';

const [L, H, GAUCHE, DROITE, HAUT, BAS] = [640, 190, 8, 30, 12, 12];

/**
 * `series` : [{ nom, couleur, valeurs, pointilles }] sur 20, null pour un trou.
 * `titres` : ce que désigne chaque abscisse.
 */
export function grapheHtml({ series, titres, description, aire = false }) {
  const n = titres.length;
  const x = i => (n < 2 ? (L - DROITE) / 2 : GAUCHE + (i * (L - GAUCHE - DROITE)) / (n - 1));
  const y = v => HAUT + (1 - v / 20) * (H - HAUT - BAS);
  const grille = [0, 10, 20]
    .map(v => `<line class="g-grille" x1="0" x2="${L - DROITE + 4}" y1="${y(v)}" y2="${y(v)}"/><text class="g-axe" x="${L}" y="${y(v) + 4}">${v}</text>`)
    .join('');
  const traces = series
    .map(({ couleur, valeurs, pointilles }) => {
      const points = valeurs.map((v, i) => (v == null ? null : [x(i), y(v)])).filter(Boolean);
      if (!points.length) return '';
      const d = points.map(([a, b], i) => `${i ? 'L' : 'M'}${a.toFixed(1)} ${b.toFixed(1)}`).join('');
      const fond = aire ? `<path class="g-aire" d="${d}L${points.at(-1)[0]} ${y(0)}L${points[0][0]} ${y(0)}Z"/>` : '';
      const marques = pointilles ? '' : (aire ? points.slice(-1) : points).map(([a, b]) => `<circle cx="${a}" cy="${b}" r="4.5"/>`).join('');
      return `<g style="--k:${couleur}">${fond}<path class="g-ligne${pointilles ? ' pointilles' : ''}" d="${d}"/>${marques}</g>`;
    })
    .join('');
  const donnees = titres.map((titre, i) => ({
    x: x(i) / L,
    texte: [titre, ...series.filter(s => s.valeurs[i] != null).map(s => `${s.nom} ${f(s.valeurs[i])}`)].join(' · '),
  }));
  const legende =
    series.length > 1
      ? `<figcaption class="g-legende">${series.map(s => `<span><i style="--k:${s.couleur}"${s.pointilles ? ' class="pointilles"' : ''}></i>${esc(s.nom)}</span>`).join('')}</figcaption>`
      : '';
  return `<figure class="graphe" data-graphe="${esc(JSON.stringify(donnees))}">${legende}
    <div class="g-cadre"><svg viewBox="0 0 ${L} ${H}" role="img" aria-label="${esc(description)}">${grille}${traces}</svg>
    <span class="g-curseur" hidden></span><output class="g-bulle" hidden></output></div>
  </figure>`;
}

export function installerGraphes(racine) {
  const masquer = figure => figure.querySelectorAll('.g-curseur, .g-bulle').forEach(e => (e.hidden = true));
  const montrer = evenement => {
    const figure = evenement.target.closest?.('.graphe');
    if (!figure) return;
    const points = JSON.parse(figure.dataset.graphe);
    const cadre = figure.querySelector('.g-cadre');
    const { left, width } = cadre.getBoundingClientRect();
    const position = (evenement.clientX - left) / width;
    const proche = points.reduce((a, b) => (Math.abs(b.x - position) < Math.abs(a.x - position) ? b : a));
    const [curseur, bulle] = [figure.querySelector('.g-curseur'), figure.querySelector('.g-bulle')];
    curseur.hidden = bulle.hidden = false;
    curseur.style.left = `${proche.x * 100}%`;
    bulle.textContent = proche.texte;
    const demi = bulle.offsetWidth / 2;
    bulle.style.left = `${Math.min(width - demi, Math.max(demi, proche.x * width))}px`;
  };
  racine.addEventListener('pointermove', montrer);
  racine.addEventListener('pointerdown', montrer);
  racine.addEventListener('pointerout', evenement => {
    const figure = evenement.target.closest?.('.graphe');
    if (figure && !figure.contains(evenement.relatedTarget)) masquer(figure);
  });
}
