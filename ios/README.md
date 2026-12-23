# Moyeo pour iOS

Application native en SwiftUI (iOS 17 et plus, iPhone et iPad). Elle se connecte
directement à PRONOTE. Un serveur Moyeo est facultatif : il tient à jour tout seul
les emplois du temps des amis et ajoute la version web.

## Connexion directe à PRONOTE

- L'adresse, l'identifiant et le mot de passe sont ceux de l'espace Élèves de
  PRONOTE. Le mot de passe reste dans le trousseau de l'iPhone.
- Le code PIN de la double authentification est demandé si PRONOTE l'exige.
- Un établissement accessible seulement par un ENT n'est pas pris en charge.
- Le protocole n'est pas officiel : une mise à jour de PRONOTE peut le casser.
  L'application passe alors par le serveur, s'il y en a un.
- Après un refus, l'application n'essaie plus le mot de passe gardé : PRONOTE
  suspend les adresses IP qui insistent.

## Installer depuis Windows, sans Mac

GitHub compile l'application à chaque modification de `ios/`.

1. Sur GitHub : onglet *Actions* → *iOS* → dernière exécution → *Artifacts* →
   `Moyeo-ipa`. Décompresse le fichier pour obtenir `Moyeo.ipa`.
2. Installe [Sideloadly](https://sideloadly.io) et la version d'iTunes qu'il
   demande (celle du site d'Apple, pas du Microsoft Store).
3. Branche l'iPhone en USB, accepte « Se fier à cet ordinateur », glisse
   `Moyeo.ipa` dans Sideloadly, saisis ton identifiant Apple, puis *Start*.
4. Sur l'iPhone : Réglages → Général → VPN et gestion de l'appareil → fais
   confiance à ton identifiant. Puis Réglages → Confidentialité et sécurité →
   Mode développeur → active-le et redémarre.

Avec un compte Apple gratuit, l'application expire au bout de 7 jours : refais
l'étape 3, ou laisse Sideloadly la renouveler. Un compte Apple secondaire est
préférable, puisque Sideloadly est un outil tiers.

## Installer avec un Mac

Il faut Xcode 26 ou plus récent.

1. Ouvre `ios/Moyeo.xcodeproj`.
2. Cible *Moyeo* → *Signing & Capabilities* : choisis ton équipe (*Team*). Si
   l'identifiant `com.yotomiy.moyeo` est refusé, mets-en un à toi.
3. Branche l'iPhone, sélectionne-le en haut de la fenêtre, puis ⌘R.

Avec un compte Apple gratuit, l'application est à réinstaller tous les 7 jours.
TestFlight et l'App Store demandent un compte développeur payant.

## Adresse du serveur (facultatif)

| Situation | Adresse à saisir |
| --- | --- |
| Tunnel Cloudflare (voir `deploy/cloudflared-setup.sh`) | `moyeo.mondomaine.fr` |
| Tailscale (voir ci-dessous) | `raspberrypi.ton-tailnet.ts.net` |
| Même Wi-Fi, serveur lancé avec `--host 0.0.0.0` | `192.168.1.20:8765` |

Le certificat auto-signé de `--https` est refusé par iOS : sur le réseau local,
utilise HTTP. Ailleurs, HTTPS avec un vrai certificat est obligatoire.

### Raspberry Pi avec Tailscale

Active MagicDNS et les certificats HTTPS dans la console Tailscale (*DNS*),
installe Tailscale sur l'iPhone, puis sur le Pi :

```bash
# Service installé par deploy/install-pi.sh (certificat auto-signé)
sudo tailscale serve --bg https+insecure://localhost:8765
tailscale serve status    # affiche l'adresse à saisir dans l'application
```

Tailscale fournit un vrai certificat : ni le serveur ni l'application ne changent.
L'adresse brute en `100.x.y.z` ne convient pas, l'application la refuse sans
certificat valide. Tailscale doit rester actif sur l'iPhone.

## Amis sans serveur

*Planning → + → Ma carte* affiche un QR code qui contient l'emploi du temps des deux
semaines à venir : matières et horaires, et les moyennes si l'élève l'active. Rien
ne passe par Internet. La carte ne se met pas à jour et peut être retransmise. À
distance, la même carte s'envoie en fichier `.moyeo`.

Les amis se trouvent en haut du planning : toucher un ami glisse son emploi du temps
à côté du tien, le toucher de nouveau le retire.

## Vacances et notes de l'année

Un jour sans aucun cours, week-end compris, affiche « Vacances » et le jour de la
reprise. L'application lit 60 jours de devoirs et, si une pause d'au moins cinq jours
approche, cinq semaines de cours : les contrôles de la rentrée sont visibles avant.
*Mes notes* réunit toutes les périodes ; une note rangée dans plusieurs n'apparaît qu'une fois.

Le compte à rebours vient du calendrier de l'établissement dans PRONOTE. S'il est
vide, l'application le déduit de l'emploi du temps.

## S'organiser

- **Tâches** : un devoir ou un contrôle absent de PRONOTE s'ajoute dans *Devoirs → +*.
- **Révisions** : les séances sont réparties avant un contrôle (J-1, J-3, J-6, J-10…),
  avec un rappel chacune. Les séances manquées se replanifient.
- **Réveil** : premier cours maintenu, moins le trajet et la préparation. À partir
  d'iOS 26, c'est une vraie alarme (AlarmKit). Avant, ce sont des notifications,
  muettes en mode silencieux. L'heure suit une annulation si l'iPhone a pu relire PRONOTE.
- **Objectifs** : note à viser au prochain contrôle, par matière ou pour la moyenne générale.
- **Bac** : estimation avec les coefficients de la session 2027
  (`MoyeoCore/Sources/MoyeoCore/Bac.swift`, à revoir si la réforme change).
- **Pièces jointes** : les fichiers déposés dans PRONOTE s'ouvrent dans l'application
  et restent lisibles hors ligne. Il faut la connexion directe.

Tâches, révisions et objectifs restent sur l'iPhone, même après une déconnexion.
*Supprimer mes données* les efface.

## Siri et Raccourcis

« Prochain cours avec Moyeo » et « Devoirs pour demain avec Moyeo » répondent à
partir des dernières données gardées sur l'iPhone.

## Notifications

Le rappel des devoirs et contrôles du lendemain est programmé d'avance sur
l'iPhone : il arrive à l'heure choisie. Les alertes de nouvelles notes, de cours
annulés et de changements de salle dépendent d'iOS.

Le Web Push du serveur ne peut pas atteindre une application native. Elle
interroge donc elle-même PRONOTE, ou le serveur, quand iOS la réveille en arrière-plan, puis
affiche une notification locale. iOS décide du moment : l'alerte peut arriver
des heures après, et jamais si l'application a été fermée de force. Des alertes
immédiates demanderaient d'ajouter APNs au serveur, avec un compte développeur
payant.

## Essayer sans compte PRONOTE

« Essayer la démo » fonctionne sans réseau. `pronote_factice.py` parle le
protocole chiffré de PRONOTE ; ce script le lance avec un vrai serveur Moyeo
(mot de passe : `secret`) :

```bash
python ios/serveur-factice.py --host 0.0.0.0
```

## Avec ou sans serveur

| Sur l'iPhone, sans serveur | Avec le serveur Moyeo |
| --- | --- |
| Notes, devoirs, emploi du temps, absences, informations, cantine (à activer dans Réglages), en direct de PRONOTE | Emplois du temps et moyennes des amis tenus à jour tout seuls |
| Amis et classement par carte (QR code ou fichier) | Codes de partage à 6 chiffres |
| Moyennes, objectifs et simulateur, statistiques, roulette, export CSV | Secours si la connexion directe cesse de fonctionner |
| Recherche Parcoursup (appel direct aux données ouvertes) | Synchronisation avec la version web |
| Dernières données, consultables hors ligne | Administration |

## Organisation

```
MoyeoCore/     modèles, calculs, clients de l'API et de PRONOTE, sans interface
Moyeo/         application SwiftUI
MoyeoUITests/  parcours automatisés : démo, puis vraie connexion
```

Les calculs sont portés de `web/js/lib` et testés avec les mêmes cas. Deux
formats sont partagés avec le web et doivent rester identiques : la clé d'un
devoir coché et la signature d'une note révélée.

```bash
swift test --package-path ios/MoyeoCore
```
