# Hosted grupni PHOTO/VOICE — izvršeno 14.12.2026.

Dokaz je [hosted-execution.json](hosted-execution.json), status `HOSTED_MEDIA_AND_OWNED_CLOSURE_PASS`. [hosted-probe.cjs](hosted-probe.cjs) koristi stvarnu GoTrue prijavu lozinkom, postojeći media Edge i postojeće korisničke RPC komande. JWT ostaje samo u memoriji; nema čitanja service ključa, potpisivanja sopstvenog JWT-a, slanja email-a ili registracije push uređaja.

## Cilj, preduslovi i jednokratni namespace

- Jedini cilj je potvrđeni LAB `fvyqqudqvizjrxaflhex`, sa markerom `ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION`. Pre izvođenja proveriti `get_project` i marker; istorijsko dashboard ime nije autoritet za javni PROD. DEV nije cilj ovog paketa.
- Potrebni su Node sa ugrađenim `fetch`/`AbortSignal.timeout`, instalirane projektne zavisnosti, ovlašćen LAB SQL konektor i postojeći aktivni media/closure radnici. `prepare` dodatno koristi `bcryptjs@3.0.3` iz izolovanog alatnog direktorijuma, izvan app lockfile-a.
- Privatni scratch mora biti apsolutna putanja izvan repozitorijuma. Na Windows-u postaviti ACL samo za operatera; `mode: 0o600/0o700` iz Node-a nije zamena za Windows ACL. `credentials.json` i generisani `seed.sql` sadrže tajne/privremene hash-eve i ne smeju u log, Git ili dokaz.
- Fiksni namespace je `00000000-0000-4000-8000-00000000fe01` requester, `fe02` photo, `fe03` voice, `fe04` outsider i `fe20` Need. Pre seed-a ne sme postojati nijedan `fe%` Auth subjekt, taj Need ili nezatvorena closure izvršenja. Postojeći LAB korisnici moraju ostati očuvani; stvarni početni presek imao je **3 korisnika, 2 sesije i 0 Storage objekata**, ne praznu bazu.
- Ovaj namespace je **već potrošen i zatvoren**. Zadržani pseudonimni Auth tombstone redovi namerno sprečavaju novi seed. Ne brisati ih i ne zaobilaziti guard. Komande ispod dokumentuju izvršeni postupak; novo ponavljanje zahteva zasebno odobren nov namespace i usaglašen paket.

## Tačan postupak

Iz korena repozitorijuma, posle potvrde cilja, napraviti svež privatni `preflight.json` iz autorizovanog SQL čitanja. Ne kopirati stare digest-e kao aktuelan admission:

```sql
SELECT jsonb_build_object(
  'project', 'fvyqqudqvizjrxaflhex',
  'sourceReady', private.retention_ai_source_ready(),
  'closureReady', private.closure_erasure_binding_v5() IS NOT NULL,
  'sourceDigest', private.closure_source_digest_v5(),
  'erasureDigest', private.closure_erasure_program_digest_v5(),
  'fixtureCollision', (SELECT count(*) FROM auth.users
    WHERE id::text LIKE '00000000-0000-4000-8000-00000000fe%')
    + (SELECT count(*) FROM public.needs
       WHERE id='00000000-0000-4000-8000-00000000fe20'),
  'activeClosure', (SELECT count(*) FROM private.closure_executions_v5 WHERE state<>'CLOSED'),
  'authUsers', (SELECT count(*) FROM auth.users),
  'activeAuthUsers', (SELECT count(*) FROM auth.users WHERE deleted_at IS NULL),
  'sessions', (SELECT count(*) FROM auth.sessions),
  'objects', (SELECT count(*) FROM storage.objects)
);
```

Izvršeni Windows scratch bio je `%LOCALAPPDATA%\Temp\uskoci-group-media-20261214-fe`; izolovani alatni direktorijum bio je `%LOCALAPPDATA%\Temp\uskoci-group-media-tools-bcryptjs-3.0.3`. Ako alat još ne postoji, prethodno instalirati samo operator dependency: `npm install --prefix <alatni-direktorijum> --no-save --package-lock=false --no-audit --no-fund bcryptjs@3.0.3`.

```powershell
$mediaScratch = Join-Path $env:LOCALAPPDATA 'Temp\uskoci-group-media-20261214-fe'
$mediaTools = Join-Path $env:LOCALAPPDATA 'Temp\uskoci-group-media-tools-bcryptjs-3.0.3\node_modules'
$previousNodePath = $env:NODE_PATH
try {
  $env:NODE_PATH = $mediaTools
  node scripts/lab/group-media-qualification-20261214/hosted-probe.cjs prepare $mediaScratch
  if ($LASTEXITCODE -ne 0) { throw 'MEDIA_PREPARE_FAILED' }
} finally { $env:NODE_PATH = $previousNodePath }
```

`prepare` je lokalni korak. Generisani seed proverava tačan LAB marker, svež privacy admission i oba digest-a, slobodan namespace i odsustvo aktivnih closure izvršenja. Formira četiri potvrđena sintetička Auth/identity reda i postojeći poslovni group fixture; ne isključuje constraint-e ili poslovne guardove. Pre primene je izvršena ista transakcija sa završnim `ROLLBACK` umesto `COMMIT`, zatim originalna guarded transakcija sa `COMMIT`. Izvršeni seed SHA256: `1bfff12189a5d84db1d858683a360eb10486e4b9c78929045422e6be3da6a56b`.

Seed se izvršava isključivo kroz potvrđeni ovlašćeni LAB SQL konektor. Sačuvati vraćeni **context objekat iz commit izvršenja** kao privatni `context.json`; rollback UUID-evi nisu commit kontekst. Zatim:

```powershell
node scripts/lab/group-media-qualification-20261214/hosted-probe.cjs qualify $mediaScratch
if ($LASTEXITCODE -ne 0) { throw 'MEDIA_QUALIFICATION_INCOMPLETE' }
node scripts/lab/group-media-qualification-20261214/hosted-probe.cjs close $mediaScratch
if ($LASTEXITCODE -ne 0) { throw 'MEDIA_CLOSURE_START_INCOMPLETE' }
# Sačekati postojeći closure worker/Cron i proveriti stvarno CLOSED stanje svih 4 generacija.
node scripts/lab/group-media-qualification-20261214/hosted-probe.cjs verify-closed $mediaScratch
if ($LASTEXITCODE -ne 0) { throw 'MEDIA_CLOSED_AUTH_NOT_CONFIRMED' }
```

`qualify` šalje generisani PNG i postojeći sintetički M4A fixture kroz `group-media-upload`, proverava isti asset pri replay-u, vezuje poruku kroz `rpc_send_group_media_message_v5`, čita stvarne bajtove kao autor i drugi član i potvrđuje odbijanje outsider-a. PHOTO mora biti sanitizovani JPEG; VOICE mora sačuvati ulazni SHA256. HTTP greška/timeout nije potvrđen neuspeh upisa: prvo pregledati privatni `evidence.json` i autoritativno stanje istih request ID-eva, bez novog seed-a ili nekontrolisanog ponavljanja.

## Cleanup i nezavisan dokaz

`close` otkazuje dva Dogovora običnom vlasničkom komandom, zatim za četiri sintetička naloga radi prepare→review→start account closure. U nastavku postojeći worker briše Storage/Auth i rediguje odobrene relacije. Nema direktnog SQL brisanja korisnika/objekata niti ručnog menjanja closure statusa. Prekid se nastavlja iz sačuvanih request/generation ID-eva; `close` preskače već evidentirane početke. `verify-closed` dokazuje samo odbijanje stvarnih lozinki, pa njegov izlaz namerno traži nezavisan readback pre završnog PASS-a.

Sačuvani dokaz sadrži 22 HTTP koraka, oba asset/hash/size zapisa, četiri closure generacije, nezavisan SQL readback, konačni admission presek i 25 potvrđenih worker odgovora. Tokom ove probe prenet je postojeći bounded closure worker v18 iz `81bfcb7d3`; [tačan deploy/readback](../../../docs/plan/proofs/integral-v17-20261214/closure-edge-deploy.json). Dodatni dispatch koristio je postojeći `net.http_post` sa server-side Vault pristupom, isključivo za tačna četiri account/generation para; ključ nije vraćen klijentu, nije pokretan opšti push tick niti ponavljan nepoznat ishod. Sačekati Cron je standardan nastavak, ne uvoditi novi scheduler radi probe.

Nezavisno zatvaranje potvrđeno je 14.12.2026. u 14:30–14:31 UTC:

| Provera | Sačuvani rezultat |
|---|---|
| PHOTO / VOICE | READY, vezani za poruku; 293 B JPEG / 4433 B M4A; autor i drugi član čitaju jednake bajtove, outsider odbijen |
| Closure | 4 CLOSED, 396/396 relational koraka; AUTH_IDENTITY_ERASE, RELATIONAL_REDACT i oba STORAGE_DELETE VERIFIED |
| Fizički objekti i sesije | 0 Storage objekata, 0 probe sesija, 0 probe push uređaja; 3 prethodna korisnika očuvana |
| Završni receipt | Nema izuzetaka ni retainedDatasets; pseudonimni audit i 4 obrisana Auth tombstone reda ostaju prema postojećem ugovoru |
| Stvarna prijava nakon zatvaranja | Sva četiri naloga HTTP400 `invalid_credentials` |
| Admission | sourceReady/closureReady true, nepromenjeni digest-i u ovom datiranom izvršenju; nisu pečat naknadnih SQL promena |

Privatni scratch nije automatski uklonjen: automatic approval review odbio je pokušaj brisanja lokalnih `credentials.json` i `seed.sql` porukom „blocked by policy“. Nije pokušano zaobilaženje; ostali su izvan Git-a pod privatnim ACL-om. Njihove lozinke više ne omogućavaju prijavu zatvorenih naloga. To lokalno uklanjanje ostaje odvojeno od uspešno potvrđenog hosted cleanup-a i evidentirano je u `privateScratchCleanup`.

## Granica rezultata

Ovo je stvaran hosted Auth→Edge→Storage→poruka→autorizovano čitanje→vlasnički cleanup. Audio je sintetički kontejner: **nije izvršeno fizičko snimanje mikrofonom, phone playback, instalacija APK-a, FCM/Expo isporuka ili javno izdanje**. Native mikrofon/reprodukcija i push ostaju DEVICE_PENDING. LAB build kapija za grupne medije zato dopušta samo potvrđeni LAB profil; nije PROD admission. Paket se oslanja na postojeći group fixture i media/closure autoritete, bez nove runtime arhitekture.
