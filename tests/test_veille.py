from __future__ import annotations

import pytest

import moyeo.config as config
import moyeo.store as store
import moyeo.veille as veille


class FausseMatiere:
    def __init__(self, nom):
        self.name = nom


class FausseNote:
    def __init__(self, matiere, note, identifiant):
        self.id = identifiant
        self.subject = FausseMatiere(matiere)
        self.grade = note
        self.out_of = "20"
        self.coefficient = "1"
        self.date = "2026-12-08"


class FaussePeriode:
    def __init__(self, notes):
        self.grades = notes


class FauxClient:
    def __init__(self, notes):
        self.current_period = FaussePeriode(notes)


@pytest.fixture(autouse=True)
def base(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "veille.sqlite3")
    monkeypatch.setattr(config, "VAPID", tmp_path / "vapid.pem")
    store.init()
    veille.oublier()
    yield
    veille.oublier()


def compte():
    return {
        "id": "c1",
        "url": "https://exemple.fr/eleve.html",
        "identifiant": "e",
        "secret": "x",
        "veille": 1,
    }


def brancher(monkeypatch, notes):
    monkeypatch.setattr(veille, "client_compte", lambda _: FauxClient(notes))
    envois = []
    monkeypatch.setattr(
        veille.push, "envoyer", lambda compte, titre, corps, **k: envois.append((titre, corps)) or 1
    )
    return envois


def test_signature_stable():
    note = {"id": "1", "matiere": "Maths", "date": "2026-12-08", "note": 15.0, "sur": 20.0, "coef": 1.0}
    assert veille.signature(note) == veille.signature(dict(note))


def test_signature_distingue_les_notes():
    a = {"id": "1", "matiere": "Maths", "date": "2026-12-08", "note": 15.0, "sur": 20.0, "coef": 1.0}
    b = {**a, "note": 16.0}
    assert veille.signature(a) != veille.signature(b)


def test_premier_passage_amorce_sans_notifier(monkeypatch):
    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    assert veille.verifier_compte(compte()) == 0
    assert envois == []
    assert len(store.notes_vues("c1")) == 1


def test_nouvelle_note_notifiee(monkeypatch):
    brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    veille.verifier_compte(compte())

    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1"), FausseNote("Anglais", "17", "2")])
    assert veille.verifier_compte(compte()) == 1
    assert len(envois) == 1
    assert "Anglais" in envois[0][1]
    assert "17" not in envois[0][1]


def test_devoirs_ne_notifient_plus(monkeypatch):
    class ClientSansDevoirs(FauxClient):
        def homework(self, debut, fin):
            raise AssertionError("la veille ne doit plus interroger les devoirs")

    monkeypatch.setattr(
        veille, "client_compte", lambda _: ClientSansDevoirs([FausseNote("Maths", "15", "1")])
    )
    envois = []
    monkeypatch.setattr(
        veille.push, "envoyer", lambda compte, titre, corps, **k: envois.append((titre, corps)) or 1
    )
    assert veille.verifier_compte(compte()) == 0
    monkeypatch.setattr(
        veille,
        "client_compte",
        lambda _: ClientSansDevoirs([FausseNote("Maths", "15", "1"), FausseNote("SVT", "12", "9")]),
    )
    assert veille.verifier_compte(compte()) == 1
    assert [titre for titre, _ in envois] == ["Nouvelle note"]


def test_pas_de_doublon(monkeypatch):
    brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    veille.verifier_compte(compte())
    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    assert veille.verifier_compte(compte()) == 0
    assert envois == []


def test_marquer_vues_evite_la_notification(monkeypatch):
    notes = [{"id": "1", "matiere": "Maths", "date": "2026-12-08", "note": 15.0, "sur": 20.0, "coef": 1.0}]
    veille.marquer_vues("c1", notes)
    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    assert veille.verifier_compte(compte()) == 0
    assert envois == []


def test_tour_ignore_les_comptes_sans_veille(monkeypatch):
    store.ecrire_compte("https://exemple.fr/eleve.html", "e", "x", veille=False)
    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    assert veille.tour() == 0
    assert envois == []


def test_tour_traite_les_comptes_suivis(monkeypatch):
    store.ecrire_compte("https://exemple.fr/eleve.html", "e", "x", veille=True)
    brancher(monkeypatch, [FausseNote("Maths", "15", "1")])
    veille.tour()
    envois = brancher(monkeypatch, [FausseNote("Maths", "15", "1"), FausseNote("SVT", "12", "9")])
    assert veille.tour() == 1
    assert len(envois) == 1
