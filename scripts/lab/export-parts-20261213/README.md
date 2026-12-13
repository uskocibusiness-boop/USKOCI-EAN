# WI70 — jedna zamrznuta kopija, isporuka u delovima

## Status i granica

Ovo je **kandidat za LAB**, pripremljen iz grane `work/wi70-large-export-20261213`, sa osnovom `8cb73620a`. Nema izvršenog deploy-a, promene LAB baze, DEV-a, javnog PROD-a, aktiviranja politike, reattestation-a ili podizanja R10 readiness-a u ovom paketu. `retention_ai_source_ready()` mora ostati `false`.

Preimage sadrži 27 potpunih definicija i njihovih owner/ACL/argument/source pinova. Većina potiče iz punog LAB metadata snimka od 13.12.2026. u 14:25:35 UTC. Definicija `closure_erasure_program_digest_v5` namerno odgovara pregledanom **SQL006 postimage-u**. To nije tvrdnja da je SQL006 primenjen. `preflight.sql` odbija stariji ili bilo koji drugačiji runtime; odgovorna integracija prvo mora pribaviti potvrđen SQL006 readback. `bucket-preimage.json` je zasebno stvarno, read-only opažanje LAB bucket-a i broja artefakata, bez korisničkih redova.

Promena obuhvata 14 postojećih rutina, dve nove rutine i tri kolone u postojećem ledger-u. Nema nove tabele, paralelnog sistema za izvoz, novog naplatnog servisa ili zasebnog korisničkog zahteva po delu. Posle SQL006 očekivani broj aplikacionih rutina je 769; ovaj paket dodaje dve. Broj aplikacionih relacija ostaje 169.

## Ispravljeno poslovno ponašanje

Stari claim odbijao je celu kopiju veću od 8 MiB i trajno postavljao zahtev u `FAILED`. Sada je 8 MiB veličina pojedinačnog transportnog/Storage dela, a ne ukupna granica korisnikove kopije. Jedan postojeći zahtev, jedan `artifactGeneration`, ista projekcija i isti ukupni SHA256/MD5 predstavljaju jednu završnu JSON datoteku.

Postojeći `snapshot_text` nastaje jednom. Svaki naredni deo čita iste zamrznute UTF8 bajtove, ne ponavlja `data_export_snapshot` nad promenjenim tabelama. Delovi smeju preseći UTF8 znak; nijedan deo se zasebno ne parsira kao JSON. Prvi deo zadržava postojeći tačan `account/receipt/generation.json` put, naredni su `generation.json.N.part`, od N=1. Postojeće dozvoljene male kopije dobijaju jedan deo i ne menjaju put.

Tri nove kolone su `part_sha256`, `uploaded_part_count` i `worker_claim_id`. Poseban claim token sprečava da zakasneli worker potvrdi ili obori kasniji worker iste zamrznute generacije. Provereni prefiks se ne preskače; ACK je idempotentan. Normalan kraj radnog vremenskog intervala otpušta claim i ne troši postojeći budžet od pet neuspelih pokušaja. Nepoznat upload se proverava na istom tačnom putu; nema upsert-a, proizvoljnog novog artefakta ili brisanja nepoznato potvrđenog dela.

`READY` odmah uklanja privremeni `snapshot_text`. Opoziv, terminalna greška, istek i cleanup takođe ga uklanjaju pod postojećim redosledom zaključavanja. Globalni hold i closure uslovi, vlasništvo i autorizacija ostaju u postojećim potpunim funkcijama. Spremna kopija može se potvrditi nakon isteka privremenog snapshot-a ako su svi delovi već potvrđeni, bez ponovnog generisanja podataka.

Svaki download dela ponavlja proveru korisnikove sesije, svojine, aktivne generacije i dozvole. Manifest se proverava pre i posle Storage čitanja, a potvrda sopstvenim korisničkim tokenom i konačna provera isteka dolaze neposredno pre izdavanja bajtova. Nema javnog bucket-a niti potpisanog URL-a. Storage ostaje ograničen na 8 MiB po objektu; MIME postaje `application/octet-stream`, jer deo nije samostalan JSON dokument.

Cleanup obrađuje najviše 16 tačnih putanja po Storage batch-u i četiri paralelna absence čitanja. Generički HTTP 404 nije dokaz odsustva. Svaki očekivani deo mora biti potvrđeno odsutan, a tombstone ostaje podoban za usaglašavanje zakasnelog upload-a. Closure inventory i redaction provera uključuju sve delove, kao i decoder closure worker-a.

## Klijent i fizička datoteka

Klijent bira destinaciju pre čitanja delova. Svaki deo ima svež session read, potvrđene identifikatore/dužine/hash vrednosti, SHA256 proveru, ograničen buffer i svoj rok prekida. A→B→A promena naloga se odbija preko `accountRevision`, kao i promena rute, opoziv, istek i prekid. Nema nove polling petlje.

Native SDK58 koristi `File.open(FileMode.WriteOnly)` i čeka `writeBytes` za svaki deo pre brisanja radnog buffer-a. Write-only režim podržava SAF URI. Završni `await file.digest('MD5')` radi asinhrono preko nativnog IO dispatchera i streaming buffer-a; deprecated sinhroni `file.md5` se ne koristi. Oznaka `SAVED` sledi tek nakon fizičke dužine, digest-a i ponovne potvrde aktivnog vlasnika. Prekinut novi fajl se zatvara pre cleanup-a; neuspešan cleanup je eksplicitan.

Na web-u direktan directory picker i Web Locks omogućavaju tok sa ograničenim delovima. Lock po izvoznom filename-u obuhvata existence→create→exclusive writable→write/cleanup i sprečava dva taba aplikacije da prisvoje isti prazan entry. `getFileHandle({create:true})` sam po sebi nije dokaz exclusive creation-a; delete ownership se daje tek nakon uspešnog exclusive writable i potvrđenog praznog preimage-a. `showSaveFilePicker` se ne koristi, jer specifikacija dopušta pražnjenje ranije postojeće izabrane datoteke pre vraćanja handle-a.

Web swap se objavljuje tek nakon svih delova. Zatim se fizička datoteka proverava ograničenim slice čitanjima i per-part SHA256 vrednostima. Posle `close()` neproverena metadata ne postaje dokaz za brisanje: izmenjena/nepoznata datoteka ostaje na mestu uz `CLEANUP_FAILED`. Pri kasnom prekidu cleanup ponovo potvrđuje očekivani sadržaj, entry i metadata pre uklanjanja. Web Locks obuhvataju tabove iste origin/storage oblasti, nisu OS-wide transakcija nad spoljnim programima.

**Kompatibilni Blob fallback ostaje.** Kada directory/crypto/Web Locks mogućnosti nisu dostupne, browser prima sekvencijalni `ReadableStream` i sam materijalizuje kompletnu Blob kopiju. Aplikacija ne zadržava niz svih delova, ali ovaj fallback nije dokaz ograničene ukupne memorije ili disk streaming-a. Nema proizvoljnog ukupnog limita. Vraća `DOWNLOAD_STARTED`, ne potvrdu fizičkog čuvanja. Ruta ne prekida uspešno izdat Blob URL odmah po povratku adaptera; adapter poseduje kratak prozor za njegovo oslobađanje.

## Očuvane granice

`data_export_snapshot`, `data_export_dataset_catalog`, `data_export_policy_binding` i `data_export_projection_sha_v5` ostaju byte-for-byte isti. Nema promene skupa podataka, prava, pravne projekcije, trajanja politike, hold ugovora ili objave pravnih dokumenata. Nova ACK rutina ima samo service_role EXECUTE; privatni helper je postgres-only. R10 source inventory uključuje ceo postojeći export životni ciklus i novu ACK putanju (164→181), bez podizanja readiness-a ili menjanja binding-a.

## Fajlovi i reprodukcija

| Fajl | Namena |
| --- | --- |
| `preimage.json`, `bucket-preimage.json` | Tačne definicije/ACL/preimage i read-only bucket opažanje |
| `new-functions.sql` | Potpune ručno pregledane definicije novih/ponovo uređenih export rutina |
| `build.py` | Deterministička lokalna izgradnja, bez mreže i bez SQL izvršavanja |
| `preflight.sql` | READ ONLY: LAB marker, zatvoren readiness, potpuni routine pinovi, tabela/bucket, bez živog producer lease-a |
| `schema.sql`, `definitions.sql` | Izdvojeni izvršni izvor za pregled i fixture |
| `forward.sql` | Atomski preflight→DDL/full definitions→postflight |
| `rollback.sql`, `rollback-definitions.sql` | Guarded potpuni povrat prethodnih definicija, kolona, ograničenja i MIME-a |
| `native-rehearsal.md` | Precizna parent-owned savepoint rehearsal/apply specifikacija |
| `manifest.json`, `local-proof.json` | Source pinovi i stvarni lokalni rezultati; bez PII |

```sh
python scripts/lab/export-parts-20261213/build.py
node --test scripts/export-parts-sql.test.cjs scripts/export-parts-flow.test.cjs scripts/export-outcome-flow.test.cjs scripts/closure-privacy-support.test.cjs scripts/group-media-closure.test.cjs scripts/data-export-maintenance.test.mjs
node --test --test-name-pattern='export|Export|F-332' scripts/supabase-key-compatibility.test.cjs
./node_modules/.bin/tsc --noEmit --pretty false
```

## Rollback i primena

Rollback ne briše korisničke podatke da bi prošao. Odbija bilo koji multipart artefakt ili aktivan zahtev sa generacijom jer bi stari writer/čitalac time izgubio potreban ugovor. Za završenu kompatibilnu kopiju od jednog dela, lokalna stvarna SQL proba vraća definicije/ACL/bucket i čuva red, pa ponovo primenjuje kandidat. Pre primene mora biti potvrđen da nema živog producer lease-a.

Redosled integracije pripada parent-u: potvrđen SQL006 runtime→tačan WI70 preflight→pregledana atomska native rehearsal/primena→celoviti readback→usklađeni deploy export worker-a, download worker-a i closure worker-a→usaglašen klijent. Ne puštati stari writer paralelno sa novim ugovorom; bucket i novi writer prelaze zajedno. R10 ostaje zatvoren. Nakon promene capture/fresh izvor i native CI moraju doći iz istog potvrđenog HEAD-a.

## Dokazi i preostala praktična kvalifikacija

Na ovom kandidatu završni povezani batch ima 43/43 prolazne provere, odvojene Auth/key/grant provere 6/6 i maintenance provere 6/6: ukupno 55 relevantnih testova. TypeScript prolazi. Lint ima nula grešaka i dva postojeća upozorenja o eksplicitnim owner-epoch hook zavisnostima; zaštita promene naloga nije uklonjena radi lint rezultata. Ponovljeni generator daje isti manifest. Tačni source hash-evi i granice dokaza su u `local-proof.json`.

`export-parts-sql.test.cjs` izvršava stvarni PostgreSQL lifecycle u PGlite-u, uključujući reprodukciju starog >8 MiB odbijanja, granice, zamrznutu generaciju, claim/ACK retry, expiry/revoke/ACL i rollback. Snapshot projekcija i aktivna politika su eksplicitni fixture seam; njihove potpune produkcione definicije su zasebno byte-pinned, nisu proglašene live dokazanima na osnovu stuba.

`export-parts-flow.test.cjs` povezuje stvarni SQL, Edge handlere, strogi client decoder i native/web adaptere, sa lažnim Auth/Storage transportom i fizičkim privremenim Node datotekama. Obuhvata nepoznate upload/ACK ishode, UTF8 preseke, ponovne claim-ove, opoziv, A→B→A, korupciju, pozni istek, sve cleanup putanje, closure delove, async digest, dva app taba i post-close tuđe izmene. UI testovi proveravaju eksplicitan novi zahtev, rezultat browser download-a i obavezno čitanje servera nakon neuspeha.

To nisu stvarni Android/SAF/cloud-provider, browser permission/picker ili Supabase Auth/PostgREST/Storage mrežni dokazi. Te provere, native PostgreSQL rehearsal/readback i post-deploy integracija ostaju označeni kao nepotvrđeni dok se stvarno ne izvrše. Nema upisivanja export payload-a, tokena ili drugih PII u logove.

Primarni API izvori: lokalni instalirani Expo SDK58 `File.types.ts`, `NativeFileSystem.types.ts`, Android `FileSystemModule.kt`/`FileSystemFile.kt`; [File System Access](https://wicg.github.io/file-system-access/), [WHATWG File System](https://fs.spec.whatwg.org/), [Web Locks](https://w3c.github.io/web-locks/).
