"""Accès PRONOTE avec un client gardé en mémoire.

Avant, chaque requête refaisait une connexion complète. Le client est maintenant
créé une fois par session et réutilisé, ce qui rend le rafraîchissement
périodique quasi gratuit.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import re
import secrets
import threading
import time
from dataclasses import dataclass, field
from html import unescape
from typing import Any

import pronotepy

from .config import DUREE_SESSION
from .matiere import normaliser

VERIF_INTERVALLE = 300.0


class IdentifiantsRefuses(Exception):
    """PRONOTE a refusé la connexion."""


class SessionExpiree(Exception):
    """La session PRONOTE n'est plus valide."""


class Introuvable(Exception):
    """PRONOTE ne propose pas (ou plus) ce qui est demandé."""


def nombre(texte: Any) -> float | None:
    try:
        return float(str(texte).replace(",", "."))
    except (TypeError, ValueError):
        return None


def _capitaliser(texte: str) -> str:
    return " ".join(
        "-".join(
            partie[:1].upper() + partie[1:].lower() if partie else partie
            for partie in mot.split("-")
        )
        for mot in texte.split()
    )


def nom_affiche(client: pronotepy.Client) -> str:
    """Prénom de l'élève tel que PRONOTE le connaît (« CHACUN Léo » → « Léo »).

    PRONOTE expose le nom complet dans ``client.info.name``, généralement
    « NOM Prénom ». On garde le prénom pour éviter d'afficher l'identifiant de
    connexion (« Chacl18 ») partout dans l'application.
    """
    info = getattr(client, "info", None)
    complet = (getattr(info, "name", "") or "").strip()
    morceaux = complet.split()
    prenom: list[str] = []
    for morceau in morceaux:
        if morceau.isupper():
            if prenom:
                break
            continue
        prenom.append(morceau)
    if not prenom and morceaux:
        prenom = [morceaux[-1]]
    texte = " ".join(prenom).strip()
    if not texte:
        return getattr(client, "username", "") or ""
    return _capitaliser(texte)

@dataclass
class Session:
    jeton: str
    client: pronotepy.Client
    eleve: str
    cree: float
    vu: float
    verifie: float
    verrou: threading.Lock = field(default_factory=threading.Lock)
    compte: str = ""

    @property
    def age(self) -> float:
        return time.time() - self.cree


_sessions: dict[str, Session] = {}
_verrou = threading.Lock()

_verrous_comptes: dict[str, threading.Lock] = {}
_verrou_comptes = threading.Lock()


def verrou_compte(compte: str) -> threading.Lock:
    """Verrou partagé par tout ce qui parle à PRONOTE pour un même compte."""
    with _verrou_comptes:
        return _verrous_comptes.setdefault(compte, threading.Lock())


def ouvrir(url: str, identifiant: str, mot_de_passe: str) -> Session:
    if not url.startswith("https://"):
        raise IdentifiantsRefuses("L'adresse doit commencer par https://")
    try:
        client = pronotepy.Client(url, username=identifiant, password=mot_de_passe)
    except Exception as erreur:  # pronotepy lève des erreurs variées
        raise IdentifiantsRefuses(str(erreur) or "Connexion refusée") from erreur
    if not client.logged_in:
        raise IdentifiantsRefuses("Connexion refusée")

    maintenant = time.time()
    session = Session(
        jeton=secrets.token_urlsafe(32),
        client=client,
        eleve=nom_affiche(client) or identifiant,
        cree=maintenant,
        vu=maintenant,
        verifie=maintenant,
    )
    with _verrou:
        purger()
        _sessions[session.jeton] = session
    return session


def obtenir(jeton: str | None) -> Session | None:
    if not jeton:
        return None
    with _verrou:
        session = _sessions.get(jeton)
    if session is None:
        session = _restaurer(jeton)
        if session is None:
            return None
    if session.age > DUREE_SESSION:
        fermer(jeton)
        return None
    session.vu = time.time()
    return session


def _restaurer(jeton: str) -> Session | None:
    """Reconstruit une session depuis SQLite après un redémarrage du serveur."""
    from . import coffre, store

    ligne = store.lire_session(jeton)
    if ligne is None:
        return None
    compte = store.lire_compte(ligne["compte"])
    if compte is None:
        store.supprimer_session(jeton)
        return None
    try:
        client = pronotepy.Client(
            compte["url"],
            username=compte["identifiant"],
            password=coffre.dechiffrer(compte["secret"]),
        )
    except Exception:
        store.supprimer_session(jeton)
        return None
    if not client.logged_in:
        store.supprimer_session(jeton)
        return None
    maintenant = time.time()
    eleve = nom_affiche(client) or compte.get("eleve") or compte["identifiant"]
    if eleve != compte.get("eleve"):
        store.maj_eleve_compte(compte["id"], eleve)
    session = Session(
        jeton=jeton,
        client=client,
        eleve=eleve,
        cree=maintenant,
        vu=maintenant,
        verifie=maintenant,
        compte=compte["id"],
    )
    with _verrou:
        _sessions[jeton] = session
    from . import veille

    veille.adopter(compte["id"], client)
    return session


def enregistrer(session: Session) -> None:
    """Persiste la session pour qu'elle survive à un redémarrage."""
    if not session.compte:
        return
    from . import store

    store.ecrire_session(session.jeton, session.compte)


def fermer(jeton: str | None) -> None:
    if not jeton:
        return
    with _verrou:
        _sessions.pop(jeton, None)
    from . import store

    store.supprimer_session(jeton)


def purger() -> None:
    maintenant = time.time()
    for jeton, session in list(_sessions.items()):
        if maintenant - session.cree > DUREE_SESSION:
            _sessions.pop(jeton, None)
    from . import store

    limite = dt.datetime.fromtimestamp(maintenant - DUREE_SESSION, dt.UTC)
    store.purger_sessions(limite.isoformat(timespec="seconds"))


def compter() -> int:
    with _verrou:
        return len(_sessions)


def _client(session: Session) -> pronotepy.Client:
    """Vérifie la session au plus toutes les 5 minutes, et la rouvre au besoin."""
    if time.time() - session.verifie > VERIF_INTERVALLE:
        try:
            valide = session.client.session_check()
        except Exception:
            valide = False
        if not valide:
            session.client = _reconnecter(session)
        session.verifie = time.time()
    return session.client


def _reconnecter(session: Session) -> pronotepy.Client:
    """Rouvre une session PRONOTE avec les identifiants enregistrés.

    PRONOTE ferme parfois la session côté serveur (autre appareil, veille) :
    on se reconnecte sans redemander le mot de passe à l'élève.
    """
    from . import coffre, store

    compte = store.lire_compte(session.compte) if session.compte else None
    if compte is None:
        raise SessionExpiree("Session PRONOTE expirée")
    try:
        client = pronotepy.Client(
            compte["url"],
            username=compte["identifiant"],
            password=coffre.dechiffrer(compte["secret"]),
        )
    except Exception as erreur:
        raise SessionExpiree(str(erreur) or "Session PRONOTE expirée") from erreur
    if not client.logged_in:
        raise SessionExpiree("Session PRONOTE expirée")
    return client


def _avec_verrou(session: Session, action):
    verrou = verrou_compte(session.compte) if session.compte else session.verrou
    with verrou:
        return action(_client(session))


def _periode(client: pronotepy.Client, nom: str | None = None):
    if not nom:
        return client.current_period
    for periode in client.periods:
        if periode.name == nom:
            return periode
    return None


def _notes_de(client: pronotepy.Client, nom: str | None = None) -> dict[str, Any]:
    periode = _periode(client, nom)
    if periode is None:
        return {"periode": None, "notes": []}
    return {
        "periode": {
            "nom": periode.name,
            "debut": str(periode.start),
            "fin": str(periode.end),
        },
        "notes": [
            {
                "id": getattr(note, "id", None),
                "matiere": normaliser(note.subject.name),
                "note": nombre(note.grade),
                "sur": nombre(note.out_of),
                "coef": nombre(note.coefficient),
                "date": str(note.date),
                "bonus": bool(note.is_bonus or note.is_optionnal),
                "classe": nombre(note.average),
                "commentaire": (getattr(note, "comment", "") or "").strip(),
            }
            for note in periode.grades
        ],
    }


def notes(session: Session, periode: str | None = None) -> dict[str, Any]:
    return _avec_verrou(session, lambda client: _notes_de(client, periode))


def notes_compte(client: pronotepy.Client) -> dict[str, Any]:
    """Notes d'un client brut (partage), protégé par le verrou de partage."""
    with _verrou_partage:
        return _notes_de(client)


def periodes(session: Session) -> list[dict[str, Any]]:
    def action(client: pronotepy.Client) -> list[dict[str, Any]]:
        courante = client.current_period
        return [
            {
                "nom": periode.name,
                "debut": str(periode.start),
                "fin": str(periode.end),
                "courante": bool(courante and periode.name == courante.name),
            }
            for periode in client.periods
        ]

    return _avec_verrou(session, action)


def absences(session: Session) -> dict[str, Any]:
    """Absences, retards et punitions de la période courante."""

    def action(client: pronotepy.Client) -> dict[str, Any]:
        periode = client.current_period
        if periode is None:
            return {"absences": [], "retards": [], "punitions": []}
        sortie: dict[str, Any] = {"absences": [], "retards": [], "punitions": []}
        try:
            sortie["absences"] = [
                {
                    "debut": absence.from_date.isoformat(),
                    "fin": absence.to_date.isoformat(),
                    "justifiee": bool(absence.justified),
                    "heures": absence.hours or "",
                    "jours": int(absence.days or 0),
                    "motifs": list(absence.reasons or []),
                }
                for absence in periode.absences
            ]
        except Exception:
            pass
        try:
            sortie["retards"] = [
                {
                    "date": retard.date.isoformat(),
                    "minutes": int(retard.minutes or 0),
                    "justifie": bool(retard.justified),
                    "motifs": list(retard.reasons or []),
                }
                for retard in periode.delays
            ]
        except Exception:
            pass
        try:
            sortie["punitions"] = [
                {
                    "date": getattr(punition, "given", None).isoformat()
                    if getattr(punition, "given", None)
                    else "",
                    "motifs": list(getattr(punition, "reasons", []) or []),
                    "fait": bool(getattr(punition, "done", False)),
                }
                for punition in periode.punishments
            ]
        except Exception:
            pass
        return sortie

    return _avec_verrou(session, action)


def _cle_devoir(travail: Any) -> str:
    """Clé courte et stable : l'adresse des fichiers PRONOTE change à chaque session."""
    texte = f"{travail.subject.name}|{travail.date}|{travail.description or ''}"
    return hashlib.sha256(texte.encode()).hexdigest()[:16]


def _fichiers(travail: Any) -> list[dict[str, str]]:
    cle = _cle_devoir(travail)
    return [
        {
            "nom": fichier.name,
            "url": fichier.url,
            "telechargement": f"/api/v1/devoirs/fichier?date={travail.date}&devoir={cle}&rang={rang}"
            if getattr(fichier, "type", 0) == 1
            else "",
        }
        for rang, fichier in enumerate(travail.files or [])
    ]


def devoirs_de(client: pronotepy.Client, debut: dt.date, fin: dt.date) -> list[dict[str, Any]]:
    return [
        {
            "matiere": normaliser(travail.subject.name),
            "texte": travail.description or "",
            "date": str(travail.date),
            "fait": bool(travail.done),
            "fichiers": _fichiers(travail),
        }
        for travail in client.homework(debut, fin)
    ]


def devoirs(session: Session, debut: dt.date, fin: dt.date) -> list[dict[str, Any]]:
    return _avec_verrou(session, lambda client: devoirs_de(client, debut, fin))


FICHIER_MAX = 50 * 1024 * 1024


def fichier(session: Session, date: dt.date, devoir: str, rang: int) -> tuple[str, bytes]:
    """Fichier déposé par un professeur : son nom et son contenu.

    Le devoir est relu, car l'adresse du fichier ne vaut que pour la session en cours.
    """

    def action(client: pronotepy.Client) -> tuple[str, bytes]:
        for travail in client.homework(date, date):
            if _cle_devoir(travail) != devoir:
                continue
            joints = travail.files or []
            if rang >= len(joints) or getattr(joints[rang], "type", 0) != 1:
                break
            with client.communication.session.get(
                joints[rang].url, stream=True, timeout=30
            ) as reponse:
                if reponse.status_code != 200:
                    break
                contenu = bytearray()
                for bloc in reponse.iter_content(65536):
                    contenu += bloc
                    if len(contenu) > FICHIER_MAX:
                        raise Introuvable("Fichier trop volumineux : ouvre-le dans PRONOTE")
            return joints[rang].name or "fichier", bytes(contenu)
        raise Introuvable("Ce fichier n'est plus disponible dans PRONOTE")

    return _avec_verrou(session, action)


def _jour_pronote(noeud: Any) -> dt.date | None:
    try:
        return dt.datetime.strptime(str(noeud["V"])[:10].strip(), "%d/%m/%Y").date()
    except (KeyError, TypeError, ValueError):
        return None


def conges(session: Session) -> list[dict[str, str]]:
    """Vacances et jours fériés de l'établissement, donnés à l'ouverture de la session."""

    def action(client: pronotepy.Client) -> list[dict[str, str]]:
        try:
            brut = client.func_options["dataSec"]["data"]["General"]["listeJoursFeries"]["V"]
        except (AttributeError, KeyError, TypeError):
            return []
        sortie = []
        for ligne in brut:
            debut = _jour_pronote(ligne.get("dateDebut"))
            if debut is None:
                continue
            fin = max(debut, _jour_pronote(ligne.get("dateFin")) or debut)
            sortie.append(
                {"nom": str(ligne.get("L") or "").strip(), "debut": str(debut), "fin": str(fin)}
            )
        return sortie

    return _avec_verrou(session, action)


def menus(session: Session, lundi: dt.date) -> list[dict[str, Any]]:
    """Repas de la semaine, plats dans l'ordre du service."""

    def action(client: pronotepy.Client) -> list[dict[str, Any]]:
        sortie = []
        for menu in client.menus(lundi, lundi + dt.timedelta(days=6)):
            services = (
                menu.first_meal,
                menu.main_meal,
                menu.side_meal,
                menu.other_meal,
                menu.cheese,
                menu.dessert,
            )
            plats = [[plat.name for plat in service if plat.name] for service in services if service]
            if any(plats):
                sortie.append(
                    {
                        "date": str(menu.date),
                        "soir": bool(menu.is_dinner),
                        "plats": [plat for plat in plats if plat],
                    }
                )
        return sorted(sortie, key=lambda repas: (repas["date"], repas["soir"]))

    return _avec_verrou(session, action)


def informations(session: Session) -> list[dict[str, Any]]:
    """Informations et sondages, du plus récent au plus ancien. Lecture seule."""

    def action(client: pronotepy.Client) -> list[dict[str, Any]]:
        vues: dict[str, dict[str, Any]] = {}
        for info in client.information_and_surveys():
            date = info.start_date or info.creation_date
            vues.setdefault(
                info.id,
                {
                    "id": info.id,
                    "titre": info.title or "",
                    "auteur": info.author or "",
                    "date": str(date.date()) if date else "",
                    "lue": bool(info.read),
                    "sondage": bool(info.survey),
                },
            )
        return sorted(vues.values(), key=lambda info: info["date"], reverse=True)

    return _avec_verrou(session, action)


def texte_information(session: Session, identifiant: str) -> str:
    """Texte d'une information. Elle n'est pas marquée comme lue dans PRONOTE."""

    def action(client: pronotepy.Client) -> str:
        reponse = client.post(
            "PageActualites",
            8,
            {
                "actualite": {
                    "N": identifiant,
                    "genrePublic": 4,
                    "public": {"N": client.info.id, "G": 4},
                },
                "genreRequeteActualite": 1,
                "modeAffActu": 0,
            },
        )
        try:
            questions = reponse["dataSec"]["data"]["detailsActualite"]["listeQuestions"]["V"]
        except (KeyError, TypeError) as erreur:
            raise Introuvable("Cette information n'est plus disponible") from erreur
        textes = [str((question.get("texte") or {}).get("V") or "") for question in questions]
        return "\n\n".join(texte_brut(texte) for texte in textes if texte).strip()

    return _avec_verrou(session, action)


def texte_brut(html: str) -> str:
    """HTML de PRONOTE en texte simple, sauts de ligne gardés."""
    html = re.sub(r"(?i)<br\s*/?>|</(p|div|li|h\d|tr)>", "\n", html)
    texte = unescape(re.sub(r"<[^>]+>", "", html)).replace("\xa0", " ")
    return re.sub(r"\n{3,}", "\n\n", "\n".join(ligne.strip() for ligne in texte.split("\n"))).strip()


def _lecons(client: pronotepy.Client, debut: dt.date, fin: dt.date) -> list[Any]:
    """Cours de `debut` à `fin` inclus : pronotepy s'arrête à minuit au début du dernier jour."""
    return [
        lecon
        for lecon in client.lessons(debut, fin + dt.timedelta(days=1))
        if lecon.start.date() <= fin
    ]


def cours_de(client: pronotepy.Client, debut: dt.date, fin: dt.date) -> list[dict[str, Any]]:
    return [
        {
            "matiere": normaliser(lecon.subject.name) if lecon.subject else "Cours",
            "debut": lecon.start.isoformat(),
            "fin": lecon.end.isoformat(),
            "salle": lecon.classroom or "",
            "annule": bool(lecon.canceled),
            "controle": bool(lecon.test),
            "prof": getattr(lecon, "teacher_name", "") or "",
        }
        for lecon in _lecons(client, debut, fin)
    ]


def cours(session: Session, debut: dt.date, fin: dt.date) -> list[dict[str, Any]]:
    return _avec_verrou(session, lambda client: cours_de(client, debut, fin))


_verrou_partage = threading.Lock()


def cours_partage(client: pronotepy.Client, debut: dt.date, fin: dt.date) -> list[dict[str, Any]]:
    """Vue strictement partageable : liste blanche de champs, jamais de note."""
    with _verrou_partage:
        lecons = _lecons(client, debut, fin)
    return [
        {
            "matiere": normaliser(lecon.subject.name) if lecon.subject else "Cours",
            "debut": lecon.start.isoformat(),
            "fin": lecon.end.isoformat(),
            "salle": lecon.classroom or "",
            "prof": getattr(lecon, "teacher_name", "") or "",
            "classe": getattr(lecon, "group_name", "") or "",
            "annule": bool(lecon.canceled),
            "controle": bool(lecon.test),
            "absent": bool(getattr(lecon, "exempted", False)),
        }
        for lecon in lecons
    ]
