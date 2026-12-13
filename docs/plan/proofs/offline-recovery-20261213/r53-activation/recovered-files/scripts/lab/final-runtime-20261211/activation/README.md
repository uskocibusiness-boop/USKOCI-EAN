# Izvršna veza R53, izvoza i brisanja u LAB-u

Ovo je dopuna postojećeg `final-runtime` paketa. Kanonski tekstualni kandidat ostaje `legal-internal/retention-policy-candidate-20261130.json`, a izvršni vlasnici ostaju postojeće tabele i funkcije. Nije napravljen novi registar, novi master plan niti nova tvrdnja o pravnoj reviziji SQL-a. Nije izvršen hosted upis.

## Konkretno utvrđeno i pripremljeno

Pravni par R53 je stvarno objavljen u LAB-u u **2026-12-13 20:01:24.306157 UTC**; dokaz je u `../../legal-r53-20261213/lab-publication-result.json`. To je izolovana LAB publikacija već prihvaćenog sadržaja. Javni PROD time nije aktiviran.

Read-only provera **20:14 UTC** utvrdila je da su `private.retention_data_classes` i `private.processor_provider_inventory` prazni. Aktuelni closure i export katalozi ipak sadrže istih **15 klasa**, a export katalog ima **76 skupova podataka**. Klase su postojeći tehnički inventar iz P3 i naknadno uvedene klase `AGREEMENT_REVIEWS`; njihov nedostajući seed nije neodobren rok čuvanja.

`reference-forward.sql` popunjava samo tih 15 klasa. Opisi postojećih tehničkih površina nalaze se uz isti kandidat, a stvarna imena se porede sa oba aktuelna kataloga. Opis klase obuhvata i aktivne podatke; rok za njen završeni/neaktivni podskup ne sužava tehnički inventar. Upis zahteva tačan LAB marker, PostgreSQL 17, vlasnika/ACL/RLS i oblik tabele, zatvorene politike i source veze. Prazan inventar popunjava se jednom; tačan replay čuva prve vremenske oznake; delimičan ili drugačiji inventar se odbija. Pre i posle upisa porede se pravni dokumenti, provider inventar, processor map i sva tri digest-a. Nema nove tabele, funkcije, pravila čuvanja ili source sertifikata. `reference-rollback.sql` odbija uklanjanje inventara posle vezivanja politike.

Kandidat je povezan sa autentičnim R53 ZIP-om i PRIVACY SHA-256. Svih 15 pravila sadrži odgovarajuću svrhu, kriterijum, izuzetak i osnov koji već postoji u R53. Za preciznu lokaciju i reputaciju nije dodat proizvoljan broj dana. Za command ledgere i pokušaje dostave naveden je opšti odobreni kriterijum svrhe; nema tvrdnje da je odobren univerzalni rok od 30 dana. Tekstualna matrica ne uključuje automatsko brisanje tih klasa.

`counselReference` beleži stvarni kontinuitet **O-09/O-10/R53** sa dokaznom putanjom i hash-om. Izričito ne tvrdi novu pravnu reviziju SQL adaptera. `effectiveAt` ostaje `null` u pripremi: stvarni trenutak eventualne zasebne LAB publikacije mora nastati u njenoj transakciji. Ne traži se ponovno odobrenje već potvrđenog sadržaja.

## Dva različita izvršna ugovora

| Tok | Stvarni uslov | Šta nije uslov tog toka |
| --- | --- | --- |
| Izvoz sopstvenih podataka | Postojeći `rpc_publish_retention_policy`, 15 pravila, objavljena R53 PRIVACY, tačan `USKOCI_EXPORT_DELIVERY_V2` payload, pregledana `OWN_ACCOUNT_V5_20` projekcija i upareni Edge/Storage tok | Processor map, erasure source sertifikat i uključivanje automatskog purge adaptera |
| Brisanje naloga putem `OWNER_AF_D22_EVENT_ERASURE_V1` | Konačan kvalifikovan izvor, tačan `closure_erasure_source_v5` zapis, stvarno važeći `retention_ai_source_ready()` i kvalifikovan Auth/Storage worker | Nova potvrda sadržaja, `retention_policy_sets` ili processor map; ovaj adapter izričito vraća `legalPolicyAttested=false` |

Read-only raspad **neizmenjenog aktuelnog readiness predikata** daje 12 strukturnih uslova `true`; jedino istorijsko poređenje source pečata daje `false`. Oba source registra su prazna. Ovo određuje stvarnu tehničku prepreku, ali samo po sebi ne opravdava novi pečat. Mora se kvalifikovati završni kohort funkcija i stvarni Auth/Storage životni ciklus, pa tek onda vezati tačno taj izvor. Ovde nema rebaseline-a niti zamene hosted predikata.

## Gotov export payload i potvrđeni redosled integracije

`export-preview.sql` je read-only. Vraća svih 15 pravila i po jednu eksplicitnu `INCLUDE` odluku sa dozvoljenim poljima za svih 76 pregledanih skupova. Nema čitanja ličnih redova. R53 ograničenje kopije je najviše sedam dana: artifact i privremeni snapshot koriste 604800 sekundi, a pojedinačna dozvola preuzimanja postojeći maksimum validatora od 900 sekundi. Hash sadržaja izračunava sam PostgreSQL nad JSONB prikazom, ne drugi JSON serializer.

Aktuelni pregledani payload ima `contentSha256` **`ea230bad2050dd3f4135334848ef93f3f4cd4365832e728004fca01d71131a01`** i projection SHA-256 **`5146eb4d20c26d083f37deb4ae313ac45d39b9f2311514dafdc95c84b6aa74fc`**. Preview odbija promenjen katalog, validator ili projekciju. Njegov payload se ne koristi posle kasnijeg O10/media zahvata bez novog očitavanja i pregleda stvarnog završnog izvora.

O10 hosted build admission trenutno traži sva četiri binding-a `NULL`, iako njegov uži forward preflight proverava `retention_execution IS NULL`. O10 menja katalog i projekciju. Zato se prvo dovršava postojeći pregledani O10/media kohort, zatim ponovo očitava stvarni katalog/projekcija, pa se objavljuje export-only konfiguracija kroz postojeći ugovor. Ne preskače se postojeći guard i ne održava paralelni draft registar.

**Postojeća hosted Edge verzija još nije uparena sa novim SQL-om.** Byte-readback dokazuje da `uskoci-data-export-worker` v13 i `uskoci-data-export-download` v12 još nemaju multipart kod koji postoji u repozitorijumu. `uskoci-account-closure-worker` v13 ima jednak `index.ts`, ali drugačiji `closure.ts` i deljeni `data-export.ts`. Dokaz sa hash-ovima svih povučenih datoteka je `edge-source-observation.json`. Potreban je kvalifikovan deploy odgovarajućeg postojećeg worker/download/closure kohorta; sama politika ne popravlja ovo neslaganje.

## Provider činjenice i stvarno nepotvrđeni podaci

| Oblast | Potvrđen izvor | Šta se iz toga ne sme izmisliti |
| --- | --- | --- |
| Supabase | Aktuelni projektni metadata: LAB `fvyqqudqvizjrxaflhex`, `eu-central-1`, PostgreSQL 17.11; R53 navodi Frankfurt i mogućnost prateće obrade van regiona | Konkretan ugovorni entitet/uloga, primenljivi DPA i transfer mehanizam, kompletan raspored podobrađivača i rezervnih kopija |
| Gemini | Aktuelni kod i postavljeni AI entrypoint-i; R53 identifikuje Gemini i navodi objavljenu politiku za plaćeni API, uključujući 55 dana zaštite od zloupotreba | Da je konkretan LAB kredencijal na plaćenom režimu, da je podešena posebna regionalna obrada ili da ne postoji drugo tehničko zadržavanje |
| LocationIQ | Aktuelni `uskoci-location-search` i worker resolver koriste odobreni `eu1.locationiq.com` endpoint | Da naziv endpoint-a dokazuje ceo ugovorni region, period čuvanja ili transfer zaštitu |
| Expo/FCM | Postoji postavljeni Expo transport i Android/Firebase integracija; R53 imenuje lanac dostave | Da su FCM credential, transport flags, enhanced security i prijem na telefonu stvarno kvalifikovani; APNs se ne proglašava aktivnim Android uslovom |
| Cloudflare, SES, ImprovMX, Gmail | R53 je prihvaćen izvor imenovanih svrha. **ImprovMX evidencija od sedam dana već je potvrđena**, odvojeno od Gmail sandučeta | Da je SMTP konkretnog LAB-a već konfigurisan na SES, da Gmail ima isti rok ili da su ugovorni/transfer detalji već provereni |
| Google/Apple prijava | Postojeći Google tok i uslovna Apple formulacija u R53; administrativna granica je dokumentovana u `docs/plan/proofs/lab-admin-access-20261213.json` | Da je nepročitani kredencijal odsutan ili da treba uvoditi novu Apple integraciju da bi Android LAB radio |

Prazan processor inventar nije popunjen pretpostavljenim ili istorijski karantinisanim ugovornim činjenicama. Stari `OPENAI_AI` se ne vraća: OpenAI adapter i njegovi runtime ključevi su povučeni. Za kasniju processor mapu treba upisati potvrđene aktuelne rute i stvarne ugovorne podatke u postojeći vlasnički registar; to nije runtime uslov za gore opisani export/owner-erasure tok. Nije potreban novi plaćeni servis ili budžet za ovaj posao.

## Provera i granica dokaza

Pokretanje:

```sh
python scripts/lab/final-runtime-20261211/activation/build.py --check
node scripts/lab/final-runtime-20261211/activation/verify.cjs
```

`local-verification.json` potvrđuje seed/replay/rollback i odbijanje drift-a, tačan postojeći publish RPC sa 15 pravila i stvarni V5_20 validator sa nativnim JSONB hash-om. Nepotpuno pravilo, pogrešan PRIVACY hash i neaktivan dokument se odbijaju. To je **PGlite PG18 uska validacija**, sa izričitim test seam-om za digest/katalog i zatvoreni closure/readiness. Ne predstavlja native PG17, R10 source, provider, telefon niti Auth/Storage HTTP kvalifikaciju. Neizmenjen PG17 kandidat je odbio PG18; samo verzijski guard promenjen je u memoriji testne instance.

`hosted-readonly-results.json` sadrži stvarne read-only rezultate za reference preflight, razloženi readiness i export preview, sa tačnim hash-ovima upita. `provider-observation.json` i `edge-source-observation.json` odvajaju projektni/Edge metadata od ugovora i credential konfiguracije. Nema hosted upisa, promene R53 paketa, source pečata, DEV upisa ili aktivacije javnog PROD-a.
