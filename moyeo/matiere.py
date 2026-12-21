"""Normalisation des noms de matières renvoyés par PRONOTE.

PRONOTE écrit parfois les matières en majuscules, et répète le nom quand la
matière a une sous-catégorie : « PHILOSOPHIE > PHILOSOPHIE ». On nettoie ici,
une fois pour toutes, pour que l'API et l'interface reçoivent un nom lisible.
"""
from __future__ import annotations

import re
import unicodedata

_SEPARATEURS = re.compile(r"\s*(?:>|›|»|\||/)\s*")
_ESPACES = re.compile(r"\s+")
_PETITS = {"de", "du", "des", "la", "le", "les", "et", "en", "aux", "au", "sur", "sous"}
_SIGLES = {
    "EPS", "SVT", "NSI", "SES", "EMC", "SNT", "SI", "ISN", "DNL",
    "STMG", "STI2D", "ST2S", "BTS", "CAP", "CFA", "IUT", "CPGE",
    "HGGSP", "HLP", "AMC", "LLCER", "EPPCS", "ULIS", "SEGPA",
    "LV1", "LV2", "LV3", "LVA", "LVB",
}


def sans_accents(texte: str) -> str:
    decompose = unicodedata.normalize("NFD", str(texte or ""))
    return "".join(c for c in decompose if unicodedata.category(c) != "Mn")


def _majuscules(texte: str) -> bool:
    lettres = [c for c in texte if c.isalpha()]
    return bool(lettres) and all(c.isupper() for c in lettres)


def _titre(texte: str) -> str:
    mots = []
    for index, mot in enumerate(texte.split(" ")):
        if not mot:
            continue
        bas = mot.lower()
        # Les sigles restent en majuscules : EPS, SVT, NSI, LV1.
        sigle = mot.isupper() and (mot in _SIGLES or any(c.isdigit() for c in mot))
        if sigle:
            mots.append(mot)
        elif index > 0 and bas in _PETITS:
            mots.append(bas)
        else:
            mots.append(bas[:1].upper() + bas[1:])
    return " ".join(mots)


def _uniques(morceaux: list[str]) -> list[str]:
    vus: set[str] = set()
    sortie: list[str] = []
    for morceau in morceaux:
        cle = sans_accents(morceau).casefold()
        if cle in vus:
            continue
        vus.add(cle)
        sortie.append(morceau)
    return sortie


def normaliser(nom: str | None) -> str:
    """« PHILOSOPHIE > PHILOSOPHIE » devient « Philosophie »."""
    texte = _ESPACES.sub(" ", str(nom or "").strip())
    if not texte:
        return "Cours"

    morceaux = _uniques([m.strip() for m in _SEPARATEURS.split(texte) if m.strip()])
    if not morceaux:
        return "Cours"

    if len(morceaux) > 1:
        premier = sans_accents(morceaux[0]).casefold()
        second = sans_accents(morceaux[1]).casefold()
        # « MATHEMATIQUES > MATHEMATIQUES SPECIALITE » : on garde le plus précis.
        texte = morceaux[1] if second.startswith(premier) else morceaux[0]
    else:
        texte = morceaux[0]

    if _majuscules(texte):
        texte = _titre(texte)
    return texte.strip(" -–—:;,") or "Cours"
