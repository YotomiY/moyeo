"""Certificat auto-signé pour servir Moyeo en HTTPS sur le réseau local.

Le service worker, l'installation sur l'écran d'accueil et les notifications
d'iOS exigent un contexte sécurisé : https, ou http sur localhost.
"""
from __future__ import annotations

import datetime as dt
import ipaddress
import socket
from pathlib import Path

from .config import DONNEES

CERT = DONNEES / "cert.pem"
CLE = DONNEES / "key.pem"


def adresses_locales() -> list[str]:
    trouvees: set[str] = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None):
            trouvees.add(info[4][0])
    except OSError:
        pass
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sonde:
            sonde.connect(("192.0.2.1", 80))
            trouvees.add(sonde.getsockname()[0])
    except OSError:
        pass
    return sorted(a for a in trouvees if ":" not in a and not a.startswith("127."))


def _valide(cert: Path) -> bool:
    try:
        from cryptography import x509

        with cert.open("rb") as fichier:
            donnees = x509.load_pem_x509_certificate(fichier.read())
        return donnees.not_valid_after_utc > dt.datetime.now(dt.UTC) + dt.timedelta(days=1)
    except Exception:
        return False


def ensure_cert(certfile: str | None = None, keyfile: str | None = None) -> tuple[str, str]:
    if certfile and keyfile:
        return certfile, keyfile
    if CERT.exists() and CLE.exists() and _valide(CERT):
        return str(CERT), str(CLE)

    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.x509.oid import NameOID

    cle = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    nom = x509.Name(
        [
            x509.NameAttribute(NameOID.COMMON_NAME, "Moyeo"),
            x509.NameAttribute(NameOID.ORGANIZATION_NAME, "Moyeo local"),
        ]
    )
    noms: list[x509.GeneralName] = [
        x509.DNSName("localhost"),
        x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
        x509.IPAddress(ipaddress.ip_address("::1")),
    ]
    for adresse in adresses_locales():
        try:
            noms.append(x509.IPAddress(ipaddress.ip_address(adresse)))
        except ValueError:
            continue

    maintenant = dt.datetime.now(dt.UTC)
    certificat = (
        x509.CertificateBuilder()
        .subject_name(nom)
        .issuer_name(nom)
        .public_key(cle.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(maintenant - dt.timedelta(minutes=5))
        .not_valid_after(maintenant + dt.timedelta(days=825))
        .add_extension(x509.SubjectAlternativeName(noms), critical=False)
        .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
        .sign(cle, hashes.SHA256())
    )

    DONNEES.mkdir(parents=True, exist_ok=True)
    CLE.write_bytes(
        cle.private_bytes(
            encoding=serialization.Encoding.PEM,
            format=serialization.PrivateFormat.TraditionalOpenSSL,
            encryption_algorithm=serialization.NoEncryption(),
        )
    )
    CERT.write_bytes(certificat.public_bytes(serialization.Encoding.PEM))
    return str(CERT), str(CLE)
