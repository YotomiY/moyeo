from __future__ import annotations

import httpx
import pytest
from fastapi.testclient import TestClient

import moyeo.config as config
import moyeo.orientation as orientation
from moyeo.server import create_app

ENREGISTREMENT = {
    "lib_for_voe_ins": "Licence - Droit",
    "g_ea_lib_vx": "Université Paris 1 Panthéon-Sorbonne",
    "ville_etab": "Paris",
    "taux_acces_ens": 32.0,
    "pct_b": 41.0,
    "pct_tb": 18.0,
    "session": "2025",
}


@pytest.fixture(autouse=True)
def cache_vide():
    orientation.vider()
    yield
    orientation.vider()


def test_normalise_et_met_en_cache(monkeypatch):
    appels = []

    def faux(params):
        appels.append(params)
        return {"results": [ENREGISTREMENT, "invalide"]}

    monkeypatch.setattr(orientation, "_appeler", faux)

    premier = orientation.chercher("droit", 5)
    second = orientation.chercher("droit", 5)

    assert premier == second
    assert len(appels) == 1
    assert premier == [
        {
            "formation": "Licence - Droit",
            "etablissement": "Université Paris 1 Panthéon-Sorbonne",
            "ville": "Paris",
            "taux_acces": 32.0,
            "mention_bien": 41.0,
            "mention_tres_bien": 18.0,
            "session": "2025",
        }
    ]
    assert appels[0]["where"] == 'search(*,"droit")'


def test_requete_trop_courte_ne_sort_pas(monkeypatch):
    monkeypatch.setattr(orientation, "_appeler", lambda params: pytest.fail("appel inutile"))
    assert orientation.chercher("a") == []


def test_source_indisponible(monkeypatch):
    def echoue(params):
        raise httpx.ConnectError("hors ligne")

    monkeypatch.setattr(orientation, "_appeler", echoue)
    with pytest.raises(orientation.SourceIndisponible):
        orientation.chercher("droit")


@pytest.fixture()
def client(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "test.sqlite3")
    with TestClient(create_app()) as test_client:
        yield test_client


def test_route_orientation(client, monkeypatch):
    monkeypatch.setattr(
        orientation,
        "chercher",
        lambda requete, limite=15: [orientation.normaliser(ENREGISTREMENT)],
    )
    reponse = client.get("/api/v1/orientation", params={"q": "droit"})
    assert reponse.status_code == 200
    corps = reponse.json()
    assert corps["requete"] == "droit"
    assert corps["resultats"][0]["formation"] == "Licence - Droit"


def test_route_orientation_indisponible(client, monkeypatch):
    def echoue(requete, limite=15):
        raise orientation.SourceIndisponible("Le service Parcoursup ne répond pas")

    monkeypatch.setattr(orientation, "chercher", echoue)
    reponse = client.get("/api/v1/orientation", params={"q": "droit"})
    assert reponse.status_code == 502
    assert "Parcoursup" in reponse.json()["detail"]


def test_route_orientation_requete_invalide(client):
    assert client.get("/api/v1/orientation", params={"q": "a"}).status_code == 422
