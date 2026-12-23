"""Veille de fond : surveille PRONOTE et pousse une notification par nouveauté.

Tourne dans un thread du serveur. Pour chaque compte enregistré, le client
PRONOTE est gardé en mémoire et vérifié périodiquement ; les notes et devoirs
déjà vus sont mémorisés en SQLite pour ne jamais notifier deux fois la même
chose.
"""
from __future__ import annotations

import datetime as dt
import logging
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from typing import Any

import pronotepy

from . import coffre, config, pronote, push, store

log = logging.getLogger("moyeo.veille")

_clients: dict[str, pronotepy.Client] = {}
_verrou = threading.Lock()
_thread: threading.Thread | None = None
_arret = threading.Event()
_derniere_purge = 0.0
# Dernier emploi du temps lu par compte, avec l'heure de lecture : sert aux
# alertes de changement, au réveil et à l'heure de départ.
_emplois: dict[str, tuple[float, list[dict[str, Any]]]] = {}
JOURS_EMPLOI = 7


def signature(note: dict[str, Any]) -> str:
    identifiant = note.get("id") or ""
    return "|".join(
        str(note.get(cle) or "")
        for cle in ("matiere", "date", "note", "sur", "coef", identifiant)
    )


def signatures(notes: list[dict[str, Any]]) -> list[str]:
    return [signature(note) for note in notes]


def signature_devoir(devoir: dict[str, Any]) -> str:
    return "devoir|" + "|".join(
        str(devoir.get(cle) or "") for cle in ("matiere", "date", "texte")
    )


def marquer_vues(compte: str, notes: list[dict[str, Any]]) -> None:
    """Appelé à l'affichage : ce que l'élève a déjà vu ne sera pas notifié."""
    store.marquer_notes_vues(compte, signatures(notes))


def marquer_devoirs_vus(compte: str, devoirs: list[dict[str, Any]]) -> None:
    store.marquer_notes_vues(compte, [signature_devoir(devoir) for devoir in devoirs])


def client_compte(compte: dict[str, Any]) -> pronotepy.Client:
    """Client PRONOTE partagé pour un compte, reconnecté au besoin."""
    cle = compte["id"]
    with _verrou:
        client = _clients.get(cle)
    if client is not None:
        try:
            if client.session_check():
                return client
        except Exception:
            pass
    client = pronotepy.Client(
        compte["url"],
        username=compte["identifiant"],
        password=coffre.dechiffrer(compte["secret"]),
    )
    if not client.logged_in:
        raise RuntimeError("connexion refusée")
    with _verrou:
        _clients[cle] = client
    return client


# Ancien nom privé, conservé pour les appels existants.
_client = client_compte


def oublier(compte: str | None = None) -> None:
    with _verrou:
        if compte is None:
            _clients.clear()
            _emplois.clear()
        else:
            _clients.pop(compte, None)
            _emplois.pop(compte, None)


def adopter(compte: str, client: pronotepy.Client) -> None:
    """Réutilise le client déjà ouvert par la session web : une seule connexion PRONOTE."""
    with _verrou:
        _clients[compte] = client


def _nouvelles_notes(client: pronotepy.Client, compte: dict[str, Any]) -> int:
    periode = client.current_period
    if periode is None:
        return 0

    notes = [
        {
            "id": getattr(note, "id", None),
            "matiere": note.subject.name,
            "note": pronote.nombre(note.grade),
            "sur": pronote.nombre(note.out_of),
            "coef": pronote.nombre(note.coefficient),
            "date": str(note.date),
        }
        for note in periode.grades
    ]

    vues = store.notes_vues(compte["id"])
    nouvelles = [note for note in notes if signature(note) not in vues]
    if not nouvelles:
        return 0

    deja_amorcee = bool(vues)
    store.marquer_notes_vues(compte["id"], signatures(nouvelles))
    if not deja_amorcee:
        return 0

    for note in nouvelles:
        push.envoyer(
            compte["id"],
            "Nouvelle note",
            f"{note['matiere']} : nouvelle note",
            url="/?vue=Accueil",
            tag=f"note-{signature(note)}",
        )
    return len(nouvelles)


def changements(
    avant: list[dict[str, Any]], apres: list[dict[str, Any]], base: dt.date
) -> list[tuple[str, str, str]]:
    """Cours ajoutés, annulés, rétablis ou déplacés : (tag, titre, corps)."""

    def cle(c: dict[str, Any]) -> str:
        return f"{c['debut']}-{c['matiere']}"

    connus = {cle(c): c for c in avant}
    # Un jour absent de la lecture précédente n'est pas un changement.
    jours = {c["debut"][:10] for c in avant}
    sortie = []
    for c in sorted(apres, key=lambda c: c["debut"]):
        jour = c["debut"][:10]
        if jour not in jours or jour < str(base):
            continue
        ecart = (dt.date.fromisoformat(jour) - base).days
        delai = ["aujourd'hui", "demain"][ecart] if ecart < 2 else f"dans {ecart} jours"
        quand = f"{c['matiere']}, {delai} à {c['debut'][11:16]}"
        ancien = connus.get(cle(c))
        if ancien is None:
            if not c["annule"]:
                sortie.append((f"cours-{cle(c)}-ajout", "Cours ajouté", quand))
        elif c["annule"] != ancien["annule"]:
            titre = "Cours annulé" if c["annule"] else "Cours rétabli"
            sortie.append((f"cours-{cle(c)}-{c['annule']}", titre, quand))
        elif c["salle"] and c["salle"] != ancien["salle"] and not c["annule"]:
            sortie.append(
                (f"cours-{cle(c)}-{c['salle']}", "Changement de salle", f"{quand} : salle {c['salle']}")
            )
    return sortie


def emploi(compte: dict[str, Any], age_max: float = 1800.0) -> list[dict[str, Any]]:
    """Cours des prochains jours, relus s'ils datent trop. Prévient des changements."""
    ancien = _emplois.get(compte["id"])
    if ancien and time.monotonic() - ancien[0] < age_max:
        return ancien[1]
    base = dt.date.today()
    with pronote.verrou_compte(compte["id"]):
        lus = pronote.cours_de(client_compte(compte), base, base + dt.timedelta(days=JOURS_EMPLOI))
    _emplois[compte["id"]] = (time.monotonic(), lus)
    for tag, titre, corps in changements(ancien[1] if ancien else [], lus, base):
        push.envoyer(compte["id"], titre, corps, url="/?vue=Planning", tag=tag)
    return lus


def verifier_compte(compte: dict[str, Any]) -> int:
    """Retourne le nombre de nouveautés détectées et notifiées."""
    with pronote.verrou_compte(compte["id"]):
        client = client_compte(compte)
        total = _nouvelles_notes(client, compte)
    if push.compter(compte["id"]):
        try:
            emploi(compte, age_max=0)
        except Exception as erreur:
            log.warning("emploi du temps %s : %s", compte["id"], erreur)
    if compte.get("erreur"):
        store.maj_erreur_compte(compte["id"], "")
    return total


def _purger() -> None:
    global _derniere_purge
    maintenant = time.monotonic()
    if maintenant - _derniere_purge < 86400:
        return
    _derniere_purge = maintenant
    limite = dt.datetime.now(dt.UTC) - dt.timedelta(days=config.NOTES_VUES_JOURS)
    store.purger_notes_vues(limite.isoformat(timespec="seconds"))


def tour() -> int:
    comptes = [compte for compte in store.lire_comptes() if compte.get("veille")]
    if not comptes:
        return 0
    total = 0

    def un(compte: dict[str, Any]) -> int:
        try:
            return verifier_compte(compte)
        except Exception as erreur:
            log.warning("veille %s : %s", compte.get("url"), erreur)
            store.maj_erreur_compte(compte["id"], str(erreur) or type(erreur).__name__)
            oublier(compte.get("id"))
            return 0

    pool = ThreadPoolExecutor(
        max_workers=min(4, len(comptes)), thread_name_prefix="moyeo-veille"
    )
    try:
        for futur in [pool.submit(un, compte) for compte in comptes]:
            try:
                total += futur.result(timeout=90)
            except Exception:
                continue
    finally:
        # Ne jamais bloquer l'arrêt du processus sur un appel PRONOTE en cours.
        pool.shutdown(wait=False, cancel_futures=True)
    _purger()
    return total


def _boucle(intervalle: int) -> None:
    while not _arret.is_set():
        try:
            tour()
        except Exception as erreur:
            log.warning("veille : %s", erreur)
        _arret.wait(intervalle)


def demarrer(intervalle: int | None = None) -> None:
    global _thread
    if _thread and _thread.is_alive():
        return
    _arret.clear()
    _thread = threading.Thread(
        target=_boucle,
        args=(intervalle or config.VEILLE_INTERVALLE,),
        name="moyeo-veille",
        daemon=True,
    )
    _thread.start()


def arreter() -> None:
    _arret.set()
    if _thread:
        _thread.join(timeout=2)
