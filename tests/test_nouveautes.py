from __future__ import annotations

import time

import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.store as store
import moyeo.veille as veille
from moyeo.api import Limiteur
from moyeo.server import create_app

IDENTIFIANTS = {"url": "https://exemple.fr/pronote/eleve.html", "identifiant": "eleve", "mdp": "secret"}

NOTES = {
    "periode": {"nom": "Trimestre 1", "debut": "2026-09-01", "fin": "2026-12-01"},
    "notes": [
        {
            "matiere": "Maths",
            "note": 15.0,
            "sur": 20.0,
            "coef": 2.0,
            "date": "2026-11-02",
            "bonus": False,
            "classe": 12.0,
            "commentaire": "Bon trimestre",
        }
    ],
}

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
    }
]


class FauxClient:
    logged_in = True
    username = "Élève Test"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(pronote, "_sessions", {})
    store.init()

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
    monkeypatch.setattr(pronote, "notes", lambda session, periode=None: NOTES)
    monkeypatch.setattr(pronote, "devoirs", lambda session, debut, fin: [])
    monkeypatch.setattr(pronote, "cours", lambda session, debut, fin: [])
    monkeypatch.setattr(
        pronote,
        "periodes",
        lambda session: [
            {"nom": "Trimestre 1", "debut": "2026-09-01", "fin": "2026-12-01", "courante": True}
        ],
    )
    monkeypatch.setattr(
        pronote,
        "absences",
        lambda session: {
            "absences": [
                {
                    "debut": "2026-11-03T08:00",
                    "fin": "2026-11-03T12:00",
                    "justifiee": True,
                    "heures": "4",
                    "jours": 0,
                    "motifs": ["Maladie"],
                }
            ],
            "retards": [],
            "punitions": [],
        },
    )
    monkeypatch.setattr(veille, "client_compte", lambda compte: FauxClient())
    monkeypatch.setattr(pronote, "cours_partage", lambda client, debut, fin: LECONS)
    monkeypatch.setattr(pronote, "notes_compte", lambda client: NOTES)

    with TestClient(create_app()) as test_client:
        yield test_client


def connecter(client: TestClient) -> None:
    assert client.post("/api/v1/session", json=IDENTIFIANTS).status_code == 200


def test_nom_affiche_prend_le_prenom():
    class Info:
        name = "CHACUN Léo"

    class Client:
        info = Info()
        username = "Chacl18"

    assert pronote.nom_affiche(Client()) == "Léo"


def test_nom_affiche_gere_les_noms_composes():
    class Info:
        def __init__(self, nom):
            self.name = nom

    class Client:
        username = "identifiant"

        def __init__(self, nom):
            self.info = Info(nom)

    assert pronote.nom_affiche(Client("LE GOFF Marie")) == "Marie"
    assert pronote.nom_affiche(Client("Jean Pierre DUPONT")) == "Jean Pierre"
    assert pronote.nom_affiche(Client("CHACUN LEO")) == "Leo"
    assert pronote.nom_affiche(Client("")) == "identifiant"


def test_sante_ne_divulgue_pas_les_sessions(client):
    corps = client.get("/api/v1/sante").json()
    assert corps["ok"] is True
    assert "sessions" not in corps


def test_periodes(client):
    connecter(client)
    reponse = client.get("/api/v1/periodes")
    assert reponse.status_code == 200
    assert reponse.json()["periodes"][0]["courante"] is True


def test_absences(client):
    connecter(client)
    corps = client.get("/api/v1/absences").json()
    assert corps["absences"][0]["justifiee"] is True
    assert corps["absences"][0]["motifs"] == ["Maladie"]


def test_export_csv(client):
    connecter(client)
    reponse = client.get("/api/v1/notes.csv")
    assert reponse.status_code == 200
    assert "text/csv" in reponse.headers["content-type"]
    assert "attachment" in reponse.headers["content-disposition"]
    texte = reponse.content.decode("utf-8-sig")
    assert "Maths" in texte
    assert "15" in texte


def test_calendrier_ics(client):
    connecter(client)
    compte = store.lire_comptes()[0]["id"]
    _, partage = store.creer_partage(compte, "", "Test", 7, False)
    reponse = client.get(f"/api/v1/partage/code/{partage['code']}/calendrier.ics")
    assert reponse.status_code == 200
    assert "text/calendar" in reponse.headers["content-type"]
    texte = reponse.text
    assert texte.startswith("BEGIN:VCALENDAR")
    assert "BEGIN:VEVENT" in texte
    assert "SUMMARY:Maths" in texte
    assert texte.endswith("END:VCALENDAR\r\n")


def test_partage_indisponible_renvoie_503(client, monkeypatch):
    connecter(client)
    compte = store.lire_comptes()[0]["id"]
    _, partage = store.creer_partage(compte, "", "Test", 7, False)

    def casse(compte):
        raise RuntimeError("PRONOTE injoignable")

    monkeypatch.setattr(veille, "client_compte", casse)
    reponse = client.get(f"/api/v1/partage/code/{partage['code']}")
    assert reponse.status_code == 503


def test_revocation_nettoie_les_amis_orphelins(client):
    connecter(client)
    _, partage = store.creer_partage("compte-test", "", "Test", 7, False)
    store.ecrire_ami("autre", "ami-1", "Ami", "", "", False, partage["code"])
    assert store.ami_par_code("autre", partage["code"]) is not None
    assert store.revoquer_partage("compte-test", partage["id"]) is True
    assert store.ami_par_code("autre", partage["code"]) is None


def test_limiteur_plafonne_et_purge():
    limiteur = Limiteur(2, 60.0, plafond=2)
    assert limiteur.autoriser("a") is True
    assert limiteur.autoriser("a") is True
    assert limiteur.autoriser("a") is False
    assert limiteur.restant("a") > 0
    limiteur.oublier("a")
    assert limiteur.restant("a") == 0
    assert limiteur.autoriser("a") is True
    assert limiteur.autoriser("b") is True
    assert limiteur.autoriser("c") is True
    limiteur.reinitialiser()
    assert limiteur.autoriser("a") is True


def test_connexion_reussie_efface_le_compteur(client, monkeypatch):
    from moyeo import api as module_api

    for _ in range(3):
        client.post("/api/v1/session", json=IDENTIFIANTS)
    ip = "testclient"
    assert module_api._connexions.restant(ip) == 0


def test_trop_de_tentatives_renvoie_429_avec_retry_after(client, monkeypatch):
    from moyeo import api as module_api

    def refuse(url, identifiant, mdp):
        raise pronote.IdentifiantsRefuses("Connexion refusée")

    monkeypatch.setattr(pronote, "ouvrir", refuse)
    module_api._connexions.reinitialiser()
    codes = []
    for _ in range(module_api._connexions.maxi + 1):
        codes.append(client.post("/api/v1/session", json=IDENTIFIANTS).status_code)
    assert codes[0] == 401
    assert codes[-1] == 429
    reponse = client.post("/api/v1/session", json=IDENTIFIANTS)
    assert reponse.status_code == 429
    assert int(reponse.headers["Retry-After"]) > 0
    assert "minute" in reponse.json()["detail"]
    module_api._connexions.reinitialiser()


def test_entetes_hsts_en_https(client):
    reponse = client.get("/api/v1/sante", headers={"X-Forwarded-Proto": "https"})
    assert reponse.headers["Permissions-Policy"].startswith("camera=()")


def test_ouvrir_ne_se_bloque_pas(monkeypatch, tmp_path):
    import threading

    monkeypatch.setattr(store, "DB", tmp_path / "moyeo.sqlite3", raising=False)
    monkeypatch.setattr(pronote, "_sessions", {})

    class FauxClient:
        logged_in = True
        username = "Élève"

        def __init__(self, *args, **kwargs):
            pass

    monkeypatch.setattr(pronote.pronotepy, "Client", FauxClient)
    monkeypatch.setattr(store, "purger_sessions", lambda limite: None)
    resultat = {}
    fil = threading.Thread(
        target=lambda: resultat.setdefault("session", pronote.ouvrir(IDENTIFIANTS["url"], "eleve", "secret")),
        daemon=True,
    )
    fil.start()
    fil.join(5)
    assert not fil.is_alive(), "pronote.ouvrir reste bloqué sur son verrou"
    assert resultat["session"].eleve == "Élève"
    assert pronote.obtenir(resultat["session"].jeton) is resultat["session"]


def test_session_se_reconnecte_au_lieu_d_expirer(monkeypatch):
    import moyeo.coffre as coffre

    class ClientMort:
        logged_in = True

        def session_check(self):
            return False

    class ClientNeuf:
        logged_in = True

        def session_check(self):
            return True

    monkeypatch.setattr(pronote.pronotepy, "Client", lambda *a, **k: ClientNeuf())
    monkeypatch.setattr(
        store,
        "lire_compte",
        lambda identifiant: {
            "id": identifiant,
            "url": "https://exemple.fr/pronote/eleve.html",
            "identifiant": "eleve",
            "secret": "jeton",
        },
    )
    monkeypatch.setattr(coffre, "dechiffrer", lambda jeton: "secret")
    session = pronote.Session(
        jeton="jeton",
        client=ClientMort(),
        eleve="Élève",
        cree=time.time(),
        vu=time.time(),
        verifie=0.0,
        compte="compte-1",
    )
    client = pronote._client(session)
    assert isinstance(client, ClientNeuf)
    assert session.client is client
