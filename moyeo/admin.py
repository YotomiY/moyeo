"""Accès au panneau d'administration : un mot de passe, une session en mémoire.

Le mot de passe vient de la variable d'environnement
`MOYEO_ADMIN_MOTDEPASSE`, sinon du fichier `data/admin.key`, sinon il est
généré au premier démarrage et écrit dans ce fichier (droits 600).
"""
from __future__ import annotations

import hmac
import os
import secrets
import threading
import time

from . import config

DUREE = 2 * 3600

_verrou = threading.Lock()
_sessions: dict[str, float] = {}
_mot_de_passe: str | None = None


def _lire_fichier() -> str:
    try:
        return config.ADMIN_FICHIER.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def mot_de_passe() -> str:
    """Mot de passe courant, créé au besoin."""
    global _mot_de_passe
    with _verrou:
        if _mot_de_passe:
            return _mot_de_passe
        valeur = (os.environ.get("MOYEO_ADMIN_MOTDEPASSE") or "").strip()
        if not valeur:
            valeur = _lire_fichier()
        if not valeur:
            valeur = secrets.token_urlsafe(9)
            config.ADMIN_FICHIER.parent.mkdir(parents=True, exist_ok=True)
            config.ADMIN_FICHIER.write_text(valeur + "\n", encoding="utf-8")
            try:
                config.ADMIN_FICHIER.chmod(0o600)
            except OSError:
                pass
        _mot_de_passe = valeur
        return valeur


def verifier(candidat: str) -> bool:
    return hmac.compare_digest(str(candidat or "").encode(), mot_de_passe().encode())


def ouvrir() -> str:
    jeton = secrets.token_urlsafe(32)
    maintenant = time.time()
    with _verrou:
        for cle, fin in list(_sessions.items()):
            if fin <= maintenant:
                _sessions.pop(cle, None)
        _sessions[jeton] = maintenant + DUREE
    return jeton


def valide(jeton: str | None) -> bool:
    if not jeton:
        return False
    with _verrou:
        fin = _sessions.get(jeton)
        if fin is None:
            return False
        if fin <= time.time():
            _sessions.pop(jeton, None)
            return False
        return True


def fermer(jeton: str | None) -> None:
    if not jeton:
        return
    with _verrou:
        _sessions.pop(jeton, None)
