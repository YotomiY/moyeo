"""Faux serveur PRONOTE : même protocole chiffré que le vrai, données inventées.

Sert à comparer deux clients sur les mêmes réponses : pronotepy (côté serveur
Moyeo) et `ClientPronote` (dans l'application iOS).

Mot de passe : « secret ». Comptes particuliers :
- « pin » : double authentification, code 1234 au premier passage d'un appareil ;
- « coupe » : la session est fermée par PRONOTE à la 8e requête.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import re
import secrets
import threading
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from socketserver import TCPServer

from Crypto.Cipher import AES
from Crypto.Util import Padding

ESPACE = 3


def _md5(donnees: bytes) -> bytes:
    return hashlib.md5(donnees).digest()


def _jour(decalage: int) -> dt.date:
    return dt.date.today() + dt.timedelta(days=decalage)


def _date(jour: dt.date, heure: str = "") -> dict:
    return {"_T": 7, "V": f"{jour:%d/%m/%Y}" + (f" {heure}" if heure else "")}


def _v(valeur) -> dict:
    return {"_T": 24, "V": valeur}


def _pdf(texte: str) -> bytes:
    flux = f"BT /F1 28 Tf 60 720 Td ({texte}) Tj ET".encode()
    objets = [
        b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
        b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>",
        b"<</Length %d>>stream\n%s\nendstream" % (len(flux), flux), b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>",
    ]
    sortie, places = b"%PDF-1.4\n", []
    for i, objet in enumerate(objets, 1):
        places.append(len(sortie))
        sortie += b"%d 0 obj%s endobj\n" % (i, objet)
    table = b"".join(b"%010d 00000 n \n" % p for p in places)
    return sortie + b"xref\n0 6\n0000000000 65535 f \n" + table + b"trailer<</Size 6/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % len(sortie)


class Seance:
    def __init__(self, chiffre: bool, compresse: bool) -> None:
        self.cle, self.iv = _md5(b""), bytes(16)
        self.chiffre, self.compresse = chiffre, compresse
        self.attendu = 1
        self.identifiant = ""
        self.navigateur = ""
        self.connectee = False
        self.pin_requis = False
        self.requetes = 0
        self.verrou = threading.Lock()

    def aes(self, donnees: bytes, chiffrer: bool) -> bytes:
        c = AES.new(self.cle, AES.MODE_CBC, self.iv)
        if chiffrer:
            return c.encrypt(Padding.pad(donnees, 16))
        return Padding.unpad(c.decrypt(donnees), 16)

    def ouvrir(self, data) -> dict:
        if not self.chiffre and not self.compresse:
            return data
        brut = bytes.fromhex(data)
        if self.chiffre:
            brut = self.aes(brut, False)
        if self.compresse:
            brut = bytes.fromhex(zlib.decompress(brut, wbits=-15).decode())
        return json.loads(brut)

    def fermer(self, data: dict):
        if not self.chiffre and not self.compresse:
            return data
        brut = json.dumps(data, ensure_ascii=False).encode()
        if self.compresse:
            c = zlib.compressobj(6, zlib.DEFLATED, -15)
            brut = c.compress(brut) + c.flush()
        if self.chiffre:
            brut = self.aes(brut, True)
        return brut.hex().upper()


class Pronote:
    def __init__(self, chiffre: bool = True, compresse: bool = True) -> None:
        self.chiffre, self.compresse = chiffre, compresse
        self.seances: dict[str, Seance] = {}
        self.appareils: set[str] = set()
        self.journal: list[str] = []
        self.lundi = _jour(-100)
        self.lundi -= dt.timedelta(days=self.lundi.weekday())

    # -- données ----------------------------------------------------------

    def _periodes(self) -> list[dict]:
        return [
            {"L": nom, "N": f"P#{i}", "G": 1, "dateDebut": _date(_jour(debut)), "dateFin": _date(_jour(fin))}
            for i, (nom, debut, fin) in enumerate([("Trimestre 1 + été", -90, -1), ("Trimestre 2", 0, 90)], 1)
        ]

    def _general(self) -> dict:
        fins = ["08h55", "09h50", "11h00", "11h55", "12h50", "13h55", "14h50", "16h00", "16h55", "17h50"]
        return {
            "PremierLundi": _date(self.lundi), "DerniereDate": _date(_jour(200)),
            "ListePeriodes": self._periodes(), "versionPN": "2026.0.0",
            "ListeHeures": _v([{"G": i, "L": f"{8 + i:02d}h00"} for i in range(11)]),
            "ListeHeuresFin": _v([{"G": i, "L": h} for i, h in enumerate(fins)]),
            "listeJoursFeries": _v([
                {"L": "Vacances d'essai", "N": "V#1", "dateDebut": _date(_jour(30)), "dateFin": _date(_jour(44))}]),
        }

    def _notes(self, periode: str) -> list[dict]:
        def note(i, matiere, valeur, classe, decalage, **plus):
            return {
                "N": f"D{periode}{i}", "note": _v(valeur), "bareme": _v("20"), "baremeParDefaut": _v("20"),
                "date": _date(_jour(decalage)), "service": _v({"L": matiere, "N": f"S{i}"}),
                "periode": _v({"N": periode}), "moyenne": _v(classe), "coefficient": "1", **plus,
            }
        notes = [
            note(1, "MATHEMATIQUES > MATHEMATIQUES SPECIALITE", "14,5", "11", -9, coefficient="0,5", commentaire=" Contrôle n°3 "),
            note(2, "ANGLAIS LV1", "16", "13", -4, bareme=_v("25"), estBonus=True),
            note(3, "PHYSIQUE-CHIMIE", "|1", "12", -1, estFacultatif=True),
        ]
        return notes if periode == "P#2" else notes[:2]

    def _cours(self, semaine: int) -> list[dict]:
        lundi = self.lundi + dt.timedelta(days=7 * (semaine - 1))
        sortie = []
        for j in range(7):
            jour = lundi + dt.timedelta(days=j)
            for place, heure, matiere, plus in (
                (1, "09:00:00", "MATHEMATIQUES", {"DateDuCoursFin": _date(jour, "10:00:00")}),
                (2, "10:00:00", "ANGLAIS LV1", {"cahierDeTextes": _v({"estDevoir": j % 4 == 2})}),
                (6, "14:00:00", "HISTOIRE", {"estAnnule": True, "Statut": "Prof. absent"}),
            ):
                sortie.append({
                    "N": f"C{semaine}-{j}-{place}", "place": j * 9 + place, "duree": 2, "P": 1,
                    "DateDuCours": _date(jour, heure), **plus,
                    "ListeContenus": _v([
                        {"L": matiere, "G": 16, "N": f"M{place}"}, {"L": "M. PETIT", "G": 3}, {"L": "Mme DUR", "G": 3},
                        {"L": "A04", "G": 17}, {"L": "T3", "G": 2}, {"L": "sans genre"},
                    ]),
                })
        return sortie

    def _devoirs(self) -> list[dict]:
        def devoir(i, matiere, texte, decalage, fait=False, pieces=()):
            return {
                "N": f"T{i}", "descriptif": _v(texte), "TAFFait": fait, "Matiere": _v({"L": matiere, "N": f"M{i}"}),
                "PourLe": _date(_jour(decalage)), "CouleurFond": "#123456", "ListePieceJointe": _v(list(pieces)),
            }
        return [
            devoir(1, "MATHEMATIQUES", "<div>Contr&ocirc;le sur les fonctions&nbsp;: f(x) &lt; 2 &amp; g</div>", 2),
            devoir(2, "ANGLAIS LV1", "Lire le chapitre&#160;4<br>p.&#x20;12 &eacutet&eacute; &inconnu; &#150; &#8217;", 1, True, [
                {"L": "Fiche n° 2 (été).pdf", "N": "F#12", "G": 1},
                {"L": "Vidéo", "N": "F#13", "G": 0, "url": "https://exemple.fr/v?a=1"},
                {"L": "https://exemple.fr/lien", "N": "F#14", "G": 0},
            ]),
            devoir(3, "HISTOIRE", "Hors de la plage demandée", 40),
        ]

    def _menus(self, lundi: dt.date) -> list[dict]:
        def plat(genre: int, *noms: str) -> dict:
            return {"G": genre, "ListeAliments": _v([
                {"L": n, "N": f"L{n}", "listeLabelsAlimentaires": _v([])} for n in noms])}
        return [
            {"Date": _date(lundi + dt.timedelta(days=j)), "ListeRepas": _v([
                {"N": f"R{j}", "G": 0, "ListePlats": _v([
                    plat(4, "Compote"), plat(0, "Carottes râpées"), plat(1, "Poulet rôti", "Omelette"), plat(2, "Riz")])}])}
            for j in range(5)
        ]

    def _infos(self) -> list[dict]:
        return [{
            "N": "I#1", "L": "Journée portes ouvertes", "auteur": "Mme la Proviseure", "lue": False,
            "dateCreation": _date(_jour(-3), "08:00:00"), "dateDebut": _date(_jour(-2)), "dateFin": _date(_jour(10)),
            "nature": _v({"L": "Information"}), "estSondage": False, "reponseAnonyme": False,
        }]

    def _presence(self) -> list[dict]:
        nature = _v({"L": "Retenue", "estAvecARParent": "non"})
        return [
            {"G": 13, "N": "A1", "dateDebut": _date(_jour(-6), "08:00:00"), "dateFin": _date(_jour(-6), "12:00:00"),
             "justifie": True, "NbrHeures": "4h00", "NbrJours": 0, "listeMotifs": _v([{"L": "Maladie"}])},
            {"G": 13, "N": "A2", "dateDebut": _date(_jour(-3), "08:00:00"), "dateFin": _date(_jour(-2), "18:00:00"), "NbrJours": 2},
            {"G": 14, "N": "R1", "date": _date(_jour(-2), "08:05:00"), "duree": 5, "listeMotifs": _v([{"L": "Transport"}])},
            {"G": 41, "N": "X1", "dateDemande": _date(_jour(-5)), "horsCours": False, "placeDemande": 2,
             "estUneExclusion": False, "circonstances": "Bavardage", "documentsCirconstances": _v([]), "nature": nature,
             "listeMotifs": _v([{"L": "Bavardage"}]), "demandeur": _v({"L": "M. PETIT"}), "estProgrammable": False},
            {"G": 41, "N": "X2", "dateDemande": _date(_jour(-7)), "horsCours": True,
             "estUneExclusion": False, "circonstances": "", "documentsCirconstances": _v([]), "nature": nature,
             "listeMotifs": _v([{"L": "Oubli"}]), "demandeur": _v({"L": "M. PETIT"}), "estProgrammable": False},
        ]

    # -- fonctions --------------------------------------------------------

    def appeler(self, s: Seance, nom: str, requete: dict) -> dict:
        data = requete.get("data") or {}
        if nom == "FonctionParametres":
            s.navigateur = data.get("identifiantNav") or secrets.token_hex(8)
            return {"identifiantNav": s.navigateur, "General": self._general()}
        if nom == "Identification":
            s.identifiant = data["identifiant"]
            s.defi, s.alea = secrets.token_hex(16), secrets.token_hex(8)
            return {"challenge": s.defi, "alea": s.alea, "modeCompLog": 1, "modeCompMdp": 0}
        if nom == "Authentification":
            condense = hashlib.sha256((s.alea + "secret").encode()).hexdigest().upper()
            cle = _md5((s.identifiant.lower() + condense).encode())
            try:
                recu = Padding.unpad(AES.new(cle, AES.MODE_CBC, s.iv).decrypt(bytes.fromhex(data["challenge"])), 16)
            except ValueError:
                recu = b""
            if recu.decode(errors="replace") != s.defi:
                return {"Acces": 1}
            nouvelle = secrets.token_bytes(16)
            liste = ",".join(str(o) for o in nouvelle).encode()
            chiffree = AES.new(cle, AES.MODE_CBC, s.iv).encrypt(Padding.pad(liste, 16)).hex()
            s.prochaine_cle = _md5(nouvelle)
            s.connectee = True
            reponse = {"cle": chiffree, "libelleUtil": "x", "derniereConnexion": _date(_jour(0), "07:00:00")}
            if s.identifiant == "pin" and s.navigateur not in self.appareils:
                s.pin_requis = True
                reponse["actionsDoubleAuth"] = {"_T": 26, "V": "[3]"}
            return reponse
        if not s.connectee:
            raise PermissionError
        if nom == "SecurisationCompteDoubleAuth":
            bon = s.aes(bytes.fromhex(data["codePin"]), False) == b"1234"
            if data["action"] == 0:
                return {"result": bon}
            if bon and data["avecIdentification"] and data["strIdentification"]:
                self.appareils.add(s.navigateur)
                s.pin_requis = False
            return {}
        if s.pin_requis:
            raise PermissionError
        if nom == "ParametresUtilisateur":
            return {
                "ressource": {
                    "L": f"FACTICE DUPONT {s.identifiant.capitalize()}", "N": "E#1", "G": 4,
                    "listeOngletsPourPeriodes": _v([
                        {"G": 13, "periodeParDefaut": _v({"N": "P#1"})}, {"G": 198, "periodeParDefaut": _v({"N": "P#2"})},
                    ]),
                },
                "listeOnglets": [{"G": 7}, {"G": 16, "Onglet": [{"G": 88}]}, {"G": 198}, {"G": 19}, {"G": 10}, {"G": 8}],
            }
        onglet = requete.get("Signature", {}).get("onglet")
        attendus = {"Navigation": 7, "PageEmploiDuTemps": 16, "PageCahierDeTexte": 88, "DernieresNotes": 198, "PagePresence": 19,
                    "PageMenus": 10, "PageActualites": 8}
        assert attendus[nom] == onglet, (nom, onglet)
        if nom == "PageEmploiDuTemps":
            assert data["ressource"]["N"] == "E#1" and data["NumeroSemaine"] == data["numeroSemaine"]
            return {"ListeCours": self._cours(data["numeroSemaine"])}
        if nom == "PageCahierDeTexte":
            assert re.fullmatch(r"\[\d+\.\.\d+\]", data["domaine"]["V"]) and data["domaine"]["_T"] == 8
            return {"ListeTravauxAFaire": _v(self._devoirs())}
        if nom == "DernieresNotes":
            return {"listeDevoirs": _v(self._notes(data["Periode"]["N"]))}
        if nom == "PageMenus":
            lundi = dt.datetime.strptime(data["date"]["V"].split()[0], "%d/%m/%Y").date()
            assert lundi.weekday() == 0
            return {"ListeJours": _v(self._menus(lundi))}
        if nom == "PageActualites":
            if "actualite" in data:
                assert data["actualite"]["public"]["N"] == "E#1" and data["actualite"]["N"] == "I#1"
                question = {"texte": _v("<div>Les portes ouvrent &agrave; 9&nbsp;h.</div><p>Merci de pr&eacute;venir.</p>"),
                            "listePiecesJointes": _v([])}
                return {"detailsActualite": {"listeQuestions": _v([question])}}
            return {"listeModesAff": [{"G": 0, "listeActualites": _v(self._infos())}, {"G": 1, "listeActualites": _v([])}]}
        if nom == "PagePresence":
            assert re.fullmatch(r"\d\d/\d\d/\d{4} \d\d:\d\d:\d\d", data["DateDebut"]["V"])
            return {"listeAbsences": _v(self._presence())}
        return {}

    def fichier(self, chemin: str, session: str) -> bytes | None:
        s = self.seances.get(session)
        m = re.fullmatch(r"/pronote/FichiersExternes/([0-9a-f]+)/[^/]+", chemin)
        if not s or not s.connectee or not m:
            return None
        try:
            demande = json.loads(Padding.unpad(s.aes(bytes.fromhex(m[1]), False), 16))
        except ValueError:
            return None
        return _pdf("Fiche de revision") if demande == {"N": "F#12", "Actif": True} else None

    def traiter(self, identifiant: str, corps: dict) -> dict:
        def erreur(code: int, titre: str) -> dict:
            return {"Erreur": {"G": code, "Titre": titre}}

        s = self.seances.get(identifiant)
        if s is None:
            return erreur(10, "La page a expiré !")
        with s.verrou:
            nom = corps["id"]
            self.journal.append(nom)
            try:
                numero = int(s.aes(bytes.fromhex(corps["no"]), False))
            except ValueError:
                return erreur(1, "Numéro illisible")
            if numero != s.attendu or corps["session"] != int(identifiant):
                return erreur(2, f"Numéro d'ordre {numero}, attendu {s.attendu}")
            s.attendu += 2
            s.requetes += 1
            requete = s.ouvrir(corps["dataSec"])
            if s.identifiant == "coupe" and s.requetes == 8:
                del self.seances[identifiant]
                return erreur(10, "La page a expiré !")
            try:
                data = self.appeler(s, nom, requete)
            except PermissionError:
                return erreur(3, "Accès refusé")
            if nom == "FonctionParametres":
                import base64
                s.iv = _md5(base64.b64decode(requete["data"]["Uuid"]))
            reponse = {"id": nom, "session": corps["session"], "dataSec": s.fermer({"nom": nom, "data": data})}
            if nom == "Authentification" and s.connectee:
                s.cle = s.prochaine_cle
            return reponse


class Serveur(ThreadingHTTPServer):
    daemon_threads = True

    def server_bind(self) -> None:
        # HTTPServer cherche ici le nom de la machine, ce qui peut bloquer sur macOS.
        TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


def lancer(port: int = 0, hote: str = "127.0.0.1", **options) -> tuple[Pronote, ThreadingHTTPServer]:
    pronote = Pronote(**options)

    class Gestionnaire(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def _repondre(self, corps: str | bytes, type_: str, statut: int = 200) -> None:
            octets = corps if isinstance(corps, bytes) else corps.encode()
            self.send_response(statut)
            self.send_header("Content-Type", type_ if isinstance(corps, bytes) else type_ + "; charset=utf-8")
            self.send_header("Content-Length", str(len(octets)))
            self.end_headers()
            self.wfile.write(octets)

        def do_GET(self) -> None:
            page, _, reste = self.path.partition("?")
            if page.startswith("/pronote/FichiersExternes/"):
                octets = pronote.fichier(page, reste.removeprefix("Session="))
                if octets is None:
                    return self._repondre("<html><body>404</body></html>", "text/html", 404)
                return self._repondre(octets, "application/pdf")
            if page != "/pronote/eleve.html":
                return self._repondre("<html><body>Portail de l'ENT</body></html>", "text/html")
            identifiant = str(secrets.randbelow(9_000_000) + 1_000_000)
            pronote.seances[identifiant] = Seance(pronote.chiffre, pronote.compresse)
            options = "".join(f",{n}:true" for n, actif in (("CrA", pronote.chiffre), ("CoA", pronote.compresse)) if actif)
            self._repondre(
                f"<html><body onload=\"try {{ Start ({{h:'{identifiant}',a:{ESPACE},d:true{options}}}) }} catch (e) {{}}\">"
                "</body></html>", "text/html")

        def do_POST(self) -> None:
            corps = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            m = re.fullmatch(rf"/pronote/appelfonction/{ESPACE}/(\d+)/([0-9a-fA-F]+)", self.path)
            if not m or m[2] != corps["no"]:
                return self._repondre('{"Erreur":{"G":1,"Titre":"Adresse"}}', "application/json")
            self._repondre(json.dumps(pronote.traiter(m[1], corps)), "application/json")

        def log_message(self, *_) -> None:
            pass

    serveur = Serveur((hote, port), Gestionnaire)
    threading.Thread(target=serveur.serve_forever, daemon=True).start()
    return pronote, serveur
