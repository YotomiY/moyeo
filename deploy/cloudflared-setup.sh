#!/usr/bin/env bash
# Accès externe au Pi via Cloudflare Tunnel, sans ouvrir de port sur la box.
# À lancer en root :  sudo bash deploy/cloudflared-setup.sh
#
# Deux modes :
#   - tunnel rapide (aucun compte) : une URL https://xxx.trycloudflare.com
#     change à chaque redémarrage, suffisant pour essayer ;
#   - tunnel nommé (compte Cloudflare + domaine) : URL stable, recommandé.
set -euo pipefail

echo "==> Dépôt Cloudflare"
install -d -m 0755 /usr/share/keyrings
if [ ! -f /usr/share/keyrings/cloudflare-main.gpg ]; then
  curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg \
    -o /usr/share/keyrings/cloudflare-main.gpg
fi
echo "deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main" \
  > /etc/apt/sources.list.d/cloudflared.list
apt-get update -qq
apt-get install -y -qq cloudflared

echo "==> Moyeo en écoute sur 127.0.0.1:8765"
if [ -f /etc/systemd/system/moyeo.service ]; then
  cp /etc/systemd/system/moyeo.service /etc/systemd/system/moyeo.service.bak
fi
install -m 0644 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/moyeo-tunnel.service" \
  /etc/systemd/system/moyeo.service
systemctl daemon-reload
systemctl restart moyeo.service
sleep 2
curl -fsS http://127.0.0.1:8765/api/v1/sante >/dev/null && echo "    Moyeo répond."

cat <<MESSAGE

Choisis un mode :

A. Tunnel rapide, sans compte (URL temporaire) :
     cloudflared tunnel --url http://127.0.0.1:8765
   Copie l'URL https://....trycloudflare.com affichée, ouvre-la sur le téléphone.

B. Tunnel nommé, URL stable (recommandé) :
     cloudflared tunnel login
     cloudflared tunnel create moyeo
     cloudflared tunnel route dns moyeo moyeo.mondomaine.fr
     cloudflared tunnel run --url http://127.0.0.1:8765 moyeo
   Puis, pour le lancer au démarrage :
     cloudflared service install
     systemctl enable --now cloudflared

Dans les deux cas le HTTPS est terminé par Cloudflare : le certificat
auto-signé du Pi n'est plus nécessaire, et aucun port n'est ouvert sur la box.
MESSAGE
