# Aktuelna čista instalacija i stvarna lokalna HTTP kvalifikacija

13.12.2026: Home summary je na LAB-u sveden na `schemaVersion: 2` i
`counts/next/ratings`; ne računaju se niti šalju neiskorišćeni prompt redovi.
SHA256-pinovan `source/home-agreements-summary-slim.sql` prati prethodno
povlačenje paged prompt RPC-a, a prethodi lifecycle invalidaciji. Guarded
forward i rollback su u `home-agreements-summary-slim-20261213/`. LAB readback
i ciljane lokalne provere potvrđuju ovaj zahvat; puni native fresh replay
novijeg M02/Worker/R10/SQL-004 lanca i dalje nije dokazan. Stariji APK sa
Home ugovorom v1 treba zameniti novim buildom pre praktičnog LAB testiranja.

13.12.2026: aktivni Home više ne čita paginirani „Čeka Vas“ RPC. Funkcija
`rpc_home_agreement_prompts_page_v1` povučena je na LAB-u, a SHA256-pinovan
overlay `source/home-agreement-prompts-retirement.sql` ponavlja to povlačenje
posle starog Home attention overlay-a. Home summary ostaje. Ovaj overlay ne
dokazuje puni fresh replay novijeg M02/R10/LAB lanca.

13.12.2026: runner posle SQL-018 sada uključuje i dva SHA256-pinovana
overlay-a: `source/taxonomy-producer-retirement.sql` (SQL-014) i
`source/capacity4-probe-retirement.sql` (SQL-003). Oba su stvarno primenjena
na LAB-u i proverena readback-om; redosled i izvori su u
`source/reviewed-source.json`. To ne potvrđuje potpuni native fresh replay:
M02/Worker/R10/SQL-004 lanac još nije izvršno komponovan.

13.12.2026: `run.py` sada pre stvaranja stack-a proverava svih 19 M02
funkcijskih preimage MD5 iz pinovanog `durable-install/forward.sql` prema
uhvaćenom čistom aplikacionom SQL-u i beleži
`m02-baseline-preimage-audit.json`. Sva 19 se poklapaju; isti paket i dalje ima
tri stroga hosted LAB marker guarda, pa nije lokalni fresh replay. Provera
potvrđuje samo pre-M02 baseline, ne redosled kasnijih overlay-a ni R10/SQL-004
kompoziciju.

13.12.2026: SQL-018 overlay posle referentnog seeda povlači sedam praznih
V1 leksičkih taxonomy tabela i četiri pomoćne funkcije. Runner proverava SHA256
izvora i odsustvo svih jedanaest objekata; izvori i povratak su u
`legacy-taxonomy-retirement-20261213/`. Ovo ne menja postojeći status
`freshReplaySupported: false`: puni kasniji M02/R10/LAB lanac još nije
izvršno reprodukovan na praznoj bazi.

13.12.2026: posle postojećih izvršnih overlay-a runner sada redom povlači
`home-attention-retirement-20261213/forward.sql` i
`agreement-lifecycle-invalidation-20261213/forward.sql`. Prvi zahteva tačno
uhvaćeno telo stare Home rutine i odsustvo izvršnih zavisnosti; drugi zahteva
postojeću Realtime projekciju i prazno R10 izvršno/binding stanje. Kopije imaju
samo završni readback, a runner proverava SHA256, dva nova tela funkcija i sva
tri lifecycle trigger-a pre referentnog seeda i HTTP proba. Ovo je source-only
proširenje redosleda; novi native fresh replay i LAB paritet nisu potvrđeni.
 M02/Worker/R10/SQL-004 i njihovi kasniji zavisni paketi ostaju van izvršnog niza.

13.12.2026: posle LAB Edge v27 uklonjen je i veliki odbijajući V1 paged SQL
RPC kroz `retired-catalog-query-20261213/forward.sql`. Installer sada istu
promenu izvodi posle UI-011 i proverava odsustvo funkcije. Tačan preimage i
rollback su u paketu; stvarno LAB izvršenje je zabeleženo u centralnom planu.
Ni ovaj dodatak ne predstavlja native fresh replay celog najnovijeg LAB-a.

13.12.2026: ovaj installer i dalje izvršava snimak pre M02. Pregledani
`source/reviewed-source.json` sada proverava SHA256 poznatog M02, Worker/R10 i
SQL-004 izvornog lanca, uključujući naknadni jedan-fit/no-ranking, GC tick i
SQL-004 candidate-state paket. Ti izvori nisu deo izvršnog instalacionog niza:
M02 durable install proverava konkretan hosted LAB preimage, a celovit niz
posle njega još nije komponovan niti kvalifikovan od prazne baze. Spisak je
poznata linija izvora, ne tvrdnja da sadrži svaku međumigraciju. CI dokaz
`qualification.json` izričito beleži `labParity: NOT_VERIFIED` i
`freshReplaySupported: false`. Potrebni su pregledan čist M02/Worker/R10/SQL-004
lanac ili novi konsolidovani snapshot, zatim native fresh/upgrade i R10 readback.

12.12.2026: LAB je dobio jednu kasniju izmenu grupnog media upload RPC-a
(`PROCESSING` lease). Pošto je potpuni snimak šeme nastao pre nje,
`run.py` najpre dokazuje tačan paritet tog snimka, a zatim na sopstvenom
praznom lokalnom stack-u primenjuje samo
`source/group-media-processing-lease.sql`. Njegovo telo je identično
`group-media-20261211/processing-lease-forward.sql`, uz pin starog i novog
`pg_proc.prosrc`, vlasnika i ACL-a. Poseban readback prethodi HTTP proverama.
Ovaj lokalni overlay ne menja stari snimak, DEV niti hosted LAB; pun novi
LAB katalog i dalje treba ponovo uhvatiti pre konačnog produkcionog installera.

CI [48954787073](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/48954787073)
na `7e3fba64` je prvi potpuni izolovani PASS za tačnu aplikacionu šemu,
objektni paritet, lokalni Auth/Email/Storage/Media/Export/Closure HTTP i
dvosession MVCC primitiv. Sačuvani sanitizovani izvodi nalaze se u
`docs/plan/proofs/ci-fresh-48954787073/`. Proba koristi sintetičke naloge,
lokalni Mailpit i izričito sintetičku policy/source konfiguraciju. Ne dokazuje
hosted LAB/DEV deploy, kompletan M02 matcher, pravno odobrenje, spoljni servis
ili fizički uređaj. Sopstveni stack je uklonjen.

## Istorija dijagnostike pre uspešnog prolaza

CI48952734636 je prošao praznu Vault pripremu 0.3.1, kompletnu instalaciju,
objektni paritet, tri privatna Storage bucket-a i početni stvarni Auth/session
tok. Stao je na prvom media HTTP zahtevu sa `503 MEDIA_UNAVAILABLE`. Pinovani
Početna pretpostavka da CLI 3.6.0 postavlja internu Edge adresu
`http://kong:8000` bila je pogrešna za ovaj eksperimentalni stack. Stvarni
interni URL i razlika u JWT issuer-u utvrđeni su narednim izolovanim CI probama.
`scripts/media-handler-admission.test.cjs`
proverava prihvat i odbijanje drugog HTTP hosta/porta. Potpun HTTP i MVCC rezultat
čeka sledeći izolovani CI; LAB i DEV nisu promenjeni ovim pokušajem.

CI48953342550 je zatim ponovio `503 MEDIA_UNAVAILABLE` nakon uske izmene.
Prolazni `uskoci-local-config-probe` pripada isključivo CI stack-u i vraća samo
booleane o čitljivosti ključeva i dopuštenu klasu internog URL-a, bez vrednosti
promenljivih. Njegov readback treba koristiti za konkretnu sledeću ispravku;
ne smatra se hosted Edge funkcijom niti kvalifikacijom medija.

CI48954213360 je utvrdio stvarni interni `host.supabase.internal` sa dinamičkim
portom, uz čitljiva oba moderna ključa. Media i export transport prihvataju baš
taj lokalni hostname sa eksplicitnim portom. Lokalni JWT issuer ostaje spoljašnji
API URL, pa se posle stvarne Auth `/user` provere identitet/sesija više ne poredi
sa internim transportnim originom. Sve ostale sesijske i Storage provere ostaju.
Ovaj izvor još čeka pun izolovani CI readback.

Ovaj paket nastavlja postojeći R01 generator. Prva dva pokušaja su
zaustavljena pre aplikacionog DDL-a; oba sopstvena stack-a su uklonjena. Prvi
CI48887411229 na e3869b9 otkrio je native socket/proxy problem. Drugi CI48891600908
na5311c74 potvrdio je ispravan Docker/TCP transport i otkrio preusku Python proveru
kanonskog PostgreSQL INET teksta. Ona je ispravljena uz stvarni artefakt kao
regresioni ulaz; instalacioni i HTTP PASS i dalje zahtevaju novi stvarni CI.
Ovo nije hosted instalacija, produkcioni installer niti R10 odobrenje.

## Tačan ulaz

Root je 11.12.2026. u `21:54:02.354829Z` izvršio postojeći read-only
`scripts/bootstrap/capture-metadata.sql` nad potvrđenim LAB identitetom. Privatni
format3 snimak ima SHA256
`1eec0b46f53bd915832380fff53a245f9d2ba0352e5523e8baae9cbfe060f19d`.
Sirovi snimak nije kopiran u Git ili CI artefakte.

`source/current-application.sql`, manifest i coverage izvedeni su postojećim
generatorom. Pregledan je tačan novi tuple **777 aplikacionih rutina,178 relacija,
169 tabela,0 view-ova i9 sekvenci**; prethodna tri dozvoljena oblika ostaju
sačuvana. Četiri managed Auth rutine objašnjavaju781 u punom inventaru.
`source/inventory-review.json` sadrži object-level razliku prema prethodnom
787/177/167/1 snimku i pregled svih 13 publication upozorenja. Nema blocking nalaza.
Upozorenja obuhvataju postojeći kontrolisani dinamički SQL, Vault nazive i URL
validacione izraze; vrednosti Vault tajni nisu izvezene.

Razlika čuva AI confirmed-pin, grupne medije, CITY,18+, account-integral,
export-outcome i closure zahvate. Povučeni taxonomy pending/availability objekti
ostaju uklonjeni. SQL-M02 prototip i privremene probe nisu deo ove baze.

`source/reviewed-source.json` povezuje tačne SHA256 izvedenih SQL/manifest fajlova,
publication pregleda i referentnih ulaza. Promena bilo kog od njih zaustavlja
izvršavanje dok se konkretan novi ulaz ne pregleda.

## Aktuelne reference, bez istorijskog V15 seeda

`build_reference.py` koristi isključivo 23 izričito uhvaćene runtime tabele i
`closure_dataset_catalog_v5`. Ulazni JSON se citira kao podatak bez gubitka
decimalnih koordinata. Nema proizvoljnog SQL-a iz JSON ključeva. Seed izvršava
redovne constraint-e i zatim poredi svaku punu tabelu sa originalnim JSONB ulazom
unutar iste transakcije.

| Aktuelni referentni ugovor | Redovi |
| --- | ---: |
| V2 kategorije / dozvoljeni režimi |369 /392 |
| Closure dataset klase / navedene relacije |15 /129 |
| Need facts / javne geometrije okruga |24 /25 |
| Besplatna `REQUESTER_SELECTION_V1` politika |1 |
| Postojeći owner-product publication bundles / pravila |2 /21 |
| CITY provider cache / taxonomy aliases / service maps |0 |

Owner-product publication metadata ostaje onakva kakva je stvarno očitana,
uključujući `legal_certification:false`. To nije nova pravna saglasnost. Ne
kopiraju se korisnici, sesije, AI budžet, Storage objekti, Vault tajne, Cron,
retention policy, closure lineage ili source/certificate redovi. Sekvenca uz
referentna risk-rule ID polja napreduje iz ubačenih lokalnih redova; hosted
`last_value` nije kopiran. Istorijski `system-reference-seed.sql` se ne izvršava.

Tri privatna bucket-a se stvaraju kroz **stvarni lokalni Storage API**, sa
aktuelnim imenima, limitima i MIME listama iz `source/storage-buckets.json`.
SQL readback mora potvrditi tačnu jednakost. Istorijska Storage migracija sa
drugim system identifier-om se ne prilagođava ovom targetu.

## Stvarna PostgreSQL platforma i izvršavanje

Workflow `.github/workflows/uskoci-fresh-qualification.yml` dozvoljava samo
`uskocibusiness-boop/USKOCI-EAN`, granu `work/lab-integral-resume-20261211` i
jedan od ova dva konkretna ulaza:

- Push čija je cela HEAD poruka `Qualify isolated current LAB schema 20261211`.
- Ručni workflow-dispatch sa `reviewed_sha` jednakim stvarnom checkout SHA.

Običan checkpoint ne pokreće posao. Pokretanje obavlja root posle pregleda
integralnog izvora; ovaj paket ne šalje workflow-dispatch niti pravi commit.
GitHub dozvola je samo `contents:read`; hosted token, projektni link i GitHub
secrets nisu potrebni. Izolovani runtime radi stvarni kvalifikacioni posao na
runneru, a ne preuzima arhive radi zaobilaženja ograničenja drugog izvršioca.

CLI je pinovan na3.6.0. `supabase.lock` pin-uje izdanja, image digest i checksum-e
arhiva; ponovljeni posao koristi `--frozen --runtime docker --eager` i isti
PostgreSQL17.12.0.006-r0 pin. **To samo po sebi nije dokaz kompatibilnosti** sa LAB
platformom. Pre aplikacionog DDL-a runner zahteva:

- SQL konekciju na literalni loopback, bazu/rolu `postgres`, PostgreSQL17 i
  `NOSUPERUSER`.
- Stvarni `pg_settings` zapis `supautils.privileged_role`, kontekst `sighup`,
  vrednost `supabase_privileged_role` i neposredno nasleđeno `USAGE` pravo.
- `public` vlasnika `pg_database_owner`, šest stvarnih managed Auth/Storage/
  Realtime tabela i prazne aplikacione šeme.
- Svih osam tačnih LAB ekstenzija. Nedostajuća se dodaje samo ako je upravo
  pinovana verzija stvarno raspoloživa. Jedina izričita priprema postojeće
  verzije opisana je ispod, samo za potpuno prazan lokalni Vault.

| Ekstenzija | Šema | Verzija |
| --- | --- | --- |
| pg_cron | pg_catalog |1.6.4 |
| pg_net | public |0.20.4 |
| pg_stat_statements | extensions |1.11 |
| pgcrypto | extensions |1.3 |
| plpgsql | pg_catalog |1.0 |
| postgis | extensions |3.3.7 |
| supabase_vault | vault |0.3.1 |
| uuid-ossp | extensions |1.1 |

Ako pinovana platforma ne zadovoljava ove uslove, `platform-before.json`
beleži stvarno dostupne verzije i posao staje pre DDL-a. Guard se ne menja,
uloga se ne unapređuje i ne imitira se managed Auth običnim PostgreSQL tabelama.
Tada se rešava konkretan platformski pin preko podržanog runtime ugovora.

### Prvi stvarni kvar i uska ispravka transporta

`ci/run-48887411229/` čuva originalni ZIP i svih pet izvučenih JSON dokaza sa
SHA256. Stvarni native rezultat pokazuje PostgreSQL17.12, postgres NOSUPERUSER,
stvarni SIGHUP supautils/inherited-role i managed tabele, ali SQL adresu i port
NULL. Ovo ostaje **FAIL**, nezavisno od uspešnog čišćenja. Tačan CLI3.6.0 izvor
potvrđuje da native server namerno sluša samo Unix socket iza javnog TCP proxy-ja;
`platform/cli-3.6.0-source-review.json` vezuje četiri zvanična izvora za Git blob
i SHA256. Managed isolation polja se ne menjaju radi prolaska guard-a.

Podržani Docker runtime omogućava stvarni TCP loopback unutar DB kontejnera.
`docker_psql.py` najpre povezuje stvarni CLI stack/project identitet sa tačnim
lokalnim daemon-om, container ID-jem, pinovanim image-om, svim četiri Supabase
label-a, privatnom root-key bind putanjom i stvarnim storage marker-om/volume
subpath-om. Sadržaj root-key fajla i Docker `Config.Env` se ne čitaju.
Pre **svake** SQL konekcije ponavlja se ta provera, pa se pokreće
`psql -h127.0.0.1 -p5432 -U postgres -d postgres` unutar upravo tog kontejnera.
Server readback i dalje mora imati stvarni TCP loopback i port5432. Privatni
adapter prosleđuje lozinku samo po imenu env promenljive; postojeći HTTP driver-i
koriste svoj `USKOCI_LOCAL_PSQL` ulaz i isti SQL/HTTP assertions. Dokazi izričito
navode runtime `docker`; on nije označen kao CLI native runtime.

`ci/run-48891600908/` čuva drugi originalni ZIP i svih sedam JSON dokaza sa
SHA256. Stvarni `database-transport.json` potvrđuje tačan kontejner, image,
daemon, volume/subpath i TCP; `platform-before.json` ima adresu `127.0.0.1/32`,
port5432 i pune očekivane managed/role uslove. Python je pogrešno zahtevao oblik
bez maske. Ispravka dozvoljava samo `127.0.0.1`/`127.0.0.1/32` i
`::1`/`::1/128`, odnosno ista dva tačna hosta sa potpunom host maskom. Šire
mreže, drugi127/8 hostovi, mapped IPv6, hostname i NULL ostaju odbijeni. SQL
uslovi, Docker ownership, role i extension pravila nisu promenjeni. Izvorni
drugi rezultat ostaje FAIL pre DDL-a; offline replay njegovog metadata ulaza
nije preimenovan u uspešan CI. `platform/cidr-retry-local-validation.json`
beleži16/16 ciljnih runner provera ovog zahvata.

Prvi artefakt je takođe pokazao instaliran Vault0.3.2 i dostupnu0.3.1.
`platform/prepare-empty-vault-031.sql` dozvoljava isključivo ovu poznatu razliku
na sopstvenom praznom disposable stack-u, pre instalacije aplikacije. Treći CI
je dokazao da `postgres` NOSUPERUSER ne može zadati verziju ekstenzije: Supabase
instalira podrazumevanu 0.3.2 i obavezni readback pravilno odbija rezultat.
Zato jedini platform-preparation poziv sada koristi lokalnog `supabase_admin`
SUPERUSER-a u istom tačno identifikovanom kontejneru. SQL ponovo zahteva
LOCAL_ONLY, stvarni loopback/PG17, odvojenu `postgres` NOSUPERUSER ulogu,
supautils i prazne aplikacione šeme; zaključava i proverava da su Auth, Storage
i Vault prazni. Sve aplikacione definicije, test SQL i naknadni readback i dalje
idu kroz neprivilegovanog `postgres` korisnika.
`DROP EXTENSION ... RESTRICT` i tačan `CREATE ... VERSION '0.3.1'` čine jednu
transakciju sa readback-om. Nema CASCADE, promene managed setting-a, čitanja
tajni ili hosted izvršavanja. Svaka spoljna zavisnost, nedostupna verzija ili
nedovoljno stvarno pravo zaustavlja posao. To nije postupak promene verzije
postojeće korisničke baze. Novi CI prolaz tek treba da potvrdi ovu ispravku.

Posle instalacije isti read-only catalog capture i isti stdlib generator
proveravaju tačne aplikacione objekte, potpise/tela/vlasnike/ACL, kolone,
constraint-e, index-e, RLS/policies, aplikacione Auth/Storage hooks, sekvence i
event trigger. Hosted operativne uloge nisu označene kao lokalno identične.
Installer čuva `authenticator` pre-request
`public.rpc_closure_api_guard` i šalje oba PostgREST reload obaveštenja. HTTP
proba odjavljene sesije zasebno dokazuje da taj guard stvarno deluje.

## HTTP i konkurentne provere

Privatni mode0600 runtime JSON iz stvarnog CLI statusa ostaje izvan repozitorijuma
i artefakata. Sadrži samo prolazne lokalne ključeve, DB adresu, Mailpit adresu,
stack identitet i source SHA. `SUPABASE_*` i `PG*` ulazi domaćina se ne prenose.
Nijedan ključ/DSN nije command-line argument. Sve kopirane Edge datoteke imaju
readback hash; ne kopiraju se `.env` datoteke.

Prvo se izvršava postojeći `lifecycle/local-http-media.cjs`: stvarni GoTrue,
sesije, privatni/grupni upload/read/retry/unknown ishodi, Storage zabrane,
pin sidecars, export worker/download/revoke i svih pet stvarnih closure tokova.
Runner zahteva konačan JSON dokaz i source SHA, uz exit0. Explicit lokalni
qualification input ostaje test input, bez hosted R10 sertifikata. Očekivani
završetak čuva pet soft-deleted Auth subjekata i pseudonimni audit, uz nula
aktivnih sesija, Storage objekata i običnog ličnog sadržaja.

Zatim `lifecycle/local-http-auth.cjs` koristi stvarni klijentski Auth servis i
lokalnu Mailpit isporuku za običnu registraciju,18+/pravni uslov, email potvrdu,
reset, refresh, odjavu i promenu naloga. Lokalni redirect-i uključuju
`uskociapp://auth?form=login` i `uskociapp://oporavak`; email limit20 služi samo
tom izolovanom Mailpit poslu. Spoljni SMTP i Google provider se ne pozivaju.

Na kraju dve nezavisne `psql` konekcije dobijaju writer/publication SQL pre
čekanja bilo koje od njih. Strogi matching `concurrency-proof/local/` assertions
proveravaju MVCC snapshot naspram ranijeg sequence broja i kasnijeg commit-a,
pa se njihov sopstveni sintetički schema uklanja uz ownership proveru. Ovaj
dokaz ima tačan obim **native MVCC primitive**, ne gotov SQL-M02 matcher niti
R13 load kvalifikaciju.

## Dokazi, čišćenje i granice

Samo `proofs/` se objavljuje kao artefakt
`uskoci-fresh-qualification-<tačan SHA>`, sedam dana. Raw logovi, runtime ključevi,
catalog snimci, runtime home i projektni radni direktorijum ostaju privatni i
brišu se posle uništavanja **samo ovog** verifikovanog stack-a. Čišćenje radi i
posle neuspeha; tuđi source/stack identitet ne može biti target. Posle CLI destroy
proverava se da ne postoji nijedan kontejner sa oba sopstvena stack/root label-a.
Nema opšteg Docker čišćenja niti uklanjanja tuđih volume-a.

`local-validation.json` razlikuje offline 24/24 admission/platform/generator
granice, parser 6641+60 iskaza, validan CLI config i stvarnu runtime kvalifikaciju.
To je sačuvani dokaz prvog izvora. `platform/docker-retry-local-validation.json`
zasebno beleži provere ispravke posle stvarnog CI neuspeha; nije runtime PASS.
Python runner i oba R01 modula imaju samo standard-library zavisnosti.
Pglast7.25 korišćen je zasebno za lokalni parser dokaz, nije skrivena CI zavisnost.

Aktuelni SQL sadrži 260 CRLF parova unutar uhvaćenih funkcijskih tela. Zato
`source/**` ima usko Git `-text` pravilo, a runner čita SQL kao UTF-8 bajtove,
bez Python universal-newline prevođenja. Regresija proverava upravo stvarni
capture: normalizovano čitanje bi promenilo hash, lossless čitanje ostaje
`15d0a16eafe0a97aeca90d5fc5ac696b9705d3147c5992de8096d10a46612237`.

Izvršilac prethodno nije mogao da preuzme native arhive zbog DNS greške ka
zvaničnom GitHub/S3 izvoru. To nije prećutano kao platform PASS. CI rezultat,
spoljni provider-i, fizička Samsung/HONOR provera, novi APK, konačna produkciona
instalacija/AAB i Store odobrenje imaju zasebne dokaze.

Zvanični runtime ugovor:
https://supabase.com/docs/guides/local-development/docker-and-native-runtimes

Zvanična lokalna Edge secrets konfiguracija:
https://supabase.com/docs/guides/functions/secrets
