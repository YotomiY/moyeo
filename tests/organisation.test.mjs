// Mêmes cas que ios/MoyeoCore/Tests/MoyeoCoreTests/OrganisationTests.swift.
import test from 'node:test';
import assert from 'node:assert/strict';

import { ajouterJours, hhmm, lireNombre, lundi, minutes, relatif } from '../web/js/lib/format.js';
import { besoin, besoinGeneral, controle, fusionner } from '../web/js/lib/grades.js';
import { evaluations } from '../web/js/lib/priorite.js';
import { decompte, pauseProche, reprise } from '../web/js/lib/vacances.js';
import { joursDeRevision, manquees, repartir, seancesConseillees } from '../web/js/lib/revisions.js';
import { matinees } from '../web/js/lib/journee.js';
import { epreuves, mention, notesDePremiere, resultat } from '../web/js/lib/bac.js';
import { lienFichier } from '../web/js/lib/dom.js';
import { statutAmi } from '../web/js/lib/amis.js';
import { styleMatiere } from '../web/js/lib/matiere.js';

const base = '2026-12-07'; // un lundi
const j = n => ajouterJours(base, n);
const c = (jour, debut = '09:00', matiere = 'Maths', plus = {}) => ({
  matiere, debut: `${jour}T${debut}:00`, fin: `${jour}T18:00:00`, annule: false, controle: false, ...plus,
});
const oui = () => true;
const non = () => false;
const note = (matiere, valeur, plus = {}) => ({ matiere, note: valeur, sur: 20, coef: 1, date: base, ...plus });

test('dates et nombres', () => {
  assert.equal(lundi('2026-12-13'), base);
  assert.equal(minutes('2026-12-07T08:30:00'), 510);
  assert.equal(minutes('08:30'), 510);
  assert.equal(hhmm(65), '01:05');
  assert.deepEqual([relatif(base, base), relatif(j(1), base), relatif(j(-1), base)], ["Aujourd'hui", 'Demain', 'Hier']);
  assert.equal(relatif(j(3), base), 'Jeudi 10 déc.');
  assert.equal(lireNombre('12,5'), 12.5);
  assert.ok(Number.isNaN(lireNombre('')));
});

test('les révisions s’espacent, au plus une par jour', () => {
  assert.deepEqual(joursDeRevision(base, j(12), 4), [j(2), j(6), j(9), j(11)]);
  assert.deepEqual(joursDeRevision(base, j(4), 3), [j(0), j(1), j(3)]);
  assert.deepEqual(joursDeRevision(base, j(1), 5), [base]);
  assert.deepEqual(joursDeRevision(base, base, 2), []);
  for (let dispo = 1; dispo <= 40; dispo += 1) {
    for (let n = 1; n <= 10; n += 1) {
      const jours = joursDeRevision(base, j(dispo), n);
      assert.equal(jours.length, Math.min(n, dispo));
      assert.deepEqual(jours, [...new Set(jours)].sort());
      assert.ok(jours.every(x => x >= base && x < j(dispo)));
    }
    assert.ok(seancesConseillees(base, j(dispo)) > 0);
  }
  assert.equal(seancesConseillees(base, base), 0);
});

test('les séances manquées sont replacées, les faites gardées', () => {
  const seances = [
    { jour: j(-3), faite: true }, { jour: j(-1), faite: false }, { jour: j(0), faite: true }, { jour: j(3), faite: false },
  ];
  assert.equal(manquees({ seances }, base), 1);
  const neuves = repartir(seances, base, j(5));
  assert.equal(neuves.length, 4);
  assert.deepEqual(neuves.filter(s => !s.faite).map(s => s.jour), [j(2), j(4)]);
  assert.equal(repartir(seances, j(5), j(5)), seances);
});

test('une tâche n’est un contrôle que si l’élève l’a dit', () => {
  assert.equal(controle({ texte: 'Relire le contrôle', controle: false }), false);
  assert.equal(controle({ texte: 'Chapitre 3', controle: true }), true);
  assert.equal(controle({ texte: 'Contrôle' }), true);
});

test('les contrôles d’après les vacances restent visibles, pas les annulés', () => {
  const devoirs = [{ matiere: 'SVT', texte: 'Évaluation', date: j(28) }];
  const cours = [c(j(1), '09:00', 'Maths', { controle: true, annule: true }), c(j(2), '09:00', 'Maths', { controle: true })];
  assert.deepEqual(evaluations(devoirs, cours, base).map(e => e.date), [j(2), j(28)]);
});

test('le lever suit le premier cours maintenu', () => {
  const cours = [
    c(j(0), '08:00', 'Maths', { annule: true }), c(j(0), '10:00', 'SVT'), c(j(1), '09:00'), c(j(1), '08:00'), c(j(7), '08:00'),
    c(j(2), '00:30'), c(j(3), '09:00', 'Maths', { annule: true }),
  ];
  const m = matinees(cours, base, { preparation: 40, trajet: 25 });
  assert.deepEqual(m.map(x => x.jour), [j(0), j(1), j(2)]);
  assert.equal(m[0].cours.matiere, 'SVT');
  assert.deepEqual([m[0].reveil, m[0].depart], [535, 575]);
  assert.equal(hhmm(m[1].reveil), '06:55');
  assert.equal(m[2].reveil, 0);
});

test('compte à rebours avec le calendrier de l’établissement', () => {
  const conges = [{ nom: 'Noël', debut: '2026-12-21', fin: '2027-01-03' }, { nom: 'Férié', debut: j(2), fin: j(2) }];
  const semaines = Array.from({ length: 12 }, (_, i) => i).filter(i => i % 7 < 5).map(i => c(j(i)));
  const d = (cours, jour, connu = non, liste = conges) => decompte({ conges: liste, cours, base: jour, connu });
  assert.deepEqual(d(semaines, base, x => x <= '2026-12-20'), { type: 'vacances', nom: 'Noël', jour: '2026-12-19' });
  // Un samedi travaillé n'est pas encore les vacances.
  assert.equal(d([...semaines, c('2026-12-19')], base).jour, '2026-12-20');
  for (const jour of ['2026-12-19', '2026-12-23', '2027-01-03'])
    assert.deepEqual(d(semaines, jour), { type: 'reprise', jour: '2027-01-04' });
  assert.equal(d([c('2027-01-05')], '2026-12-23', oui).jour, '2027-01-05');
  // PRONOTE peut donner le jour de rentrée comme fin.
  assert.equal(d([c('2027-01-04')], '2026-12-23', oui, [{ nom: '', debut: '2026-12-19', fin: '2027-01-04' }]).jour, '2027-01-04');
  assert.equal(d([c('2027-01-05')], '2027-01-05'), null);
});

test('compte à rebours déduit de l’emploi du temps', () => {
  const avant = Array.from({ length: 12 }, (_, i) => i).filter(i => i % 7 < 5).map(i => c(j(i)));
  const cours = [...avant, c('2027-01-04')];
  const d = (jour, connu = oui, liste = cours) => decompte({ conges: [], cours: liste, base: jour, connu });
  assert.deepEqual(d(base), { type: 'vacances', nom: null, jour: '2026-12-19' });
  assert.deepEqual(d('2026-12-30'), { type: 'reprise', jour: '2027-01-04' });
  // Un week-end ordinaire annonce les vacances, pas la « reprise » de lundi.
  assert.equal(d(j(5)).type, 'vacances');
  assert.equal(d(base, x => x < j(12), avant), null);
  assert.equal(reprise(cours, '2026-12-20', x => x < '2027-01-01'), null);
  assert.equal(pauseProche(avant, base), false);
  assert.equal(pauseProche(avant, '2026-12-14'), true);
});

test('note nécessaire pour un objectif', () => {
  const notes = [note('Maths', 10), note('Maths', 6, { sur: 10, coef: 2 }), note('EPS', 18)];
  assert.deepEqual(besoin(notes, 'Maths', 13), { etat: 'note', note: 18 });
  assert.deepEqual(besoin(notes, 'Maths', 13, { nombre: 2 }), { etat: 'note', note: 15.5 });
  assert.equal(besoin(notes, 'Maths', 15).etat, 'impossible');
  assert.equal(besoin(notes, 'Maths', 8).etat, 'atteint');
  assert.equal(besoin(notes, 'Maths', 8, { coef: 0 }), null);
  assert.ok(Math.abs(besoinGeneral(notes, 'Maths', 15).note - 14) < 1e-9);
});

test('fusionner garde les vraies répétitions', () => {
  const a = note('Maths', 12, { date: '2026-10-01' });
  const b = note('Anglais', 15, { date: '2026-12-01' });
  assert.deepEqual(fusionner([[a, a], [b], [b, a, a]]).map(n => n.matiere), ['Anglais', 'Maths', 'Maths']);
  assert.deepEqual(fusionner([]), []);
});

test('bac : notes déjà acquises en première', () => {
  assert.deepEqual(notesDePremiere.map(e => [e.id, e.coef]), [['francais-ecrit', 5], ['francais-oral', 5], ['maths', 2], ['abandonnee', 8]]);
  const notes = { 'francais-ecrit': 12, 'francais-oral': 14, maths: 10, abandonnee: 15 };
  const r = resultat({ voie: 'generale', classe: 'terminale', options: 0, notes, matieres: {} }, {});
  assert.equal(r.remplis, 20);
  assert.equal(r.moyenne, (12 * 5 + 14 * 5 + 10 * 2 + 15 * 8) / 20);
});

test('bac : coefficients et estimation', () => {
  const r = { voie: 'generale', classe: 'terminale', options: 0, notes: {}, matieres: {} };
  for (const voie of ['generale', 'technologique']) {
    const e = epreuves({ ...r, voie });
    assert.equal(e.reduce((s, x) => s + x.coef, 0), 100);
    assert.equal(e.filter(x => x.continu).reduce((s, x) => s + x.coef, 0), 40);
    assert.equal(new Set(e.map(x => x.id)).size, e.length);
  }
  const b = resultat(
    { ...r, options: 2, notes: { 'francais-ecrit': 12 }, matieres: { 'spe-1': 'Mathématiques', 'lvb-t': '' } },
    {
      Mathématiques: 16, Philosophie: 10, 'Histoire-géographie': 14, 'Hist. géo. géopol. sc. po.': 5, 'Anglais LV1': 15,
      'Espagnol LV2': 13, 'Éducation physique et sportive': 18, 'Ens. moral et civique': 17, 'Enseignement scientifique': 11,
    },
  );
  const v = id => b.lignes.find(l => l.epreuve.id === id)?.valeur;
  assert.equal(b.total, 104);
  assert.deepEqual(
    ['francais-ecrit', 'spe-1', 'philo', 'histoire-t', 'lva-t', 'eps', 'emc-t', 'scientifique-t'].map(v),
    [12, 16, 10, 14, 15, 18, 17, 11],
  );
  assert.deepEqual(['histoire-1', 'lvb-t', 'spe-2', 'maths'].map(v), [null, null, null, null]);
  assert.equal(b.remplis, 45);
  assert.ok(Math.abs((b.moyenne * 45 + b.necessaire(14) * 59) / 104 - 14) < 1e-9);
  assert.equal(resultat(r, {}).moyenne, null);
  assert.equal(mention(11.99), 'Admis, sans mention');
});

test('liens des pièces jointes', () => {
  const href = x => lienFichier({ nom: 'a', url: '', ...x }).match(/href="([^"]*)"/)?.[1];
  assert.equal(href({ url: 'www.exemple.fr/a' }), 'https://www.exemple.fr/a');
  assert.equal(href({ url: 'http://exemple.fr' }), 'http://exemple.fr');
  // Adresse de session PRONOTE : seul le téléchargement par le serveur marche.
  assert.equal(href({ url: 'https://x.fr/pronote/FichiersExternes/ab/a.pdf?Session=1' }), undefined);
  assert.equal(href({ telechargement: '/api/v1/devoirs/fichier?date=1&rang=0' }), '/api/v1/devoirs/fichier?date=1&#38;rang=0');
  assert.equal(href({ telechargement: '//mal.fr/a' }), undefined);
  assert.equal(href({ url: 'javascript:alert(1)' }), undefined);
  assert.ok(!lienFichier({ nom: '<b>', url: 'https://a.fr' }).includes('<b>'));
});

test('le sport n’est pas de la physique', () => {
  assert.equal(styleMatiere('Éducation physique et sportive').icone, styleMatiere('EPS').icone);
  assert.notEqual(styleMatiere('Physique-chimie').couleur, styleMatiere('EPS').couleur);
  assert.equal(styleMatiere('Matière inconnue').couleur, styleMatiere('Matière inconnue').couleur);
});

test('où en est un ami', () => {
  const cours = (debut, fin, plus = {}) => ({ matiere: 'Maths', debut: `${base}T${debut}:00`, fin: `${base}T${fin}:00`, annule: false, ...plus });
  const ami = { id: 'lea', cours: [cours('14:00', '16:00'), cours('09:00', '11:00'), cours('16:00', '18:00', { annule: true })], erreur: '' };
  assert.deepEqual(statutAmi(ami, base), { texte: '09:00 – 16:00', etat: 'prevu' });
  assert.equal(statutAmi(ami, base, 480).etat, 'prevu');
  assert.deepEqual(statutAmi(ami, base, 540), { texte: 'en cours → 11:00', etat: 'cours' });
  assert.deepEqual(statutAmi(ami, base, 660), { texte: 'libre → 14:00', etat: 'libre' });
  assert.deepEqual(statutAmi(ami, base, 960), { texte: 'a fini', etat: 'libre' });
  assert.deepEqual(statutAmi(ami, j(1)), { texte: 'pas de cours', etat: 'libre' });
  assert.deepEqual(statutAmi({ ...ami, erreur: 'code révoqué' }, base), { texte: 'indisponible', etat: 'inconnu' });
});
