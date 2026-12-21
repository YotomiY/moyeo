from __future__ import annotations

import pytest

from moyeo.matiere import normaliser


@pytest.mark.parametrize(
    "brut,attendu",
    [
        ("PHILOSOPHIE", "Philosophie"),
        ("PHILOSOPHIE > PHILOSOPHIE", "Philosophie"),
        ("philosophie > PHILOSOPHIE", "philosophie"),
        ("  MATHEMATIQUES  ", "Mathematiques"),
        ("MATHEMATIQUES > MATHEMATIQUES SPECIALITE", "Mathematiques Specialite"),
        ("EPS", "EPS"),
        ("SVT", "SVT"),
        ("NSI", "NSI"),
        ("LV1", "LV1"),
        ("Histoire-Géographie", "Histoire-Géographie"),
        ("SCIENCES DE LA VIE ET DE LA TERRE", "Sciences de la Vie et de la Terre"),
        ("", "Cours"),
        (None, "Cours"),
        ("   ", "Cours"),
        ("FRANCAIS | FRANCAIS", "Francais"),
        ("Anglais » Anglais", "Anglais"),
    ],
)
def test_normaliser(brut, attendu):
    assert normaliser(brut) == attendu


def test_normaliser_ne_touche_pas_un_nom_propre():
    assert normaliser("Maths") == "Maths"
    assert normaliser("Physique-Chimie") == "Physique-Chimie"
