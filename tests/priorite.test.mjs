import test from 'node:test';
import assert from 'node:assert/strict';

import { rang, etiquette, urgence, grouper } from '../web/js/lib/priorite.js';

test('les matières prioritaires sont classées maths, physique, philosophie', () => {
  assert.equal(rang('Mathématiques'), 0);
  assert.equal(rang('Maths'), 0);
  assert.equal(rang('Physique-Chimie'), 1);
  assert.equal(rang('Chimie'), 1);
  assert.equal(rang('Philosophie'), 2);
  assert.equal(rang('Histoire-Géographie'), 3);
  assert.equal(rang(undefined), 3);
});

test('les étiquettes suivent le rang', () => {
  assert.equal(etiquette('Maths'), 'Priorité 1');
  assert.equal(etiquette('Physique'), 'Priorité 2');
  assert.equal(etiquette('Philo'), 'Priorité 3');
  assert.equal(etiquette('SVT'), 'Autre');
});

test('urgence se lit en jours', () => {
  assert.equal(urgence('2026-12-08', '2026-12-08').niveau, 'jour');
  assert.equal(urgence('2026-12-09', '2026-12-08').texte, 'demain');
  assert.equal(urgence('2026-12-11', '2026-12-08').niveau, 'proche');
  assert.equal(urgence('2026-12-20', '2026-12-08').niveau, 'loin');
  assert.equal(urgence('2026-12-01', '2026-12-08').niveau, 'passe');
});

test('grouper trie par jour puis par priorité', () => {
  const devoirs = [
    { matiere: 'Histoire', date: '2026-12-10', texte: 'b' },
    { matiere: 'Maths', date: '2026-12-09', texte: 'a' },
    { matiere: 'SVT', date: '2026-12-09', texte: 'c' },
    { matiere: 'Physique', date: '2026-12-09', texte: 'd' },
  ];
  const jours = grouper(devoirs, '2026-12-08');
  assert.deepEqual(
    jours.map(j => j.jour),
    ['2026-12-09', '2026-12-10'],
  );
  assert.deepEqual(
    jours[0].devoirs.map(x => x.devoir.matiere),
    ['Maths', 'Physique', 'SVT'],
  );
  assert.equal(jours[0].devoirs[0].index, 1);
});

test('grouper respecte la limite de date', () => {
  const devoirs = [
    { matiere: 'Maths', date: '2026-12-09', texte: 'a' },
    { matiere: 'Maths', date: '2026-12-30', texte: 'b' },
  ];
  const jours = grouper(devoirs, '2026-12-08', '2026-12-15');
  assert.equal(jours.length, 1);
  assert.equal(jours[0].devoirs.length, 1);
});
