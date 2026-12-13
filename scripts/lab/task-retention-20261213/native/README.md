# O-10 — izolovana native kvalifikacija

Ovaj scenario proširuje **postojeći owned fresh runner**. Ne koristi hosted LAB pristup, ne pravi LAB marker, ne kreira novi servis i ne tretira istek MCP potvrde kao dozvolu za drugi put do hosted izmene.

Na grani `work/codex-integral-resume-20261212` tačan marker je:

```text
Qualify isolated task retention candidate 20261213
```

Admission vezuje repozitorijum, granu, event HEAD, stvarni checkout i tačan marker. Ručni poziv zahteva isti pregledani SHA i eksplicitni `retention-candidate`. Ostali postojeći markeri zadržavaju svoje scenarije. Workflow prenosi priznati scenario iz admission izlaza; ne izvodi ga ponovo iz približnog imena grane.

## Stvarni redosled

Runner instalira jednu postojeću konsolidovanu 773 osnovu, potvrđuje ceo katalog, referentne podatke i stvarne lokalne Storage bucket-e. Zatim koristi **neizmenjeni postojeći SQL006/WI70 native harness** da dokaže prelaz `773 → 769 → 771`, sa njegovim punim rollback/replay ugovorom. O-10 počinje tek posle nezavisnog capture-a tog stvarnog 771 postimage-a.

O-10 faze su `O10_BASELINE → O10_FORWARD → O10_MANUAL_ROLLBACK → O10_SAVEPOINT_RESTORED → O10_FINAL`. Dokazuju `771 → 776 → 771 → 771 → 776` rutina i stalnih 169 relacija. Očekivani kompletan katalog izvodi se unapred iz tačnog 771 capture-a i pregledanog kataloškog ugovora. Uključuje pune definicije, metapodatke, ACL i efektivna prava rutina, sedam novih kolona, pet constraint redova, tri indeksa i oba dodatna preseka za `needs`. Rezultat izvršenog DDL-a nije izvor sopstvenog očekivanja.

Jedine adaptacije hosted O-10 SQL paketa su uklanjanje spoljašnjeg transaction wrapper-a, zamena tačnog LAB target bloka strožom proverom stvarnog owned loopback PG17 runtime-a i upotreba **stvarnog lokalnog preimage digest-a** iz te iste native baze. Poslovni SQL, preimage potpisi/ACL/body pinovi, policy/lease guard-ovi i rollback odbijanje task stanja ostaju neizmenjeni. `hosted-preimage.json` se ne pravi. Disposable OID digest ne postaje hosted seal.

Manualni rollback mora vratiti stare rutine, prava, nullable ugovor i constraint-e. PostgreSQL tada sme da zadrži samo nove dropped slotove. Povratak na savepoint dodatno vraća svaki izvorni `pg_attribute` red i `relnatts`. Replay mora imati isti puni očekivani katalog i iste tri lokalne hash vrednosti kao prvo izvršenje. Posle jedinog commit-a posebna veza ponovo proverava stvarni runtime i ceo katalog.

## Poslovni SQL i dva izvršioca

Poslovna proba koristi stvarne native tabele, FK-ove, SQL rutine i originalne triggere. Sintetički Auth redovi prolaze kroz postojeći Auth initializer. Samo sat istorijskog terminalnog reda postavlja se kontrolisano; originalni need guard je vraćen pre bilo kog retention pokušaja. Nije tvrdnja da je tokom testa proteklo 30 dana.

Postojeći transaction-only tehnički fixture privremeno vezuje **isključivo istorijski source literal** originalnog readiness predikata za tačan lokalni digest. Sve strukturne provere ostaju na snazi. Ovlašćenje za taj izolovani postupak potvrđeno je u aktivnoj koordinaciji; nema pravnog ili trajnog source sertifikata. Posle savepoint rollback-a potvrđuju se puna originalna definicija, ceo katalog, sva tri digest-a, prazni sintetički Auth/job redovi i `readiness=false` iz zasebne veze.

Proba obuhvata mladi i aktivni zadatak, publication immutable guard, brisanje zadatka sa privatnom lokacijom, odlukom, opportunity redom i task journal-om, idempotentni replay, odbijanje starog attempt-a, late-failure rollback dece i novi uspešni attempt, hold primaoca dodat posle claim-a, uspešan nastavak posle release-a, izvoz novih kolona i closure vlasništvo globalnog kursora posle brisanja zadatka. Kasni pad je namerno izazvan privremenim testnim DELETE trigger-om; oba privremena digest prilagođavanja i trigger nestaju rollback-om.

Zatim dve nezavisne `psql` veze dobijaju ceo SQL pre nego što runner čeka bilo koju. Oba pokušaja pozivaju pravi service RPC za isti job/attempt. Druga veza prvo opaža prvu u `PgSleep` sa otvorenom transakcijom, zatim stvarno čeka njenu bravu. Prvi rezultat mora biti `HELD`, drugi isti rezultat sa `idempotentReplay=true`, uz samo jedan deferred audit zapis i sačuvane podatke primaoca. Ovo je dokaz konkurentnog izvršenja sa hold ishodom; nije predstavljen kao konkurentno uspešno brisanje. Readiness definicija tokom te dve sesije ostaje originalna i false. Sintetički policy se potom odvezuje; sintetički poslovni redovi ostaju jasno označeni do obaveznog uništenja isključivo ovog owned stack-a.

## Bajtovi, lokalne provere i izlaz

Raw WI70 izvor ima SHA-256 `e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a` i 263 CR bajta. Raniji `c951d329...` bio je hash teksta posle Python newline normalizacije. Sada se svi pinovani SQL ulazi čitaju preko `read_bytes().decode('utf-8')`. Svih 13 O-10 preimage definicija nezavisno je upoređeno sa raw izvorom: nijedna nema CR i svi body MD5 ostaju isti. Ispravka oznake celog izvora nije promenila izvršni O-10 SQL.

```sh
node --test scripts/fresh-qualification-admission.test.cjs scripts/lab/task-retention-20261213/native/*.test.cjs
python -B -m unittest discover -s scripts/lab/task-retention-20261213/native -p 'test_*.py'
python -B scripts/lab/fresh-install-20261211/test_runner.py
```

`catalog-contract.json` je pregledani oblik novih PG17 objekata, kanonizovan u PGlite-u pre native izvršenja. On nije native dokaz. Lokalni testovi potvrđuju source/admission, punu kompoziciju, kanonski oblik i stvarni fizički rollback/savepoint/replay u PGlite-u. Stvarni Docker/PG17 rezultat nastaje isključivo u CI-u.

Uspešan CI daje `ISOLATED_NATIVE_O10_RETENTION_PASS`, čist `isolated-retention-candidate-application.sql`, metadata provenance i odvojene DDL, poslovne i dvosesijske dokaze. Prethodni WI70 HTTP/Auth PASS iz run-a `49140327354` ostaje prethodna 771 osnova. Ovaj scenario ne menja njegov strogo vezani HTTP cohort i **ne proglašava novi 776 HTTP PASS**.

Task-media Storage cleanup, merenje velikog opterećenja, hosted apply, javni PROD, telefon i pravna/runtime aktivacija ostaju van ovog dokaza.
