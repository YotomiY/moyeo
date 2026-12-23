import { esc, ico } from '../lib/format.js';
import { VUES } from '../lib/vues.js';

export const rendre = () => `<div class="grid menu-plus">${VUES.filter(v => !v.principal && !v.cachee)
    .map(
      v => `<button type="button" class="card tuile" data-action="aller" data-vue="${v.id}"><span class="tuile-ico" style="--k:var(--c-${v.couleur})">${ico(v.id)}</span><b>${esc(v.nom)}</b><small>${esc(v.detail)}</small></button>`,
    )
    .join('')}</div>`;
