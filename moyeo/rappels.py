"""Rappels à heure fixe : révisions, réveil, départ et devoirs du lendemain.

Tourne dans un thread du serveur et passe par les notifications push. Les heures
sont celles du serveur : il doit être réglé sur le fuseau de l'élève.
"""
from __future__ import annotations

import datetime as dt
import logging
import re
import threading
import time
from typing import Any, NamedTuple

from . import pronote, push, store, veille

log = logging.getLogger("moyeo.rappels")

PERIODE = 30
# Un rappel raté de peu (serveur occupé ou redémarré) part quand même.
RETARD_MAX = 10
# Après un échec de PRONOTE, on n'insiste pas : trop de connexions refusées
# bloquent l'adresse du serveur.
PAUSE = 300.0
_CONTROLE = re.compile(r"contr[ôo]le|[ée]valuation|interro|\bDS\b", re.IGNORECASE)

_thread: threading.Thread | None = None
_arret = threading.Event()
_envoyes: set[tuple[str, str]] = set()
_pauses: dict[str, float] = {}


class Rappel(NamedTuple):
    minute: int
    tag: str
    titre: str
    corps: str
    url: str


def hhmm(minutes: int) -> str:
    return f"{minutes // 60:02d}:{minutes % 60:02d}"


def revisions(carnet: dict[str, Any], jour: str) -> list[Rappel]:
    sortie = []
    for plan in carnet.get("plans", []):
        if any(s["jour"] == jour and not s["faite"] for s in plan["seances"]) and plan["date"] > jour:
            reste = (dt.date.fromisoformat(plan["date"]) - dt.date.fromisoformat(jour)).days
            quand = "demain" if reste == 1 else f"dans {reste} jours"
            sortie.append(
                Rappel(
                    plan["heure"],
                    f"revision-{jour}-{plan['matiere']}-{plan['date']}",
                    f"Révision : {plan['matiere']}",
                    f"{plan['minutes']} min pour ton contrôle {quand}.",
                    "/?vue=Revisions",
                )
            )
    return sortie


def matin(carnet: dict[str, Any], cours: list[dict[str, Any]], jour: str) -> list[Rappel]:
    """Réveil et départ selon le premier cours maintenu."""
    reglages = carnet.get("reveil", {})
    du_jour = [c for c in cours if c["debut"][:10] == jour and not c["annule"]]
    if not reglages.get("actif") or jour in reglages["sautes"] or not du_jour:
        return []
    premier = min(du_jour, key=lambda c: c["debut"])
    debut = int(premier["debut"][11:13]) * 60 + int(premier["debut"][14:16])
    depart = max(0, debut - reglages["trajet"])
    detail = f"{premier['matiere']} à {hhmm(debut)}" + (
        f", salle {premier['salle']}" if premier["salle"] else ""
    )
    sortie = [
        Rappel(
            max(0, depart - reglages["preparation"]),
            f"reveil-{jour}",
            "Debout !",
            f"{detail}. Départ à {hhmm(depart)}.",
            "/?vue=Reveil",
        )
    ]
    if reglages["depart"] and reglages["trajet"]:
        sortie.append(
            Rappel(depart, f"depart-{jour}", "C'est l'heure de partir", f"{detail}.", "/?vue=Planning")
        )
    return sortie


def pour_demain(
    devoirs: list[dict[str, Any]], cours: list[dict[str, Any]], jour: str
) -> str:
    """Résumé du lendemain, vide s'il n'y a rien à préparer. `devoirs` : ceux à faire."""

    def controle(d: dict[str, Any]) -> bool:
        return d["controle"] if "controle" in d else bool(_CONTROLE.search(d["texte"]))

    du_jour = [c for c in cours if c["debut"][:10] == jour and not c["annule"]]
    controles = [d["matiere"] for d in devoirs if controle(d)]
    controles += [c["matiere"] for c in du_jour if c["controle"]]
    simples = [d["matiere"] for d in devoirs if not controle(d)]
    morceaux = []
    if controles:
        morceaux.append("Contrôle : " + ", ".join(dict.fromkeys(controles)))
    if simples:
        pluriel = "s" if len(simples) > 1 else ""
        morceaux.append(f"{len(simples)} devoir{pluriel} à rendre : " + ", ".join(dict.fromkeys(simples)))
    if not morceaux:
        return ""
    if du_jour:
        morceaux.append(f"Premier cours à {min(c['debut'] for c in du_jour)[11:16]}")
    return ". ".join(morceaux) + "."


def _soir(compte: dict[str, Any], carnet: dict[str, Any], aujourdhui: dt.date) -> str:
    demain = aujourdhui + dt.timedelta(days=1)
    jour = str(demain)
    with pronote.verrou_compte(compte["id"]):
        devoirs = pronote.devoirs_de(veille.client_compte(compte), demain, demain)
    faits = store.lire_devoirs(compte["id"])
    a_faire = [
        d for d in devoirs if not faits.get(f"{d['matiere']}{d['date']}{d['texte']}", d["fait"])
    ]
    a_faire += [t for t in carnet.get("taches", []) if t["date"] == jour and not t["fait"]]
    return pour_demain(a_faire, veille.emploi(compte), jour)


def du_compte(compte: dict[str, Any], carnet: dict[str, Any], maintenant: dt.datetime) -> int:
    """Envoie les rappels qui viennent d'arriver à échéance."""
    jour = str(maintenant.date())
    minute = maintenant.hour * 60 + maintenant.minute

    def du(rappel_minute: int, tag: str) -> bool:
        return (
            0 <= minute - rappel_minute < RETARD_MAX and (compte["id"], tag) not in _envoyes
        )

    prevus = revisions(carnet, jour)
    if time.monotonic() >= _pauses.get(compte["id"], 0.0):
        try:
            # Inutile d'interroger PRONOTE l'après-midi pour une heure de lever.
            if carnet.get("reveil", {}).get("actif") and minute < 13 * 60:
                prevus += matin(carnet, veille.emploi(compte), jour)
            soir = carnet.get("rappel", {})
            if soir.get("actif") and du(soir["heure"] * 60, f"rappel-{jour}"):
                corps = _soir(compte, carnet, maintenant.date())
                if corps:
                    prevus.append(
                        Rappel(soir["heure"] * 60, f"rappel-{jour}", "Pour demain", corps, "/?vue=Devoirs")
                    )
                else:
                    _envoyes.add((compte["id"], f"rappel-{jour}"))
        except Exception as erreur:
            log.warning("rappels %s : %s", compte["id"], erreur)
            _pauses[compte["id"]] = time.monotonic() + PAUSE
    total = 0
    for rappel in prevus:
        if du(rappel.minute, rappel.tag):
            _envoyes.add((compte["id"], rappel.tag))
            push.envoyer(compte["id"], rappel.titre, rappel.corps, url=rappel.url, tag=rappel.tag)
            total += 1
    return total


def tour(maintenant: dt.datetime | None = None) -> int:
    maintenant = maintenant or dt.datetime.now()
    # Les tags portent le jour : ceux des jours passés ne servent plus.
    hier = str(maintenant.date() - dt.timedelta(days=1))
    _envoyes.difference_update(
        {cle for cle in _envoyes if (trouve := re.search(r"\d{4}-\d\d-\d\d", cle[1])) and trouve[0] < hier}
    )
    total = 0
    for identifiant, carnet in store.lire_carnets().items():
        compte = store.lire_compte(identifiant)
        if compte is None or not push.compter(identifiant):
            continue
        try:
            total += du_compte(compte, carnet, maintenant)
        except Exception as erreur:
            log.warning("rappels %s : %s", identifiant, erreur)
    return total


def _boucle() -> None:
    while not _arret.wait(PERIODE):
        try:
            tour()
        except Exception as erreur:
            log.warning("rappels : %s", erreur)


def demarrer() -> None:
    global _thread
    if _thread and _thread.is_alive():
        return
    _arret.clear()
    _thread = threading.Thread(target=_boucle, name="moyeo-rappels", daemon=True)
    _thread.start()


def arreter() -> None:
    _arret.set()
    if _thread:
        _thread.join(timeout=2)
