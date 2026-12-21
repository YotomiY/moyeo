"""Moyeo : consulter PRONOTE dans son navigateur, en local."""
from __future__ import annotations

import argparse

import uvicorn

from moyeo.server import create_app


def main() -> None:
    parseur = argparse.ArgumentParser(description="Moyeo, ton PRONOTE en local.")
    parseur.add_argument("--host", default="127.0.0.1", help="127.0.0.1 (défaut) ou 0.0.0.0 pour le téléphone")
    parseur.add_argument("--port", type=int, default=8765)
    parseur.add_argument("--https", action="store_true", help="certificat auto-signé, requis pour le PWA sur iPhone")
    parseur.add_argument("--certfile", help="certificat PEM existant")
    parseur.add_argument("--keyfile", help="clé PEM existante")
    parseur.add_argument(
        "--proxy-headers",
        action=argparse.BooleanOptionalAction,
        default=True,
        help="lit X-Forwarded-For/Proto derrière cloudflared (activé par défaut)",
    )
    parseur.add_argument(
        "--forwarded-allow-ips",
        default="127.0.0.1",
        help="proxys de confiance pour les entêtes Forwarded (défaut : 127.0.0.1)",
    )
    args = parseur.parse_args()

    options: dict[str, str] = {}
    if args.https or args.certfile:
        from moyeo.tls import ensure_cert

        cert, cle = ensure_cert(args.certfile, args.keyfile)
        options = {"ssl_certfile": cert, "ssl_keyfile": cle}

    schema = "https" if options else "http"
    hote = "127.0.0.1" if args.host in {"0.0.0.0", "::"} else args.host
    print(f"Ouvre {schema}://{hote}:{args.port}")
    if args.host in {"0.0.0.0", "::"}:
        print("Sur le téléphone : ouvre l'adresse IP du PC sur le même Wi-Fi.")

    uvicorn.run(
        create_app(),
        host=args.host,
        port=args.port,
        log_level="warning",
        proxy_headers=args.proxy_headers,
        forwarded_allow_ips=args.forwarded_allow_ips,
        **options,
    )


if __name__ == "__main__":
    main()
