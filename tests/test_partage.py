from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.veille as veille
from moyeo.server import create_app

IDENTIFIANTS = {"url": "https://exemple.fr/pronote/eleve.html", "identifiant": "eleve", "mdp": "secret"}

LECONS = [
    {
        "matiere": "Maths",
        "debut": "2026-12-10T09:00",
        "fin": "2026-12-10T10:00",
        "salle": "A04",
        "prof": "M. Petit",
        "classe": "2nde B",
        "annule": False,
        "controle": True,
        "absent": False,
    },
    {
        "matiere": "Histoire",
        "debut": "2026-12-10T14:00",
        "fin": "2026-12-10T15:00",
        "salle": "C21",
        "prof": "",
        "classe": "2nde B",
        "annule": True,
        "controle": False,
        "absent": True,
    },
]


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
                    "commentaire": "Très bien",
                }
            ],
        },
    )
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])
    monkeypatch.setattr(
        pronote,
        "notes_compte",
        lambda client: {
            "periode": None,
            "notes": [
                {"matiere": "Maths", "note": 15.0, "sur": 20.0, "coef": 1.0, "date": "2026-11-02"},
                {"matiere": "Anglais", "note": 12.0, "sur": 20.0, "coef": 1.0, "date": "2026-11-03"},
            ],
        },
    )
    monkeypatch.setattr(veille, "client_compte", lambda compte: FauxClient())
    monkeypatch.setattr(pronote, "cours_partage", lambda client, debut, fin: LECONS)

    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client: TestClient) -> None:
    assert client.post("/api/v1/session", json=IDENTIFIANTS).status_code == 200


def test_partages_sans_session(client):
    assert client.get("/api/v1/partages").status_code == 401
    assert client.post("/api/v1/partages", json={"libelle": "x", "jours": 7}).status_code == 401


def test_creation_puis_lecture_publique(client):
    connecter(client)
    cree = client.post("/api/v1/partages", json={"libelle": "Léa", "jours": 7})
    assert cree.status_code == 201
    corps = cree.json()
    assert corps["libelle"] == "Léa"
    assert corps["revoque"] is False
    jeton = corps["jeton"]
    assert len(jeton) >= 32
    code = corps["code"]
    assert len(code) == 6 and code.isdigit()

    liste = client.get("/api/v1/partages").json()
    assert len(liste) == 1
    assert "jeton" not in liste[0]
    assert liste[0]["code"] == code

    client.cookies.clear()
    public = client.get(f"/api/v1/partage/{jeton}", params={"debut": "2026-12-07", "fin": "2026-12-20"})
    assert public.status_code == 200
    par_code = client.get(
        f"/api/v1/partage/code/{code}", params={"debut": "2026-12-07", "fin": "2026-12-20"}
    )
    assert par_code.status_code == 200
    assert par_code.json() == public.json()
    donnees = public.json()
    assert donnees["libelle"] == "Léa"
    assert len(donnees["cours"]) == 2
    premier = donnees["cours"][0]
    assert premier["matiere"] == "Maths"
    assert premier["salle"] == "A04"
    assert premier["prof"] == "M. Petit"
    assert premier["classe"] == "2nde B"
    assert premier["controle"] is True
    assert donnees["cours"][1]["annule"] is True
    assert donnees["cours"][1]["absent"] is True


def test_aucun_champ_de_note(client):
    connecter(client)
    cree = client.post("/api/v1/partages", json={"libelle": "", "jours": 1}).json()
    client.cookies.clear()
    corps = client.get(f"/api/v1/partage/code/{cree['code']}").json()
    assert corps["moyennes"] == []
    for cours in corps["cours"]:
        assert set(cours) == {
            "matiere",
            "debut",
            "fin",
            "salle",
            "prof",
            "classe",
            "annule",
            "controle",
            "absent",
        }
        for interdit in ("note", "moyenne", "commentaire", "coef", "sur", "devoir"):
            assert interdit not in cours


def test_partage_avec_notes(client):
    connecter(client)
    cree = client.post("/api/v1/partages", json={"libelle": "Léa", "jours": 7, "notes": True}).json()
    assert cree["notes"] is True
    client.cookies.clear()
    corps = client.get(f"/api/v1/partage/code/{cree['code']}").json()
    assert [m["matiere"] for m in corps["moyennes"]] == ["Anglais", "Maths"]
    assert corps["moyennes"][1]["moyenne"] == 15.0
    assert "commentaire" not in str(corps["moyennes"])


def test_jeton_inconnu(client):
    assert client.get("/api/v1/partage/inconnu").status_code == 404
    assert client.get("/api/v1/partage/code/000000").status_code == 404
    assert client.get("/api/v1/partage/code/abc").status_code == 404


def test_revocation(client):
    connecter(client)
    cree = client.post("/api/v1/partages", json={"libelle": "Léa", "jours": 7}).json()
    assert client.delete(f"/api/v1/partages/{cree['id']}").status_code == 204
    client.cookies.clear()
    assert client.get(f"/api/v1/partage/{cree['jeton']}").status_code == 404
    assert client.get(f"/api/v1/partage/code/{cree['code']}").status_code == 404
    assert client.delete(f"/api/v1/partages/{cree['id']}").status_code == 401


def test_partage_reciproque_avec_un_seul_code(client, monkeypatch):
    def ouvrir_par_identifiant(url, identifiant, mot_de_passe):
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

    monkeypatch.setattr(pronote, "ouvrir", ouvrir_par_identifiant)
    autre = TestClient(client.app)
    assert client.post("/api/v1/session", json={**IDENTIFIANTS, "identifiant": "alice"}).status_code == 200
    assert autre.post("/api/v1/session", json={**IDENTIFIANTS, "identifiant": "bob"}).status_code == 200

    code = client.post("/api/v1/partages", json={"libelle": "", "jours": 7}).json()["code"]
    assert autre.post("/api/v1/amis", json={"code": code}).status_code == 201

    assert [ami["libelle"] for ami in autre.get("/api/v1/amis").json()] == ["alice"]
    assert [ami["libelle"] for ami in client.get("/api/v1/amis").json()] == ["bob"]


def test_expiration(client):
    connecter(client)
    cree = client.post("/api/v1/partages", json={"libelle": "", "jours": 1}).json()
    from moyeo import store

    with store._verrou, store._connexion() as con:
        con.execute("UPDATE partages SET expire = ?", ("2000-01-01T00:00:00+00:00",))
    client.cookies.clear()
    assert client.get(f"/api/v1/partage/{cree['jeton']}").status_code == 404
    assert client.get(f"/api/v1/partage/code/{cree['code']}").status_code == 404
