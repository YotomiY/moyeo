# Moyeo

Tableau de bord PRONOTE auto-hébergé : notes, devoirs, emploi du temps, absences,
partage d'emploi du temps entre amis, notifications push. Une seule instance peut
servir plusieurs élèves, chacun avec ses propres données.

## Ce que fait l'application

- **Notes** : moyennes par matière, moyenne générale, écart à la classe, objectif,
  historique par période, export CSV.
- **Devoirs** : liste jour par jour, contrôles repérés, cases « fait », pièces
  jointes, devoirs et contrôles ajoutés par l'élève.
- **Révisions** : séances réparties avant chaque contrôle, avec rappel.
- **Objectifs et bac** : note à viser et notes imaginaires, estimation de la
  moyenne et de la mention au bac.
- **Prise en main** : visite à la première ouverture, notes du bac déjà obtenues,
  guides des amis et des objectifs (à revoir depuis Réglages).
- **Emploi du temps** : vue jour et vue semaine, navigation par date, export ICS,
  jours de vacances et compte à rebours.
- **Réveil** : heure de lever et de départ selon le premier cours et le trajet.
- **Établissement** : informations, et menus de la cantine si on les active dans
  Réglages.
- **Absences** : absences, retards et punitions de la période courante.
- **Partage** : un code à 6 chiffres donne accès à l'emploi du temps (et aux
  moyennes si l'élève l'autorise). Les amis ajoutés apparaissent en haut du
  planning : un clic affiche leur emploi du temps à côté du sien.
- **Notifications** : Web Push (VAPID) sur iPhone/Android, veille de fond toutes
  les 15 minutes pour les nouvelles notes et les cours annulés ou déplacés ;
  rappels à heure fixe (révisions, lever, départ, devoirs du lendemain).
- **Administration** : liste des comptes, dernière erreur de veille, suppression.

## Démarrage local

```bash
python -m venv .venv
.venv/bin/pip install -r requirements.txt      # ou : pip install -e ".[dev]"
python app.py                                  # http://127.0.0.1:8765
```

Options utiles : `--host 0.0.0.0` (accès depuis le téléphone sur le même Wi-Fi),
`--https` (certificat auto-signé, requis pour installer le PWA sur iPhone).

## Application iOS

Une application native SwiftUI se trouve dans `ios/`. Elle se connecte
directement à PRONOTE ; ce serveur y est facultatif : voir [ios/README.md](ios/README.md).

## Tests

```bash
pytest -q                       # tests backend
node --test tests/*.test.mjs    # tests frontend
ruff check .
```

## Déploiement sur Raspberry Pi

```bash
sudo bash deploy/install-pi.sh            # première installation
sudo bash deploy/install-pi.sh --update   # mise à jour, données conservées
bash deploy/sauvegarde.sh                 # sauvegarde SQLite cohérente
```

Le service systemd tourne sous l'utilisateur `moyeo`, avec `ProtectSystem=strict`
et `ReadWritePaths=/opt/moyeo/data`. Les données vivent dans `/opt/moyeo/data` :
base SQLite, `secret.key`, `admin.key`, `vapid.pem`, certificats.

Les rappels partent à l'heure du serveur : vérifie son fuseau avec `timedatectl`
(`sudo timedatectl set-timezone Europe/Paris` au besoin).

## Configuration

| Variable | Effet |
| --- | --- |
| `MOYEO_VAPID_SUJET` | Contact VAPID (`mailto:` ou URL). Remplace `mailto:moyeo@example.com`. |
| `MOYEO_NOTES_VUES_JOURS` | Rétention des signatures de notes déjà vues (défaut 400 jours). |

## Sécurité

- Sessions en cookie `HttpOnly`, `SameSite=Strict`, `Secure` derrière HTTPS.
- Mots de passe PRONOTE chiffrés au repos (`secret.key`).
- Limitation par IP sur la connexion, les codes de partage et la recherche
  Parcoursup ; plafond mémoire sur les compteurs.
- En-têtes CSP, `X-Frame-Options`, `Permissions-Policy`, HSTS en HTTPS.
- Les jetons de partage sont stockés hachés ; seul le code à 6 chiffres est
  conservé en clair pour l'affichage.

## Structure

```
app.py              point d'entrée uvicorn
moyeo/              backend FastAPI (api, store, pronote, veille, push, ...)
ios/                application iOS native (SwiftUI)
web/                PWA sans dépendance (modules ES, styles.css, sw.js)
tests/              pytest + node --test
deploy/             install-pi.sh, moyeo.service, sauvegarde.sh
tools/              génération des icônes
```

## Licence

Usage personnel. PRONOTE est un produit Index Éducation ; ce projet n'y est pas
affilié.
