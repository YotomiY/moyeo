from __future__ import annotations

import pytest

import moyeo.config as config
import moyeo.push as push
import moyeo.store as store

COMPTE = "compte-push"
AUTRE = "compte-autre"


@pytest.fixture(autouse=True)
def base(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "push.sqlite3")
    monkeypatch.setattr(config, "VAPID", tmp_path / "vapid.pem")
    store.init()
    push._verrou = __import__("threading").Lock()


def abonnement(endpoint="https://push.example/1"):
    return {"endpoint": endpoint, "keys": {"p256dh": "abc", "auth": "def"}}


def test_cle_publique_stable():
    premiere = push.cle_publique()
    seconde = push.cle_publique()
    assert premiere == seconde
    assert len(premiere) > 80
    assert "=" not in premiere


def test_enregistrement_compte_les_abonnes():
    assert push.enregistrer(COMPTE, abonnement()) == 1
    assert push.enregistrer(COMPTE, abonnement("https://push.example/2")) == 2
    assert push.compter(COMPTE) == 2
    assert push.compter() == 2


def test_enregistrement_idempotent():
    push.enregistrer(COMPTE, abonnement())
    push.enregistrer(COMPTE, abonnement())
    assert push.compter(COMPTE) == 1


def test_suppression():
    push.enregistrer(COMPTE, abonnement())
    assert push.supprimer(COMPTE, "https://push.example/1") == 0
    assert push.compter(COMPTE) == 0


def test_abonnement_sans_endpoint_refuse():
    with pytest.raises(ValueError):
        push.enregistrer(COMPTE, {"keys": {}})


def test_envoi_sans_abonne():
    assert push.envoyer(COMPTE, "t", "c") == 0


def test_envoi_appelle_webpush(monkeypatch):
    push.enregistrer(COMPTE, abonnement())
    appels = []

    def faux_webpush(**kwargs):
        appels.append(kwargs)

    monkeypatch.setattr("pywebpush.webpush", faux_webpush)
    assert push.envoyer(COMPTE, "Nouvelle note", "Maths : 15/20") == 1
    assert len(appels) == 1
    assert "Maths" in appels[0]["data"]
    assert appels[0]["subscription_info"]["endpoint"] == "https://push.example/1"


def test_abonnement_expire_supprime(monkeypatch):
    from pywebpush import WebPushException

    push.enregistrer(COMPTE, abonnement())

    class Reponse:
        status_code = 410

    def faux_webpush(**kwargs):
        raise WebPushException("expiré", response=Reponse())

    monkeypatch.setattr("pywebpush.webpush", faux_webpush)
    assert push.envoyer(COMPTE, "t", "c") == 0
    assert push.compter(COMPTE) == 0


def test_envoi_isole_par_compte(monkeypatch):
    push.enregistrer(COMPTE, abonnement())
    push.enregistrer(AUTRE, abonnement("https://push.example/2"))
    appels = []
    monkeypatch.setattr("pywebpush.webpush", lambda **kwargs: appels.append(kwargs))
    assert push.envoyer(COMPTE, "t", "c") == 1
    assert len(appels) == 1
    assert appels[0]["subscription_info"]["endpoint"] == "https://push.example/1"
