"""Schémas d'entrée et de sortie de l'API."""
from __future__ import annotations

from typing import Any

from pydantic import BaseModel, Field, field_validator, model_validator


class Connexion(BaseModel):
    url: str = Field(min_length=8, max_length=500)
    identifiant: str = Field(min_length=1, max_length=200)
    mdp: str = Field(min_length=1, max_length=500)

    @field_validator("url")
    @classmethod
    def https_uniquement(cls, valeur: str) -> str:
        if not valeur.startswith("https://"):
            raise ValueError("L'adresse doit commencer par https://")
        return valeur


class Periode(BaseModel):
    nom: str
    debut: str
    fin: str


class Note(BaseModel):
    id: str | None = None
    matiere: str
    note: float | None = None
    sur: float | None = None
    coef: float | None = None
    date: str
    bonus: bool = False
    classe: float | None = None
    commentaire: str = ""


class NotesReponse(BaseModel):
    periode: Periode | None = None
    notes: list[Note] = Field(default_factory=list)


class PeriodeItem(BaseModel):
    nom: str
    debut: str
    fin: str
    courante: bool = False


class PeriodesReponse(BaseModel):
    periodes: list[PeriodeItem] = Field(default_factory=list)


class Absence(BaseModel):
    debut: str
    fin: str
    justifiee: bool = False
    heures: str = ""
    jours: int = 0
    motifs: list[str] = Field(default_factory=list)


class Retard(BaseModel):
    date: str
    minutes: int = 0
    justifie: bool = False
    motifs: list[str] = Field(default_factory=list)


class Punition(BaseModel):
    date: str = ""
    motifs: list[str] = Field(default_factory=list)
    fait: bool = False


class AbsencesReponse(BaseModel):
    absences: list[Absence] = Field(default_factory=list)
    retards: list[Retard] = Field(default_factory=list)
    punitions: list[Punition] = Field(default_factory=list)


class Fichier(BaseModel):
    nom: str
    url: str


class Devoir(BaseModel):
    matiere: str
    texte: str = ""
    date: str
    fait: bool = False
    fichiers: list[Fichier] = Field(default_factory=list)


class Cours(BaseModel):
    matiere: str
    debut: str
    fin: str
    salle: str = ""
    annule: bool = False
    controle: bool = False
    prof: str = ""


class SessionReponse(BaseModel):
    eleve: str
    expire_dans: int


class Prefs(BaseModel):
    objectif: float = Field(default=14, ge=0, le=20)

    model_config = {"extra": "allow"}


class DevoirFait(BaseModel):
    cle: str = Field(min_length=1, max_length=400)
    fait: bool


class Abonnement(BaseModel):
    endpoint: str = Field(min_length=8, max_length=1000)
    keys: dict[str, str]
    appareil: str = ""

    model_config = {"extra": "allow"}


class ClePush(BaseModel):
    cle: str
    abonnes: int


class Formation(BaseModel):
    formation: str = ""
    etablissement: str = ""
    ville: str = ""
    taux_acces: float | None = None
    mention_bien: float | None = None
    mention_tres_bien: float | None = None
    session: str = ""


class OrientationReponse(BaseModel):
    requete: str
    resultats: list[Formation] = Field(default_factory=list)


class EtatReponse(BaseModel):
    prefs: dict[str, Any] = Field(default_factory=dict)
    devoirs_faits: dict[str, bool] = Field(default_factory=dict)
    abonnes: int = 0
    veille: bool = False


class NotesRevelees(BaseModel):
    signatures: list[str] = Field(default_factory=list)


class PartageDemande(BaseModel):
    libelle: str = Field(default="", max_length=80)
    jours: int = Field(default=7, ge=1, le=60)
    notes: bool = False


class Partage(BaseModel):
    id: str
    libelle: str = ""
    expire: str
    cree: str
    revoque: bool = False
    notes: bool = False
    code: str = ""


class PartageCree(Partage):
    jeton: str


class PartageCours(BaseModel):
    matiere: str
    debut: str
    fin: str
    salle: str = ""
    prof: str = ""
    classe: str = ""
    annule: bool = False
    controle: bool = False
    absent: bool = False


class Moyenne(BaseModel):
    matiere: str
    moyenne: float | None = None
    sur: float = 20


class PartageReponse(BaseModel):
    libelle: str = ""
    expire: str
    eleve: str = ""
    cours: list[PartageCours] = Field(default_factory=list)
    moyennes: list[Moyenne] = Field(default_factory=list)


class AmiDemande(BaseModel):
    lien: str = Field(default="", max_length=1000)
    code: str = Field(default="", max_length=12)
    libelle: str = Field(default="", max_length=80)
    notes: bool = False

    @field_validator("code")
    @classmethod
    def code_valide(cls, valeur: str) -> str:
        valeur = (valeur or "").strip()
        if valeur and (len(valeur) != 6 or not valeur.isdigit()):
            raise ValueError("Le code doit contenir 6 chiffres")
        return valeur

    @field_validator("lien")
    @classmethod
    def lien_ou_code(cls, valeur: str) -> str:
        return (valeur or "").strip()

    @model_validator(mode="after")
    def code_ou_lien_requis(self) -> AmiDemande:
        if not self.code and not self.lien:
            raise ValueError("Indique un code à 6 chiffres ou un lien de partage")
        return self


class AmiNotes(BaseModel):
    notes: bool = False


class Ami(BaseModel):
    id: str
    libelle: str = ""
    url: str
    notes: bool = False
    cree: str = ""
    maj: str = ""
    code: str = ""


class AmiEmploi(BaseModel):
    id: str
    libelle: str = ""
    eleve: str = ""
    erreur: str = ""
    cours: list[PartageCours] = Field(default_factory=list)


class AmisEmplois(BaseModel):
    amis: list[AmiEmploi] = Field(default_factory=list)


class RangLigne(BaseModel):
    nom: str
    moyenne: float | None = None
    moi: bool = False


class ClassementMatiere(BaseModel):
    matiere: str
    rangs: list[RangLigne] = Field(default_factory=list)


class Classement(BaseModel):
    matieres: list[ClassementMatiere] = Field(default_factory=list)
    ignores: list[str] = Field(default_factory=list)


class AdminConnexion(BaseModel):
    motdepasse: str = Field(min_length=1, max_length=200)


class AdminSession(BaseModel):
    connecte: bool = False


class AdminCompte(BaseModel):
    id: str
    eleve: str = ""
    identifiant: str = ""
    hote: str = ""
    cree: str = ""
    maj: str = ""
    veille: bool = True
    partages: int = 0
    amis: int = 0
    abonnes: int = 0
    erreur: str = ""
    erreur_le: str = ""


class AdminReponse(BaseModel):
    total: int = 0
    partages: int = 0
    amis: int = 0
    abonnes: int = 0
    comptes: list[AdminCompte] = Field(default_factory=list)
