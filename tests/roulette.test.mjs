import assert from 'node:assert/strict';
import test from 'node:test';

import {
  signature,
  estVerrouillee,
  valeurSur20,
  valeursRoulette,
  positionCible,
  jitter,
} from '../web/js/lib/roulette.js';

const note = (valeur, extra = {}) => ({
  matiere: 'Maths',
  note: valeur,
  sur: 20,
  coef: 1,
  date: '2026-12-14',
  ...extra,
});

test('signature est stable et distingue les notes', () => {
  assert.equal(signature(note(14)), signature(note(14)));
  assert.notEqual(signature(note(14)), signature(note(15)));
  assert.notEqual(signature(note(14)), signature(note(14, { date: '2026-12-15' })));
});

test('estVerrouillee ne verrouille que les notes non révélées', () => {
  const valeur = note(14);
  assert.equal(estVerrouillee(valeur, []), true);
  assert.equal(estVerrouillee(valeur, [signature(valeur)]), false);
  assert.equal(estVerrouillee(note(null), []), false);
  assert.equal(estVerrouillee(null, []), false);
});

test('valeurSur20 ramène la note sur 20 et la borne', () => {
  assert.equal(valeurSur20({ note: 7, sur: 10 }), 14);
  assert.equal(valeurSur20({ note: 25, sur: 20 }), 20);
  assert.equal(valeurSur20({ note: 14.3, sur: 20 }), 14.5);
  assert.equal(valeurSur20({ note: 12, sur: 0 }), 12);
});

test('valeursRoulette place la vraie note à l’index cible', () => {
  const { valeurs, cible, index } = valeursRoulette(note(14), { graine: 7 });
  assert.equal(valeurs.length, 26);
  assert.equal(valeurs[index], cible);
  assert.equal(cible, 14);
  assert.ok(index < valeurs.length - 1);
  for (const valeur of valeurs) {
    assert.ok(valeur >= 0 && valeur <= 20);
    assert.ok(Math.abs(valeur - cible) <= 3);
  }
});

test('valeursRoulette est déterministe pour une graine donnée', () => {
  const a = valeursRoulette(note(12), { graine: 42 });
  const b = valeursRoulette(note(12), { graine: 42 });
  assert.deepEqual(a, b);
  const c = valeursRoulette(note(12), { graine: 43 });
  assert.notDeepEqual(a.valeurs, c.valeurs);
});

test('valeursRoulette gère les bords 0 et 20', () => {
  const bas = valeursRoulette(note(0), { graine: 3 });
  assert.equal(bas.cible, 0);
  for (const valeur of bas.valeurs) assert.ok(valeur >= 0 && valeur <= 20);
  const haut = valeursRoulette(note(20), { graine: 3 });
  assert.equal(haut.cible, 20);
  for (const valeur of haut.valeurs) assert.ok(valeur >= 0 && valeur <= 20);
});

test('positionCible centre la carte sous l’indicateur', () => {
  assert.equal(positionCible({ index: 0, pas: 100, fenetre: 300 }), 100);
  assert.equal(positionCible({ index: 2, pas: 100, fenetre: 300 }), -100);
  assert.equal(positionCible({ index: 1, pas: 100, fenetre: 300, jitter: 12 }), 12);
});

test('jitter reste dans la largeur d’une carte', () => {
  for (let graine = 0; graine < 50; graine += 1) {
    assert.ok(Math.abs(jitter(graine, 100)) <= 7);
  }
});
