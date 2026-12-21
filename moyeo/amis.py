"""Récupération des emplois du temps des amis.

Chaque ami expose un lien de partage sur sa propre instance. On interroge ce
lien côté serveur : l'ami n'a jamais besoin de partager ses identifiants PRONOTE
et son instance n'a pas à être joignable depuis le navigateur du destinataire.
"""
from __future__ import annotations

import datetime as dt
import threading
import time
from typing import Any
from urllib.parse import parse_qs, urlparse

import httpx

DELAI = 8.0
CACHE_TTL = 60.0
_verrou = threading.Lock()
_cache: dict[tuple[str, str, str, str, str], tuple[float, dict[str, Any]]] = {}


class LienInvalide(ValueError):
    """Le lien de partage fourni n'est pas exploitable."""


def analyser_lien(lien: str) -> tuple[str, str]:
    """Extrait l'URL de base et le jeton d'un lien de partage."""
    texte = (lien or "").strip()
    if not texte:
        raise LienInvalide("Lien vide")
    if "://" not in texte:
        texte = f"https://{texte}"
    analyse = urlparse(texte)
    if analyse.scheme not in {"http", "https"}:
        raise LienInvalide("Le lien doit commencer par http:// ou https://")
    if not analyse.netloc:
        raise LienInvalide("Lien sans adresse")

    jeton = (parse_qs(analyse.query).get("t") or [""])[0].strip()
    if not jeton:
        morceaux = [partie for partie in analyse.path.split("/") if partie]
        if len(morceaux) >= 2 and morceaux[-2] == "partage":
            jeton = morceaux[-1]
    if not jeton:
        raise LienInvalide("Le lien ne contient pas de jeton de partage")
    return f"{analyse.scheme}://{analyse.netloc}", jeton


def _adresse(url: str, jeton: str, debut: str, fin: str) -> str:
    return f"{url}/api/v1/partage/{jeton}?debut={debut}&fin={fin}"


def _recuperer_code(code: str, debut: str, fin: str) -> dict[str, Any]:
    """Résout un code de partage sur cette instance, sans passer par le réseau."""
    from . import pronote, store, veille
    from .moyennes import moyennes

    partage = store.lire_partage_par_code(code)
    if partage is None:
        raise LienInvalide("Code inconnu ou expiré")
    compte = store.lire_compte(partage["compte"])
    if compte is None:
        raise LienInvalide("Compte du partage introuvable")
    client = veille.client_compte(compte)
    cours = pronote.cours_partage(client, dt.date.fromisoformat(debut), dt.date.fromisoformat(fin))
    partagees = moyennes(pronote.notes_compte(client)["notes"]) if partage["notes"] else []
    return {
        "eleve": pronote.nom_affiche(client),
        "cours": cours,
        "moyennes": partagees,
    }


def recuperer(ami: dict[str, Any], debut: str, fin: str) -> dict[str, Any]:
    """Interroge le partage de l'ami, avec un cache mémoire de 60 secondes."""
    url = (ami.get("url") or "").rstrip("/")
    jeton = ami.get("jeton") or ""
    cle = (ami["id"], url, jeton, debut, fin)
    maintenant = time.monotonic()
    with _verrou:
        entree = _cache.get(cle)
        if entree and maintenant - entree[0] < CACHE_TTL:
            return entree[1]

    if ami.get("code"):
        resultat = _recuperer_code(ami["code"], debut, fin)
        with _verrou:
            _cache[cle] = (maintenant, resultat)
        return resultat

    try:
        with httpx.Client(timeout=DELAI, follow_redirects=True) as client:
            reponse = client.get(_adresse(url, jeton, debut, fin))
        if reponse.status_code == 404:
            raise LienInvalide("Lien révoqué ou expiré")
        if reponse.status_code != 200:
            raise LienInvalide(f"Réponse {reponse.status_code}")
        donnees = reponse.json()
    except LienInvalide:
        raise
    except httpx.HTTPError as erreur:
        raise LienInvalide(f"Injoignable ({type(erreur).__name__})") from erreur
    except ValueError as erreur:
        raise LienInvalide("Réponse illisible") from erreur

    resultat = {
        "eleve": donnees.get("eleve") or "",
        "cours": donnees.get("cours") or [],
        "moyennes": donnees.get("moyennes") or [],
    }
    with _verrou:
        _cache[cle] = (maintenant, resultat)
    return resultat


def oublier(identifiant: str | None = None) -> None:
    with _verrou:
        if identifiant is None:
            _cache.clear()
            return
        for cle in [cle for cle in _cache if cle[0] == identifiant]:
            _cache.pop(cle, None)


def emplois(amis: list[dict[str, Any]], debut: str, fin: str) -> list[dict[str, Any]]:
    resultats = []
    for ami in amis:
        entree = {
            "id": ami["id"],
            "libelle": ami["libelle"],
            "eleve": "",
            "erreur": "",
            "cours": [],
        }
        try:
            donnees = recuperer(ami, debut, fin)
            entree["eleve"] = donnees["eleve"]
            entree["cours"] = donnees["cours"]
        except LienInvalide as erreur:
            entree["erreur"] = str(erreur)
        except Exception as erreur:  # un ami cassé ne doit pas casser la vue
            entree["erreur"] = f"Indisponible ({type(erreur).__name__})"
        resultats.append(entree)
    return resultats


def classement(
    moi: str,
    mes_moyennes: list[dict[str, Any]],
    amis: list[dict[str, Any]],
    debut: str,
    fin: str,
) -> tuple[list[dict[str, Any]], list[str]]:
    """Classe les moyennes par matière. Seuls les amis qui partagent leurs notes comptent."""
    par_matiere: dict[str, list[dict[str, Any]]] = {}
    ignores: list[str] = []

    for moyenne in mes_moyennes:
        if moyenne.get("moyenne") is None:
            continue
        par_matiere.setdefault(moyenne["matiere"], []).append(
            {"nom": moi, "moyenne": moyenne["moyenne"], "moi": True}
        )

    for ami in amis:
        if not ami.get("notes"):
            ignores.append(ami["libelle"] or ami["id"])
            continue
        try:
            donnees = recuperer(ami, debut, fin)
        except Exception:
            ignores.append(ami["libelle"] or ami["id"])
            continue
        for moyenne in donnees["moyennes"]:
            if moyenne.get("moyenne") is None:
                continue
            par_matiere.setdefault(moyenne["matiere"], []).append(
                {
                    "nom": ami["libelle"] or donnees["eleve"] or "Ami",
                    "moyenne": moyenne["moyenne"],
                    "moi": False,
                }
            )

    matieres = []
    for matiere in sorted(par_matiere, key=str.casefold):
        rangs = sorted(par_matiere[matiere], key=lambda ligne: ligne["moyenne"], reverse=True)
        matieres.append({"matiere": matiere, "rangs": rangs})
    return matieres, ignores
