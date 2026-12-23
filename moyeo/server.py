"""Assemblage de l'application FastAPI."""
from __future__ import annotations

from contextlib import asynccontextmanager

import pronotepy
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles

from . import __version__, rappels, store, veille
from .api import reinitialiser_limites, routeur
from .config import WEB
from .pronote import IdentifiantsRefuses, Introuvable, SessionExpiree

ENTETES = {
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
    "X-Frame-Options": "DENY",
    "Permissions-Policy": "camera=(), microphone=(), geolocation=(), payment=(), usb=()",
    "Content-Security-Policy": (
        "default-src 'self'; "
        "connect-src 'self'; "
        "img-src 'self' data:; "
        "style-src 'self' 'unsafe-inline'; "
        "script-src 'self'; "
        "manifest-src 'self'; "
        "frame-ancestors 'none'; "
        "base-uri 'self'"
    ),
}

SANS_CACHE = ("/", "/index.html", "/sw.js", "/manifest.webmanifest", "/partage.html")


def create_app() -> FastAPI:
    store.init()
    reinitialiser_limites()

    @asynccontextmanager
    async def cycle(app: FastAPI):
        veille.demarrer()
        rappels.demarrer()
        try:
            yield
        finally:
            rappels.arreter()
            veille.arreter()

    app = FastAPI(
        title="Moyeo",
        version=__version__,
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
        lifespan=cycle,
    )
    app.include_router(routeur)

    @app.exception_handler(SessionExpiree)
    async def _expiree(_: Request, erreur: SessionExpiree) -> JSONResponse:
        return JSONResponse({"detail": str(erreur)}, status_code=401)

    @app.exception_handler(IdentifiantsRefuses)
    async def _refuses(_: Request, erreur: IdentifiantsRefuses) -> JSONResponse:
        return JSONResponse({"detail": str(erreur)}, status_code=401)

    @app.exception_handler(Introuvable)
    async def _introuvable(_: Request, erreur: Introuvable) -> JSONResponse:
        return JSONResponse({"detail": str(erreur)}, status_code=404)

    @app.exception_handler(pronotepy.PronoteAPIError)
    async def _refus_pronote(_: Request, erreur: pronotepy.PronoteAPIError) -> JSONResponse:
        return JSONResponse(
            {"detail": "PRONOTE n'a pas pu répondre. Cette rubrique est peut-être fermée dans ton établissement."},
            status_code=502,
        )

    @app.middleware("http")
    async def _entetes(requete: Request, suite):
        reponse = await suite(requete)
        for cle, valeur in ENTETES.items():
            reponse.headers.setdefault(cle, valeur)
        if requete.url.scheme == "https":
            reponse.headers.setdefault(
                "Strict-Transport-Security", "max-age=31536000; includeSubDomains"
            )
        if requete.url.path.startswith("/api/"):
            reponse.headers["Cache-Control"] = "no-store"
        elif requete.url.path in SANS_CACHE:
            reponse.headers["Cache-Control"] = "no-cache"
        elif requete.url.path.startswith("/icons/"):
            reponse.headers["Cache-Control"] = "public, max-age=604800"
        return reponse

    app.mount("/", StaticFiles(directory=WEB, html=True), name="web")
    return app
