"""Moyennes pondérées par matière, partagées par l'API et les amis."""
from __future__ import annotations

from typing import Any


def moyennes(notes: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Moyenne pondérée par matière, ramenée sur 20."""
    cumul: dict[str, list[tuple[float, float]]] = {}
    for note in notes:
        valeur = note.get("note")
        if valeur is None:
            continue
        sur = note.get("sur") or 20
        coef = note.get("coef") or 1
        if not sur or not coef or coef <= 0:
            continue
        cumul.setdefault(note["matiere"], []).append((valeur / sur * 20, coef))
    resultat = []
    for matiere in sorted(cumul, key=str.casefold):
        couples = cumul[matiere]
        total = sum(coef for _, coef in couples)
        if total <= 0:
            continue
        moyenne = sum(valeur * coef for valeur, coef in couples) / total
        resultat.append({"matiere": matiere, "moyenne": round(moyenne, 2), "sur": 20})
    return resultat
