import assert from 'node:assert/strict';
import test from 'node:test';

import {
  valides,
  v20,
  moy,
  tri,
  controle,
  cle,
  ecartType,
  noteCible,
  progression,
} from '../web/js/lib/grades.js';

const note = (matiere, valeur, extra = {}) => ({
  matiere,
  note: valeur,
  sur: 20,
  coef: 1,
  date: '2026-11-02',
  bonus: false,
  ...extra,
});

test('valides écarte les notes absentes et les bonus', () => {
  const liste = [note('Maths', 12), note('Maths', null), note('Maths', 18, { bonus: true })];
  assert.equal(valides(liste).length, 1);
});

test('v20 ramène sur 20', () => {
  assert.equal(v20({ note: 8, sur: 10 }), 16);
  assert.equal(v20({ note: 15, sur: 20 }), 15);
});

test('moy pondère par coefficient', () => {
  const resultat = moy([note('Maths', 10, { coef: 1 }), note('Maths', 16, { coef: 3 })]);
  assert.equal(resultat.par.Maths, 14.5);
  assert.equal(resultat.gen, 14.5);
});

test('moy moyenne les matières à poids égal', () => {
  const resultat = moy([note('Maths', 10), note('Anglais', 16)]);
  assert.equal(resultat.gen, 13);
});

test('moy renvoie null sans note exploitable', () => {
  assert.equal(moy([]).gen, null);
  assert.equal(moy([note('Maths', null)]).gen, null);
});

test('moy accepte une valeur personnalisée', () => {
  const resultat = moy([note('Maths', 15, { classe: 12 })], n => (n.classe / n.sur) * 20);
  assert.equal(resultat.gen, 12);
});

test('tri ordonne par date croissante', () => {
  const liste = [note('A', 10, { date: '2026-11-05' }), note('B', 10, { date: '2026-10-01' })];
  assert.deepEqual(tri(liste).map(n => n.matiere), ['B', 'A']);
});

test('controle repère les évaluations', () => {
  assert.equal(controle({ texte: 'Contrôle sur les fonctions' }), true);
  assert.equal(controle({ texte: 'Interrogation écrite' }), true);
  assert.equal(controle({ texte: 'Lire le chapitre 4' }), false);
});

test('cle est stable', () => {
  assert.equal(cle({ matiere: 'Maths', date: '2026-12-10', texte: 'x' }), 'Maths2026-12-10x');
});

test('ecartType mesure la dispersion', () => {
  assert.equal(ecartType([10, 10, 10]), 0);
  assert.equal(ecartType([0, 20]), 10);
  assert.equal(ecartType([]), null);
});

test('noteCible atteint l objectif', () => {
  const notes = [note('Maths', 10), note('Anglais', 10)];
  const cible = noteCible(notes, 'Maths', 1, 12);
  assert.ok(Math.abs(cible - 18) < 1e-9, `cible=${cible}`);
  const apres = moy([...notes, note('Maths', cible)]).gen;
  assert.ok(Math.abs(apres - 12) < 1e-9);
});

test('noteCible signale un objectif hors de portée', () => {
  const notes = [note('Maths', 10), note('Anglais', 10)];
  assert.ok(noteCible(notes, 'Maths', 1, 20) > 20);
});

test('progression donne une moyenne cumulée par note', () => {
  const notes = [
    note('Maths', 10, { date: '2026-10-01' }),
    note('Maths', 20, { date: '2026-10-02' }),
  ];
  assert.deepEqual(progression(notes), [10, 15]);
});
