# Jedan konsolidovan izvor čiste instalacije

**14.12.2026 — privacy naslednik ima novi native clean-install/parity PASS.**
Run `49336974895`, source `3178d67d29cbec0a4e88ba7d15336d2bedb6d6a8`,
izvršio je sedam tačnih izmena postojećih tela, celokupno poređenje kataloga
i čistu instalaciju u drugom zasebnom stack-u. Konačni SQL i izvorni
qualification/parity dokazi sačuvani su u `ci/run-49336974895/`;
`manifest.json` jednoznačno navodi sve instalacione ulaze i njihove hash-eve.
Nepromenjeni reference SQL i bucket specifikacija koriste postojeću 850
arhivu. Oba stack-a su uklonjena. Ovo je native SQL i RLS dokaz; ne dodaje
novu HTTP/provider, produkcionu ili fizičku kvalifikaciju.

**Naknadni R10 naslednik, 14.12.2026 — pripremljen za novu kvalifikaciju.**
Isti `privacy-clean-install` sada uključuje još osam postojećih tela iz
`r10-agreement-content-20261214/cancelled-nonmember/definitions.sql`, SHA-256
`35ccb4db28f8856a7d1a1351a666ded47492bef88041fcd3fde68df4b45433d6`.
Time se zatvaraju odobreni rok otkazanog sadržaja, opseg stvarnih članova grupe
i potvrđeni redosled zatvaranja potrage. Ukupno je **15 promenjenih postojećih
tela (5 privacy + 2 pin + 8 R10)**, uz nepromenjenih **850 rutina, 170 relacija
i 160 tabela**. Prethodni run `49336974895` ostaje dokaz za sedam ranijih tela;
ne predstavlja native dokaz ovog proširenog izvora. Nova native instalacija
mora biti izvršena na njegovom tačnom narednom checkpointu. Lokalne postojeće
Python provere ovog nastavka prošle su: successor 8/8, runner 32/32 i generator
19/19. One potvrđuju ulaze i granice izvođenja; ne zamenjuju native instalaciju.

Postojeći workflow prihvata eksplicitni `privacy-clean-install` kroz
`workflow_dispatch` na `work/codex-integral-resume-20261212`, uz tačan
`reviewed_sha`, ili kroz tačan commit marker
`Qualify isolated privacy clean install 20261214` na istoj grani. Push ulaz
zahteva identičan event after/head SHA i checkout HEAD; obični checkpointi,
forkovi, drugi ref i izmenjen marker ostaju odbijeni. Ovaj uski ulaz služi
odobrenoj kvalifikaciji kada povezani GitHub alat nema dispatch mogućnost.
Ne menja istorijski podrazumevani773 scenario. Taj scenario direktno uzima provereni konsolidovani850 iz
`scripts/lab/r10-operational-retention-20261214/ci/run-49265610276/proofs/`
i pet tačnih definicija iz `privacy-lifecycle-recovery-20261214/definitions.sql`,
dva potvrđena AI04 tela iz `confirmed-pin-recovery-20261214/definitions.sql`,
osam odobrenih R10 tela iz navedenog trećeg paketa i postojeću privatnu
Realtime inbox politiku iz `inbox-realtime-20261214/`.
Ne prepisuje istorijski `source/`773 niti njegove dokaze.

`privacy_successor.py` proverava hash-eve arhive i oba tela svake funkcije,
menja samo tih 15 definicija u svom izolovanom stack-u i poredi ceo katalog
sa nezavisno izvedenim očekivanim izmenama. Postojeći generator zatim stvara
jedan završni SQL; postojeći `clean_install` ga izvršava u drugom praznom
stack-u i ponovo poredi sve objekte. Reference i Storage bucket-i ostaju
iz originalnog850 izvora. Hosted readiness literal, OID sealovi, politike
aktivacije, korisnici i tajne ne prenose se. Završna baza ostaje sa zatvorenim
readiness gate-om i nevezanim pravilima. LAB c9 policy ID, njegova publikacija,
stari prihvaćeni pravni dokumenti i buduća javna Privacy 1.1 nisu instalacioni
ulazi; njihov odobreni operativni postupak ostaje zaseban.

Managed šema `realtime` namerno nije deo aplikacionog kataloga. Zato isti
pregledani `forward.sql` čini poseban, jednoznačan instalacioni ulaz
`managed-realtime-inbox.sql`, posle aplikacionog SQL-a i pre otvaranja readiness
gate-a. Na oba različita native stack-a stvarna RLS provera mora dozvoliti
isključivo kanal prijavljenog naloga, a odbiti drugi nalog, drugi topic i anon
ulaz. Probni redovi se vraćaju rollback-om. Dokazi
`privacy-inbox-derivation.json` i `privacy-inbox-clean.json` moraju potvrditi
identičnu jednu politiku, nepromenjene producere, triggere i sva tri aplikaciona
pečata. Ova provera sama ne predstavlja WebSocket isporuku na telefonu.

Jedini novi native rezultat tog scenarija može biti
`ISOLATED_PRIVACY_RECOVERY_850_CLEAN_INSTALL_PARITY_PASS`; nije ponovljena
HTTP/Auth/M02 kvalifikacija. Stari850 HTTP dokazi i novi hosted privacy dokazi
zadržavaju odvojeno poreklo. Offline testovi ne predstavljaju native izvršenje.
Sledeći opis773 ostaje istorija izvornog scenarija `current-lab`.

**WI70 kandidat ima zaseban native SQL/HTTP/Auth PASS.** Run `49140327354`
na tačnom SHA `94ed81c4868635859351848aff3795fa0bfbac73` uspešno je završio
scenario `wi70-candidate`, sa originalnim dokazima u `ci/run-49140327354/`.
Nepromenjeni `source/` i dalje predstavljaju stvarni LAB snimak sa 773
aplikacione rutine. Kandidat sa 771 rutinom kvalifikovan je samo u svom novom
lokalnom stack-u; njegov rezultat nije hosted LAB primena niti novo pravno
odobrenje.

Paket sada instalira **jednu kompletnu aktuelnu aplikacionu šemu** iz
`source/current-application.sql`, zatim jedan izričit referentni seed.
M02, Worker/R10, SQL-004, aktuelni Home ugovori i završno AI-006 povlačenje
outbox sistema već su sadržani u završnim definicijama. Runner ne ponavlja
istorijske migracije niti pokušava da hosted LAB guard predstavi kao lokalni
identitet. Duplirane overlay kopije uklonjene su iz aktivnog `source/` paketa;
originalni forward/rollback paketi ostaju istorija nadogradnje.

**Aktuelni izvor je nativno kvalifikovan u izolovanom PG17/Supabase stack-u.**
Run `49133361544` na tačnom Git SHA
`040b41c134343aca09efed868e5496822efc9362` završio je ceo workflow uspešno:
pun objektni paritet, stvarni HTTP media i Email/Auth lifecycle, native M02
publication race, own-account R10 scenario i provereno uklanjanje svog stack-a.
Originalni artefakt i precizni dokazi su u `ci/run-49133361544/`.
Ovo potvrđuje tekući izvor sa 773 rutine; ne uključuje zasebni WI70 multipart
kandidat, hosted promene, pravno odobrenje, telefon ili spoljne provajdere.
Prazna instalacija ne predstavlja probu nadogradnje postojeće baze sa
korisničkim podacima.

## Poreklo i pregled aktuelnog izvora

Read-only `scripts/bootstrap/capture-metadata.sql` izvršen je nad LAB-om
`fvyqqudqvizjrxaflhex` 13.12.2026. u `14:25:35.083291Z`. Nema DEV upisa.
Tačan SHA256 privatnog sirovog capture-a, vremena, izvedenog SQL-a i svih
pridruženih ulaza nalaze se u `source/reviewed-source.json` V2. Sirovi capture
ne ide u Git niti u javne CI artefakte.

Postojeći `scripts/bootstrap/generate.py` reprodukuje **773 aplikacione rutine,
169 relacija: 159 tabela i 10 sekvenci; nema view-ova**. Četiri managed Auth
helpera pripadaju platformi. Nova M02 globalna sekvenca
`private.dispatch_match_fact_order_v1` namerno nema `OWNED BY` kolonu; generator
prihvata samo njenu tačnu pregledanu definiciju. Ostali sequence ownership,
owner, ACL, RLS, trigger i platformski uslovi ostaju strogi.

`source/inventory-review.json` beleži tačne dodate, uklonjene i promenjene
objekte u odnosu na prethodni snimak. Pregledano je 15 publication upozorenja,
bez blokirajućih nalaza. Kontrolisani dinamički SQL, Vault **nazivi** i HTTPS
validacioni izrazi ostaju izvorni kod; nisu prenete tajne, konfiguracija aktivnih
spoljnih poziva, Cron poslovi, retention politike niti source sertifikati.

Proveravaju se SHA256 svakog pregledanog fajla, provenance generatora,
publication review, poreklo referenci i svih 47 HTTP cohort objekata. Promena
ulaza bez usaglašenog pregleda zatvara admission. Ni status generisanja niti
manifest ne predstavljaju runtime PASS.

## Reference bez istorijskog ponavljanja

`build_reference.py` koristi 15 izričito uhvaćenih runtime tabela i
`closure_dataset_catalog_v5`. Seed čuva stvarne kolone i vrednosti, izvršava
redovne constraint-e i triggere i poredi pun sadržaj svake tabele sa originalnim
JSONB-om unutar iste transakcije. Povučene V1 leksičke, binding i outbox control
tabele nisu deo seeda.

| Referentni ugovor | Redovi |
| --- | ---: |
| V2 kategorije / režimi | 369 / 392 |
| Closure data klase / navedene relacije | 15 / 126 |
| Need facts / javne geometrije okruga | 24 / 25 |
| Besplatna `REQUESTER_SELECTION_V1` politika | 1 |
| Owner-product publication bundles / pravila | 2 / 21 |
| CITY provider cache / taxonomy aliases / relations | 0 |

Prvo izdanje ostaje bez provizije: seed zahteva `platform_cost_rsd=0` i
`PROMOTIONAL_FREE`. Owner-product publication metadata zadržava stvarno
`legal_certification:false`; to nije novo pravno odobrenje.

Ne kopiraju se korisnici, sesije, Storage objekti, AI budžet, Vault, Cron,
retention politike, closure izvršenja niti source/certificate redovi. Seed
pomera samo svoju lokalnu identity sekvencu prema ubačenim referentnim ID-ovima;
hosted `last_value` se ne kopira. Tri privatna bucket-a stvaraju se kroz pravi
lokalni Storage API, a SQL readback poredi njihove limite i MIME liste sa
`source/storage-buckets.json`.

## Izvršni redosled i dokaz jednakosti

1. Event admission, tačan čist checkout, sopstveni izolovani Docker stack i
   stvarna PG17/Supabase platforma moraju biti potvrđeni pre aplikacionog DDL-a.
2. Instalira se `current-application.sql` jednom. Isti read-only catalog capture
   i isti generator porede svaku normalizovanu aplikacionu definiciju, owner,
   ACL, kolone, constraint-e, indekse, policies, Auth/Storage hookove, sekvence,
   event trigger i PostgREST pre-request ugovor.
3. Jedan referentni seed popunjava pregledane reference i proverava svaku tabelu.
   Storage API zatim stvara privatne bucket-e i proverava njihovu konfiguraciju.
4. `current-runtime-readback.sql` zatim proverava M02 privatnost/globalnu
   sekvencu, završna povlačenja, aktuelna runtime tela i prazna R10 binding stanja.
   Digesti uključuju završne referentne redove i bucket konfiguraciju koju
   `agreement_voice_surface_v1()` ugrađuje u source digest.
5. Lokalni HTTP lifecycle proverava stvarni Auth/PostgREST/Edge/Storage tok.
   Njegova izričito sintetička politika i privremeni readiness ulaz važe samo
   u disposable stack-u. Na kraju, i posle greške, vraća se **tačna izvorna
   definicija** `retention_ai_source_ready`; celo funkcijsko poređenje se ponavlja.
6. Runner ponovo hvata ceo application catalog i zahteva isti puni paritet,
   iste lokalne source/erasure/schema digeste i vraćen neaktivan readiness.
   Zadržani test policy binding beleži se odvojeno od početnog praznog stanja.
   Stvarni lokalni Email/Auth lifecycle zasebno otvara isti pregledani sintetički
   readiness okvir nad zadržanim policy/source redovima, bez njihovog ponovnog
   upisa. Njegov `finally` vraća tačnu originalnu definiciju; runner zatim ponovo
   proverava ceo application catalog i sva tri neizmenjena native seal-a.
   Sledi MVCC primitiv. Workflow zatim
   nezavisno proverava već instalirani aktuelni M02 i R10 runtime.
7. Objavljuju se samo sanitizovani dokazi i uklanja samo sopstveni potvrđeni stack.

Stvarni run `49129843643` na izvoru `4ffc33e899bb1e4145661ba2129c952a92b8535c`
ostaje **FAILED**, sa originalnim artefaktom u `ci/run-49129843643/`.
Jedinstvena instalacija i puni application paritet pre/posle HTTP-a jesu prošli,
kao i svih 32 HTTP etapa. Početni source seal je greškom uzet pre kreiranja
`agreement-voice` bucket-a, pa je kasnije strogo poređenje ispravno odbilo taj
nepotpuni baseline. Redosled je ispravljen; source/schema/erasure jednakost nije
oslabljena. Email/Auth i native M02/R10 u tom run-u nisu izvršeni. Novi native
rezultat mora zasebno potvrditi ovaj popravljeni izvršni redosled.

Naredni run `49130748786` na `b53d624a9dd2530570ed880e41b2cb97021edd4e`
potvrdio je puni catalog paritet i **tačnu jednakost sva tri native seal-a**
pre/posle media HTTP toka, sa vraćenim `retentionAiSourceReady=false`.
I taj run ostaje **FAILED**, arhiviran u `ci/run-49130748786/`: stari Email/Auth
preflight očekivao je da prethodni media fixture i dalje drži readiness aktivan.
Popravka daje Auth scenariju njegov zaseban pregledani LOCAL-only okvir i
obavezno vraćanje izvora. Closure/export precondition i produkcijski readiness
nisu oslabljeni. Kompletan native tok tek treba ponovo potvrditi ovu kompoziciju.

Run `49132011623` na `3ad39f88bd9a911de1a9fd79c59ea574e21c6459` stvarno je
potvrdio `FRESH_APPLICATION_AND_LOCAL_HTTP_PASS`: jedinstvenu praznu instalaciju,
32 media HTTP koraka, 12 Email/Auth koraka, puni catalog paritet pre i posle oba
scenarija i identične source/schema/erasure pečate sa vraćenim readiness=false.
Dokazi i originalni ZIP su u `ci/run-49132011623/`. Ceo workflow je ipak
**FAILED** u naknadnom M02 scenariju: dva SQL `SELECT set_config` ispisa ometala
su ugovor da se vrati tačno jedan JSON proof. M02 i own-account R10 time nisu
kvalifikovani; uspešna fresh instalacija nije preimenovana u kompletan
native PASS. Strogi parser rezultata ostaje nepromenjen.

Završni run `49133361544` na `040b41c134343aca09efed868e5496822efc9362` je
**SUCCESS** za ceo tekući workflow. Pored ponovljenih fresh/media/Auth dokaza,
native M02 proverio je nezavisne konkurentne sesije, očuvanje svih 22 ranije
istorijske činjenice tokom GC trke i stvaran signed REMOTE Save → signed
objavu → tačno jednu delivery i activity event stavku, sa nepromenjenim
identitetima i brojevima pri ponovljenom zahtevu. Native R10 potvrdio je
izvoz sopstvenih podataka i isključenje tuđih, legal-hold ograničenje,
zabranu brisanja originalne vidljive činjenice, dopušteni ograničeni DELETE
i vraćanje transakcije. Oba scenarija koristila su već instalirane runtime
funkcije; nisu zamenila njihova tela starim overlay definicijama.

R10 source/schema/erasure digest algoritmi sadrže native OID vrednosti. Zato se
hosted digest ne kopira u novu bazu i ne proglašava njena pravna spremnost.
Dokaz ekvivalentnog izvora je puni normalizovani object manifest; stvarni
lokalni R10 digesti se izračunavaju i beleže zasebno. Aktuelni readiness ostaje
`false`, uz sve originalne strukturne i equality provere. Zadržani sintetički
HTTP policy i pseudonimni closure audit redovi ostaju samo u stack-u koji se
uništava; readiness definicija se obavezno vraća pre naredne kvalifikacije.

HTTP input koristi neizmenjene istorijske rollback template fajlove uz njihove
SHA256 pinove. Samo stari projection label i tačan istorijski source operand
zamenjuju se vrednostima pregledanog trenutnog capture-a. Svi policy hash,
source mismatch, nedostajući dataset/rule, strana Storage polja i druga
negativna dokazivanja ostaju. `runtime-http-cohort.json` vezuje svaki cohort
red za odgovarajući hash objekta u generation manifestu; upload RPC više nije
izuzet iz te provere.

## Zaseban SQL006 + WI70 native kandidat

Isti workflow prihvata tačno dodatnu granu
`work/wi70-native-rehearsal-20261213` i celu commit poruku
`Qualify isolated WI70 export candidate 20261213`. `admit.cjs` vezuje marker,
event SHA i checkout HEAD za scenario `wi70-candidate`; druga grana ne može
otvoriti ovaj scenario. Permission ostaje `contents: read`, a cleanup ostaje
ograničen na isti provereni Docker stack. Nema hosted deploy-a niti novih
plaćenih resursa.

1. Runner instalira nepromenjeni 773 izvor i proverava pun aplikacioni katalog,
   referentni seed, stvarne Storage bucket-e i izmerene lokalne R10 seal-ove.
   Dokaz run-a `49133361544` služi kao tačna referenca za već izvršene M02 i
   own-account R10 probe; te probe se ne ponavljaju u ovom candidate scenariju.
2. `export-parts-20261213/native-rehearsal/harness.py` koristi isti ownership
   provereni `postgres` transport i jednu SQL sesiju za SQL006 forward,
   rollback, replay, zatim WI70 forward, stvarni manual rollback, savepoint
   povratak fizičke strukture i završni replay. Svaka faza poredi kompletne
   normalizovane metadata podatke sa preimage-om i pregledanim konkretnim DDL-om.
   Izračunati lokalni OID seal nije hosted sertifikat; originalna readiness
   definicija ostaje neaktivna, sva četiri binding-a prazna.
3. Tek posle COMMIT-a isti capture SQL ponovo čita bazu. Runner poredi ceo
   normalizovani snimak sa nezavisno izvedenim očekivanim postimage-om, zatim
   isti generator daje manifest za **771 rutinu / 169 relacija**. Taj oblik
   generator prihvata samo uz eksplicitni `ISOLATED_NATIVE_REHEARSAL`; običan
   current-LAB režim ga i dalje odbija.
4. Iz stvarnog novog snimka bira se svih **65 rutinskih metadata redova** za
   HTTP tok, uključujući svaki overload postojećeg cohort-a i ceo pregledani
   export footprint. Privatni `wi70-candidate/` sadrži capture, manifest,
   cohort, SQL receipt i review sa hashovima; ništa ne prepisuje `source/`.
   `rehearsal-cohort.cjs` proverava Git/stack identitet, vlasnički Docker
   transport, mode0700/0600 putanje, svaki hash, svih 771 function metadata
   redova i tačne package body/owner/ACL ugovore pre korišćenja cohort-a.
5. Tek tada kreće prvi HTTP poziv kandidatu. Edge proces može biti pokrenut
   ranije: provereni entrypointi pri učitavanju samo registruju handlere,
   bez RPC/Storage poziva, tajmera ili samostalnog workera. Stvarni izvoz,
   cleanup i closure pokreće tek primljeni zahtev posle admission barijere.
   Proba izvoza većeg od jednog dela koristi 2300 važećih sintetičkih poruka,
   stvarne raw UTF-8 delove, proveru hashova, isteka i opoziva, te fizičko
   uklanjanje svih putanja kroz postojeći closure worker.
6. Media i Email/Auth koriste postojeći kratki LOCAL-only readiness fixture
   i vraćaju originalnu definiciju u `finally`. Posle svakog toka runner
   zahteva puni katalog istog stvarnog 771 kandidata i iste lokalne
   source/schema/erasure seal-ove, sa readiness=false. Sintetičke politike
   i pseudonimni audit ne brišu se mimo FK pravila; ceo stack se zatim uništava.

Očekivani završni status je `ISOLATED_WI70_CANDIDATE_SQL_HTTP_AUTH_PASS`, uz
`scope: ISOLATED_NATIVE_REHEARSAL`, zaseban `candidate-post-commit-parity.json`,
SQL fazne receipts, `candidate-cohort-lineage.json`, oba HTTP dokaza, puni
post-HTTP/Auth paritet i cleanup. Konsolidovani
`proofs/isolated-candidate-application.sql` čuva tačne, publication-proverene
bajtove stvarno izmerenog 771 kandidata pre HTTP fixture-a; lineage sadrži
njegov SHA256 i izričit `ISOLATED_NATIVE_REHEARSAL` obim. Nema raw capture-a,
tajni ili sintetičkih policy redova, niti oznake CURRENT_LAB/release-ready.
Taj završni status potvrđen je stvarnim PG17/Storage/Edge run-om
`49140327354`, opisanim ispod; lokalni unit testovi zasebno dokazuju
admission/transport i redosled. Kandidat ne tvrdi upgrade postojećih
korisničkih podataka niti novu hosted LAB konfiguraciju.

Prvi stvarni candidate run `49137560472` na
`d082c1ef5062c8e6eea4d1ed5236062be390cb35` ostaje **FAILED**. Svih osam
SQL faza, fizičko vraćanje savepoint-a, nezavisni post-COMMIT full catalog
paritet i stvarni 771/cohort65 snimak prošli su. Prošao je i stvaran
izvoz **9.314.179 UTF-8 bajtova u dva dela**, spojenih u jedan JSON sa svih
2300 pripadajućih poruka. Driver je zatim odbio HTTP500/SQLSTATE55000 na
namernoj late-expiry probi jer je taj poziv dopuštao samo HTTP400/409.
Uska ispravka prihvata samo HTTP500 uz tačne `55000` i
`EXPORT_GRANT_EXPIRED`; nepovezani HTTP500 ostaje neuspeh, a provera istog
READY artefakta ostaje obavezna. Poslovni SQL i Edge nisu menjani.
Originalni ZIP, originalni log bajtovi, fazni rezultati i generisani 771 SQL
su u `ci/run-49137560472/`, sa hashovima i scan-om bez secret-pattern nalaza.
Readiness i svih 65 cohort objekata vraćeni su u `finally`, a stack je
uklonjen. Email/Auth i završni post-HTTP katalog u tom pokušaju nisu izvršeni.
Kasniji pokušaji zasebno proveravaju povezani nastavak.

Retry `49138590337` na `68f54357d9d972183ebc014c8176f73c252b10e4`
potvrdio je tačan expiry HTTP500/55000/`EXPORT_GRANT_EXPIRED`, nepromenjen
READY artefakt, opoziv narednog dela izvoza, retention hold/race/replay i
pripremu pet stvarnih Storage objekata za closure. I ovaj run ostaje
**FAILED**: prvi closure worker vratio je HTTP409/`CLOSURE_NOT_AVAILABLE`.
Nezavisna reprodukcija tačnog uhvaćenog
`rpc_claim_account_closure_action_service` tela, MD5
`07bb86e336f7da12bb3c41522833b57f`, dokazala je SQLSTATE `42703`:
PL/pgSQL promenljiva `a private.closure_actions_v5` zasenjuje novi multipart
SQL alias `a`, pa `a.part_sha256` ne postoji u toj promenljivoj. Ovo je
`SOURCE_REPRODUCED` nalaz; originalni native log **nije** sačuvao underlying
SQLSTATE, pa mu se takav zapis ne dopisuje. Uska izmena aliasa i odgovarajućih
pinova čuva hold i idempotence provere; trajna reprodukcija je u
`scripts/closure-group-storage-lifecycle.test.cjs`, a RED/GREEN dokazi u
`scripts/lab/export-parts-20261213/closure-alias-proof/`.
Originalni dokazi su u `ci/run-49138590337/`; readiness/cohort restore i
cleanup su prošli. U ovom drugom pokušaju završni closure, Email/Auth i
post-HTTP/Auth full catalog paritet nisu izvršeni.

Treći run **`49140327354`** na
**`94ed81c4868635859351848aff3795fa0bfbac73`** završio je ceo workflow sa
`ISOLATED_WI70_CANDIDATE_SQL_HTTP_AUTH_PASS`. Svih osam SQL faza prošlo je sa
punim metadata paritetom, `check_function_bodies=on`, readiness=false i
praznim binding-ima. Savepoint je tačno vratio `pg_attribute` i `relnatts`;
prvi i završni WI70 forward imaju isti normalizovani katalog i seal-ove,
bez tvrdnje da imaju iste sirove fizičke identifikatore. Nezavisan stvarni
post-COMMIT capture potvrđuje **771 rutinu / 169 relacija**, a HTTP cohort
sadrži svih **65** pregledanih rutinskih metadata redova.

Svih **36 media HTTP koraka** i **12 Email/Auth koraka** prošlo je. Stvarni
izvoz sadrži **9.311.879 raw UTF-8 bajtova**, svih 2300 pripadajućih AI poruka,
dva Storage dela i jedan završni JSON. Potvrđeni su tačan istek
HTTP500/55000/`EXPORT_GRANT_EXPIRED`, nepromenjen READY artefakt i opoziv
narednog dela. Closure worker zatvorio je svih pet media naloga i fizički
uklonio obe export putanje, bez sintetički upisanog dokaza njihovog odsustva.
Email/Auth je potom zatvorio i oba stvarno registrovana naloga. Završni
readback beleži **sedam CLOSED izvršenja i sedam zadržanih pseudonimnih Auth
subjekata**, nula aktivnih korisnika/sesija/Storage objekata; nije obrisan svaki
Auth red. Media readback zasebno potvrđuje odsustvo ličnih AI poruka, pinova,
upload redova i ostataka redaction sertifikata.

Posle media i posle Email/Auth toka vraćena je tačna izvorna readiness
definicija, puni application catalog paritet je PASS i sva tri lokalna
source/schema/erasure seal-a ostaju ista. `retentionAiSourceReady=false`.
`bindingsUnbound` je **true u svih osam SQL faza i pre HTTP-a**, a **false
posle HTTP/Auth-a** zbog zadržanih sintetičkih policy/source i audit referenci.
Ne tvrdi se da su četiri binding-a na završnom HTTP stanju NULL. Sopstveni
stack je zatim potvrđeno uništen (`OWN_ISOLATED_STACK_DESTROYED`).

Originalni ZIP sa svih 28 članova, jobs/run metadata i originalni log bajtovi
sačuvani su u `ci/run-49140327354/`; manifest beleži njihove hashove i scan
bez secret-pattern nalaza. Konsolidovani kandidat
`isolated-candidate-application.sql` ima SHA256
`e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a` i
ostaje `ISOLATED_NATIVE_REHEARSAL`, ne CURRENT_LAB/release-ready. M02/native
R10 nisu ponovljeni za kandidata; eksplicitno se referiše kvalifikovani 773
baseline iz run-a `49133361544`. Hosted primena, spoljni servisi, pravno
odobrenje, fizički uređaj i native cache/navigacija nisu obuhvaćeni ovim PASS-om.

## Stvarna platforma i autorizovan workflow

`.github/workflows/uskoci-fresh-qualification.yml` i `admit.cjs` određuju
odobrene grane/poruke. Za aktuelnu granu
`work/codex-integral-resume-20261212` push okidač je cela HEAD poruka
`Qualify isolated current LAB schema 20261212`; običan checkpoint ne pokreće
kvalifikaciju. Ručni dispatch, ako je dostupan, zahteva `reviewed_sha` jednak
checkout SHA. Ovaj paket sam ne pravi commit niti šalje dispatch.

CLI je pinovan na `3.6.0`, stack koristi pregledani `supabase.lock` i
`--frozen --runtime docker --eager`. Pre DDL-a zahtevaju se doslovni loopback,
`postgres` baza/uloga, PG17, `postgres NOSUPERUSER`, stvarni SIGHUP
`supautils.privileged_role=supabase_privileged_role` sa nasleđenim `USAGE`,
`public` owner `pg_database_owner`, šest managed Auth/Storage/Realtime tabela
i prazne aplikacione šeme.

| Ekstenzija | Šema | Verzija |
| --- | --- | --- |
| pg_cron | pg_catalog | 1.6.4 |
| pg_net | public | 0.20.4 |
| pg_stat_statements | extensions | 1.11 |
| pgcrypto | extensions | 1.3 |
| plpgsql | pg_catalog | 1.0 |
| postgis | extensions | 3.3.7 |
| supabase_vault | vault | 0.3.1 |
| uuid-ossp | extensions | 1.1 |

Jedina posebna priprema je poznati prazni lokalni Vault 0.3.2 → 0.3.1 iz
`platform/prepare-empty-vault-031.sql`. Ona koristi eksplicitni admin transport
u istom potvrđenom kontejneru, prazne Auth/Storage/Vault uslove i `RESTRICT`.
Sve aplikacione definicije i probe koristi neprivilegovani `postgres`. Nema
podizanja uloge, imitacije managed Auth tabela niti hosted promene verzije.

`docker_psql.py` pre svake konekcije proverava container ID, exact image,
stack/project label-e, daemon, storage marker, volume subpath i privatnu root-key
bind putanju. Sadržaj ključa i Docker env se ne čitaju. Psql radi kroz pravi
TCP `127.0.0.1:5432` unutar tog kontejnera. NULL/socket, šire mreže, drugi127/8
hostovi, mapped IPv6 i strani container ostaju odbijeni.

## HTTP obim, dokazi i preostali gateovi

Media lifecycle obuhvata stvarne potvrđene naloge, sesije/odjavu, privatne i
grupne fotografije/glas, retry/unknown ishode, Storage autorizaciju, AI pin
sidecars, export/download/revoke i pet stvarnih closure tokova. Očekivani
završetak ima pet soft-deleted Auth subjekata, bez aktivnih sesija, Storage
objekata i običnog ličnog sadržaja. Email/Auth koristi lokalni Mailpit za
registraciju, 18+ uslov, potvrdu, reset, refresh, odjavu i promenu naloga.
Spoljni SMTP, Google, Gemini i plaćeni servisi se ne pozivaju.

Prolaz scenarija `current-lab` zahteva `qualification.json` sa statusom
`FRESH_APPLICATION_AND_LOCAL_HTTP_PASS`, `labSchemaParity` i
`applicationCatalogAfterHttp` oba `NORMALIZED_OBJECT_PARITY_PASS`, tačnim
`sourceSha`, `captureSha256` i `sourceSqlSha256`. MVCC primitiv i native
matcher/R10 imaju zasebne rezultate; jedan ne dokazuje drugi.

Samo `proofs/` se objavljuje kao `uskoci-fresh-qualification-<SHA>` tokom sedam
dana. Runtime JSON je mode0600 van repozitorijuma i artefakata; ključevi/DSN
nisu argumenti procesa. Raw capture, logovi, projekat i runtime home brišu se
posle ownership-proverenog uništenja stack-a. Nema opšteg Docker cleanup-a.

Istorijski native PASS dokazi i prvi transportni FAIL artefakti ostaju u
`ci/` i `docs/plan/proofs/`; njihov status se ne prepisuje. Aktuelni kod čuva
CR znakove unutar uhvaćenih funkcijskih tela: SQL se čita kao UTF-8 bajtovi,
bez universal-newline normalizacije, uz usko Git `-text` pravilo za `source/`.

Pre konačnog PROD installera ostaju odvojeni gateovi: native fresh/upgrade
aktuelnog SHA, stvarni eksterni servisi, pravna politika, fizički uređaji,
finalno usaglašen UI, release potpisivanje i vlasničko odobrenje PROD/Store.
Nijedan od tih gateova ne dobija PASS iz lokalnih parser/admission testova.
