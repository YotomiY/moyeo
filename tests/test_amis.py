from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.amis as liens
import moyeo.config as config
import moyeo.pronote as pronote
from moyeo.server import create_app

IDENTIFIANTS = {"url": "https://exemple.fr/pronote/eleve.html", "identifiant": "eleve", "mdp": "secret"}
LIEN_AMI = "https://ami.local:8765/partage.html?t=JETONAMI"

COURS_AMI = [
    {
        "matiere": "Maths",
        "debut": "2026-12-10T09:00",
        "fin": "2026-12-10T10:00",
        "salle": "A04",
        "prof": "M. Petit",
        "classe": "2nde B",
        "annule": False,
        "controle": False,
        "absent": False,
    }
]


class FauxClient:
    logged_in = True
    username = "Élève Test"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})
    liens.oublier()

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
            "periode": None,
            "notes": [
                {"matiere": "Maths", "note": 15.0, "sur": 20.0, "coef": 1.0, "date": "2026-11-02"},
                {"matiere": "Anglais", "note": 10.0, "sur": 20.0, "coef": 1.0, "date": "2026-11-03"},
            ],
        },
    )
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])

    def faux_recuperer(ami, debut, fin):
        return {
            "eleve": "Ami Test",
            "cours": COURS_AMI,
            "moyennes": [
                {"matiere": "Maths", "moyenne": 17.0, "sur": 20},
                {"matiere": "Anglais", "moyenne": 8.0, "sur": 20},
            ],
        }

    monkeypatch.setattr(liens, "recuperer", faux_recuperer)

    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client: TestClient) -> None:
    assert client.post("/api/v1/session", json=IDENTIFIANTS).status_code == 200


def test_amis_sans_session(client):
    assert client.get("/api/v1/amis").status_code == 401
    assert client.get("/api/v1/amis/emplois").status_code == 401
    assert client.get("/api/v1/amis/classement").status_code == 401


def test_analyser_lien():
    assert liens.analyser_lien(LIEN_AMI) == ("https://ami.local:8765", "JETONAMI")
    assert liens.analyser_lien("https://ami.local/api/v1/partage/ABC") == ("https://ami.local", "ABC")
    with pytest.raises(liens.LienInvalide):
        liens.analyser_lien("https://ami.local/partage.html")
    with pytest.raises(liens.LienInvalide):
        liens.analyser_lien("ftp://ami.local/partage.html?t=x")


def test_ajout_puis_liste(client):
    connecter(client)
    reponse = client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa", "notes": True})
    assert reponse.status_code == 201
    corps = reponse.json()
    assert corps["libelle"] == "Léa"
    assert corps["url"] == "https://ami.local:8765"
    assert corps["notes"] is True

    liste = client.get("/api/v1/amis").json()
    assert len(liste) == 1
    assert "jeton" not in liste[0]


def test_lien_invalide_refuse(client):
    connecter(client)
    reponse = client.post("/api/v1/amis", json={"lien": "https://ami.local/partage.html"})
    assert reponse.status_code == 422


def test_code_invalide_refuse(client):
    connecter(client)
    assert client.post("/api/v1/amis", json={"code": "12345"}).status_code == 422
    assert client.post("/api/v1/amis", json={"code": "abcdef"}).status_code == 422
    assert client.post("/api/v1/amis", json={}).status_code == 422


def test_recuperer_par_code(monkeypatch):
    appels = []

    def faux(code, debut, fin):
        appels.append((code, debut, fin))
        return {"eleve": "Ami", "cours": COURS_AMI, "moyennes": []}

    monkeypatch.setattr(liens, "_recuperer_code", faux)
    liens.oublier()
    donnees = liens.recuperer(
        {"id": "a1", "code": "123456", "url": "", "jeton": ""}, "2026-12-07", "2026-12-20"
    )
    assert appels == [("123456", "2026-12-07", "2026-12-20")]
    assert donnees["cours"] == COURS_AMI


def test_emplois_amis(client):
    connecter(client)
    client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa"})
    donnees = client.get("/api/v1/amis/emplois", params={"debut": "2026-12-07", "fin": "2026-12-20"}).json()
    assert len(donnees["amis"]) == 1
    ami = donnees["amis"][0]
    assert ami["libelle"] == "Léa"
    assert ami["erreur"] == ""
    assert ami["cours"][0]["matiere"] == "Maths"
    assert ami["cours"][0]["classe"] == "2nde B"


def test_erreur_ami_remontee(client, monkeypatch):
    connecter(client)
    client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa"})

    def echoue(ami, debut, fin):
        raise liens.LienInvalide("Lien révoqué ou expiré")

    monkeypatch.setattr(liens, "recuperer", echoue)
    donnees = client.get("/api/v1/amis/emplois").json()
    assert donnees["amis"][0]["erreur"] == "Lien révoqué ou expiré"
    assert donnees["amis"][0]["cours"] == []


def test_classement(client):
    connecter(client)
    client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa", "notes": True})
    client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Tom", "notes": False})
    donnees = client.get("/api/v1/amis/classement").json()
    matieres = {entree["matiere"]: entree["rangs"] for entree in donnees["matieres"]}
    assert [ligne["nom"] for ligne in matieres["Maths"]] == ["Léa", "Élève Test"]
    assert matieres["Maths"][0]["moyenne"] == 17.0
    assert matieres["Maths"][1]["moi"] is True
    assert [ligne["nom"] for ligne in matieres["Anglais"]] == ["Élève Test", "Léa"]
    assert donnees["ignores"] == ["Tom"]


def test_suppression_ami(client):
    connecter(client)
    identifiant = client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa"}).json()["id"]
    assert client.delete(f"/api/v1/amis/{identifiant}").status_code == 204
    assert client.get("/api/v1/amis").json() == []
    assert client.delete(f"/api/v1/amis/{identifiant}").status_code == 404


def test_bascule_notes(client):
    connecter(client)
    identifiant = client.post("/api/v1/amis", json={"lien": LIEN_AMI, "libelle": "Léa"}).json()["id"]
    reponse = client.put(f"/api/v1/amis/{identifiant}", json={"notes": True})
    assert reponse.status_code == 200
    assert reponse.json()["notes"] is True
    assert client.get("/api/v1/amis").json()[0]["notes"] is True
    assert client.get("/api/v1/amis").json()[0]["url"] == "https://ami.local:8765"
