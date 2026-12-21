"""Vrai serveur Moyeo, faux PRONOTE : pour essayer l'application iOS sans compte.

    python ios/serveur-factice.py [--host 0.0.0.0] [--port 8765]

N'importe quel identifiant fonctionne avec le mot de passe « secret ». Le mot de
passe administrateur est « admin-factice ». Les données vont dans un dossier
temporaire, jamais dans data/.
"""
from __future__ import annotations

import argparse
import datetime as dt
import os
import sys
import tempfile
from pathlib import Path
from types import SimpleNamespace as Objet

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ["MOYEO_ADMIN_MOTDEPASSE"] = "admin-factice"

import pronotepy  # noqa: E402
import uvicorn  # noqa: E402

from moyeo import config  # noqa: E402


def _jour(decalage: int) -> dt.date:
    return dt.date.today() + dt.timedelta(days=decalage)


def _note(matiere: str, valeur: str, classe: str, decalage: int, coef: str = "1") -> Objet:
    return Objet(
        id=None, subject=Objet(name=matiere), grade=valeur, out_of="20", coefficient=coef,
        date=_jour(decalage), is_bonus=False, is_optionnal=False, average=classe, comment="",
    )


class FauxClient:
    logged_in = True

    def __init__(self, url: str, username: str = "", password: str = "") -> None:
        if password != "secret":
            raise ValueError("Identifiants incorrects")
        self.username = username
        self.info = Objet(name=f"FACTICE {username.capitalize()}")
        self.periods = [self._periode("Trimestre 1 + été", -90, -1), self._periode("Trimestre 2", 0, 90)]
        self.current_period = self.periods[1]

    @staticmethod
    def _periode(nom: str, debut: int, fin: int) -> Objet:
        absence = Objet(
            from_date=dt.datetime.combine(_jour(-6), dt.time(8)), to_date=dt.datetime.combine(_jour(-6), dt.time(12)),
            justified=True, hours="4h00", days=0, reasons=["Maladie"],
        )
        return Objet(
            name=nom, start=_jour(debut), end=_jour(fin), absences=[absence], delays=[], punishments=[],
            grades=[_note("MATHEMATIQUES", "14,5", "11", -9, "0,5"), _note("ANGLAIS", "16", "13", -4),
                    _note("PHYSIQUE-CHIMIE", "Absent", "12", -1)],
        )

    def session_check(self) -> bool:
        return True

    def lessons(self, debut: dt.date, fin: dt.date) -> list[Objet]:
        sortie = []
        for ecart in range((fin - debut).days + 1):
            jour = debut + dt.timedelta(days=ecart)
            for heure, matiere, annule in ((9, "MATHEMATIQUES", False), (10, "ANGLAIS", False), (14, "HISTOIRE", True)):
                sortie.append(Objet(
                    subject=Objet(name=matiere), start=dt.datetime.combine(jour, dt.time(heure)),
                    end=dt.datetime.combine(jour, dt.time(heure + 1)), classroom="A04", canceled=annule,
                    test=heure == 10 and ecart % 4 == 2, teacher_name="M. Petit",
                ))
        return sortie

    def homework(self, debut: dt.date, fin: dt.date) -> list[Objet]:
        return [
            Objet(subject=Objet(name="MATHEMATIQUES"), description="Contrôle sur les fonctions", date=_jour(2), done=False, files=[]),
            Objet(subject=Objet(name="ANGLAIS"), description="Lire le chapitre 4", date=_jour(1), done=False, files=[]),
        ]


def main() -> None:
    parseur = argparse.ArgumentParser(description=__doc__)
    parseur.add_argument("--host", default="127.0.0.1")
    parseur.add_argument("--port", type=int, default=8765)
    args = parseur.parse_args()

    with tempfile.TemporaryDirectory(prefix="moyeo-factice-") as dossier:
        config.DONNEES = Path(dossier)
        config.BASE = config.DONNEES / "moyeo.sqlite3"
        config.VAPID = config.DONNEES / "vapid.pem"
        config.SECRET = config.DONNEES / "secret.key"
        config.ADMIN_FICHIER = config.DONNEES / "admin.key"
        pronotepy.Client = FauxClient

        from moyeo.server import create_app

        print(f"Moyeo factice sur http://{args.host}:{args.port} (mot de passe : secret)")
        uvicorn.run(create_app(), host=args.host, port=args.port, log_level="warning")


if __name__ == "__main__":
    main()
