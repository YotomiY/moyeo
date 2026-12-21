#!/usr/bin/env bash
# Sauvegarde cohérente de la base Moyeo (SQLite en mode WAL).
# Usage : ./deploy/sauvegarde.sh [dossier_destination]
set -euo pipefail

SOURCE="${MOYEO_BASE:-/opt/moyeo/data/moyeo.sqlite3}"
DESTINATION="${1:-$HOME/sauvegardes-moyeo}"
GARDER="${MOYEO_SAUVEGARDES:-14}"

if [ ! -f "$SOURCE" ]; then
  echo "Base introuvable : $SOURCE" >&2
  exit 1
fi

mkdir -p "$DESTINATION"
horodatage="$(date +%Y%m%d-%H%M%S)"
cible="$DESTINATION/moyeo-$horodatage.sqlite3"

# .backup est sûr même pendant une écriture, contrairement à cp.
python3 - "$SOURCE" "$cible" <<'PY'
import sqlite3, sys
source, cible = sys.argv[1], sys.argv[2]
with sqlite3.connect(source) as entree, sqlite3.connect(cible) as sortie:
    entree.backup(sortie)
PY

gzip -f "$cible"
echo "Sauvegarde : $cible.gz"

# Ne garde que les N plus récentes.
ls -1t "$DESTINATION"/moyeo-*.sqlite3.gz 2>/dev/null | tail -n "+$((GARDER + 1))" | while read -r vieux; do
  rm -f -- "$vieux"
done
