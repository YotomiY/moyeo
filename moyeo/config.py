"""Chemins et constantes partagés."""
from __future__ import annotations

import os
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent
WEB = RACINE / "web"
DONNEES = RACINE / "data"
BASE = DONNEES / "moyeo.sqlite3"

COOKIE = "moyeo_session"
COOKIE_ADMIN = "moyeo_admin"
DUREE_SESSION = 30 * 86400
JOURS_MAX = 62
VAPID = DONNEES / "vapid.pem"
SECRET = DONNEES / "secret.key"
ADMIN_FICHIER = DONNEES / "admin.key"
VEILLE_INTERVALLE = 900

# Sujet VAPID : un mailto: ou une URL de contact. Les services de push
# refusent parfois « localhost », d'où la possibilité de le remplacer.
VAPID_SUJET = (os.environ.get("MOYEO_VAPID_SUJET") or "").strip() or "mailto:moyeo@example.com"

# Rétention des signatures de notes déjà vues (évite une table infinie).
NOTES_VUES_JOURS = int(os.environ.get("MOYEO_NOTES_VUES_JOURS") or 400)

# Limite de la recherche Parcoursup (proxy public).
ORIENTATION_MAX = 30
ORIENTATION_FENETRE = 60.0
ORIENTATION_QUOTA = 30
