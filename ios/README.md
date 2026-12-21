# Moyeo pour iOS

Application native en SwiftUI (iOS 17 et plus, iPhone et iPad). Elle utilise
l'API `/api/v1` du serveur Moyeo existant : il doit tourner et être joignable
depuis l'iPhone. Le serveur n'a pas besoin d'être modifié.

## Installer sur ton iPhone

Il faut un Mac avec Xcode 16 ou plus récent.

1. Ouvre `ios/Moyeo.xcodeproj`.
2. Cible *Moyeo* → *Signing & Capabilities* : choisis ton équipe (*Team*). Si
   l'identifiant `com.yotomiy.moyeo` est refusé, mets-en un à toi.
3. Branche l'iPhone, sélectionne-le en haut de la fenêtre, puis ⌘R.

Avec un compte Apple gratuit, l'application est à réinstaller tous les 7 jours.
TestFlight et l'App Store demandent un compte développeur payant.

## Adresse du serveur

| Situation | Adresse à saisir |
| --- | --- |
| Tunnel Cloudflare (voir `deploy/cloudflared-setup.sh`) | `moyeo.mondomaine.fr` |
| Même Wi-Fi, serveur lancé avec `--host 0.0.0.0` | `192.168.1.20:8765` |

Le certificat auto-signé de `--https` est refusé par iOS : sur le réseau local,
utilise HTTP. Ailleurs, HTTPS avec un vrai certificat est obligatoire.

## Notifications

Le Web Push du serveur ne peut pas atteindre une application native. Elle
interroge donc elle-même le serveur quand iOS la réveille en arrière-plan, puis
affiche une notification locale. iOS décide du moment : l'alerte peut arriver
des heures après, et jamais si l'application a été fermée de force. Des alertes
immédiates demanderaient d'ajouter APNs au serveur, avec un compte développeur
payant.

## Essayer sans compte PRONOTE

« Essayer la démo » fonctionne sans serveur. Pour tester la vraie connexion avec
un PRONOTE simulé (mot de passe : `secret`) :

```bash
python ios/serveur-factice.py --host 0.0.0.0
```

## Organisation

```
MoyeoCore/     modèles, calculs et client de l'API, sans interface
Moyeo/         application SwiftUI
MoyeoUITests/  parcours automatisés : démo, puis vraie connexion
```

Les calculs sont portés de `web/js/lib` et testés avec les mêmes cas. Deux
formats sont partagés avec le web et doivent rester identiques : la clé d'un
devoir coché et la signature d'une note révélée.

```bash
swift test --package-path ios/MoyeoCore
```
