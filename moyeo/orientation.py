"""Recherche dans le jeu de données Parcoursup (API Opendatasoft).

Le domaine historique `data.enseignementsuperieur.gouv.fr` ne résout plus :
l'API officielle est servie par `data.enseignementsup-recherche.gouv.fr`.
La requête passe par le serveur (pas de CORS, pas de CSP à élargir) et le
résultat est mis en cache quelques minutes pour épargner l'API publique.
"""
from __future__ import annotations

import threading
import time
from typing import Any

import httpx

BASE = (
    "https://data.enseignementsup-recherche.gouv.fr/api/explore/v2.1"
    "/catalog/datasets/fr-esr-parcoursup/records"
)
DUREE_CACHE = 600
TAILLE_CACHE = 64
DELAI = 12.0

_cache: dict[str, tuple[float, list[dict[str, Any]]]] = {}
_verrou = threading.Lock()


class SourceIndisponible(RuntimeError):
    """L'API Parcoursup n'a pas répondu correctement."""


def _nombre(valeur: Any) -> float | None:
    try:
        return float(valeur)
    except (TypeError, ValueError):
        return None


def normaliser(enregistrement: dict[str, Any]) -> dict[str, Any]:
    return {
        "formation": str(enregistrement.get("lib_for_voe_ins") or ""),
        "etablissement": str(enregistrement.get("g_ea_lib_vx") or ""),
        "ville": str(enregistrement.get("ville_etab") or ""),
        "taux_acces": _nombre(enregistrement.get("taux_acces_ens")),
        "mention_bien": _nombre(enregistrement.get("pct_b")),
        "mention_tres_bien": _nombre(enregistrement.get("pct_tb")),
        "session": str(enregistrement.get("session") or ""),
    }


def _appeler(params: dict[str, Any]) -> dict[str, Any]:
    with httpx.Client(timeout=DELAI, follow_redirects=True) as http:
        reponse = http.get(BASE, params=params)
        reponse.raise_for_status()
        return reponse.json()


def _echapper(requete: str) -> str:
    return requete.replace("\\", " ").replace('"', " ").strip()


def chercher(requete: str, limite: int = 15) -> list[dict[str, Any]]:
    terme = _echapper(requete)
    if len(terme) < 2:
        return []
    cle = f"{terme.lower()}|{limite}"
    maintenant = time.monotonic()
    with _verrou:
        entree = _cache.get(cle)
        if entree and maintenant - entree[0] < DUREE_CACHE:
            return entree[1]

    try:
        donnees = _appeler(
            {
                "limit": limite,
                "where": f'search(*,"{terme}")',
                "select": (
                    "lib_for_voe_ins,g_ea_lib_vx,ville_etab,"
                    "taux_acces_ens,pct_b,pct_tb,session"
                ),
            }
        )
    except (httpx.HTTPError, ValueError) as erreur:
        raise SourceIndisponible("Le service Parcoursup ne répond pas") from erreur

    resultats = [normaliser(x) for x in donnees.get("results") or [] if isinstance(x, dict)]
    with _verrou:
        if len(_cache) >= TAILLE_CACHE:
            _cache.pop(next(iter(_cache)))
        _cache[cle] = (maintenant, resultats)
    return resultats


def vider() -> None:
    with _verrou:
        _cache.clear()
