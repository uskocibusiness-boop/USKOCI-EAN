# R10 — kvalifikovana odobrena konfiguracija

**Konfiguracioni paket je prošao ciljanu proveru: 6/6 TAP testova, pet sadržajnih scenarija i 15 pravilno odbijenih negativnih kontrola.** [Actions run 49212172363](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49212172363) završen je sa rezultatom success u prvom pokušaju. Izvor je postojeći native kvalifikovani runtime sa 797 rutina. Hosted primena i source aktivacija nisu izvršene.

## Tačan izvor i sačuvani rezultat

| Dokaz | Identitet |
| --- | --- |
| Izvor konfiguracione CI provere | 46f07a10b99832ccbd55b8ce35ee5360d20f9bfd |
| Uspešni konfiguracioni run / job | 49212172363 / 151394168102 |
| Commit sa tačnim generisanim paketom i arhivom | 2ae6091fa20c84c8d096e7ab8a4c1508300321de |
| Kvalifikovani runtime izvor / native run | d093c99a04555ca22a532c7984c8885554993b80 / 49202158145 |
| Commit sa originalnim native arhivom | df43e3ffa22c92ba0532f414dbff457f9c9497a4 |
| Source contract SHA256 | 8c870ba6b27d90d617b22649a6b240bcb2c77b6df9cd59eec16e4b25d37ffdfe |
| Konfiguracioni manifest SHA256 | cca2c87f067d284c6b62ff428cbd97142b7ec2bdde7dd4f7ee13c1f299ab3487 |
| Native application SQL SHA256 | f754f81f4fe84d7c9daa6e57f1695fd88892a60a923e283ff6938945dc067cfe |
| Export projection SHA256 | 91be3511458a1a22aa247f66cf148f33d4b7c481d74caa9d91d83c026cce8871 |

Jedan stvarno izvršen harvest uporedio je svih 797 punih routine metadata redova i tela sa originalnim native izvorom. Konfiguracioni ugovor obuhvata 11 potpunih definicija, identitetskih argumenata i ACL-ova, 170 relacija, 78 export dataset-a i 15 closure klasa sa 127 relacija. Pri izvodu je svih šest binding-a bilo NULL, obe source tabele prazne, a readiness false.

Generator je zatim proizveo novi povezani SQL/manifest. Ciljani test je izvršio stvarnu konfiguraciju i povlačenje, a završni build --check potvrdio je tačne generisane bajtove. Builder, policy input, source ugovor i generisani SQL nisu naknadno menjani radi ovog README ažuriranja.

## Odobreni sadržaj i izvršni ugovor

Svih 15 originalnih pravila, rokovi, policy ID/version, owner O-09/O-10 autoritet i originalni R53 dokumenti ostaju sačuvani. Tri provenance polja vezana su za stvarni runtime, native arhiv i export projekciju. Istorijska oznaka u policyVersion-u ne zamenjuje ova precizna source polja.

| Deo | Provereni ugovor |
| --- | --- |
| Napušteni nevezani AI | AI_ABANDONED_UNBOUND; 2.592.000 sekundi od utvrđene neaktivnosti |
| Terminalni zadatak bez Dogovora | NEED_TERMINAL_UNAGREED; 2.592.000 sekundi od serverskog terminalnog prelaza; task-only precizna lokacija PURPOSE_END |
| Pravne saglasnosti posle zatvaranja | LEGAL_CONSENT_CLOSED; tri kalendarske godine od potvrđenog zatvaranja, UTC |
| Export artefakt i privremeni snapshot | 604.800 sekundi |
| Pojedinačni download grant | 300 sekundi |
| Export sadržaj | Svih 78 postojećih dataset-a sa njihovim tačnim poljima |

legalConsent metadata je tačno:

~~~json
{
  "schemaVersion": 1,
  "adapterVersion": "R53_LEGAL_CONSENT_CLOSED_V1",
  "dataset": "LEGAL_CONSENT_CLOSED",
  "dataClass": "LEGAL_CONSENT",
  "action": "DELETE",
  "trigger": "CONFIRMED_ACCOUNT_CLOSED",
  "calendarYears": 3,
  "calendarZone": "UTC"
}
~~~

U izvršenoj konfiguracionoj proveri objava je napravila četiri policy binding-a: export, AI, Need i legalConsent. Nije napravila korisnička prihvatanja, processor map, source potvrde ili legacy closure binding. Source readiness ostao je false; stvarni claim vratio je NOT_READY / SOURCE_NOT_READY.

Tri periodična adaptera pokrivaju svoje tačno definisane podtipove. Ovaj paket ne proglašava sve ostale periode i podtipove iz 15 pravila već implementiranim.

## Šta je stvarno provereno

| Sadržajni scenario | Ishod |
| --- | --- |
| Tačan izvor i autoritet | Odbijeni pogrešan PG17 cilj, odsutan/pogrešan R53 izvor, pogrešan marker, STRICT/ACL odstupanje, promenjen katalog i neodgovarajući inventar |
| Objava i binding-i | Sačuvano 15 klasa/pravila, postojeći reference timestamps, pravni redovi i runtime definicije; četiri očekivana binding-a prisutna |
| Duplikat i izmenjena politika | Odbijena druga objava i validno hash-ovan predug export rok |
| Tačan legalConsent ugovor | Odbijeni drugi period, druga zona, odsutan adapter i dodatno polje uprkos ispravnom novom content hash-u; originalni binding vraćen |
| Stvarni zahtev i povlačenje | Prihvaćen export zahtev sprečio retirement; posle vraćanja testnog zahteva nekorišćena politika povučena uz sačuvana pravila i po jedan tačan publication/retirement audit |

TAP sadrži pet podscenarija i njihov roditeljski test: 6 passed, 0 failed, 0 cancelled i 0 skipped. Posebni proof beleži pet poslovnih scenarija i 15 odbijanja; ti brojevi ne predstavljaju dodatne TAP testove.

Mutatori koriste eksplicitni READ COMMITTED. Retirement uzima direktan ACCESS EXCLUSIVE lock na public.data_export_requests pre provere nekorišćenosti. Provera je namerno postavila session default na SERIALIZABLE, a stvarni readback potvrdio je read committed iz kandidata. Povlačenje čuva policy identitet, svih 15 pravila, kanonski inventar i audit istoriju; svi policy binding-i zatim postaju NULL.

## Datoteke i reprodukcija

| Datoteka | Svrha |
| --- | --- |
| [approved-policy-input.json](approved-policy-input.json) | Postojeća odobrena pravila i stvarni source identiteti |
| [source-contract.json](source-contract.json) | Tačan native source ugovor i poreklo svih proveravanih pinova |
| [build.py](build.py), [manifest.json](manifest.json) | Determinističko generisanje i hash-evi izlaza |
| [preflight.sql](preflight.sql), [readback.sql](readback.sql) | Ponovljive read-only provere sa ROLLBACK |
| [forward.review.sql](forward.review.sql) | Jedna atomska konfiguraciona transakcija sa stvarnim audit-om |
| [retire-unused.review.sql](retire-unused.review.sql) | Povlačenje isključivo potpuno nekorišćene konfiguracije |
| [configuration.test.cjs](configuration.test.cjs) | Pet povezanih scenarija i stvarne negativne kontrole |
| [qualification.json](qualification.json), [local-qualification.tap](local-qualification.tap) | Novi stvarni rezultat ovog paketa |
| [proofs/source-harvest-proof.json](proofs/source-harvest-proof.json) | Potvrđeno poređenje svih 797 rutina i 11 potpunih pinova |
| [ci/run-49212172363/](ci/run-49212172363/) | Potpuni sačuvani izvori, izlazi, originalni logovi i inventar |

Za namernu reprodukciju sa zaključanim zavisnostima:

~~~sh
python3 -B scripts/lab/r10-approved-config-20261213/build.py --check
node --test --test-reporter=tap scripts/lab/r10-approved-config-20261213/configuration.test.cjs
~~~

Ponovno izvođenje source ugovora dostupno je preko istog harvest-a; nije potrebno ponavljati ga bez promene izvora ili konkretne sumnje u reprodukciju:

~~~sh
node scripts/lab/r10-approved-config-20261213/proofs/harvest.cjs \
  --archive-dir scripts/lab/fresh-install-20261211/ci/run-49202158145/proofs \
  --archive-commit df43e3ffa22c92ba0532f414dbff457f9c9497a4 \
  --run-metadata scripts/lab/fresh-install-20261211/ci/run-49202158145/github-run.json \
  --check
~~~

## Granice dokaza i hosted primena

Konfiguracioni test izvršen je u PGlite PostgreSQL 18.3, server_version_num 180003. Originalna PG17 provera cilja prvo je stvarno odbijena; test potom menja samo jednu verzijsku proveru u memoriji. Poslovne funkcije nisu zamenjene stubovima. Ovo nije nova native PG17 provera konfiguracionog SQL-a niti dvosesijski MVCC dokaz.

Odvojeni native runtime dokaz run-a 49202158145 obuhvata jednu čistu instalaciju kvalifikovanog izvora sa 795 rutina, stvarni R10 replay do 797 rutina, rollback/savepoint, 13 semantičkih slučajeva i HTTP/Auth tokove. Ne tvrdi zasebnu fresh instalaciju sa 797 rutina. Njegovi OID-zavisni seals ne kopiraju se u LAB.

Oznaka SOURCE_CANDIDATE_NOT_HOSTED_APPLIED u manifestu označava izostanak hosted primene. Uspeh konfiguracione provere je dokumentovan gornjim stvarnim run-om i proof-ovima. Pre hosted objave ostaju potrebni aktuelan konačni source readback i pripremljen export worker/transport, pošto objavljena export konfiguracija omogućava prihvatanje zahteva. Source potvrde, procesorske činjenice i javna produkcija ovim paketom nisu aktivirani.

Arhivski CI qualification zapis nastao je pre Git object publication koraka i zato izvorno čuva PENDING / NOT_ASSERTED_BEFORE_RUN_COMPLETION. Taj original nije prepisan: naknadni stvarni Actions run završen je success i napravio je gore navedeni commit 2ae6091f. Ovo razlikuje trenutak nastanka dokaza od završenog ishoda.

## Istorijska osnova

Prethodni c8/797 paket, izgubljeni originalni lokalni logovi i sačuvana rekonstrukcija ostaju istorijski trag. Njihovi rezultati nisu korišćeni kao novi PASS. Detalji su sačuvani u [prethodnom README-u](https://github.com/uskocibusiness-boop/USKOCI-EAN/blob/fc63b2bf1061badb61a48f2a4504482e2f856e6a/scripts/lab/r10-approved-config-20261213/README.md) i u arhivskom izvornom README-u ovog CI run-a; aktuelni autoritet su gornji kvalifikovani source ugovor i stvarni rezultat run-a 49212172363.
