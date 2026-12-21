from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
from moyeo.server import create_app

IDENTIFIANTS = {"url": "https://exemple.fr/pronote/eleve.html", "identifiant": "eleve", "mdp": "secret"}


class FauxClient:
    logged_in = True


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
    monkeypatch.setattr(
        pronote,
        "notes",
        lambda session, periode=None: {
            "periode": {"nom": "Trimestre 1", "debut": "2026-09-01", "fin": "2026-12-01"},
            "notes": [
                {
                    "matiere": "Maths",
                    "note": 15.0,
                    "sur": 20.0,
                    "coef": 1.0,
                    "date": "2026-11-02",
                    "bonus": False,
                    "classe": 12.0,
                    "commentaire": "",
                }
            ],
        },
    )
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])

    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client: TestClient) -> None:
    reponse = client.post("/api/v1/session", json=IDENTIFIANTS)
    assert reponse.status_code == 200


def test_sante(client):
    reponse = client.get("/api/v1/sante")
    assert reponse.status_code == 200
    assert reponse.json()["ok"] is True


def test_notes_sans_session(client):
    assert client.get("/api/v1/notes").status_code == 401


def test_connexion_puis_notes(client):
    reponse = client.post("/api/v1/session", json=IDENTIFIANTS)
    assert reponse.status_code == 200
    assert reponse.json()["eleve"] == "Élève Test"
    assert client.cookies.get("moyeo_session") == "jeton-test"

    notes = client.get("/api/v1/notes")
    assert notes.status_code == 200
    corps = notes.json()
    assert corps["periode"]["nom"] == "Trimestre 1"
    assert corps["notes"][0]["matiere"] == "Maths"


def test_url_http_refusee(client):
    reponse = client.post("/api/v1/session", json={**IDENTIFIANTS, "url": "http://exemple.fr/eleve.html"})
    assert reponse.status_code == 422


def test_plage_trop_large(client):
    connecter(client)
    reponse = client.get("/api/v1/cours", params={"debut": "2026-01-01", "fin": "2026-12-31"})
    assert reponse.status_code == 422


def test_plage_inversee(client):
    connecter(client)
    reponse = client.get("/api/v1/devoirs", params={"debut": "2026-12-10", "fin": "2026-12-01"})
    assert reponse.status_code == 422


def test_prefs_persistees(client):
    connecter(client)
    assert client.put("/api/v1/etat/prefs", json={"objectif": 17}).status_code == 200
    etat = client.get("/api/v1/etat").json()
    assert etat["prefs"]["objectif"] == 17


def test_objectif_hors_bornes(client):
    connecter(client)
    assert client.put("/api/v1/etat/prefs", json={"objectif": 25}).status_code == 422


def test_devoir_coche(client):
    connecter(client)
    cle = "Maths2026-12-10Contrôle"
    reponse = client.put("/api/v1/etat/devoirs", json={"cle": cle, "fait": True})
    assert reponse.status_code == 200
    assert reponse.json()["devoirs_faits"][cle] is True


def test_deconnexion(client):
    connecter(client)
    assert client.delete("/api/v1/session").status_code == 204
    assert client.get("/api/v1/notes").status_code == 401


def test_entetes_securite(client):
    reponse = client.get("/api/v1/sante")
    assert reponse.headers["X-Content-Type-Options"] == "nosniff"
    assert reponse.headers["Cache-Control"] == "no-store"
    assert "frame-ancestors 'none'" in reponse.headers["Content-Security-Policy"]
