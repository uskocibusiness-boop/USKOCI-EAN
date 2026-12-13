# R10 — odobrena R53/O-10 konfiguracija za tačan c8/797 izvor

**Status: rekonstruisan i lokalno provereni izvor, bez hosted primene.** Paket priprema stvarnu politiku na osnovu postojećih O-09/O-10 odluka i originalnog R53 arhiva. Ne predstavlja novu stručnu pravnu potvrdu, potvrdu konkretnih naloga procesora ili javnu produkcionu aktivaciju.

Forward postavlja tri stvarna policy binding-a: export, napušteni nevezani AI i terminalni zadatak bez Dogovora. Export RPC zatim može prihvatiti zahtev. AI/Need izvršavanje i dalje ostaje zatvoreno jer `retention_ai_source_ready()` mora ostati `false`. Zato objava ove konfiguracije zahteva kvalifikovan konačni izvor i stvarno pripremljen export worker/transport; ovo nije samo opisna dopuna inventara.

## Autoritet i izvor

- Runtime je tačan commit `c8e85d42f4def03667911eb7592825275b86f94b`, uspešno kvalifikovan u native run-u `49159911907`.
- Originalni application SQL nalazi se u `scripts/lab/fresh-install-20261211/ci/run-49159911907/proofs/isolated-candidate-application.sql`; SHA256 je `45e5835c5224242799b825c53fa4fff701a805a97e411cbd91a4b15da6d8a718`.
- Konfiguraciona osnova je njegov linearni potomak `1c6bfe7294ad5ba7d96a2d9cd02185cab97b654d`, koji čuva taj native dokaz i kanonski inventar 15 klasa. Runtime797 u njemu nije promenjen.
- Isti code/description/required/active redovi preuzimaju se iz `scripts/lab/final-runtime-20261211/activation/reference-forward.sql`, SHA256 `3a102498d4148f33efbd3a781e1ef0ac68c0e698b0e301a631a2429514b45124`. Postojeći identični redovi, uključujući `updated_at`, ostaju nepromenjeni. Prazna instalacija dobija taj isti inventar; delimičan ili različit inventar se odbija.
- Originalni `USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip` ima SHA256 `e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c`. Generator proverava njegove originalne TERMS/PRIVACY bajtove i već pripremljene identitete `1.0-R53-LAB`.
- Postojeća odobrenja i izvorna kontinuitetna evidencija nalaze se u `scripts/lab/final-runtime-20261211/legal-approval-continuity.json` i jedinom centralnom planu. Stare interne `UNRESOLVED` oznake ne stvaraju novu obavezu odobravanja već odobrenih rokova.

`approved-policy-input.json` sadrži 15 konkretnih kriterijuma, uz izvore u R53 Politici privatnosti §§2–4,6 i dokumentu Brisanje naloga §§2–3. Složene klase nisu pretvorene u jedan proizvoljan rok. Na primer, tehnički zapis, bezbednosni dokaz i uslovna evidencija reklamacije zadržavaju različite kriterijume; precizna lokacija uklanja se po prestanku svrhe, bez blanket produženja na 30 dana.

## Stvarni izvršivi deo

| Deo | Tačan ugovor |
| --- | --- |
| Napušteni nevezani AI | `AI_ABANDONED_UNBOUND`, 2.592.000 sekundi od utvrđene neaktivnosti |
| Terminalan zadatak | `NEED_TERMINAL_UNAGREED`, 2.592.000 sekundi od serverskog terminalnog prelaza, bez sadašnjeg ili istorijskog Dogovora |
| Task-only precizna lokacija | `PURPOSE_END` |
| Export artefakt i privremeni snapshot | Najviše 604.800 sekundi |
| Pojedinačni download grant | 300 sekundi, unutar postojećeg maksimalnog ugovora |
| Export projekcija | Svih 78 postojećih dataset-a i njihovih tačnih polja; projection `9f218146faa8047c7d0649d5dd22461154e1e601b0210a72660b992467aeb993` |

Postojeća dva periodična adaptera pokrivaju samo ta dva podtipa. Još 13 klasa i nepokriveni podtipovi ostaju označeni kao nedovršen izvršni kod, iako je odgovarajući kriterijum već dokumentovan. Ovaj paket ih ne proglašava implementiranim.

## Datoteke i reprodukcija

| Datoteka | Svrha |
| --- | --- |
| `approved-policy-input.json` | Stvarni odobreni kriterijumi, kanonski identiteti i granice konfiguracije |
| `source-contract.json` | Svih797 body census,10 potpunih definicija/ACL pinova,78 export i15 closure klasa/127 relacija |
| `build.py` | Deterministički generator bez izvršnog DB poziva |
| `preflight.sql` | Ponovljivo čitanje, provera tačnog LAB-a i prazne politike, pa ROLLBACK |
| `forward.review.sql` | Jedna atomska konfiguraciona transakcija i stvarni audit događaj |
| `readback.sql` | Tačno poređenje konfiguracije, audit-a i očekivanih binding-a, pa ROLLBACK |
| `retire-unused.review.sql` | Povlačenje isključivo potpuno nekorišćene konfiguracije, uz očuvanu istoriju |
| `configuration.test.cjs` | Povezana lokalna provera stvarnih funkcija i negativa |
| `qualification.json`, `local-qualification.tap` | Novi stvarni rezultat rekonstruisane verzije |
| `proofs/` | Poreklo rekonstrukcije, originalni novi neuspešan pokušaj, parser i source harvest |

```sh
python scripts/lab/r10-approved-config-20261213/build.py --check
node --test scripts/lab/r10-approved-config-20261213/configuration.test.cjs
```

`proofs/harvest.cjs` može ponovo izvesti source ugovor iz postojećeg punog relational loader-a. Svih797 tela mora biti jednako originalnim native bajtovima. Svaki od deset potpisa mora imati potpuno jednak `pg_get_functiondef`, identitetske argumente i ACL kao originalni native SQL. Harvest nije hosted readback niti zamena za native kvalifikaciju.

## Admission i oporavak

Prihvaćen je samo PostgreSQL17, baza i korisnik `postgres`, sa jednim tačnim markerom LAB projekta `fvyqqudqvizjrxaflhex`. Proverava se797 rutina/170 relacija, pun body census,10 konkretnih potpunih definicija i ACL-ova, tačan trenutni katalog i originalni aktivni R53 par. Politika/pravila moraju biti prazni. Inventar može biti prazan ili identičan već postojećem kanonskom seed-u.

Provera pune definicije je neophodna: promena audit funkcije u `STRICT` ostavlja telo i body census nepromenjenim, ali bi preskočila audit poziv sa NULL actor/version argumentima. Negativna kontrola zaista izvršava `ALTER FUNCTION ... STRICT`, zahteva odbijanje, vraća originalnu definiciju i tek onda nastavlja pozitivnu proveru. Oba konfiguraciona upisa dodatno zahtevaju stvarni tačan audit red.

Mutatori izričito počinju sa `BEGIN ISOLATION LEVEL READ COMMITTED`. Povlačenje uzima direktan `ACCESS EXCLUSIVE` lock na `public.data_export_requests`, pre provere nekorišćenosti. Ne uzima najpre slabiji lock iste tabele radi kasnijeg upgrade-a. Time prethodni request koji je već čitao tabelu završava pre unused provere, a sledeći čitalac čeka kraj povlačenja. `READ COMMITTED` obezbeđuje da unused SELECT nakon čekanja vidi ranije dovršeni zahtev, bez nasleđivanja starog session snapshot-a.

Politike, pravila, inventar, pravni redovi, potvrde izvora i izvršne tabele zaključavaju se pre relevantnih provera. Timeout ili deadlock vraća transakciju; ne zaobilazi se zaštita. Bilo koji postojeći export zahtev, artefakt, retention job ili closure execution odbija retirement. Za korišćenu politiku potreban je zaseban pregledan successor, ne brisanje istorije.

Retirement postavlja `retired_at`, čuva svih15 pravila, kanonski inventar, policy identitet i audit istoriju. Ne briše prihvatanja ili poslovne zahteve. Svi policy binding-i zatim ponovo postaju NULL. Ovo nije brisanje ili prepisivanje prethodne politike radi ponovnog uključivanja.

## Šta ostaje odvojeno

- `account_closure_execution` ostaje NULL. Novi start koristi `OWNER_AF_D22_EVENT_ERASURE_V1`; legacy blanket `RETAIN_RESTRICTED` konfiguracija nije potrebna za tu putanju.
- Obe source attestation tabele ostaju prazne, a `retention_ai_source_ready()` false. Konačna potvrda mora koristiti stvarni konačni hosted kohort i njegov pun metadata/readback; native OID-zavisni digest se ne kopira u LAB.
- Ne stvaraju se korisnički acceptance događaji. Korisnikovo prihvatanje ide kroz stvarni postojeći tok.
- Ne unose se izmišljene DPA potvrde, acceptance verzije, billing status, regioni, transfer ili backup/PITR rokovi konkretnih procesorskih naloga. R53 opis dobavljača nije dokaz njihovog stvarnog ugovornog stanja. Stari nepouzdani novembarski redovi ostaju predmet postojećeg quarantine izvora.
- Ne uvodi se novi provider runtime gate ili arhitektura. Postojeća tehnička spremnost i stvarna procesorska evidencija ostaju različite činjenice.
- Posle SQL004/795 potreban je stvaran novi kvalifikovani source harvest. Zamena samo broja797 sa795 ne zadovoljava ovaj ugovor.

## Kvalifikacija i gubitak prethodnog izvršnog okruženja

Prethodni lokalni paket nije stigao do Git checkpointa pre zamene izvršnog okruženja. Njegovi bajtovi i lokalni logovi su izgubljeni; sačuvani istorijski hash-evi i ranije prijavljeni rezultat nisu predstavljeni kao vraćeni originali. Rekonstrukcija koristi Git i originalni native c8 artefakt koji je sačuvan na udaljenom repozitorijumu.

Novi ciljani skup ima5/5 PASS i11 negativnih kontrola. Puni797 fixture koristi PGlite PostgreSQL18.3; originalni trajni PG17 guard prvo se odbija, a test menja samo tu jednu verzijsku proveru u memoriji. Poslovne funkcije, source readiness i politika nisu zamenjeni stubovima. Postojeći loader dokumentuje managed Auth/Storage i nedostupne PostGIS platform seams; prostorna operacija ostaje `NATIVE_POSTGIS_REQUIRED`.

Prvi novi pokušaj je izvršio stvarnu objavu i request/retirement granicu, ali njegov readback test koristio je rezervisani SQL alias `grant`. Originalni neuspešni log je sačuvan. Ispravljen je samo testni alias u `download`; završni novi log pokazuje5/5. Povlačenje je izvršeno sa session default `SERIALIZABLE`, a stvarni readback potvrdio je eksplicitni `read committed` iz kandidata.

Ovo nije native dvosesijski MVCC dokaz, hosted primena, procesorska potvrda ili objava javnog izdanja. Postojeći uspešni native c8 dokaz ostaje važeći samo za svoj ranije sačuvani SQL/HTTP/Auth/Storage obim.
