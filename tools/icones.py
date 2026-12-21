"""Génère les icônes de l'application : une marque neutre, sans dégradé.

Le « M » est tracé géométriquement (pas de police à installer) sur un carré
arrondi encre, ce qui reste lisible sur fond clair comme sur fond sombre.
"""
from pathlib import Path

from PIL import Image, ImageDraw

RACINE = Path(__file__).resolve().parent.parent
SORTIE = RACINE / "web" / "icons"
ENCRE = (24, 24, 27, 255)
CATALOGUE_IOS = RACINE / "ios" / "Moyeo" / "Assets.xcassets"
BLANC = (255, 255, 255, 255)
SUR_ECHANTILLON = 4


def dessiner(taille: int, fond: tuple[int, int, int, int] | None = ENCRE, marge: float = 0.0) -> Image.Image:
    """Dessine la marque à `taille` px, avec un fond optionnel et une marge interne."""
    grand = taille * SUR_ECHANTILLON
    image = Image.new("RGBA", (grand, grand), (0, 0, 0, 0))
    pinceau = ImageDraw.Draw(image)

    if fond is not None:
        rayon = int(grand * 0.22)
        pinceau.rounded_rectangle((0, 0, grand - 1, grand - 1), radius=rayon, fill=fond)

    # Zone utile : le carré moins la marge demandée.
    debut = grand * marge
    fin = grand * (1 - marge)
    cote = fin - debut
    epaisseur = max(2, int(cote * 0.085))
    couleur = BLANC if fond is not None else ENCRE

    points = [
        (debut + cote * 0.26, debut + cote * 0.74),
        (debut + cote * 0.26, debut + cote * 0.28),
        (debut + cote * 0.5, debut + cote * 0.56),
        (debut + cote * 0.74, debut + cote * 0.28),
        (debut + cote * 0.74, debut + cote * 0.74),
    ]
    pinceau.line(points, fill=couleur, width=epaisseur, joint="curve")
    for x, y in (points[0], points[-1]):
        r = epaisseur / 2
        pinceau.ellipse((x - r, y - r, x + r, y + r), fill=couleur)

    return image.resize((taille, taille), Image.LANCZOS)


def icones_ios() -> None:
    """Icône de l'application iOS : opaque et sans arrondi, iOS le découpe lui-même."""
    image = Image.new("RGB", (1024, 1024), ENCRE[:3])
    marque = dessiner(1024, fond=None)
    # La marque sans fond est encre : on s'en sert de masque pour la tracer en blanc.
    image.paste(BLANC[:3], (0, 0), marque)
    image.save(CATALOGUE_IOS / "AppIcon.appiconset" / "icone.png")
    image.resize((256, 256), Image.LANCZOS).save(CATALOGUE_IOS / "Logo.imageset" / "logo.png")


def main() -> None:
    SORTIE.mkdir(parents=True, exist_ok=True)

    dessiner(512).save(SORTIE / "icon-512.png")
    dessiner(192).save(SORTIE / "icon-192.png")
    dessiner(256).save(SORTIE / "logo.png")
    dessiner(64).save(SORTIE / "favicon.png")
    dessiner(32).save(SORTIE / "favicon.ico", sizes=[(32, 32), (16, 16)])

    # iOS : icône opaque, sans transparence.
    apple = Image.new("RGB", (180, 180), ENCRE[:3])
    apple.paste(dessiner(180, fond=None), (0, 0), dessiner(180, fond=None))
    apple.save(SORTIE / "apple-touch-icon.png")

    # Maskable : fond plein, marque réduite pour survivre au rognage circulaire.
    maskable = Image.new("RGB", (512, 512), ENCRE[:3])
    marque = dessiner(512, fond=None, marge=0.16)
    maskable.paste(marque, (0, 0), marque)
    maskable.save(SORTIE / "maskable-512.png")

    icones_ios()

    for fichier in sorted(SORTIE.iterdir()):
        with Image.open(fichier) as controle:
            print(f"{fichier.name}: {controle.size} {controle.mode}")


if __name__ == "__main__":
    main()
