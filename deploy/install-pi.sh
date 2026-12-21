#!/usr/bin/env bash
# Installation de Moyeo sur Raspberry Pi OS (Debian), testée pour un Pi 3B.
# À lancer en root depuis la racine du dépôt :
#   sudo bash deploy/install-pi.sh
#
# Le Pi 3B est un ARMv7 32 bits avec 1 Go de RAM : ce script installe un
# uvicorn sans extras compilés et agrandit le swap pour que pip puisse
# construire les roues qui n'existent pas en binaire.
set -euo pipefail

DEST=/opt/moyeo
UTILISATEUR=moyeo
SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWAP_MO=1024
MODE="${1:-install}"

if [ "$MODE" = "--update" ] || [ "$MODE" = "update" ]; then
  echo "==> Mise à jour de $DEST (données conservées)"
  if [ ! -d "$DEST" ]; then
    echo "    $DEST absent : lance d'abord l'installation complète." >&2
    exit 1
  fi

  echo "==> Sauvegarde de la base"
  MOYEO_BASE="$DEST/data/moyeo.sqlite3" bash "$SOURCE/deploy/sauvegarde.sh" "$HOME/sauvegardes-moyeo" || true

  echo "==> Copie des fichiers"
  for element in app.py moyeo web requirements.txt requirements-pi.txt LISEZMOI.txt pyproject.toml; do
    [ -e "$SOURCE/$element" ] || continue
    rm -rf "${DEST:?}/$element"
    cp -r "$SOURCE/$element" "$DEST/"
  done
  mkdir -p "$DEST/deploy"
  cp -r "$SOURCE/deploy/." "$DEST/deploy/"

  echo "==> Dépendances"
  "$DEST/.venv/bin/pip" install --quiet --upgrade pip setuptools wheel
  if [ "$(uname -m)" = "armv7l" ] && [ -f "$DEST/requirements-pi.txt" ]; then
    "$DEST/.venv/bin/pip" install --quiet -r "$DEST/requirements-pi.txt"
  else
    "$DEST/.venv/bin/pip" install --quiet -r "$DEST/requirements.txt"
  fi

  echo "==> Droits et redémarrage"
  chown -R "$UTILISATEUR:$UTILISATEUR" "$DEST"
  chmod 700 "$DEST/data"
  systemctl restart moyeo.service
  sleep 2
  systemctl --no-pager --lines=5 status moyeo.service || true
  echo "Mise à jour terminée."
  exit 0
fi

echo "==> Architecture"
uname -m
if [ "$(uname -m)" = "armv7l" ]; then
  echo "    ARMv7 détecté : installation allégée (sans uvloop/httptools)."
fi

echo "==> Swap ${SWAP_MO} Mo (compilation des dépendances)"
if [ -f /etc/dphys-swapfile ]; then
  actuel="$(sed -n 's/^CONF_SWAPSIZE=//p' /etc/dphys-swapfile || echo 0)"
  if [ "${actuel:-0}" -lt "$SWAP_MO" ]; then
    sed -i "s/^CONF_SWAPSIZE=.*/CONF_SWAPSIZE=${SWAP_MO}/" /etc/dphys-swapfile
    dphys-swapfile swapoff || true
    dphys-swapfile setup
    dphys-swapfile swapon
  fi
else
  echo "    dphys-swapfile absent, on continue."
fi

echo "==> Paquets système"
apt-get update -qq
apt-get install -y -qq python3 python3-venv python3-pip libffi-dev libssl-dev

echo "==> Utilisateur $UTILISATEUR"
id -u "$UTILISATEUR" >/dev/null 2>&1 || useradd --system --home "$DEST" --shell /usr/sbin/nologin "$UTILISATEUR"

echo "==> Copie des fichiers vers $DEST"
mkdir -p "$DEST"
for element in app.py moyeo web requirements.txt requirements-pi.txt LISEZMOI.txt pyproject.toml; do
  [ -e "$SOURCE/$element" ] || continue
  rm -rf "${DEST:?}/$element"
  cp -r "$SOURCE/$element" "$DEST/"
done
mkdir -p "$DEST/data" "$DEST/deploy"
cp -r "$SOURCE/deploy/." "$DEST/deploy/"

echo "==> Environnement Python"
python3 -m venv "$DEST/.venv"
"$DEST/.venv/bin/pip" install --quiet --upgrade pip setuptools wheel
if [ "$(uname -m)" = "armv7l" ] && [ -f "$DEST/requirements-pi.txt" ]; then
  "$DEST/.venv/bin/pip" install --quiet -r "$DEST/requirements-pi.txt"
else
  "$DEST/.venv/bin/pip" install --quiet -r "$DEST/requirements.txt"
fi

echo "==> Droits"
chown -R "$UTILISATEUR:$UTILISATEUR" "$DEST"
chmod 700 "$DEST/data"

echo "==> Service systemd"
cp "$SOURCE/deploy/moyeo.service" /etc/systemd/system/moyeo.service
systemctl daemon-reload
systemctl enable --now moyeo.service

sleep 2
systemctl --no-pager --lines=5 status moyeo.service || true

IP="$(hostname -I | awk '{print $1}')"
cat <<MESSAGE

Moyeo tourne sur le Pi. Depuis le même Wi-Fi :
  https://$IP:8765

Accès depuis l'extérieur : voir la section « Accès externe » de LISEZMOI.txt
(Cloudflare Tunnel ou Tailscale). Dans les deux cas, garde le service en
--host 127.0.0.1 : c'est le tunnel qui publie l'application, pas le port.

Journaux : journalctl -u moyeo -f
Redémarrer : sudo systemctl restart moyeo
Mettre à jour : sudo bash deploy/install-pi.sh --update
Sauvegarder : bash deploy/sauvegarde.sh
MESSAGE
