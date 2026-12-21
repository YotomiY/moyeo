from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.store as store
from moyeo.server import create_app

IDENTIFIANTS = {"url": "https://exemple.fr/pronote/eleve.html", "identifiant": "eleve", "mdp": "secret"}


class FauxClient:
    logged_in = True
    username = "Élève Test"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})

    def faux_ouvrir(url, identifiant, mot_de_passe):
        maintenant = time.time()
        session = pronote.Session(
            jeton="jeton-test",
            client=FauxClient(),
            eleve="Élève Test",
            cree=maintenant,
            vu=maintenant,
            verifie=maintenant,
        )
        pronote._sessions[session.jeton] = session
        return session

    monkeypatch.setattr(pronote, "ouvrir", faux_ouvrir)
    application = create_app()
    with TestClient(application) as test:
        yield test


def connecter(client: TestClient) -> None:
    assert client.post("/api/v1/session", json=IDENTIFIANTS).status_code == 200


def test_revelees_vides_au_depart(client):
    connecter(client)
    reponse = client.get("/api/v1/notes/revelees")
    assert reponse.status_code == 200
    assert reponse.json() == {"signatures": []}


def test_revelees_persistees(client):
    connecter(client)
    marque = "Maths|2026-12-14|16|20|1"
    reponse = client.put("/api/v1/notes/revelees", json={"signatures": [marque]})
    assert reponse.status_code == 200
    assert reponse.json()["signatures"] == [marque]
    assert client.get("/api/v1/notes/revelees").json()["signatures"] == [marque]


def test_revelees_sans_doublon(client):
    connecter(client)
    marque = "Anglais|2026-12-14|15|20|1"
    client.put("/api/v1/notes/revelees", json={"signatures": [marque]})
    client.put("/api/v1/notes/revelees", json={"signatures": [marque, "SVT|2026-12-14|12|20|1"]})
    signatures = client.get("/api/v1/notes/revelees").json()["signatures"]
    assert signatures.count(marque) == 1
    assert len(signatures) == 2


def test_revelees_exigent_une_session(client):
    assert client.get("/api/v1/notes/revelees").status_code == 401
    assert client.put("/api/v1/notes/revelees", json={"signatures": ["x"]}).status_code == 401


def test_revelees_isolees_par_compte(client):
    connecter(client)
    client.put("/api/v1/notes/revelees", json={"signatures": ["Maths|2026-12-14|16|20|1"]})
    compte = store.lire_comptes()[0]["id"]
    store.marquer_notes_revelees(compte, ["Histoire|2026-12-14|13|20|1"])
    assert len(client.get("/api/v1/notes/revelees").json()["signatures"]) == 2
    assert store.notes_revelees("autre-compte") == []


def test_suppression_du_compte_efface_les_revelees(client):
    connecter(client)
    client.put("/api/v1/notes/revelees", json={"signatures": ["Maths|2026-12-14|16|20|1"]})
    compte = store.lire_comptes()[0]["id"]
    assert store.supprimer_compte(compte) is True
    assert store.notes_revelees(compte) == []
