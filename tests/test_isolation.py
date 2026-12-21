from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
from moyeo.server import create_app

LEA = {"url": "https://lycee.fr/pronote/eleve.html", "identifiant": "lea", "mdp": "secret"}
TOM = {"url": "https://lycee.fr/pronote/eleve.html", "identifiant": "tom", "mdp": "secret"}


class FauxClient:
    logged_in = True
    username = "Élève"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})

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
    monkeypatch.setattr(pronote, "notes", lambda session, periode=None: {"periode": None, "notes": []})
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])

    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client: TestClient, identifiants: dict) -> None:
    client.cookies.clear()
    assert client.post("/api/v1/session", json=identifiants).status_code == 200


def test_prefs_isolees(client):
    connecter(client, LEA)
    client.put("/api/v1/etat/prefs", json={"objectif": 17})
    connecter(client, TOM)
    assert client.get("/api/v1/etat").json()["prefs"] == {}
    client.put("/api/v1/etat/prefs", json={"objectif": 9})
    connecter(client, LEA)
    assert client.get("/api/v1/etat").json()["prefs"]["objectif"] == 17


def test_partages_isoles(client):
    connecter(client, LEA)
    cree = client.post("/api/v1/partages", json={"libelle": "Léa", "jours": 7}).json()
    connecter(client, TOM)
    assert client.get("/api/v1/partages").json() == []
    assert client.delete(f"/api/v1/partages/{cree['id']}").status_code == 404
    connecter(client, LEA)
    assert len(client.get("/api/v1/partages").json()) == 1


def test_amis_isoles(client):
    connecter(client, LEA)
    identifiant = client.post(
        "/api/v1/amis",
        json={"lien": "https://ami.local/partage.html?t=JETON", "libelle": "Léa"},
    ).json()["id"]
    connecter(client, TOM)
    assert client.get("/api/v1/amis").json() == []
    assert client.delete(f"/api/v1/amis/{identifiant}").status_code == 404
    connecter(client, LEA)
    assert len(client.get("/api/v1/amis").json()) == 1


def test_etat_et_push_proteges(client):
    client.cookies.clear()
    assert client.get("/api/v1/etat").status_code == 401
    assert client.put("/api/v1/etat/prefs", json={"objectif": 12}).status_code == 401
    assert client.get("/api/v1/push/cle").status_code == 401
    assert client.post("/api/v1/push/test").status_code == 401
    assert client.post("/api/v1/veille/verifier").status_code == 401


def test_ami_par_code(client):
    connecter(client, LEA)
    cree = client.post("/api/v1/partages", json={"libelle": "Léa", "jours": 7}).json()
    code = cree["code"]
    assert len(code) == 6 and code.isdigit()
    assert client.post("/api/v1/amis", json={"code": code}).status_code == 409

    connecter(client, TOM)
    reponse = client.post("/api/v1/amis", json={"code": code, "libelle": "Léa"})
    assert reponse.status_code == 201
    assert reponse.json()["code"] == code
    assert client.get("/api/v1/amis").json()[0]["code"] == code

    inconnu = "999999" if code != "999999" else "999998"
    assert client.post("/api/v1/amis", json={"code": inconnu}).status_code == 404


def test_ami_nomme_avec_le_nom_pronote(client):
    connecter(client, LEA)
    code = client.post("/api/v1/partages", json={"libelle": "", "jours": 7}).json()["code"]
    connecter(client, TOM)
    reponse = client.post("/api/v1/amis", json={"code": code})
    assert reponse.status_code == 201
    assert reponse.json()["libelle"] == "lea"
    assert client.get("/api/v1/amis").json()[0]["libelle"] == "lea"


def test_ajout_reciproque(client):
    connecter(client, LEA)
    code_lea = client.post("/api/v1/partages", json={"libelle": "", "jours": 7}).json()["code"]
    connecter(client, TOM)
    assert client.post("/api/v1/amis", json={"code": code_lea}).status_code == 201
    assert [ami["libelle"] for ami in client.get("/api/v1/amis").json()] == ["lea"]

    connecter(client, LEA)
    amis = client.get("/api/v1/amis").json()
    assert [ami["libelle"] for ami in amis] == ["tom"]
    assert len(amis[0]["code"]) == 6


def test_ajout_reciproque_sans_doublon(client):
    connecter(client, LEA)
    code_lea = client.post("/api/v1/partages", json={"libelle": "", "jours": 7}).json()["code"]
    connecter(client, TOM)
    client.post("/api/v1/amis", json={"code": code_lea})
    client.post("/api/v1/amis", json={"code": code_lea})
    assert len(client.get("/api/v1/amis").json()) == 1
    connecter(client, LEA)
    assert len(client.get("/api/v1/amis").json()) == 1


def test_ancien_libelle_code_renomme(client):
    connecter(client, LEA)
    code = client.post("/api/v1/partages", json={"libelle": "", "jours": 7}).json()["code"]
    connecter(client, TOM)
    client.post("/api/v1/amis", json={"code": code, "libelle": f"Code {code}"})
    assert client.get("/api/v1/amis").json()[0]["libelle"] == "lea"


def test_suppression_compte(client):
    connecter(client, LEA)
    client.put("/api/v1/etat/prefs", json={"objectif": 17})
    assert client.delete("/api/v1/compte").status_code == 204
    assert client.get("/api/v1/session").status_code == 401
    connecter(client, LEA)
    assert client.get("/api/v1/etat").json()["prefs"] == {}
