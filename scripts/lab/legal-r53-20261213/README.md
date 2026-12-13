# R53 — konkretan paket za odobrenu objavu u LAB-u

## Rezultat i granica

Pripremljen je jedan atomski publication paket za postojeći
`private.legal_document_versions`: originalni TERMS/PRIVACY iz vlasničkog
R53 arhivskog paketa, sa jasnom oznakom `1.0-R53-LAB`. Neaktivni kandidat
koji nikada nije primenjen povučen je posle razjašnjenja lokalne LAB
semantike. Ovaj dodatak nije drugi plan; status razvoja pripada jedinom
`docs/plan/CODEX_PLAN_RADA.md`.

Vlasnik je već odobrio funkcionalan izolovani LAB sa svojim testnim
nalozima. Nije potrebno novo odobrenje istog R53 sadržaja ili O-09/O-10
rokova. Ovaj paket ne čeka budući javni PROD datum. Hosted primenu i
postflight obavlja root nakon pregleda; autor ovog paketa izvršio je samo
živa read-only čitanja. `PREPARED_NOT_APPLIED` označava stanje pri predaji
paketa, ne tvrdnju o konačnom stanju posle kasnije root primene.

## Tačan izvor i verzija

Originalni ZIP je
`docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip`:
2.784.010 bajtova, 56 članova, SHA-256
`e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c`.
Generator ponavlja postojeću proveru arhive, osam sačuvanih HTTP odgovora
i 16 ugrađenih pravnih tekstova; odbija razliku prema
`source-recovery.json`.

| Izvorni član arhive | Izvršna uloga | SHA-256 izvornih bajtova |
|---|---|---|
| `legal/uslovi-koriscenja.html` | TERMS | `5df6cec657af16c806356807e74a82e8822d8829c06d9b4040068b08c0a2eb3a` |
| `legal/politika-privatnosti.html` | PRIVACY | `05cd9cd445a44815a9bf0c806e43250d07c393cd9aa6a18d3e6c256b3d044715` |
| `legal/brisanje-naloga.html` | Referenca, bez novog SQL document_kind | `ceecd1282136af098891765b5bcb32182dc979c8caad0cb1407dcd4dae99cafe` |
| `legal/podrska.html` | Referenca, bez novog SQL document_kind | `2f49537fa3c5d12ccf950e2809de121c486e0f53cd6b9286fcf74366a00ba850` |

Izvorni sadržaj ostaje verzija `1.0`; `1.0-R53-LAB` je oznaka verzije
objavljene u izolovanom LAB registru. Ne predstavlja izmenjeni pravni
tekst. ID-evi su deterministički vezani za tačan LAB, vrstu i hash:
TERMS `444f4c6f-e248-5c2f-b11b-cd1f3a43f250`, PRIVACY
`a05495fe-659b-54c8-86a8-f1907c2798c3`. `docs/legal` nije prepisan.
Hash-evi nisu izvedeni iz normalizovanog Cloudflare odgovora.

## Zašto LAB datum nije datum javnog izdanja

R53 §1 kaže: „Ovi Uslovi primenjuju se od početka javnog pružanja usluge
putem aplikacije.” Ta klauzula ostaje nepromenjena. Privatna kvalifikacija
LAB-a ne proglašava početak javne usluge.

Konkretan SQL ugovor čita aktivan par i proverava lokalne
`published_at/effective_at <= statement_timestamp()`. Nema globalnog
PROD datuma ili provere da je javna aplikacija puštena. `lab-publish.sql`
zato hvata jedan stvarni `clock_timestamp()` unutar uspešne LAB
transakcije i koristi ga za oba dokumenta. Taj trenutak označava njihovu
dostupnost i aktivaciju u ovom LAB API-ju. Nije izmišljeni istorijski datum
sajta, datum pravnog mišljenja ili javnog PROD lansiranja.

Sačuvani HTTP odgovori iz 11. decembra dokazuju tadašnju dostupnost sajta,
ali se ne prepisuju kao prvi datum objave. Postojeći kontinuitet O-09/O-10
i R53 prihvatanja ostaje u
`scripts/lab/final-runtime-20261211/legal-approval-continuity.json`.
Ne nastaje novo stručno pravno mišljenje ili javna saglasnost.

## Jedan izvršni put

| Fajl | Uloga |
|---|---|
| `build.py` | Jedan deterministički generator; bez mreže ili baze |
| `lab-publication-metadata.json` | Tačni izvori, LAB ID-evi, verzija, vremenska semantika i routine preimage |
| `lab-guard.sql.in` | Zajednički guard izvora, okruženja, vlasništva, RLS-a, ACL-a i postojećih funkcija |
| `lab-publish.sql.in`, `lab-publish.sql` | Šablon i izvršni kandidat atomskog upisa dva aktivna LAB reda |
| `lab-rollback.sql.in`, `lab-rollback.sql` | Šablon i rollback koji odbija brisanje nakon prvog prihvatanja |
| `preflight.sql` | Samo čitanje stvarnog preimage-a |
| `lab-readback.sql` | Odvojeni readback nakon COMMIT-a ili rollback-a |
| `r10-readback.sql` | Odvojeno čitanje četiri R10 binding-a, readiness-a i izvora |
| `manifest.json` | Hash-evi konkretnog izlaza i njegovih generator/template/readback izvora |
| `verify.cjs`, `local-publication-proof.json` | Izvršena uska PGlite kvalifikacija i njena ograničenja |
| `lab-readonly-preflight.json`, `r10-before-publication.json` | Stvarni LAB read-only rezultati pre primene |

Ponovljiva lokalna provera iz korena repozitorijuma:

```sh
python3 scripts/lab/legal-r53-20261213/build.py --check
node scripts/lab/legal-r53-20261213/verify.cjs
```

Generator bez `--check` obnavlja isti izlaz; `--out` bira pregledni
direktorijum. Verifier sa `--write-report` obnavlja samo lokalni dokaz.
Ne postoji opcija za lažni kalendarski datum ili drugi publication put.

Redosled root prenosa je preflight i R10 pre-read → pregled tačnih
hash-eva → `lab-publish.sql` → poseban zahtev `lab-readback.sql` i
`r10-readback.sql` → zapis rezultata. Odvojeni readback je nameran:
postojeći getter koristi `statement_timestamp()`, dok stvarni događaj
objave pravilno koristi kasniji `clock_timestamp()` iz transakcije.

## Upis, ponavljanje i povlačenje

Guard zahteva PostgreSQL 17, korisnika i bazu `postgres`, jedini marker
`fvyqqudqvizjrxaflhex / ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION`,
vlasnika `postgres`, forced RLS i table ACL samo za `postgres`.
Četiri postojeće funkcije imaju pinovano telo, potpis, prava, jezik,
volatilnost i search_path. Nema novog RPC-a, tabele, granta ili sistema.

Prva primena zahteva prazan registar i acceptance ledger, kao i nula
retention policy/processor setova. Pod table lock-om upisuje se samo
tačan TERMS/PRIVACY par. Ponovljen identičan zahtev čuva iste redove i
prvi stvarni timestamp. Bilo koja druga postojeća verzija ili promenjena
konfiguracija zaustavlja transakciju.

Rollback zaključava legal registar sa `ACCESS EXCLUSIVE` pre provere
acceptance ledger-a. Tako čeka i stari `FOR SHARE` writer i noviji reviewed
acceptance put. Uklanja samo tačan par i samo pre prvog prihvatanja, uz
odsustvo policy/processor zavisnosti. Čim postoji acceptance,
`LEGAL_R53_ROLLBACK_AFTER_ACCEPTANCE_FORBIDDEN` čuva i dokumente i istoriju.
Povlačenje nema pravo da briše korisničke potvrde. Timeout ostavlja celu
transakciju neprimenjenom.

## Izvršeni dokazi

**Živi LAB preflight, 13.12.2026. u 19:46:24.270963 UTC:** PostgreSQL 17,
tačan marker, owner/forced RLS/table ACL, sva četiri routine preimage-a
identična pripremljenom izvoru, nula legal/acceptance/policy/processor
redova i `LEGAL_DOCUMENTS_NOT_PUBLISHED`. Upit je READ ONLY/ROLLBACK.

**Živi R10 pre-read, 19:51:48.086280 UTC:** closure, erasure, export i
retention binding su NULL; `retentionSourceReady=false`; source pečati i
policy/processor setovi imaju nula redova. Ovo je stvarno prethodno
stanje, a ne unapred proglašen postflight.

**PGlite 0.5.8 / PostgreSQL 18.3:** stvarne definicije šest tabela,
default-i, ograničenja, FK, indeksi i RLS uzeti su iz snimljenog tekućeg
SQL-a. Stvarna get/accept/reviewed-accept tela i audit writer proveravaju
objavu oba dokumenta, jedinstven stvarni timestamp, ponavljanje bez
promene, prihvatanje sa dva naloga, izolaciju naloga i idempotentne
potvrde. Pogrešan review hash, anon pristup, direktan table pristup,
pogrešan marker i proširen table/RPC ACL se odbijaju. Rollback pre
prihvatanja uspeva i može se ponoviti; posle prihvatanja odbija bez
gubitka redova ili istorije.

Pozitivan PGlite prolaz menja samo jednu proveru PG major verzije u
memoriji verifier-a, sa 17 na 18; isporučeni SQL ostaje PG17-only.
Nepromenjeni SQL dokazano odbija PG18. Auth identiteti, `auth.users` i
marker su jasno označeni lokalni fixture-i. Ovo nije native PG17,
Auth/PostgREST, telefon, puna R10 kvalifikacija ili test više paralelnih
sesija. Te granice ostaju izričite u JSON dokazu.

## R10 i postojeći SQL006/WI70 ugovori

Legal-only upis ne objavljuje retention ili processor mapu, ne dopisuje
`closure_source_v5`/`closure_erasure_source_v5`, ne menja funkcijska tela,
schema/source digest-e ili `legalPolicyAttested`.

`closure_binding_v5`, `data_export_policy_binding` i
`retention_execution_binding` vraćaju NULL već pri odsutnom policy set-u.
`closure_erasure_binding_v5` ostaje NULL uz odsutan source pečat i zatvoren
source readiness. `retention_ai_source_ready` zavisi od stvarne šeme,
triggera i funkcijskih izvora, a ne od sadržaja legal registra. Iz toga
proizlazi da ovaj upis sam ne otvara četiri R10 binding-a; stvarni rezultat
posle prenosa proverava se `r10-readback.sql`.

Aktuelni SQL006
`scripts/lab/application-submit-wrapper-retirement-20261213/forward.sql`
i rollback proveravaju četiri zatvorena binding-a, source pečate i
funkcijske/schema identitete; ne zahtevaju nula legal redova. Aktuelni
WI70 `scripts/lab/export-parts-20261213/preflight.sql`, forward i rollback
proveravaju source readiness i svoj preimage, takođe bez uslova
`activeLegal=0`. Tekući
`scripts/lab/fresh-install-20261211/source/current-runtime-readback.sql`
čita `bindingsUnbound`, bez uslova praznog legal registra. Stari
`scripts/lab/final-runtime-20261211/readback.sql` za svoj istorijski paket
ima drugačiji `activeLegal=0` uslov; nije promenjen niti predstavljen kao
aktuelni gate.

Stvarni provider/DPA/region/transfer podaci i izvršno retention/export
mapiranje ostaju zasebne postojeće obaveze. Naziv provider-a u R53 nije
dokaz tih postavki. Budući javni PROD i objava aplikacije ostaju
neaktivirani i zahtevaju predviđenu završnu vlasničku potvrdu.
