"""Rappels à heure fixe et alertes de changement d'emploi du temps."""
from __future__ import annotations

import datetime as dt

import pytest

import moyeo.config as config
import moyeo.rappels as rappels
import moyeo.store as store
import moyeo.veille as veille

JOUR = "2027-01-04"
COMPTE = {"id": "c1"}


def cours(heure, matiere="Maths", jour=JOUR, annule=False, salle="A04", controle=False):
    return {
        "debut": f"{jour}T{heure}:00", "fin": f"{jour}T23:00:00", "matiere": matiere,
        "salle": salle, "annule": annule, "controle": controle,
    }


REVEIL = {"actif": True, "preparation": 45, "trajet": 20, "depart": True, "sautes": []}
PLAN = {
    "matiere": "SVT", "texte": "", "date": "2027-01-06", "minutes": 30, "heure": 18 * 60,
    "seances": [{"jour": JOUR, "faite": False}],
}


@pytest.fixture(autouse=True)
def envois(tmp_path, monkeypatch):
    monkeypatch.setattr(config, "BASE", tmp_path / "rappels.sqlite3")
    store.init()
    veille.oublier()
    rappels._envoyes.clear()
    rappels._pauses.clear()
    liste = []
    monkeypatch.setattr(
        rappels.push, "envoyer", lambda compte, titre, corps, **k: liste.append((titre, corps)) or 1
    )
    monkeypatch.setattr(veille, "emploi", lambda compte: [cours("09:00")])
    yield liste
    veille.oublier()


def a(heure, carnet):
    h, m = map(int, heure.split(":"))
    return rappels.du_compte(COMPTE, carnet, dt.datetime(2027, 1, 4, h, m))


def test_reveil_et_depart_une_seule_fois(envois):
    carnet = {"reveil": REVEIL}
    assert a("07:54", carnet) == 0
    assert a("07:55", carnet) == 1
    assert a("07:56", carnet) == 0
    assert a("08:41", carnet) == 1
    assert envois == [
        ("Debout !", "Maths à 09:00, salle A04. Départ à 08:40."),
        ("C'est l'heure de partir", "Maths à 09:00, salle A04."),
    ]


def test_premier_cours_annule_decale_le_reveil():
    prevus = rappels.matin({"reveil": REVEIL}, [cours("08:00", annule=True), cours("10:00")], JOUR)
    assert [r.minute for r in prevus] == [8 * 60 + 55, 9 * 60 + 40]


def test_matin_saute_ou_sans_cours():
    assert rappels.matin({"reveil": {**REVEIL, "sautes": [JOUR]}}, [cours("09:00")], JOUR) == []
    assert rappels.matin({"reveil": REVEIL}, [cours("09:00", annule=True)], JOUR) == []


def test_revision(envois):
    assert a("18:00", {"plans": [PLAN]}) == 1
    assert envois == [("Révision : SVT", "30 min pour ton contrôle dans 2 jours.")]
    faite = {**PLAN, "seances": [{"jour": JOUR, "faite": True}]}
    assert rappels.revisions({"plans": [faite]}, JOUR) == []


def test_pronote_en_panne_n_empeche_pas_les_revisions(envois, monkeypatch):
    essais = []

    def panne(compte):
        essais.append(1)
        raise RuntimeError("connexion refusée")

    monkeypatch.setattr(veille, "emploi", panne)
    carnet = {"reveil": REVEIL, "plans": [{**PLAN, "heure": 9 * 60}]}
    assert a("09:00", carnet) == 1
    assert a("09:01", carnet) == 0
    assert len(essais) == 1, "PRONOTE n'est pas rappelé pendant la pause"


def test_resume_du_soir():
    devoirs = [
        {"matiere": "Maths", "texte": "Contrôle de géométrie", "date": JOUR},
        {"matiere": "Anglais", "texte": "Lire", "date": JOUR},
    ]
    assert rappels.pour_demain(devoirs, [cours("09:00")], JOUR) == (
        "Contrôle : Maths. 1 devoir à rendre : Anglais. Premier cours à 09:00."
    )
    assert rappels.pour_demain([], [cours("09:00")], JOUR) == ""


def test_changements_d_emploi_du_temps():
    base = dt.date.fromisoformat(JOUR)
    avant = [cours("09:00"), cours("10:00", "SVT"), cours("11:00", "EPS", annule=True)]
    apres = [
        cours("09:00", annule=True), cours("10:00", "SVT", salle="B12"), cours("11:00", "EPS"),
        cours("14:00", "Latin"), cours("08:00", "Grec", jour="2027-01-12"),
    ]
    assert [(t, c) for _, t, c in veille.changements(avant, apres, base)] == [
        ("Cours annulé", "Maths, aujourd'hui à 09:00"),
        ("Changement de salle", "SVT, aujourd'hui à 10:00 : salle B12"),
        ("Cours rétabli", "EPS, aujourd'hui à 11:00"),
        ("Cours ajouté", "Latin, aujourd'hui à 14:00"),
    ]
    assert veille.changements([], apres, base) == [], "première lecture : rien à annoncer"
