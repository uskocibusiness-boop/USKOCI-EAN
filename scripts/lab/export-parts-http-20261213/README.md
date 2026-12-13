# WI70 — native HTTP driver integracija

## Source checkpoint i status

Originalni pregledani feature commit `b0d6f637f431bb086713e4c48c88f58c180c4255` sačuvan je kroz `evidence/wi70-source-b0d6f637`. Samo taj feature commit replay-ovan je na main `3ad39f88bd9a911de1a9fd79c59ea574e21c6459`, nakon njegovog potvrđenog odvajanja media/Auth LOCAL-only readiness fixture-a. Replayed feature je `c3d93db3d`; ova integracija dolazi zasebnim commitom.

**Nije pokrenut novi Edge ili native HTTP driver nad starim SQL-om.** SQL006 nije potvrđen kao primenjen, WI70 nije primenjen/deployovan i postojeći current capture nije menjan. Sveži stvarni post-SQL006 + post-WI70 capture, pregled i fresh izvor obavezni su pre runtime pokretanja. Ovaj source delta ne predstavlja novi LAB, uređaj ili native HTTP PASS.

## Izvršno povezivanje

`local-http-media.cjs` sada koristi `local-http-export.cjs`. Pre prvog Edge zahteva driver zahteva captured postimage svih 29 export rutina iz SHA-pinned WI70 manifest/preimage izvora. To uključuje čitav claim/ACK/complete/download/cleanup/R10 ugovor i obe nove rutine. Stari cohort sa 47 rutina se eksplicitno odbija kodom `LOCAL_EXPORT_POST_WI70_CAPTURE_REQUIRED`.

Nakon postojećeg punog cohort/native preflight-a dodatni READ ONLY preflight potvrđuje kolone, tipove i nullability, validirani shape check, povučeni ukupni byte limit, owner/ACL/RLS, private bucket sa 8 MiB po objektu i `application/octet-stream`, te readiness=false. Postojeći `initialSQL(retained)`, `qualificationInputSQL(retained)` i `restorationSQL` nisu prepisani. LOCAL Auth fixture nastavlja samostalno otvaranje i zatvaranje istog pregledanog readiness okvira.

Priprema dopušta stvarni `PROCESSING` rezultat i pre nastavka čita autoritativni receipt. Jedan transportni `READY` odgovor nije dovoljan za download. Driver koristi postojeći prepare admission interval i ukupni test deadline; to nije nova polling petlja proizvoda.

## Prirodna velika projekcija

Fixture dodaje 2300 sintetičkih USER poruka u postojeći sopstveni AI razgovor. Svaka ostaje ispod stvarnog 4000-character CHECK-a, a zbir njihovih UTF8 tela prelazi 8 MiB. Constraint-i i trigger-i ostaju uključeni. Jedna poruka zasebnog stvarno Auth-kreiranog naloga proverava ownership filter.

`private.data_export_snapshot` i ceo dataset/policy/projection ugovor ostaju neizmenjeni. Stvarni claim i worker generišu kopiju, isporučuju delove u Storage i uklanjaju snapshot pri READY. Posle toga se menja jedna živa izvorna poruka; finalni JSON i dalje mora sadržati originalnih 2300 poruka zamrznute generacije i nijednu stranu poruku.

Driver sekvencijalno proverava granice, identifikatore, expiry i per-part SHA, upisuje jednu privremenu datoteku dozvole 0600, proverava ukupni SHA256/MD5 i fizički ponovo pročita završni JSON. Parsira samo potpun JSON. Privatna datoteka se uklanja i pri grešci. Završno kompletno JSON čitanje je namerna inspekcija sintetičkog fixture-a u Node test driver-u; ne predstavlja dokaz ograničene ukupne memorije tog driver-a niti menja produkcione adaptere.

## Autoritet, istek i brisanje

Foreign i revoke negativni pozivi sada šalju važeći `partIndex` i zahtevaju pravi autoritativni `EXPORT_NOT_AVAILABLE` odgovor. Ne mogu slučajno proći na 400 zbog starog payload-a bez indeksa.

Native grant proba prvo potvrđuje stvarni grant, zatim mu samo na privatnom lokalnom fixture-u postavlja budući rok od 200 ms. Nakon stvarnog protoka vremena own-token confirm mora dati false, a service resolve mora vratiti tačno SQLSTATE `55000` / `EXPORT_GRANT_EXPIRED`. Ponovni readback mora potvrditi isti READY artefakt; generički `EXPORT_NOT_READY` nije prihvatljiv rezultat ove probe. Ne menja autoritativne funkcije, policy ili artifact expiry. Ovo je stvarni istek granta preko Auth/PostgREST-a; **nije tvrdnja da je transportni odgovor veštački zadržan nakon SQL confirm-a**. Taj precizni after-confirm race ostaje zasebno pokriven postojećom source-level regresijom.

Novi grant zatim dopušta deo 0; stvarni revoke sprečava deo 1. Brojanje Storage fixture-a koristi tri postojeća media objekta plus stvarni broj export delova. Stvarni closure worker briše sve delove; za svaku tačnu putanju driver zatim traži pozitivan Storage `NoSuchKey`/`not_found` dokaz. Generički 404 nije dokaz odsustva. Nema umetanja fabricated Storage redova, absence potvrda ili closure receipt-a. Ovaj native scenario kvalifikuje closure cleanup delova; običan export cleanup worker ima odvojene povezane source-level provere.

## Izbor sledećeg stvarnog HTTP cohort-a

Postojeći composer je `/workspace/scratch/06877eab8578/.local-compose-fresh-review.py`; njegov current 773 capture i izlazi nisu izmenjeni. Pri sledećem stvarnom capture-u postojeći izbor `names` treba proširiti sledećom source-derived skupinom **pre** izbora metadata redova:

```python
names |= set(json.loads(subprocess.check_output([
    'node', '-e',
    "process.stdout.write(JSON.stringify(require('./scripts/lab/final-runtime-20261211/lifecycle/local-http-export.cjs').exportCohortNames()))"
], cwd=root)))
```

Helper izvodi 29 imena iz tačnog WI70 paketa. Postojeća 47 imena plus nova nedostajuća imena daju očekivanih 65 rutina uz istu overload strukturu. Broj nije zamena za dokaz: svaki izabrani aktuelni overload mora biti byte/metadata identičan objektu u punom `current-generation-manifest.json`, kroz isti capture hash i `reviewed-source.json` proveru. Ne dopisivati projektovana routine tela u LAB metadata.

JS i Python cohort testovi proveravaju tačan skup imena izveden iz pregledanih manifest-a, umesto zastarele fiksne konstante 47. Stari capture ostaje istorijski važeći podatak; multipart runtime admission ga i dalje odbija. Nakon stvarne primene nova cela skupina je obavezna.

## Lokalne provere

```sh
node --test scripts/local-http-export-runtime.test.cjs scripts/local-http-media-runtime.test.cjs scripts/local-http-auth-runtime.test.cjs
python scripts/lab/fresh-install-20261211/test_runner.py FreshAdmission.test_current_http_cohort_rows_are_exact_generation_objects FreshAdmission.test_current_http_cohort_cannot_swap_function_metadata_behind_valid_file_hash
```

Provere uključuju stvarno fizičko spajanje >8 MiB UTF8 presečenog JSON-a, brisanje privremenog fajla pri korupciji ili pogrešnom ukupnom hash-u, tačan postimage admission, minimalni schema/bucket preflight, prirodnu fixture veličinu, nastavak PROCESSING, stroge authority denials i pozitivnu Storage absence semantiku. Stvarni stack se ne podiže i mreža se ne poziva u ovim testovima. `local-proof.json` vezuje rezultate za tačne source hash-eve.
