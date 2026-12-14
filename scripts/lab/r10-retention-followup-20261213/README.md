# Zajednički R10 izvor

Paket nastavlja stvarni kvalifikovani 795 izvor iz run-a `49173065999`. Povezuje 90-dnevni rok za bezbednosne oznake u napuštenim AI razgovorima i tri UTC kalendarske godine za pravne saglasnosti posle kanonski zatvorenog naloga, kroz postojeći maintenance. Nova prihvatanja posle zatvaranja se odbijaju, a ponavljanje već završenog zahteva ostaje očuvano.

Devet postojećih definicija je promenjeno, dve interne funkcije dodate; relacijska struktura ostaje ista. Proveravaju se sva 24 polja metapodataka za 795 prethodnih i 797 narednih rutina, vlasnici, dozvole, definicije i relacijske predslike. Primena izvora ne aktivira politiku, readiness, pravne potvrde ili brisanje korisničkih podataka.

## Native PostgreSQL 17 — izvršeno

[Run49202158145](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49202158145), source `d093c99a04555ca22a532c7984c8885554993b80`, završio je stvarni ownedPG17 SQL/HTTP/Auth postupak. Pet faza potvrđuje795 prethodnik,797 forward, tačan795 rollback, SAVEPOINT restore i finalni797 COMMIT. Svih13 semantičkih scenarija,45HTTP i11email/Auth provera prolaze; originalni katalog i pečati su vraćeni, readiness=false, sopstveni probni runtime uklonjen.

[Kompletan native arhiv i konsolidovani797 instalacioni izvor](../fresh-install-20261211/ci/run-49202158145/README.md) čuvaju originalniZIP,32člana i nezavisan pregled. Ovo je direktna instalacija795 plus R10 replay; zaseban direct797 fresh replay i hosted primena nisu prisvojeni kao izvršeni.

## Stvarna obnovljena kvalifikacija

[Run 49196400810](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49196400810), source `911f41716734bebd176a2da20745b58333dea6c4`, prošao je strogu regeneraciju i **31/31** provera: AI 6, saglasnosti 7, paket/katalog 3, prijem izvora 7 i klijent 8, uz uspešan TypeScript.

Manifest: `5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a`.

[Originalna arhiva i svi članovi](ci/source-recovery-run-49196400810/) čuvaju novi rezultat. Ovo je GitHub Actions/PGlite kvalifikacija; native PG17 i hosted primena nisu izvršeni ovim run-om.

## Obnova posle prekida okruženja

Dijagnostički run `49195099148` potvrdio je identične pune SHA256 za `forward.review.sql`, `rollback.sql` i `definitions.sql` prema pre gubitka zabeleženim vrednostima. Strogi builder zahteva te iste izlazne bajtove pre zapisivanja.

Preimage `bdbb2429…` je reprodukovan. Originalni delta JSON `67f1d4f4…` nije pronađen. Stvarni novi capture `fc965c44…`, njegov ceo sirovi SHA i sva polja prihvaćeni su kao zasebno pregledan izvor. Nije dokazano da se razlika odnosila samo na lokalne pečate.

[Izvorni recovery zapis](RECOVERY.md) čuva tadašnje stanje. [Odluka o novom očekivanju](../../../docs/plan/proofs/r10-source-recovery-qualification-20261214/reviewed-input-refresh.json) povezuje prvobitni neuspeh, pregled artefakta i dokaz jednakih SQL izlaza.

Nijedan raniji test nije prepisan kao novi rezultat. DEV, budžet i javna produkcija nisu menjani.
