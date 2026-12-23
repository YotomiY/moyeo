"""Carnet de l'élève : enregistrement, conflits, isolation et effacement."""
from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.store as store
from moyeo.server import create_app

URL = "https://lycee.fr/pronote/eleve.html"


class FauxClient:
    logged_in = True
    username = "Élève"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})

    def ouvrir(url, identifiant, mot_de_passe):
        m = time.time()
        session = pronote.Session(
            jeton=f"jeton-{identifiant}", client=FauxClient(), eleve=identifiant, cree=m, vu=m, verifie=m
        )
        pronote._sessions[session.jeton] = session
        return session

    monkeypatch.setattr(pronote, "ouvrir", ouvrir)
    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client, identifiant):
    client.cookies.clear()
    reponse = client.post("/api/v1/session", json={"url": URL, "identifiant": identifiant, "mdp": "secret"})
    assert reponse.status_code == 200


def lire(client):
    return client.get("/api/v1/etat/carnet").json()


def ecrire(client, version, carnet):
    return client.put("/api/v1/etat/carnet", json={"version": version, "carnet": carnet})


TACHE = {"id": "a1", "matiere": "Latin", "texte": "César", "date": "2027-01-08", "controle": True, "fait": False}


def test_exige_une_session(client):
    assert client.get("/api/v1/etat/carnet").status_code == 401
    assert ecrire(client, 0, {}).status_code == 401


def test_vide_puis_enregistre(client):
    connecter(client, "lea")
    vide = lire(client)
    assert vide["version"] == 0
    assert vide["carnet"]["reveil"] == {
        "actif": False, "preparation": 45, "trajet": 20, "depart": True, "sautes": [],
    }
    assert ecrire(client, 0, {**vide["carnet"], "taches": [TACHE]}).json()["version"] == 1
    assert lire(client)["carnet"]["taches"] == [TACHE]


def test_conflit_ne_perd_rien(client):
    connecter(client, "lea")
    assert ecrire(client, 0, {"taches": [TACHE]}).status_code == 200
    assert ecrire(client, 0, {"objectifs": {"Maths": 15}}).status_code == 409
    assert lire(client)["carnet"]["taches"] == [TACHE]
    assert ecrire(client, 1, {"objectifs": {"Maths": 15}}).json()["version"] == 2


def test_isole_et_efface_avec_le_compte(client):
    connecter(client, "lea")
    ecrire(client, 0, {"taches": [TACHE]})
    connecter(client, "tom")
    assert lire(client)["version"] == 0
    ecrire(client, 0, {"objectifs": {"Maths": 12}})
    connecter(client, "lea")
    assert client.delete("/api/v1/compte").status_code == 204
    assert [c["objectifs"] for c in store.lire_carnets().values()] == [{"Maths": 12.0}]


@pytest.mark.parametrize(
    "carnet",
    [
        {"taches": [{**TACHE, "date": "demain"}]},
        {"taches": [{**TACHE, "texte": "x" * 5000}]},
        {"reveil": {"trajet": -5}},
        {"rappel": {"heure": 24}},
        {"objectifs": {"Maths": 50}},
        {"bac": {"voie": "autre"}},
    ],
)
def test_refuse_l_invalide(client, carnet):
    connecter(client, "lea")
    assert ecrire(client, 0, carnet).status_code == 422
    assert lire(client)["version"] == 0
