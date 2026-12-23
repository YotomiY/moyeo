"""Pièces jointes, congés, cantine et informations, lus par le vrai pronotepy
dans le faux PRONOTE qui sert aussi à l'application iOS."""
from __future__ import annotations

import datetime as dt
import sys
from pathlib import Path

import pronotepy
import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.pronote as pronote
import moyeo.veille as veille
from moyeo.server import create_app

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "ios"))
import pronote_factice  # noqa: E402


@pytest.fixture(scope="module")
def adresse():
    _, serveur = pronote_factice.lancer()
    yield f"http://127.0.0.1:{serveur.server_port}/pronote/eleve.html"
    serveur.shutdown()


@pytest.fixture()
def client(adresse, tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    monkeypatch.setattr(config, "SECRET", tmp_path / "secret.key")
    monkeypatch.setattr(pronote, "_sessions", {})
    vrai = pronotepy.Client
    monkeypatch.setattr(
        pronotepy, "Client", lambda url, username="", password="": vrai(adresse, username, password)
    )
    veille.oublier()
    with TestClient(create_app()) as test_client:
        reponse = test_client.post(
            "/api/v1/session",
            json={"url": "https://lycee.fr/pronote/eleve.html", "identifiant": "lea", "mdp": "secret"},
        )
        assert reponse.status_code == 200, reponse.text
        yield test_client
    veille.oublier()


def test_piece_jointe(client):
    fin = dt.date.today() + dt.timedelta(days=10)
    devoirs = client.get(f"/api/v1/devoirs?debut={dt.date.today()}&fin={fin}").json()
    fichiers = [f for d in devoirs for f in d["fichiers"]]
    deposes = [f for f in fichiers if f["telechargement"]]
    assert deposes and len(fichiers) > len(deposes), "les liens externes ne passent pas par le serveur"
    reponse = client.get(deposes[0]["telechargement"])
    assert reponse.status_code == 200
    assert reponse.content.startswith(b"%PDF")
    assert reponse.headers["content-type"] == "application/pdf"
    adresse, _, requete = deposes[0]["telechargement"].partition("devoir=")
    assert client.get(f"{adresse}devoir={'0' * 16}{requete[16:]}").status_code == 404
    client.cookies.clear()
    assert client.get(deposes[0]["telechargement"]).status_code == 401


def test_conges(client):
    debut = dt.date.today() + dt.timedelta(days=30)
    assert client.get("/api/v1/conges").json() == [
        {"nom": "Vacances d'essai", "debut": str(debut), "fin": str(debut + dt.timedelta(days=14))}
    ]


def test_menus_de_la_semaine(client):
    aujourdhui = dt.date.today()
    lundi = aujourdhui - dt.timedelta(days=aujourdhui.weekday())
    repas = client.get(f"/api/v1/menus?jour={aujourdhui}").json()
    assert repas
    assert all(str(lundi) <= r["date"] < str(lundi + dt.timedelta(days=7)) for r in repas)
    assert ["Poulet rôti", "Omelette"] in repas[0]["plats"]


def test_informations(client):
    info = client.get("/api/v1/informations").json()[0]
    assert info["titre"] == "Journée portes ouvertes"
    assert info["lue"] is False
    texte = client.get("/api/v1/informations/texte", params={"id": info["id"]}).json()["texte"]
    assert texte.startswith("Les portes ouvrent à 9 h.")
    assert "<" not in texte


def test_agenda_exporte(client):
    debut = dt.date.today()
    reponse = client.get(f"/api/v1/cours.ics?debut={debut}&fin={debut + dt.timedelta(days=7)}")
    assert reponse.headers["content-type"].startswith("text/calendar")
    assert reponse.text.count("BEGIN:VEVENT") == reponse.text.count("END:VEVENT") > 0
