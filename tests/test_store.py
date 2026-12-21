from __future__ import annotations

import pytest

import moyeo.config as config
import moyeo.store as store

COMPTE = "compte-test"
AUTRE = "compte-autre"


@pytest.fixture(autouse=True)
def base(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "store.sqlite3")
    store.init()


def test_prefs_vides_au_depart():
    assert store.lire_prefs(COMPTE) == {}


def test_prefs_aller_retour():
    store.ecrire_prefs(COMPTE, {"objectif": 16})
    assert store.lire_prefs(COMPTE)["objectif"] == 16


def test_prefs_ecrasement():
    store.ecrire_prefs(COMPTE, {"objectif": 16})
    store.ecrire_prefs(COMPTE, {"objectif": 12})
    assert store.lire_prefs(COMPTE)["objectif"] == 12


def test_prefs_isolees_par_compte():
    store.ecrire_prefs(COMPTE, {"objectif": 16})
    assert store.lire_prefs(AUTRE) == {}


def test_devoirs_aller_retour():
    cle = "Maths2026-12-10Contrôle"
    store.ecrire_devoir(COMPTE, cle, True)
    assert store.lire_devoirs(COMPTE)[cle] is True
    store.ecrire_devoir(COMPTE, cle, False)
    assert store.lire_devoirs(COMPTE)[cle] is False


def test_devoirs_independants():
    store.ecrire_devoir(COMPTE, "a", True)
    store.ecrire_devoir(COMPTE, "b", False)
    faits = store.lire_devoirs(COMPTE)
    assert faits == {"a": True, "b": False}


def test_devoirs_isoles_par_compte():
    store.ecrire_devoir(COMPTE, "a", True)
    assert store.lire_devoirs(AUTRE) == {}


def test_comptes_meme_url_mais_identifiants_differents():
    premier = store.ecrire_compte("https://lycee.fr/pronote/eleve.html", "lea", "x")
    second = store.ecrire_compte("https://lycee.fr/pronote/eleve.html", "tom", "y")
    assert premier != second
    assert {compte["id"] for compte in store.lire_comptes()} == {premier, second}
