"""Vrai serveur Moyeo, faux PRONOTE : pour essayer l'application iOS sans compte.

    python ios/serveur-factice.py [--host 0.0.0.0] [--port 8765]

N'importe quel identifiant fonctionne avec le mot de passe « secret ». Le mot de
passe administrateur est « admin-factice ». Les données vont dans un dossier
temporaire, jamais dans data/.
"""
from __future__ import annotations

import argparse
import os
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ["MOYEO_ADMIN_MOTDEPASSE"] = "admin-factice"

import pronote_factice  # noqa: E402
import pronotepy  # noqa: E402
import uvicorn  # noqa: E402

from moyeo import config  # noqa: E402

PORT_PRONOTE = 8766
VraiClient = pronotepy.Client


def _client(url: str, username: str = "", password: str = "") -> VraiClient:
    """Le vrai pronotepy, dirigé vers le faux PRONOTE quelle que soit l'adresse."""
    return VraiClient(f"http://127.0.0.1:{PORT_PRONOTE}/pronote/eleve.html", username, password)


def _adresse_https(app):
    """Le serveur exige https:// ; l'application de test ouvre le faux PRONOTE en http."""

    async def enveloppe(scope, receive, send):
        async def recevoir():
            message = await receive()
            if message.get("body"):
                corps = message["body"].replace(b"\\/", b"/")
                message["body"] = corps.replace(b"http://127.0.0.1:8766/", b"https://pronote.factice/")
            return message

        await app(scope, recevoir if scope["type"] == "http" else receive, send)

    return enveloppe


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
        pronotepy.Client = _client
        pronote_factice.lancer(PORT_PRONOTE, args.host)
        # Sans chiffrement ni compression, comme les PRONOTE plus anciens.
        pronote_factice.lancer(PORT_PRONOTE + 1, args.host, chiffre=False, compresse=False)
        pronote_factice.lancer(PORT_PRONOTE + 2, args.host, compresse=False)

        from moyeo.server import create_app

        print(f"PRONOTE factice sur http://{args.host}:{PORT_PRONOTE}/pronote/eleve.html")
        print(f"Moyeo factice sur http://{args.host}:{args.port} (mot de passe : secret)")
        uvicorn.run(_adresse_https(create_app()), host=args.host, port=args.port, log_level="warning")


if __name__ == "__main__":
    main()
