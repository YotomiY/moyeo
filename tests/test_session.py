from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.store as store
from moyeo.server import create_app

IDENTIFIANTS = {
    "url": "https://lycee.fr/pronote/eleve.html",
    "identifiant": "lea",
    "mdp": "secret",
}


class FauxClient:
    logged_in = True
    username = "Léa"

    def session_check(self):
        return True


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "session.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})
    store.init()

    def faux_ouvrir(url, identifiant, mot_de_passe):
        maintenant = time.time()
        session = pronote.Session(
            jeton=f"jeton-{identifiant}",
            client=FauxClient(),
            eleve=identifiant,
            cree=maintenant,
            vu=maintenant,
            verifie=maintenant,
        )
        pronote._sessions[session.jeton] = session
        return session

    monkeypatch.setattr(pronote, "ouvrir", faux_ouvrir)
    monkeypatch.setattr(pronote.pronotepy, "Client", lambda *a, **k: FauxClient())
    monkeypatch.setattr(pronote, "notes", lambda session, periode=None: {"periode": None, "notes": []})
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])

    with TestClient(create_app()) as test_client:
        yield test_client


def test_cookie_dure_un_mois(client):
    reponse = client.post("/api/v1/session", json=IDENTIFIANTS)
    assert reponse.status_code == 200
    cookie = reponse.headers["set-cookie"]
    assert "Max-Age=2592000" in cookie
    assert "HttpOnly" in cookie


def test_session_survit_au_redemarrage(client, monkeypatch):
    client.post("/api/v1/session", json=IDENTIFIANTS)
    jeton = client.cookies.get("moyeo_session")
    assert store.lire_session(jeton) is not None

    # Simule un redémarrage : la mémoire est vidée, SQLite reste.
    monkeypatch.setattr(pronote, "_sessions", {})
    reponse = client.get("/api/v1/session")
    assert reponse.status_code == 200
    assert reponse.json()["eleve"] == "Léa"


def test_deconnexion_efface_la_session(client):
    client.post("/api/v1/session", json=IDENTIFIANTS)
    jeton = client.cookies.get("moyeo_session")
    assert client.delete("/api/v1/session").status_code == 204
    assert store.lire_session(jeton) is None
    assert client.get("/api/v1/session").status_code == 401


def test_suppression_compte_efface_les_sessions(client):
    client.post("/api/v1/session", json=IDENTIFIANTS)
    jeton = client.cookies.get("moyeo_session")
    assert client.delete("/api/v1/compte").status_code == 204
    assert store.lire_session(jeton) is None
