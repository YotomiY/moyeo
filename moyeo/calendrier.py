"""Export iCalendar (ICS) d'un emploi du temps partagé.

Le fichier est généré côté serveur à partir d'un code de partage : un agenda
(Apple Calendrier, Google Agenda, Thunderbird) peut s'y abonner par URL, sans
cookie ni identifiant PRONOTE.
"""
from __future__ import annotations

import datetime as dt
from typing import Any

PRODID = "-//Moyeo//Emploi du temps//FR"


def _echapper(texte: str) -> str:
    return (
        str(texte or "")
        .replace("\\", "\\\\")
        .replace(";", "\\;")
        .replace(",", "\\,")
        .replace("\r\n", "\\n")
        .replace("\n", "\\n")
    )


def _plier(ligne: str) -> str:
    """RFC 5545 : replier les lignes de plus de 75 octets."""
    octets = ligne.encode("utf-8")
    if len(octets) <= 75:
        return ligne
    morceaux: list[str] = []
    courant = b""
    for caractere in ligne:
        encode = caractere.encode("utf-8")
        if len(courant) + len(encode) > 73:
            morceaux.append(courant.decode("utf-8"))
            courant = b""
        courant += encode
    if courant:
        morceaux.append(courant.decode("utf-8"))
    return "\r\n ".join(morceaux)


def _horodatage(iso: str) -> str:
    valeur = dt.datetime.fromisoformat(iso)
    return valeur.strftime("%Y%m%dT%H%M%S")


def _stamp() -> str:
    return dt.datetime.now(dt.UTC).strftime("%Y%m%dT%H%M%SZ")


def generer(cours: list[dict[str, Any]], nom: str = "Moyeo") -> str:
    lignes = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        f"PRODID:{PRODID}",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        f"X-WR-CALNAME:{_echapper(nom)}",
        "X-WR-TIMEZONE:Europe/Paris",
    ]
    stamp = _stamp()
    for index, lecon in enumerate(cours):
        try:
            debut = _horodatage(lecon["debut"])
            fin = _horodatage(lecon["fin"])
        except (KeyError, ValueError):
            continue
        description = " · ".join(
            valeur
            for valeur in (
                lecon.get("prof") or "",
                lecon.get("classe") or "",
                "Annulé" if lecon.get("annule") else "",
                "Contrôle" if lecon.get("controle") else "",
            )
            if valeur
        )
        lignes.extend(
            [
                "BEGIN:VEVENT",
                f"UID:moyeo-{index}-{debut}@moyeo",
                f"DTSTAMP:{stamp}",
                f"DTSTART:{debut}",
                f"DTEND:{fin}",
                f"SUMMARY:{_echapper(lecon.get('matiere') or 'Cours')}",
                f"LOCATION:{_echapper(lecon.get('salle') or '')}",
                f"DESCRIPTION:{_echapper(description)}",
                "END:VEVENT",
            ]
        )
    lignes.append("END:VCALENDAR")
    return "\r\n".join(_plier(ligne) for ligne in lignes) + "\r\n"
