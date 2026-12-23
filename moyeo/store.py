"""Petit magasin SQLite : un espace par compte PRONOTE.

Chaque ligne appartient à un compte (`compte`). Plusieurs élèves peuvent donc
partager la même instance sans voir ni modifier les préférences, les devoirs,
les partages, les amis ou les notifications des autres.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import json
import secrets
import shutil
import sqlite3
import threading
from collections.abc import Iterator
from contextlib import contextmanager
from typing import Any

from . import coffre, config

_verrou = threading.Lock()

VERSION_SCHEMA = 5

SCHEMA = """
CREATE TABLE IF NOT EXISTS comptes (
    id TEXT PRIMARY KEY,
    url TEXT NOT NULL,
    identifiant TEXT NOT NULL,
    secret TEXT NOT NULL,
    veille INTEGER NOT NULL DEFAULT 1,
    cree TEXT NOT NULL,
    maj TEXT NOT NULL,
    eleve TEXT NOT NULL DEFAULT '',
    erreur TEXT NOT NULL DEFAULT '',
    erreur_le TEXT NOT NULL DEFAULT '',
    UNIQUE(url, identifiant)
);
CREATE TABLE IF NOT EXISTS prefs (
    compte TEXT NOT NULL,
    cle TEXT NOT NULL,
    valeur TEXT NOT NULL,
    maj TEXT NOT NULL,
    PRIMARY KEY (compte, cle)
);
CREATE TABLE IF NOT EXISTS devoirs_faits (
    compte TEXT NOT NULL,
    cle TEXT NOT NULL,
    fait INTEGER NOT NULL,
    maj TEXT NOT NULL,
    PRIMARY KEY (compte, cle)
);
CREATE TABLE IF NOT EXISTS abonnements (
    endpoint TEXT PRIMARY KEY,
    compte TEXT NOT NULL,
    donnees TEXT NOT NULL,
    appareil TEXT NOT NULL DEFAULT '',
    cree TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS notes_vues (
    compte TEXT NOT NULL,
    signature TEXT NOT NULL,
    vu TEXT NOT NULL,
    PRIMARY KEY (compte, signature)
);
CREATE TABLE IF NOT EXISTS notes_revelees (
    compte TEXT NOT NULL,
    signature TEXT NOT NULL,
    vu TEXT NOT NULL,
    PRIMARY KEY (compte, signature)
);
CREATE TABLE IF NOT EXISTS partages (
    jeton TEXT PRIMARY KEY,
    compte TEXT NOT NULL,
    url TEXT NOT NULL,
    libelle TEXT NOT NULL DEFAULT '',
    expire TEXT NOT NULL,
    cree TEXT NOT NULL,
    revoque INTEGER NOT NULL DEFAULT 0,
    notes INTEGER NOT NULL DEFAULT 0,
    code TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS amis (
    id TEXT PRIMARY KEY,
    compte TEXT NOT NULL,
    libelle TEXT NOT NULL DEFAULT '',
    url TEXT NOT NULL,
    jeton TEXT NOT NULL,
    notes INTEGER NOT NULL DEFAULT 0,
    cree TEXT NOT NULL,
    maj TEXT NOT NULL,
    code TEXT NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS partages_compte ON partages(compte);
CREATE INDEX IF NOT EXISTS amis_compte ON amis(compte);
CREATE INDEX IF NOT EXISTS abonnements_compte ON abonnements(compte);
CREATE INDEX IF NOT EXISTS notes_vues_vu ON notes_vues(vu);
CREATE TABLE IF NOT EXISTS sessions (
    jeton TEXT PRIMARY KEY,
    compte TEXT NOT NULL,
    cree TEXT NOT NULL,
    vu TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS sessions_compte ON sessions(compte);
CREATE TABLE IF NOT EXISTS carnets (
    compte TEXT PRIMARY KEY,
    version INTEGER NOT NULL,
    donnees TEXT NOT NULL,
    maj TEXT NOT NULL
);
"""


@contextmanager
def connexion() -> Iterator[sqlite3.Connection]:
    """Connexion utilisable en `with` : commit, rollback et fermeture garantis."""
    con = _connexion()
    try:
        yield con
        con.commit()
    except Exception:
        con.rollback()
        raise
    finally:
        con.close()


def _maintenant() -> str:
    return dt.datetime.now(dt.UTC).isoformat(timespec="seconds")


def _connexion() -> sqlite3.Connection:
    config.BASE.parent.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(config.BASE, timeout=10)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA busy_timeout=10000")
    con.execute("PRAGMA synchronous=NORMAL")
    return con


def _colonnes(con: sqlite3.Connection, table: str) -> set[str]:
    return {ligne["name"] for ligne in con.execute(f"PRAGMA table_info({table})")}


def _tables(con: sqlite3.Connection) -> set[str]:
    return {
        ligne["name"]
        for ligne in con.execute("SELECT name FROM sqlite_master WHERE type = 'table'")
    }


def _id_compte(url: str, identifiant: str) -> str:
    """Identifiant stable d'un compte, pour migrer sans perdre les données."""
    return hashlib.sha256(f"{url}\x00{identifiant}".encode()).hexdigest()[:16]


def _migrer_comptes(con: sqlite3.Connection) -> None:
    """Remplace la clé primaire `url` par un `id`, deux élèves d'un même lycée
    partageant la même URL PRONOTE."""
    con.execute("DROP TABLE IF EXISTS comptes_ancien")
    con.execute("ALTER TABLE comptes RENAME TO comptes_ancien")
    con.execute(
        "CREATE TABLE comptes ("
        "id TEXT PRIMARY KEY, url TEXT NOT NULL, identifiant TEXT NOT NULL, "
        "secret TEXT NOT NULL, veille INTEGER NOT NULL DEFAULT 1, "
        "cree TEXT NOT NULL, maj TEXT NOT NULL, UNIQUE(url, identifiant))"
    )
    lignes = con.execute(
        "SELECT url, identifiant, secret, veille, maj FROM comptes_ancien"
    ).fetchall()
    for ligne in lignes:
        con.execute(
            "INSERT OR IGNORE INTO comptes (id, url, identifiant, secret, veille, cree, maj) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            (
                _id_compte(ligne["url"], ligne["identifiant"]),
                ligne["url"],
                ligne["identifiant"],
                ligne["secret"],
                ligne["veille"],
                ligne["maj"],
                ligne["maj"],
            ),
        )
    con.execute("DROP TABLE comptes_ancien")


def _reconstruire(
    con: sqlite3.Connection,
    table: str,
    creation: str,
    cibles: str,
    sources: str,
    defaut: str,
) -> None:
    """Recrée une table dont la clé primaire doit inclure le compte."""
    con.execute(f"DROP TABLE IF EXISTS {table}_ancien")
    con.execute(f"ALTER TABLE {table} RENAME TO {table}_ancien")
    con.execute(creation)
    con.execute(
        f"INSERT OR IGNORE INTO {table} ({cibles}) SELECT ?, {sources} FROM {table}_ancien",
        (defaut,),
    )
    con.execute(f"DROP TABLE {table}_ancien")


def _migrer(con: sqlite3.Connection) -> None:
    tables = _tables(con)
    if "comptes" in tables and "id" not in _colonnes(con, "comptes"):
        _migrer_comptes(con)

    tables = _tables(con)
    if "comptes" not in tables:
        return
    ligne = con.execute("SELECT id FROM comptes ORDER BY cree, id LIMIT 1").fetchone()
    defaut = ligne["id"] if ligne else ""

    if "prefs" in tables and "compte" not in _colonnes(con, "prefs"):
        _reconstruire(
            con,
            "prefs",
            "CREATE TABLE prefs (compte TEXT NOT NULL, cle TEXT NOT NULL, "
            "valeur TEXT NOT NULL, maj TEXT NOT NULL, PRIMARY KEY (compte, cle))",
            "compte, cle, valeur, maj",
            "cle, valeur, maj",
            defaut,
        )
    if "devoirs_faits" in tables and "compte" not in _colonnes(con, "devoirs_faits"):
        _reconstruire(
            con,
            "devoirs_faits",
            "CREATE TABLE devoirs_faits (compte TEXT NOT NULL, cle TEXT NOT NULL, "
            "fait INTEGER NOT NULL, maj TEXT NOT NULL, PRIMARY KEY (compte, cle))",
            "compte, cle, fait, maj",
            "cle, fait, maj",
            defaut,
        )
    if "notes_vues" in tables and "compte" not in _colonnes(con, "notes_vues"):
        _reconstruire(
            con,
            "notes_vues",
            "CREATE TABLE notes_vues (compte TEXT NOT NULL, signature TEXT NOT NULL, "
            "vu TEXT NOT NULL, PRIMARY KEY (compte, signature))",
            "compte, signature, vu",
            "signature, vu",
            defaut,
        )
    for table in ("partages", "amis", "abonnements"):
        if table in tables and "compte" not in _colonnes(con, table):
            con.execute(f"ALTER TABLE {table} ADD COLUMN compte TEXT NOT NULL DEFAULT ''")
            con.execute(f"UPDATE {table} SET compte = ? WHERE compte = ''", (defaut,))


def _migrations(con: sqlite3.Connection) -> None:
    """Migrations numérotées, idempotentes, suivies par PRAGMA user_version."""
    version = con.execute("PRAGMA user_version").fetchone()[0]
    if version < 2:
        colonnes = _colonnes(con, "comptes")
        if "erreur" not in colonnes:
            con.execute("ALTER TABLE comptes ADD COLUMN erreur TEXT NOT NULL DEFAULT ''")
        if "erreur_le" not in colonnes:
            con.execute("ALTER TABLE comptes ADD COLUMN erreur_le TEXT NOT NULL DEFAULT ''")
    if version < 3:
        con.execute("CREATE INDEX IF NOT EXISTS notes_vues_vu ON notes_vues(vu)")
        con.execute("CREATE INDEX IF NOT EXISTS sessions_vu ON sessions(vu)")
    if version < 4:
        con.execute(
            "CREATE TABLE IF NOT EXISTS notes_revelees ("
            "compte TEXT NOT NULL, signature TEXT NOT NULL, vu TEXT NOT NULL, "
            "PRIMARY KEY (compte, signature))"
        )
    con.execute(f"PRAGMA user_version = {VERSION_SCHEMA}")


def _reprendre_ancienne_base() -> None:
    """Reprend la base de l'ancien nom du projet au premier démarrage."""
    ancienne = config.BASE.with_name("cartable.sqlite3")
    if config.BASE.exists() or not ancienne.exists():
        return
    config.BASE.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(ancienne, config.BASE)
    for suffixe in ("-wal", "-shm"):
        source = ancienne.with_name(ancienne.name + suffixe)
        if source.exists():
            shutil.copy2(source, config.BASE.with_name(config.BASE.name + suffixe))


def init() -> None:
    _reprendre_ancienne_base()
    with _verrou, connexion() as con:
        con.execute("PRAGMA journal_mode=WAL")
        _migrer(con)
        con.executescript(SCHEMA)
        colonnes = _colonnes(con, "partages")
        if "notes" not in colonnes:
            con.execute("ALTER TABLE partages ADD COLUMN notes INTEGER NOT NULL DEFAULT 0")
        for table in ("partages", "amis"):
            if "code" not in _colonnes(con, table):
                con.execute(f"ALTER TABLE {table} ADD COLUMN code TEXT NOT NULL DEFAULT ''")
        if "eleve" not in _colonnes(con, "comptes"):
            con.execute("ALTER TABLE comptes ADD COLUMN eleve TEXT NOT NULL DEFAULT ''")
        con.execute(
            "CREATE UNIQUE INDEX IF NOT EXISTS partages_code ON partages(code) WHERE code <> ''"
        )
        _migrations(con)
        _codes_manquants(con)


def _nouveau_code(existants: set[str]) -> str:
    for _ in range(50):
        code = f"{secrets.randbelow(1_000_000):06d}"
        if code not in existants:
            return code
    raise RuntimeError("Impossible de générer un code de partage")


def _codes_manquants(con: sqlite3.Connection) -> None:
    """Donne un code aux partages actifs créés avant l'arrivée des codes."""
    existants = {
        ligne["code"] for ligne in con.execute("SELECT code FROM partages WHERE code <> ''")
    }
    lignes = con.execute(
        "SELECT jeton FROM partages WHERE code = '' AND revoque = 0"
    ).fetchall()
    for ligne in lignes:
        code = _nouveau_code(existants)
        existants.add(code)
        con.execute("UPDATE partages SET code = ? WHERE jeton = ?", (code, ligne["jeton"]))


def lire_prefs(compte: str) -> dict[str, Any]:
    with connexion() as con:
        lignes = con.execute(
            "SELECT cle, valeur FROM prefs WHERE compte = ?", (compte,)
        ).fetchall()
    prefs: dict[str, Any] = {}
    for ligne in lignes:
        try:
            prefs[ligne["cle"]] = json.loads(ligne["valeur"])
        except json.JSONDecodeError:
            continue
    return prefs


def ecrire_prefs(compte: str, prefs: dict[str, Any]) -> dict[str, Any]:
    moment = _maintenant()
    with _verrou, connexion() as con:
        for cle, valeur in prefs.items():
            con.execute(
                "INSERT INTO prefs (compte, cle, valeur, maj) VALUES (?, ?, ?, ?) "
                "ON CONFLICT(compte, cle) DO UPDATE SET valeur=excluded.valeur, maj=excluded.maj",
                (compte, str(cle), json.dumps(valeur, ensure_ascii=False), moment),
            )
    return lire_prefs(compte)


def lire_carnet(compte: str) -> tuple[int, dict[str, Any]]:
    """Version et contenu du carnet de l'élève ; version 0 s'il n'existe pas."""
    with connexion() as con:
        ligne = con.execute(
            "SELECT version, donnees FROM carnets WHERE compte = ?", (compte,)
        ).fetchone()
    return (int(ligne["version"]), json.loads(ligne["donnees"])) if ligne else (0, {})


def lire_carnets() -> dict[str, dict[str, Any]]:
    with connexion() as con:
        lignes = con.execute("SELECT compte, donnees FROM carnets").fetchall()
    return {ligne["compte"]: json.loads(ligne["donnees"]) for ligne in lignes}


def ecrire_carnet(compte: str, version: int, donnees: dict[str, Any]) -> int | None:
    """Remplace le carnet lu à `version`. None s'il a changé entre-temps."""
    texte = json.dumps(donnees, ensure_ascii=False)
    with _verrou, connexion() as con:
        curseur = con.execute(
            "UPDATE carnets SET version = version + 1, donnees = ?, maj = ? "
            "WHERE compte = ? AND version = ?",
            (texte, _maintenant(), compte, version),
        )
        if curseur.rowcount == 0:
            if version:
                return None
            curseur = con.execute(
                "INSERT OR IGNORE INTO carnets (compte, version, donnees, maj) VALUES (?, 1, ?, ?)",
                (compte, texte, _maintenant()),
            )
            if curseur.rowcount == 0:
                return None
    return version + 1


def lire_devoirs(compte: str) -> dict[str, bool]:
    with connexion() as con:
        lignes = con.execute(
            "SELECT cle, fait FROM devoirs_faits WHERE compte = ?", (compte,)
        ).fetchall()
    return {ligne["cle"]: bool(ligne["fait"]) for ligne in lignes}


def ecrire_devoir(compte: str, cle: str, fait: bool) -> dict[str, bool]:
    with _verrou, connexion() as con:
        con.execute(
            "INSERT INTO devoirs_faits (compte, cle, fait, maj) VALUES (?, ?, ?, ?) "
            "ON CONFLICT(compte, cle) DO UPDATE SET fait=excluded.fait, maj=excluded.maj",
            (compte, cle, int(fait), _maintenant()),
        )
    return lire_devoirs(compte)


def lire_comptes() -> list[dict[str, Any]]:
    with connexion() as con:
        lignes = con.execute(
            "SELECT id, url, identifiant, secret, veille, cree, maj, eleve, erreur, erreur_le "
            "FROM comptes ORDER BY cree, id"
        ).fetchall()
    return [dict(ligne) for ligne in lignes]


def lire_compte(compte: str) -> dict[str, Any] | None:
    if not compte:
        return None
    with connexion() as con:
        ligne = con.execute(
            "SELECT id, url, identifiant, secret, veille, cree, maj, eleve, erreur, erreur_le "
            "FROM comptes WHERE id = ?",
            (compte,),
        ).fetchone()
    return dict(ligne) if ligne else None


def ecrire_compte(
    url: str, identifiant: str, secret: str, veille: bool = True, eleve: str = ""
) -> str:
    """Enregistre un compte et retourne son identifiant stable."""
    moment = _maintenant()
    identifiant_compte = _id_compte(url, identifiant)
    with _verrou, connexion() as con:
        con.execute(
            "INSERT INTO comptes (id, url, identifiant, secret, veille, cree, maj, eleve) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?) "
            "ON CONFLICT(id) DO UPDATE SET url=excluded.url, identifiant=excluded.identifiant, "
            "secret=excluded.secret, veille=excluded.veille, maj=excluded.maj, "
            "eleve=CASE WHEN excluded.eleve <> '' THEN excluded.eleve ELSE comptes.eleve END, "
            "erreur='', erreur_le=''",
            (identifiant_compte, url, identifiant, secret, int(veille), moment, moment, eleve),
        )
    return identifiant_compte


def maj_erreur_compte(compte: str, erreur: str) -> None:
    """Retient la dernière erreur de veille, visible dans l'administration."""
    with _verrou, connexion() as con:
        con.execute(
            "UPDATE comptes SET erreur = ?, erreur_le = ? WHERE id = ?",
            ((erreur or "")[:300], _maintenant(), compte),
        )


def maj_eleve_compte(compte: str, eleve: str) -> None:
    """Met à jour le nom affiché quand PRONOTE en fournit un meilleur."""
    if not compte or not eleve:
        return
    with _verrou, connexion() as con:
        con.execute(
            "UPDATE comptes SET eleve = ? WHERE id = ? AND eleve <> ?",
            (eleve, compte, eleve),
        )


def statistiques_comptes() -> list[dict[str, Any]]:
    """Vue administrateur : un compte, son élève et son activité."""
    with connexion() as con:
        lignes = con.execute(
            "SELECT c.id, c.eleve, c.identifiant, c.url, c.cree, c.maj, c.veille, "
            "c.erreur, c.erreur_le, "
            "(SELECT COUNT(*) FROM partages p WHERE p.compte = c.id AND p.revoque = 0) AS partages, "
            "(SELECT COUNT(*) FROM amis a WHERE a.compte = c.id) AS amis, "
            "(SELECT COUNT(*) FROM abonnements ab WHERE ab.compte = c.id) AS abonnes "
            "FROM comptes c ORDER BY c.cree DESC"
        ).fetchall()
    return [dict(ligne) for ligne in lignes]


def _nettoyer_amis_orphelins(con: sqlite3.Connection) -> None:
    """Retire les liens d'amis dont le code de partage n'existe plus."""
    con.execute(
        "DELETE FROM amis WHERE code <> '' AND code NOT IN "
        "(SELECT code FROM partages WHERE code <> '' AND revoque = 0)"
    )


def supprimer_compte(compte: str) -> bool:
    """Efface le compte et toutes ses données (préférences, partages, amis...)."""
    with _verrou, connexion() as con:
        for table in (
            "prefs",
            "devoirs_faits",
            "notes_vues",
            "notes_revelees",
            "partages",
            "amis",
            "abonnements",
            "sessions",
            "carnets",
        ):
            con.execute(f"DELETE FROM {table} WHERE compte = ?", (compte,))
        curseur = con.execute("DELETE FROM comptes WHERE id = ?", (compte,))
        _nettoyer_amis_orphelins(con)
    return curseur.rowcount > 0


def notes_vues(compte: str) -> set[str]:
    with connexion() as con:
        return {
            ligne["signature"]
            for ligne in con.execute(
                "SELECT signature FROM notes_vues WHERE compte = ?", (compte,)
            )
        }


def marquer_notes_vues(compte: str, signatures: list[str]) -> None:
    if not signatures:
        return
    moment = _maintenant()
    with _verrou, connexion() as con:
        con.executemany(
            "INSERT OR IGNORE INTO notes_vues (compte, signature, vu) VALUES (?, ?, ?)",
            [(compte, signature, moment) for signature in signatures],
        )


def purger_notes_vues(avant: str) -> None:
    with _verrou, connexion() as con:
        con.execute("DELETE FROM notes_vues WHERE vu < ?", (avant,))


def notes_revelees(compte: str) -> list[str]:
    with connexion() as con:
        return [
            ligne["signature"]
            for ligne in con.execute(
                "SELECT signature FROM notes_revelees WHERE compte = ? ORDER BY vu", (compte,)
            )
        ]


def marquer_notes_revelees(compte: str, signatures: list[str]) -> None:
    if not signatures:
        return
    moment = _maintenant()
    with _verrou, connexion() as con:
        con.executemany(
            "INSERT OR IGNORE INTO notes_revelees (compte, signature, vu) VALUES (?, ?, ?)",
            [(compte, signature, moment) for signature in signatures],
        )


def _empreinte(jeton: str) -> str:
    return hashlib.sha256(jeton.encode("utf-8")).hexdigest()


def creer_partage(
    compte: str, url: str, libelle: str, jours: int, notes: bool = False
) -> tuple[str, dict[str, Any]]:
    """Crée un partage. Le jeton et le code en clair ne sont renvoyés qu'ici."""
    jeton = secrets.token_urlsafe(32)
    moment = dt.datetime.now(dt.UTC)
    expire = (moment + dt.timedelta(days=jours)).isoformat(timespec="seconds")
    cree = moment.isoformat(timespec="seconds")
    with _verrou, connexion() as con:
        existants = {
            ligne["code"]
            for ligne in con.execute("SELECT code FROM partages WHERE code <> ''")
        }
        for _ in range(20):
            code = _nouveau_code(existants)
            try:
                con.execute(
                    "INSERT INTO partages "
                    "(jeton, compte, url, libelle, expire, cree, revoque, notes, code) "
                    "VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?)",
                    (_empreinte(jeton), compte, url, libelle, expire, cree, int(notes), code),
                )
                break
            except sqlite3.IntegrityError:
                existants.add(code)
        else:
            raise RuntimeError("Impossible de générer un code de partage")
    return jeton, {
        "id": _empreinte(jeton)[:16],
        "libelle": libelle,
        "expire": expire,
        "cree": cree,
        "revoque": False,
        "notes": bool(notes),
        "code": code,
    }


def _partage_depuis_ligne(ligne: sqlite3.Row) -> dict[str, Any] | None:
    if ligne is None or ligne["revoque"]:
        return None
    try:
        if dt.datetime.fromisoformat(ligne["expire"]) <= dt.datetime.now(dt.UTC):
            return None
    except ValueError:
        return None
    return {
        "id": ligne["jeton"][:16],
        "compte": ligne["compte"],
        "url": ligne["url"],
        "libelle": ligne["libelle"],
        "expire": ligne["expire"],
        "cree": ligne["cree"],
        "notes": bool(ligne["notes"]),
        "code": ligne["code"],
    }


_COLONNES_PARTAGE = "jeton, compte, url, libelle, expire, cree, revoque, notes, code"


def lire_partage(jeton: str) -> dict[str, Any] | None:
    """Retourne le partage actif correspondant au jeton, sinon None."""
    if not jeton:
        return None
    with connexion() as con:
        ligne = con.execute(
            f"SELECT {_COLONNES_PARTAGE} FROM partages WHERE jeton = ?",
            (_empreinte(jeton),),
        ).fetchone()
    return _partage_depuis_ligne(ligne)


def lire_partage_par_code(code: str) -> dict[str, Any] | None:
    """Retourne le partage actif correspondant à un code à 6 chiffres."""
    code = (code or "").strip()
    if len(code) != 6 or not code.isdigit():
        return None
    with connexion() as con:
        ligne = con.execute(
            f"SELECT {_COLONNES_PARTAGE} FROM partages WHERE code = ?", (code,)
        ).fetchone()
    return _partage_depuis_ligne(ligne)


def lister_partages(compte: str) -> list[dict[str, Any]]:
    with connexion() as con:
        lignes = con.execute(
            "SELECT jeton, url, libelle, expire, cree, revoque, notes, code FROM partages "
            "WHERE compte = ? ORDER BY cree DESC",
            (compte,),
        ).fetchall()
    return [
        {
            "id": ligne["jeton"][:16],
            "libelle": ligne["libelle"],
            "expire": ligne["expire"],
            "cree": ligne["cree"],
            "revoque": bool(ligne["revoque"]),
            "notes": bool(ligne["notes"]),
            "code": ligne["code"],
        }
        for ligne in lignes
    ]


def revoquer_partage(compte: str, identifiant: str) -> bool:
    with _verrou, connexion() as con:
        curseur = con.execute(
            "UPDATE partages SET revoque = 1, code = '' "
            "WHERE substr(jeton, 1, 16) = ? AND compte = ? AND revoque = 0",
            (identifiant, compte),
        )
        _nettoyer_amis_orphelins(con)
    return curseur.rowcount > 0


def partage_actif(compte: str) -> dict[str, Any] | None:
    """Premier partage encore valide du compte, avec son code à 6 chiffres."""
    with connexion() as con:
        lignes = con.execute(
            f"SELECT {_COLONNES_PARTAGE} FROM partages "
            "WHERE compte = ? AND revoque = 0 AND code <> '' ORDER BY cree DESC",
            (compte,),
        ).fetchall()
    for ligne in lignes:
        partage = _partage_depuis_ligne(ligne)
        if partage is not None:
            return partage
    return None


def ami_par_code(compte: str, code: str) -> dict[str, Any] | None:
    """Retrouve l'ami d'un compte déjà enregistré avec ce code de partage."""
    code = (code or "").strip()
    if not code:
        return None
    with connexion() as con:
        ligne = con.execute(
            "SELECT id, libelle, url, jeton, notes, cree, maj, code FROM amis "
            "WHERE compte = ? AND code = ?",
            (compte, code),
        ).fetchone()
    if ligne is None:
        return None
    return {
        "id": ligne["id"],
        "libelle": ligne["libelle"],
        "url": ligne["url"],
        "notes": bool(ligne["notes"]),
        "cree": ligne["cree"],
        "maj": ligne["maj"],
        "code": ligne["code"],
    }


def lister_amis(compte: str) -> list[dict[str, Any]]:
    """Liste les amis du compte, jeton déchiffré (nécessaire pour les interroger)."""
    with connexion() as con:
        lignes = con.execute(
            "SELECT id, libelle, url, jeton, notes, cree, maj, code FROM amis "
            "WHERE compte = ? ORDER BY libelle COLLATE NOCASE",
            (compte,),
        ).fetchall()
    amis = []
    for ligne in lignes:
        try:
            jeton = coffre.dechiffrer(ligne["jeton"])
        except Exception:
            continue
        amis.append(
            {
                "id": ligne["id"],
                "libelle": ligne["libelle"],
                "url": ligne["url"],
                "jeton": jeton,
                "notes": bool(ligne["notes"]),
                "cree": ligne["cree"],
                "maj": ligne["maj"],
                "code": ligne["code"],
            }
        )
    return amis


def ecrire_ami(
    compte: str,
    identifiant: str,
    libelle: str,
    url: str,
    jeton: str,
    notes: bool,
    code: str = "",
) -> None:
    moment = _maintenant()
    with _verrou, connexion() as con:
        con.execute(
            "INSERT INTO amis (id, compte, libelle, url, jeton, notes, cree, maj, code) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) "
            "ON CONFLICT(id) DO UPDATE SET compte=excluded.compte, libelle=excluded.libelle, "
            "url=excluded.url, jeton=excluded.jeton, notes=excluded.notes, maj=excluded.maj, "
            "code=excluded.code",
            (
                identifiant,
                compte,
                libelle,
                url,
                coffre.chiffrer(jeton),
                int(notes),
                moment,
                moment,
                code,
            ),
        )


def supprimer_ami(compte: str, identifiant: str) -> bool:
    with _verrou, connexion() as con:
        curseur = con.execute(
            "DELETE FROM amis WHERE id = ? AND compte = ?", (identifiant, compte)
        )
    return curseur.rowcount > 0


def ecrire_session(jeton: str, compte: str) -> None:
    """Retient la session pour que l'élève reste connecté après un redémarrage."""
    moment = _maintenant()
    with _verrou, connexion() as con:
        con.execute(
            "INSERT INTO sessions (jeton, compte, cree, vu) VALUES (?, ?, ?, ?) "
            "ON CONFLICT(jeton) DO UPDATE SET compte=excluded.compte, vu=excluded.vu",
            (jeton, compte, moment, moment),
        )


def lire_session(jeton: str) -> dict[str, Any] | None:
    if not jeton:
        return None
    with connexion() as con:
        ligne = con.execute(
            "SELECT jeton, compte, cree, vu FROM sessions WHERE jeton = ?", (jeton,)
        ).fetchone()
    return dict(ligne) if ligne else None


def toucher_session(jeton: str) -> None:
    with _verrou, connexion() as con:
        con.execute("UPDATE sessions SET vu = ? WHERE jeton = ?", (_maintenant(), jeton))


def supprimer_session(jeton: str) -> None:
    if not jeton:
        return
    with _verrou, connexion() as con:
        con.execute("DELETE FROM sessions WHERE jeton = ?", (jeton,))


def purger_sessions(avant: str) -> None:
    with _verrou, connexion() as con:
        con.execute("DELETE FROM sessions WHERE vu < ?", (avant,))
