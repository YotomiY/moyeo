"""Notifications Web Push (VAPID) vers l'iPhone ou tout autre appareil.

Les clés VAPID sont générées une fois et conservées dans data/vapid.pem.
Les abonnements sont stockés en SQLite : un par appareil installé.
"""
from __future__ import annotations

import base64
import json
import threading
from typing import Any

from . import config, store

_verrou = threading.Lock()
_cles_cache: tuple[str, str] | None = None


def _b64(donnees: bytes) -> str:
    return base64.urlsafe_b64encode(donnees).rstrip(b"=").decode()


def _generer() -> tuple[str, str]:
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import ec

    chemin = config.VAPID
    if chemin.exists():
        privee = serialization.load_pem_private_key(chemin.read_bytes(), password=None)
    else:
        privee = ec.generate_private_key(ec.SECP256R1())
        config.DONNEES.mkdir(parents=True, exist_ok=True)
        chemin.write_bytes(
            privee.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.PKCS8,
                encryption_algorithm=serialization.NoEncryption(),
            )
        )
        try:
            chemin.chmod(0o600)
        except OSError:
            pass

    publique = privee.public_key().public_bytes(
        encoding=serialization.Encoding.X962,
        format=serialization.PublicFormat.UncompressedPoint,
    )
    return chemin.read_text(), _b64(publique)


def _cles() -> tuple[str, str]:
    """Retourne (clé privée PEM, clé publique base64url), lues une seule fois."""
    global _cles_cache
    with _verrou:
        if _cles_cache is None:
            _cles_cache = _generer()
        return _cles_cache


def cle_publique() -> str:
    return _cles()[1]


def enregistrer(compte: str, abonnement: dict[str, Any], appareil: str = "") -> int:
    endpoint = abonnement.get("endpoint")
    if not endpoint:
        raise ValueError("Abonnement sans endpoint")
    with _verrou, store.connexion() as con:
        con.execute(
            "INSERT INTO abonnements (endpoint, compte, donnees, appareil, cree) "
            "VALUES (?, ?, ?, ?, datetime('now')) "
            "ON CONFLICT(endpoint) DO UPDATE SET compte=excluded.compte, "
            "donnees=excluded.donnees, appareil=excluded.appareil",
            (endpoint, compte, json.dumps(abonnement, ensure_ascii=False), appareil[:120]),
        )
        total = con.execute(
            "SELECT COUNT(*) FROM abonnements WHERE compte = ?", (compte,)
        ).fetchone()[0]
    return int(total)


def supprimer(compte: str, endpoint: str) -> int:
    with _verrou, store.connexion() as con:
        con.execute(
            "DELETE FROM abonnements WHERE endpoint = ? AND compte = ?", (endpoint, compte)
        )
        return int(
            con.execute(
                "SELECT COUNT(*) FROM abonnements WHERE compte = ?", (compte,)
            ).fetchone()[0]
        )


def compter(compte: str | None = None) -> int:
    with store.connexion() as con:
        if compte is None:
            return int(con.execute("SELECT COUNT(*) FROM abonnements").fetchone()[0])
        return int(
            con.execute(
                "SELECT COUNT(*) FROM abonnements WHERE compte = ?", (compte,)
            ).fetchone()[0]
        )


def _abonnements(compte: str) -> list[tuple[str, dict[str, Any]]]:
    with store.connexion() as con:
        lignes = con.execute(
            "SELECT endpoint, donnees FROM abonnements WHERE compte = ?", (compte,)
        ).fetchall()
    resultat = []
    for ligne in lignes:
        try:
            resultat.append((ligne["endpoint"], json.loads(ligne["donnees"])))
        except json.JSONDecodeError:
            continue
    return resultat


def envoyer(compte: str, titre: str, corps: str, url: str = "/", tag: str = "moyeo") -> int:
    """Envoie aux appareils abonnés de ce compte. Retourne le nombre d'envois réussis."""
    from pywebpush import WebPushException, webpush

    abonnes = _abonnements(compte)
    if not abonnes:
        return 0

    _cles()
    charge = json.dumps({"titre": titre, "corps": corps, "url": url, "tag": tag}, ensure_ascii=False)
    envoyes = 0
    expires: list[str] = []

    for endpoint, abonnement in abonnes:
        try:
            webpush(
                subscription_info=abonnement,
                data=charge,
                vapid_private_key=str(config.VAPID),
                vapid_claims={"sub": config.VAPID_SUJET},
                timeout=10,
            )
            envoyes += 1
        except WebPushException as erreur:
            code = getattr(getattr(erreur, "response", None), "status_code", None)
            if code in {404, 410}:
                expires.append(endpoint)
        except Exception:
            continue

    for endpoint in expires:
        supprimer(compte, endpoint)
    return envoyes
