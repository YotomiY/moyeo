import sqlite3

c = sqlite3.connect("/opt/moyeo/data/moyeo.sqlite3")
print("comptes:", c.execute("select count(*) from comptes").fetchone()[0])
print("partages:", c.execute("select libelle, code, revoque from partages").fetchall())
print("amis:", c.execute("select count(*) from amis").fetchone()[0])
print("colonnes partages:", [r[1] for r in c.execute("pragma table_info(partages)")])
print("colonnes amis:", [r[1] for r in c.execute("pragma table_info(amis)")])
