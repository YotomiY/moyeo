"""L'emploi du temps comprend le dernier jour demandé."""
import datetime as dt
from types import SimpleNamespace

from moyeo import pronote


def test_dernier_jour_compris():
    cours = [
        SimpleNamespace(
            subject=SimpleNamespace(name="MATHS"), start=dt.datetime(2026, 12, jour, 9), end=dt.datetime(2026, 12, jour, 10),
            classroom="A1", canceled=False, test=False, teacher_name="M. X",
        )
        for jour in (21, 22, 23)
    ]

    class Client:
        def lessons(self, debut, fin):
            minuit = dt.datetime.min.time()
            return [c for c in cours if dt.datetime.combine(debut, minuit) <= c.start <= dt.datetime.combine(fin, minuit)]

    recus = pronote.cours_partage(Client(), dt.date(2026, 12, 21), dt.date(2026, 12, 22))
    assert [c["debut"][:10] for c in recus] == ["2026-12-21", "2026-12-22"]
