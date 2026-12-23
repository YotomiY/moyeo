"""Routes versionnées /api/v1."""
from __future__ import annotations

import csv
import datetime as dt
import io
import os
import re
import secrets
import threading
import time
from urllib.parse import quote, urlparse

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response

from . import admin, calendrier, coffre, orientation, pronote, push, store, veille
from . import amis as liens
from .config import COOKIE, COOKIE_ADMIN, DUREE_SESSION, JOURS_MAX
from .models import (
    Abonnement,
    Absence,
    AbsencesReponse,
    AdminCompte,
    AdminConnexion,
    AdminReponse,
    AdminSession,
    Ami,
    AmiDemande,
    AmiEmploi,
    AmiNotes,
    AmisEmplois,
    CarnetVersion,
    Classement,
    ClassementMatiere,
    ClePush,
    Conge,
    Connexion,
    Cours,
    Devoir,
    DevoirFait,
    EtatReponse,
    Formation,
    Information,
    Moyenne,
    NotesReponse,
    NotesRevelees,
    OrientationReponse,
    Partage,
    PartageCours,
    PartageCree,
    PartageDemande,
    PartageReponse,
    PeriodeItem,
    PeriodesReponse,
    Prefs,
    Punition,
    RangLigne,
    Repas,
    Retard,
    SessionReponse,
    TexteInformation,
)
from .moyennes import moyennes as _moyennes

routeur = APIRouter(prefix="/api/v1")


def _cookie(requete: Request, nom: str, ancien: str) -> str | None:
    """Lit le cookie actuel, puis l'ancien nom pour ne pas déconnecter les élèves."""
    return requete.cookies.get(nom) or requete.cookies.get(ancien)


def session_courante(requete: Request) -> pronote.Session:
    session = pronote.obtenir(_cookie(requete, COOKIE, "cartable_session"))
    if session is None:
        raise HTTPException(status_code=401, detail="Session absente ou expirée")
    return session


def _jour(valeur: str | None, defaut: dt.date) -> dt.date:
    if not valeur:
        return defaut
    try:
        return dt.date.fromisoformat(valeur)
    except ValueError as erreur:
        raise HTTPException(status_code=422, detail="Date attendue au format AAAA-MM-JJ") from erreur


def _plage(debut: str | None, fin: str | None) -> tuple[dt.date, dt.date]:
    aujourdhui = dt.date.today()
    d = _jour(debut, aujourdhui)
    f = _jour(fin, d + dt.timedelta(days=14))
    if f < d:
        raise HTTPException(status_code=422, detail="La fin précède le début")
    if (f - d).days > JOURS_MAX:
        raise HTTPException(status_code=422, detail=f"Plage limitée à {JOURS_MAX} jours")
    return d, f


class Limiteur:
    """Compteur de tentatives par clé, avec purge et plafond mémoire."""

    def __init__(self, maxi: int, fenetre: float, plafond: int = 5000) -> None:
        self.maxi = maxi
        self.fenetre = fenetre
        self.plafond = plafond
        self._essais: dict[str, list[float]] = {}
        self._verrou = threading.Lock()
        self._purge = 0.0

    def _nettoyer(self, maintenant: float) -> None:
        if maintenant - self._purge < 60:
            return
        self._purge = maintenant
        for cle in list(self._essais):
            restants = [t for t in self._essais[cle] if maintenant - t < self.fenetre]
            if restants:
                self._essais[cle] = restants
            else:
                del self._essais[cle]
        surplus = len(self._essais) - self.plafond
        if surplus > 0:
            for cle in sorted(self._essais, key=lambda c: self._essais[c][-1])[:surplus]:
                del self._essais[cle]

    def autoriser(self, cle: str) -> bool:
        maintenant = time.monotonic()
        with self._verrou:
            self._nettoyer(maintenant)
            essais = [t for t in self._essais.get(cle, []) if maintenant - t < self.fenetre]
            if len(essais) >= self.maxi:
                self._essais[cle] = essais
                return False
            essais.append(maintenant)
            self._essais[cle] = essais
            return True

    def reinitialiser(self) -> None:
        with self._verrou:
            self._essais.clear()

    def restant(self, cle: str) -> float:
        """Secondes avant que la clé puisse réessayer (0 si elle le peut)."""
        maintenant = time.monotonic()
        with self._verrou:
            essais = [t for t in self._essais.get(cle, []) if maintenant - t < self.fenetre]
            if len(essais) < self.maxi:
                return 0.0
            return max(0.0, self.fenetre - (maintenant - essais[0]))

    def oublier(self, cle: str) -> None:
        """Efface le compteur d'une clé (connexion réussie)."""
        with self._verrou:
            self._essais.pop(cle, None)


_connexions = Limiteur(int(os.environ.get("MOYEO_CONNEXIONS_MAX") or 20), 300.0)
_partages = Limiteur(60, 60.0)
_codes_ip = Limiteur(20, 60.0)
_orientation = Limiteur(30, 60.0)


def _ip(requete: Request) -> str:
    return requete.client.host if requete.client else "inconnu"


def _limiter_connexion(requete: Request) -> None:
    """Freine le bourrage d'identifiants quand le serveur est exposé sur Internet.

    Seules les tentatives comptent : une connexion réussie remet le compteur à
    zéro, pour qu'une faute de frappe ne bloque pas un élève pendant 5 minutes.
    """
    ip = _ip(requete)
    if _connexions.autoriser(ip):
        return
    reste = int(_connexions.restant(ip)) or 1
    minutes = max(1, (reste + 59) // 60)
    raise HTTPException(
        status_code=429,
        detail=f"Trop de tentatives. Réessaie dans {minutes} minute{'s' if minutes > 1 else ''}.",
        headers={"Retry-After": str(reste)},
    )


def reinitialiser_limites() -> None:
    """Remet à zéro les compteurs de limitation (tests, redémarrage)."""
    for limiteur in (_connexions, _partages, _codes_ip, _orientation):
        limiteur.reinitialiser()


@routeur.post("/session", response_model=SessionReponse)
def ouvrir_session(identifiants: Connexion, requete: Request, reponse: Response) -> SessionReponse:
    _limiter_connexion(requete)
    session = pronote.ouvrir(identifiants.url, identifiants.identifiant, identifiants.mdp)
    _connexions.oublier(_ip(requete))
    session.compte = store.ecrire_compte(
        identifiants.url,
        identifiants.identifiant,
        coffre.chiffrer(identifiants.mdp),
        eleve=session.eleve,
    )
    veille.adopter(session.compte, session.client)
    pronote.enregistrer(session)
    veille.demarrer()
    reponse.set_cookie(
        COOKIE,
        session.jeton,
        max_age=DUREE_SESSION,
        httponly=True,
        samesite="strict",
        secure=requete.url.scheme == "https",
        path="/",
    )
    return SessionReponse(eleve=session.eleve, expire_dans=DUREE_SESSION)


@routeur.delete("/session", status_code=204)
def fermer_session(requete: Request, reponse: Response) -> Response:
    pronote.fermer(_cookie(requete, COOKIE, "cartable_session"))
    reponse.delete_cookie(COOKIE, path="/")
    reponse.delete_cookie("cartable_session", path="/")
    reponse.status_code = 204
    return reponse


@routeur.get("/session", response_model=SessionReponse)
def lire_session(session: pronote.Session = Depends(session_courante)) -> SessionReponse:
    return SessionReponse(
        eleve=session.eleve,
        expire_dans=max(0, int(DUREE_SESSION - session.age)),
    )


@routeur.get("/periodes", response_model=PeriodesReponse)
def lire_periodes(session: pronote.Session = Depends(session_courante)) -> PeriodesReponse:
    return PeriodesReponse(
        periodes=[PeriodeItem(**periode) for periode in pronote.periodes(session)]
    )


@routeur.get("/notes", response_model=NotesReponse)
def lire_notes(
    periode: str | None = Query(default=None, max_length=80),
    session: pronote.Session = Depends(session_courante),
) -> NotesReponse:
    donnees = pronote.notes(session, periode)
    veille.marquer_vues(session.compte, donnees["notes"])
    return NotesReponse(**donnees)


@routeur.get("/notes.csv")
def exporter_notes(session: pronote.Session = Depends(session_courante)) -> Response:
    donnees = pronote.notes(session)
    tampon = io.StringIO()
    plume = csv.writer(tampon, delimiter=";", lineterminator="\r\n")
    plume.writerow(["Matiere", "Note", "Sur", "Sur 20", "Coefficient", "Date", "Moyenne classe", "Commentaire"])
    for note in donnees["notes"]:
        sur = note.get("sur") or 20
        valeur = note.get("note")
        plume.writerow(
            [
                note.get("matiere", ""),
                "" if valeur is None else f"{valeur:g}".replace(".", ","),
                f"{sur:g}".replace(".", ","),
                "" if valeur is None else f"{valeur / sur * 20:.2f}".replace(".", ","),
                "" if note.get("coef") is None else f"{note['coef']:g}".replace(".", ","),
                note.get("date", ""),
                "" if note.get("classe") is None else f"{note['classe']:g}".replace(".", ","),
                note.get("commentaire", ""),
            ]
        )
    contenu = "\ufeff" + tampon.getvalue()
    return Response(
        content=contenu.encode("utf-8"),
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="moyeo-notes.csv"'},
    )


@routeur.get("/absences", response_model=AbsencesReponse)
def lire_absences(session: pronote.Session = Depends(session_courante)) -> AbsencesReponse:
    donnees = pronote.absences(session)
    return AbsencesReponse(
        absences=[Absence(**ligne) for ligne in donnees["absences"]],
        retards=[Retard(**ligne) for ligne in donnees["retards"]],
        punitions=[Punition(**ligne) for ligne in donnees["punitions"]],
    )


@routeur.get("/devoirs", response_model=list[Devoir])
def lire_devoirs(
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> list[Devoir]:
    d, f = _plage(debut, fin)
    devoirs = pronote.devoirs(session, d, f)
    veille.marquer_devoirs_vus(session.compte, devoirs)
    return [Devoir(**devoir) for devoir in devoirs]


@routeur.get("/cours", response_model=list[Cours])
def lire_cours(
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> list[Cours]:
    d, f = _plage(debut, fin)
    return [Cours(**lecon) for lecon in pronote.cours(session, d, f)]


@routeur.get("/cours.ics")
def exporter_cours(
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> Response:
    d, f = _plage(debut, fin)
    contenu = calendrier.generer(pronote.cours(session, d, f), nom="Cours")
    return Response(
        content=contenu.encode("utf-8"),
        media_type="text/calendar; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="moyeo-cours.ics"'},
    )


# Affichables sans risque dans l'onglet ; tout autre type est seulement téléchargé.
_APERCUS = {
    "pdf": "application/pdf",
    "png": "image/png",
    "jpg": "image/jpeg",
    "jpeg": "image/jpeg",
    "gif": "image/gif",
    "webp": "image/webp",
    "txt": "text/plain; charset=utf-8",
}


@routeur.get("/devoirs/fichier")
def lire_fichier(
    date: dt.date,
    devoir: str = Query(pattern=r"^[0-9a-f]{16}$"),
    rang: int = Query(default=0, ge=0, le=100),
    session: pronote.Session = Depends(session_courante),
) -> Response:
    nom, contenu = pronote.fichier(session, date, devoir, rang)
    type_ = _APERCUS.get(nom.rsplit(".", 1)[-1].lower())
    nom = re.sub(r'[\x00-\x1f/\\]', "-", nom)
    return Response(
        content=contenu,
        media_type=type_ or "application/octet-stream",
        headers={
            "Content-Disposition": f"{'inline' if type_ else 'attachment'}; filename*=UTF-8''{quote(nom, safe='')}"
        },
    )


@routeur.get("/conges", response_model=list[Conge])
def lire_conges(session: pronote.Session = Depends(session_courante)) -> list[Conge]:
    return [Conge(**conge) for conge in pronote.conges(session)]


@routeur.get("/menus", response_model=list[Repas])
def lire_menus(
    jour: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> list[Repas]:
    d = _jour(jour, dt.date.today())
    return [Repas(**repas) for repas in pronote.menus(session, d - dt.timedelta(days=d.weekday()))]


@routeur.get("/informations", response_model=list[Information])
def lire_informations(session: pronote.Session = Depends(session_courante)) -> list[Information]:
    return [Information(**info) for info in pronote.informations(session)]


@routeur.get("/informations/texte", response_model=TexteInformation)
def lire_information(
    id: str = Query(min_length=1, max_length=300),
    session: pronote.Session = Depends(session_courante),
) -> TexteInformation:
    return TexteInformation(texte=pronote.texte_information(session, id))


@routeur.get("/etat/carnet", response_model=CarnetVersion)
def lire_carnet(session: pronote.Session = Depends(session_courante)) -> CarnetVersion:
    version, donnees = store.lire_carnet(session.compte)
    return CarnetVersion(version=version, carnet=donnees)


@routeur.put("/etat/carnet", response_model=CarnetVersion)
def ecrire_carnet(
    demande: CarnetVersion,
    session: pronote.Session = Depends(session_courante),
) -> CarnetVersion:
    version = store.ecrire_carnet(session.compte, demande.version, demande.carnet.model_dump())
    if version is None:
        raise HTTPException(status_code=409, detail="Modifié entre-temps dans une autre fenêtre")
    return CarnetVersion(version=version, carnet=demande.carnet)


def _compte(session: pronote.Session) -> dict:
    compte = store.lire_compte(session.compte)
    if compte is None:
        raise HTTPException(status_code=409, detail="Compte PRONOTE introuvable")
    return compte


@routeur.get("/partages", response_model=list[Partage])
def lire_partages(session: pronote.Session = Depends(session_courante)) -> list[Partage]:
    return [Partage(**partage) for partage in store.lister_partages(session.compte)]


@routeur.post("/partages", response_model=PartageCree, status_code=201)
def creer_partage(
    demande: PartageDemande,
    session: pronote.Session = Depends(session_courante),
) -> PartageCree:
    compte = _compte(session)
    jeton, partage = store.creer_partage(
        session.compte, compte["url"], demande.libelle.strip(), demande.jours, demande.notes
    )
    return PartageCree(**partage, jeton=jeton)


@routeur.delete("/partages/{identifiant}", status_code=204)
def revoquer_partage(
    identifiant: str,
    session: pronote.Session = Depends(session_courante),
) -> Response:
    if not store.revoquer_partage(session.compte, identifiant):
        raise HTTPException(status_code=404, detail="Partage introuvable ou déjà révoqué")
    return Response(status_code=204)


def _limiter(jeton: str) -> None:
    if not _partages.autoriser(jeton):
        raise HTTPException(status_code=429, detail="Trop de requêtes, réessaie dans une minute")


def _reponse_partage(partage: dict, debut: str | None, fin: str | None) -> PartageReponse:
    d, f = _plage(debut, fin)
    compte = store.lire_compte(partage["compte"])
    if compte is None:
        raise HTTPException(status_code=404, detail="Compte du partage introuvable")
    try:
        client = veille.client_compte(compte)
        lecons = pronote.cours_partage(client, d, f)
        moyennes: list[Moyenne] = []
        if partage["notes"]:
            moyennes = [
                Moyenne(**ligne) for ligne in _moyennes(pronote.notes_compte(client)["notes"])
            ]
    except Exception as erreur:
        raise HTTPException(
            status_code=503, detail="Emploi du temps temporairement indisponible"
        ) from erreur
    return PartageReponse(
        libelle=partage["libelle"],
        expire=partage["expire"],
        eleve=pronote.nom_affiche(client),
        cours=[PartageCours(**lecon) for lecon in lecons],
        moyennes=moyennes,
    )


@routeur.get("/partage/code/{code}/calendrier.ics")
def calendrier_partage(
    code: str,
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
) -> Response:
    _limiter(f"code:{code}")
    partage = store.lire_partage_par_code(code)
    if partage is None:
        raise HTTPException(status_code=404, detail="Code de partage invalide ou expiré")
    reponse = _reponse_partage(partage, debut, fin)
    contenu = calendrier.generer(
        [lecon.model_dump() for lecon in reponse.cours],
        nom=f"Moyeo · {reponse.eleve or reponse.libelle or code}",
    )
    return Response(
        content=contenu.encode("utf-8"),
        media_type="text/calendar; charset=utf-8",
        headers={"Content-Disposition": f'inline; filename="moyeo-{code}.ics"'},
    )


@routeur.get("/partage/code/{code}", response_model=PartageReponse)
def lire_partage_code(
    code: str,
    requete: Request,
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
) -> PartageReponse:
    _limiter(f"code:{code}")
    if not _codes_ip.autoriser(_ip(requete)):
        raise HTTPException(status_code=429, detail="Trop de codes essayés, réessaie dans une minute")
    partage = store.lire_partage_par_code(code)
    if partage is None:
        raise HTTPException(status_code=404, detail="Code de partage invalide ou expiré")
    return _reponse_partage(partage, debut, fin)


@routeur.get("/partage/{jeton}", response_model=PartageReponse)
def lire_partage(
    jeton: str,
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
) -> PartageReponse:
    _limiter(jeton)
    partage = store.lire_partage(jeton)
    if partage is None:
        raise HTTPException(status_code=404, detail="Lien de partage invalide ou expiré")
    return _reponse_partage(partage, debut, fin)


_CODE_AUTO = re.compile(r"^Code \d{6}$")


def _nom_compte(compte: dict | None) -> str:
    if not compte:
        return ""
    return (compte.get("eleve") or compte.get("identifiant") or "").strip()


def _nom_ami(ami: dict) -> str:
    """Nom affiché d'un ami : son nom PRONOTE plutôt que « Code 123456 »."""
    libelle = (ami.get("libelle") or "").strip()
    if libelle and not _CODE_AUTO.match(libelle):
        return libelle
    code = ami.get("code") or ""
    if code:
        partage = store.lire_partage_par_code(code)
        if partage is not None:
            nom = _nom_compte(store.lire_compte(partage["compte"]))
            if nom:
                return nom
    return libelle or (f"Code {code}" if code else (ami.get("url") or ""))


def _partage_personnel(session: pronote.Session) -> dict:
    """Code de partage actif du compte, créé au besoin pour le lien réciproque."""
    partage = store.partage_actif(session.compte)
    if partage is not None:
        return partage
    _, cree = store.creer_partage(session.compte, "", session.eleve, 30, False)
    return cree


def _ajouter_reciproque(session: pronote.Session, compte_ami: str) -> None:
    """L'ami ajouté reçoit le compte courant dans sa liste, s'il l'accepte."""
    if not compte_ami:
        return
    prefs = store.lire_prefs(compte_ami)
    if prefs.get("liensReciproques") is False:
        return
    mon = _partage_personnel(session)
    code = mon.get("code") or ""
    if not code:
        return
    existant = store.ami_par_code(compte_ami, code)
    identifiant = existant["id"] if existant else secrets.token_hex(8)
    store.ecrire_ami(
        compte_ami,
        identifiant,
        session.eleve,
        "",
        "",
        bool(mon.get("notes")),
        code,
    )
    liens.oublier(identifiant)


@routeur.get("/amis", response_model=list[Ami])
def lire_amis(session: pronote.Session = Depends(session_courante)) -> list[Ami]:
    resultat = []
    for ami in store.lister_amis(session.compte):
        nom = _nom_ami(ami)
        if nom != ami["libelle"]:
            store.ecrire_ami(
                session.compte,
                ami["id"],
                nom,
                ami["url"],
                ami["jeton"],
                ami["notes"],
                ami.get("code", ""),
            )
            liens.oublier(ami["id"])
        resultat.append(
            Ami(
                id=ami["id"],
                libelle=nom,
                url=ami["url"],
                notes=ami["notes"],
                cree=ami["cree"],
                maj=ami["maj"],
                code=ami.get("code", ""),
            )
        )
    return resultat


@routeur.post("/amis", response_model=Ami, status_code=201)
def ajouter_ami(
    demande: AmiDemande,
    session: pronote.Session = Depends(session_courante),
) -> Ami:
    identifiant = secrets.token_hex(8)
    if demande.code:
        partage = store.lire_partage_par_code(demande.code)
        if partage is None:
            raise HTTPException(status_code=404, detail="Code inconnu ou expiré")
        if partage["compte"] == session.compte:
            raise HTTPException(status_code=409, detail="C'est ton propre code de partage")
        url, jeton, code = "", "", demande.code
        nom = _nom_compte(store.lire_compte(partage["compte"]))
        libelle = demande.libelle.strip() or nom or f"Code {demande.code}"
        existant = store.ami_par_code(session.compte, code)
        if existant is not None:
            identifiant = existant["id"]
    else:
        try:
            url, jeton = liens.analyser_lien(demande.lien)
        except liens.LienInvalide as erreur:
            raise HTTPException(status_code=422, detail=str(erreur)) from erreur
        code = ""
        libelle = demande.libelle.strip() or url.replace("https://", "").replace("http://", "")
    store.ecrire_ami(session.compte, identifiant, libelle, url, jeton, demande.notes, code)
    liens.oublier(identifiant)
    if demande.code:
        _ajouter_reciproque(session, partage["compte"])
    return Ami(id=identifiant, libelle=libelle, url=url, notes=demande.notes, code=code)


@routeur.put("/amis/{identifiant}", response_model=Ami)
def modifier_ami(
    identifiant: str,
    demande: AmiNotes,
    session: pronote.Session = Depends(session_courante),
) -> Ami:
    for ami in store.lister_amis(session.compte):
        if ami["id"] != identifiant:
            continue
        store.ecrire_ami(
            session.compte,
            identifiant,
            ami["libelle"],
            ami["url"],
            ami["jeton"],
            demande.notes,
            ami.get("code", ""),
        )
        liens.oublier(identifiant)
        return Ami(
            id=identifiant,
            libelle=ami["libelle"],
            url=ami["url"],
            notes=demande.notes,
            cree=ami["cree"],
            maj=ami["maj"],
            code=ami.get("code", ""),
        )
    raise HTTPException(status_code=404, detail="Ami introuvable")


@routeur.delete("/amis/{identifiant}", status_code=204)
def supprimer_ami(
    identifiant: str,
    session: pronote.Session = Depends(session_courante),
) -> Response:
    if not store.supprimer_ami(session.compte, identifiant):
        raise HTTPException(status_code=404, detail="Ami introuvable")
    liens.oublier(identifiant)
    return Response(status_code=204)


@routeur.get("/amis/emplois", response_model=AmisEmplois)
def lire_emplois_amis(
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> AmisEmplois:
    d, f = _plage(debut, fin)
    donnees = liens.emplois(store.lister_amis(session.compte), str(d), str(f))
    return AmisEmplois(amis=[AmiEmploi(**entree) for entree in donnees])


@routeur.get("/amis/classement", response_model=Classement)
def lire_classement(
    debut: str | None = Query(default=None),
    fin: str | None = Query(default=None),
    session: pronote.Session = Depends(session_courante),
) -> Classement:
    d, f = _plage(debut, fin)
    mes_moyennes = _moyennes(pronote.notes(session)["notes"])
    matieres, ignores = liens.classement(
        session.eleve, mes_moyennes, store.lister_amis(session.compte), str(d), str(f)
    )
    return Classement(
        matieres=[
            ClassementMatiere(
                matiere=entree["matiere"],
                rangs=[RangLigne(**ligne) for ligne in entree["rangs"]],
            )
            for entree in matieres
        ],
        ignores=ignores,
    )


@routeur.get("/etat", response_model=EtatReponse)
def lire_etat(session: pronote.Session = Depends(session_courante)) -> EtatReponse:
    compte = _compte(session)
    return EtatReponse(
        prefs=store.lire_prefs(session.compte),
        devoirs_faits=store.lire_devoirs(session.compte),
        abonnes=push.compter(session.compte),
        veille=bool(compte.get("veille")),
    )


@routeur.put("/etat/prefs", response_model=EtatReponse)
def ecrire_prefs(
    prefs: Prefs,
    session: pronote.Session = Depends(session_courante),
) -> EtatReponse:
    store.ecrire_prefs(session.compte, prefs.model_dump())
    return lire_etat(session)


@routeur.put("/etat/devoirs", response_model=EtatReponse)
def ecrire_devoir(
    devoir: DevoirFait,
    session: pronote.Session = Depends(session_courante),
) -> EtatReponse:
    store.ecrire_devoir(session.compte, devoir.cle, devoir.fait)
    return lire_etat(session)


@routeur.get("/notes/revelees", response_model=NotesRevelees)
def lire_notes_revelees(
    session: pronote.Session = Depends(session_courante),
) -> NotesRevelees:
    return NotesRevelees(signatures=store.notes_revelees(session.compte))


@routeur.put("/notes/revelees", response_model=NotesRevelees)
def ecrire_notes_revelees(
    demande: NotesRevelees,
    session: pronote.Session = Depends(session_courante),
) -> NotesRevelees:
    store.marquer_notes_revelees(session.compte, demande.signatures)
    return NotesRevelees(signatures=store.notes_revelees(session.compte))


@routeur.get("/push/cle", response_model=ClePush)
def cle_push(session: pronote.Session = Depends(session_courante)) -> ClePush:
    return ClePush(cle=push.cle_publique(), abonnes=push.compter(session.compte))


@routeur.post("/push/abonnement", response_model=ClePush)
def abonner(
    abonnement: Abonnement,
    session: pronote.Session = Depends(session_courante),
) -> ClePush:
    total = push.enregistrer(session.compte, abonnement.model_dump(), abonnement.appareil)
    return ClePush(cle=push.cle_publique(), abonnes=total)


@routeur.delete("/push/abonnement", response_model=ClePush)
def desabonner(
    endpoint: str = Query(min_length=8),
    session: pronote.Session = Depends(session_courante),
) -> ClePush:
    return ClePush(cle=push.cle_publique(), abonnes=push.supprimer(session.compte, endpoint))


@routeur.post("/push/test")
def tester_push(session: pronote.Session = Depends(session_courante)) -> dict[str, object]:
    envoyes = push.envoyer(
        session.compte,
        "Moyeo",
        "Les notifications fonctionnent.",
        url="/",
        tag="test",
    )
    return {"envoyes": envoyes, "abonnes": push.compter(session.compte)}


@routeur.post("/veille/verifier")
def verifier_veille(session: pronote.Session = Depends(session_courante)) -> dict[str, object]:
    return {"nouvelles": veille.verifier_compte(_compte(session))}


@routeur.delete("/compte", status_code=204)
def supprimer_compte(
    reponse: Response,
    session: pronote.Session = Depends(session_courante),
) -> Response:
    """Efface le compte et toutes ses données, puis ferme la session."""
    pronote.fermer(session.jeton)
    store.supprimer_compte(session.compte)
    veille.oublier(session.compte)
    reponse.delete_cookie(COOKIE, path="/")
    reponse.status_code = 204
    return reponse


def admin_courant(requete: Request) -> None:
    if not admin.valide(_cookie(requete, COOKIE_ADMIN, "cartable_admin")):
        raise HTTPException(status_code=401, detail="Accès administrateur requis")


@routeur.post("/admin/session", response_model=AdminSession)
def ouvrir_admin(demande: AdminConnexion, requete: Request, reponse: Response) -> AdminSession:
    _limiter_connexion(requete)
    if not admin.verifier(demande.motdepasse):
        raise HTTPException(status_code=401, detail="Mot de passe administrateur incorrect")
    reponse.set_cookie(
        COOKIE_ADMIN,
        admin.ouvrir(),
        max_age=admin.DUREE,
        httponly=True,
        samesite="strict",
        secure=requete.url.scheme == "https",
        path="/",
    )
    return AdminSession(connecte=True)


@routeur.get("/admin/session", response_model=AdminSession)
def lire_admin(requete: Request) -> AdminSession:
    return AdminSession(connecte=admin.valide(_cookie(requete, COOKIE_ADMIN, "cartable_admin")))


@routeur.delete("/admin/session", status_code=204)
def fermer_admin(requete: Request, reponse: Response) -> Response:
    admin.fermer(_cookie(requete, COOKIE_ADMIN, "cartable_admin"))
    reponse.delete_cookie(COOKIE_ADMIN, path="/")
    reponse.delete_cookie("cartable_admin", path="/")
    reponse.status_code = 204
    return reponse


@routeur.get("/admin/comptes", response_model=AdminReponse)
def lire_admin_comptes(_: None = Depends(admin_courant)) -> AdminReponse:
    lignes = store.statistiques_comptes()
    comptes = [
        AdminCompte(
            id=ligne["id"],
            eleve=ligne["eleve"] or ligne["identifiant"],
            identifiant=ligne["identifiant"],
            hote=urlparse(ligne["url"]).netloc,
            cree=ligne["cree"],
            maj=ligne["maj"],
            veille=bool(ligne["veille"]),
            partages=ligne["partages"],
            amis=ligne["amis"],
            abonnes=ligne["abonnes"],
            erreur=ligne.get("erreur") or "",
            erreur_le=ligne.get("erreur_le") or "",
        )
        for ligne in lignes
    ]
    return AdminReponse(
        total=len(comptes),
        partages=sum(compte.partages for compte in comptes),
        amis=sum(compte.amis for compte in comptes),
        abonnes=sum(compte.abonnes for compte in comptes),
        comptes=comptes,
    )


@routeur.delete("/admin/comptes/{identifiant}", status_code=204)
def supprimer_admin_compte(identifiant: str, _: None = Depends(admin_courant)) -> Response:
    if not store.supprimer_compte(identifiant):
        raise HTTPException(status_code=404, detail="Compte introuvable")
    veille.oublier(identifiant)
    return Response(status_code=204)


@routeur.get("/orientation", response_model=OrientationReponse)
def chercher_orientation(
    requete: Request,
    q: str = Query(min_length=2, max_length=80),
    limite: int = Query(default=15, ge=1, le=30),
) -> OrientationReponse:
    if not _orientation.autoriser(_ip(requete)):
        raise HTTPException(status_code=429, detail="Trop de recherches, réessaie dans une minute")
    try:
        resultats = orientation.chercher(q, limite)
    except orientation.SourceIndisponible as erreur:
        raise HTTPException(status_code=502, detail=str(erreur)) from erreur
    return OrientationReponse(
        requete=q,
        resultats=[Formation(**ligne) for ligne in resultats],
    )


@routeur.get("/sante")
def sante() -> dict[str, object]:
    from . import __version__

    return {"ok": True, "version": __version__}
