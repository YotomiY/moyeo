from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

import moyeo.admin as admin
import moyeo.config as config
import moyeo.store as store
from moyeo.server import create_app

MOT_DE_PASSE = "motdepasse-test"


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "admin.sqlite3")
    monkeypatch.setattr(config, "ADMIN_FICHIER", tmp_path / "admin.key")
    monkeypatch.setattr(admin, "_mot_de_passe", MOT_DE_PASSE)
    monkeypatch.setattr(admin, "_sessions", {})
    store.init()
    store.ecrire_compte(
        "https://lycee.fr/pronote/eleve.html", "lea", "secret", eleve="Léa Martin"
    )
    store.ecrire_compte(
        "https://autre.fr/pronote/eleve.html", "tom", "secret", eleve="Tom Durand"
    )
    with TestClient(create_app()) as test_client:
        yield test_client


def test_comptes_proteges(client):
    assert client.get("/api/v1/admin/comptes").status_code == 401
    assert client.delete("/api/v1/admin/comptes/abc").status_code == 401


def test_mot_de_passe_refuse(client):
    reponse = client.post("/api/v1/admin/session", json={"motdepasse": "faux"})
    assert reponse.status_code == 401
    assert client.get("/api/v1/admin/session").json()["connecte"] is False


def test_connexion_et_liste(client):
    assert client.post("/api/v1/admin/session", json={"motdepasse": MOT_DE_PASSE}).status_code == 200
    assert client.get("/api/v1/admin/session").json()["connecte"] is True

    donnees = client.get("/api/v1/admin/comptes").json()
    assert donnees["total"] == 2
    noms = {compte["eleve"] for compte in donnees["comptes"]}
    assert noms == {"Léa Martin", "Tom Durand"}
    assert all(compte["hote"] for compte in donnees["comptes"])


def test_suppression_compte(client):
    client.post("/api/v1/admin/session", json={"motdepasse": MOT_DE_PASSE})
    identifiant = client.get("/api/v1/admin/comptes").json()["comptes"][0]["id"]
    assert client.delete(f"/api/v1/admin/comptes/{identifiant}").status_code == 204
    assert client.get("/api/v1/admin/comptes").json()["total"] == 1
    assert client.delete(f"/api/v1/admin/comptes/{identifiant}").status_code == 404


def test_deconnexion(client):
    client.post("/api/v1/admin/session", json={"motdepasse": MOT_DE_PASSE})
    assert client.delete("/api/v1/admin/session").status_code == 204
    assert client.get("/api/v1/admin/session").json()["connecte"] is False
    assert client.get("/api/v1/admin/comptes").status_code == 401


def test_mot_de_passe_genere_au_besoin(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "ADMIN_FICHIER", tmp_path / "admin.key")
    monkeypatch.setattr(admin, "_mot_de_passe", None)
    monkeypatch.delenv("MOYEO_ADMIN_MOTDEPASSE", raising=False)
    valeur = admin.mot_de_passe()
    assert len(valeur) >= 10
    assert (tmp_path / "admin.key").read_text(encoding="utf-8").strip() == valeur
    assert admin.mot_de_passe() == valeur
