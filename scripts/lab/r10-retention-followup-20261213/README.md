# Zajednički R10 izvor — obnovljen posle prekida

Produkcijski izvor je sačuvan sa potvrđenim originalnim SHA256. Paket sadrži AI90d ispravku, tri UTC kalendarske godine za pravne saglasnosti kroz postojeći maintenance, canonical closure fence za novi acceptance i povezani source/erasure inventory.

Trenutno je ovo **source recovery**, a ne potpun apply paket. Tačan obuhvat obnovljenih bajtova i nedostajućih generisanih podataka naveden je u [RECOVERY.md](RECOVERY.md) i [RECOVERY.json](RECOVERY.json).

Sačuvani strict build i harvest koriste stvarni kvalifikovani795. Nijedan očekivani preimage, policy/source guard ili readiness uslov nije oslabljen. Regresioni izvori su sačuvani, ali u offline okruženju nisu ponovo izvršeni. Native i hosted primena ostaju zasebni kasniji koraci.
