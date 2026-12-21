"""Chiffrement au repos des identifiants PRONOTE.

La veille de fond doit pouvoir se reconnecter après un redémarrage du serveur.
Le mot de passe est donc conservé chiffré (Fernet) avec une clé locale
data/secret.key, lisible uniquement par le compte qui fait tourner Moyeo.
"""
from __future__ import annotations

import os

from . import config

_fernet = None


def _cle() -> bytes:
    chemin = config.SECRET
    if chemin.exists():
        return chemin.read_bytes()
    config.DONNEES.mkdir(parents=True, exist_ok=True)
    cle = __import__("base64").urlsafe_b64encode(os.urandom(32))
    chemin.write_bytes(cle)
    try:
        chemin.chmod(0o600)
    except OSError:
        pass
    return cle


def _outil():
    global _fernet
    if _fernet is None:
        from cryptography.fernet import Fernet

        _fernet = Fernet(_cle())
    return _fernet


def chiffrer(texte: str) -> str:
    return _outil().encrypt(texte.encode()).decode()


def dechiffrer(jeton: str) -> str:
    return _outil().decrypt(jeton.encode()).decode()
