import { esc, ico } from '../lib/format.js';
import { visibles } from '../lib/vues.js';

export const rendre = s => `<div class="grid menu-plus">${visibles(s.options).filter(v => !v.principal && !v.cachee)
    .map(
      v => `<button type="button" class="card tuile" data-action="aller" data-vue="${v.id}"><span class="tuile-ico" style="--k:var(--c-${v.couleur})">${ico(v.id)}</span><b>${esc(v.nom)}</b><small>${esc(v.detail)}</small></button>`,
    )
    .join('')}</div>`;
