# USKOČI LAB — preostala serverska podešavanja

**Aktuelna read-only provera 11.12.2026, 21:49 Europe/Belgrade (20:49 UTC). LAB: `fvyqqudqvizjrxaflhex`; referentni DEV: `leqcwgzvjsxugfgzdmth`.** Identitet oba projekta potvrđen je pre udaljenih čitanja. LAB nosi istorijski Dashboard naziv `USKOCI-PROD`, ali stvarni marker je `ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION`. Ova dopuna zamenjuje zastareli opis Cron-a, Google implementacije i budžeta iz provere 19:54–19:58. Reproduktivni agregati, javni Auth odgovor, metadata i tačni read-only upiti su u `lab-runtime-config-readback-20261211.json`.

Čitani su javni `/auth/v1/settings`, imena/prisustvo dva Vault podešavanja, metadata funkcija i agregati budžeta. **Nisu čitane tajne vrednosti**, pokretani provider/SMTP/OAuth/push pozivi ili menjani projekti/budžeti. Browser provera koordinacionog agenta zatekla je cloud Dashboard na prijavi, bez dostupnog lokalnog browser dodatka ili prijavljene administrativne sesije. Dostupni Supabase konektor nema Auth-config/Edge-secrets operacije, a relevantan Management API token nije dostupan u izvršenju. Management API je podržana alternativa opisana niže; nije već povezan administrativni kanal.

## Šta je stvarno potvrđeno

| Oblast | Neposredno potvrđeno stanje | Granica dokaza / sledeći uslov |
| --- | --- | --- |
| Edge | 11 poslovnih funkcija ACTIVE, verzija 12 u ovom readback-u; metadata i bundle hash-evi sačuvani | Dva dodatna istorijska sluga ostaju 410 stubovi prema prethodnom source dokazu. Metadata ACTIVE ne pretvara ih u poslovne funkcije. Kasniji deploy ima sopstveni readback. |
| Cron | `uskoci_marketplace_tick` aktivan `* * * * *`; `uskoci_dispatch_drain` aktivan `10 seconds`; `uskoci_cron_log_cleanup` aktivan `23 3 * * *` | `uskoci_edge_workers` i povučeni `uskoci_taxonomy_postsave_tick_prod` su ugašeni. Nema razloga da se postojeći poslovi ponovo stvaraju. |
| Vault | `uskoci_edge_base_url` postoji; **`uskoci_edge_worker_key` nedostaje** | Proverena su samo imena u `vault.secrets`, nikad `decrypted_secret`. Vrednost postojećeg URL-a ovim nije proverena. |
| Auth dostupnost | HTTP 200: `external.email=true`, `disable_signup=false`, `mailer_autoconfirm=false`; `google=false`, `phone=false`, `apple=false` | Email registracija je uključena i potvrda obavezna. Ovo ne dokazuje SMTP ili isporuku. Google je stvarno isključen na projektu. |
| Google/18+ izvor i SQL | Native PKCE tok, izolovana privremena sesija i serverski `rpc_complete_google_registration_v1(uuid,boolean)` implementirani; RPC prisutan na LAB-u, source MD5 `244d0c605a6a965f5ff7d4874bf1d29e` | Native izvršenje je u `scripts/lab/auth-integral-20261211/native-execution.json`. Stvarni Google login, provider kredencijal i povratak na telefon još nisu kvalifikovani. Pravna saglasnost ostaje postojeći zajednički tok. |
| LAB budžet | 0 budget redova, 0 rezervacija | Gemini ključ sam ne omogućava poziv; singleton nedostaje. Ne formirati dodatni nezavisni budžet. |
| Prazan LAB | 0 Auth korisnika, 0 Storage objekata, 0 redova network queue-a | SQL probe ne predstavljaju upotrebu sa stvarnim nalogom, medijem ili provajderom. |
| Nepoznato | Prisustvo custom Edge tajni, privatni Auth redirect/SMTP/OAuth config, Expo FCM kredencijal i push security | Potrebno je administrativno čitanje/podešavanje u konsolidovanoj listi niže; ne proglašavati nepoznato odsutnim niti podešenim. |

Raniji publication Prepare → Accept → Publish → replay i account-integral native dokazi ostaju važeći u svom dokumentovanom obimu. Ova konfiguraciona provera ih ne izvršava ponovo i ne pretvara ih u provider/device dokaz.

## Zajednički Supabase uslovi

Handleri koriste `SUPABASE_URL` i zajednički čitač ključeva. Prednost imaju JSON mape **`SUPABASE_PUBLISHABLE_KEYS.default`** i **`SUPABASE_SECRET_KEYS.default`**. Samo kada moderna mapa ne postoji, dozvoljeni su `SUPABASE_ANON_KEY` / `SUPABASE_SERVICE_ROLE_KEY`, i to ako `USKOCI_LEGACY_SUPABASE_KEYS_ENABLED` nije postavljen ili je tačno `true`. Neispravna prisutna moderna mapa zatvara pristup, bez tihog povratka na stari ključ.

`SUPABASE_*` su **rezervisana imena koja platforma sama postavlja**; ne unositi ih kao custom secrets. U ovom poslu ne treba rotirati ili ukidati ključeve. Moderni serverski ključ ide kroz `apikey`, ne kroz Bearer JWT. Izvor: `supabase/functions/_shared/supabaseKeys.mjs` i [zvanična dokumentacija](https://supabase.com/docs/guides/functions/secrets).

Aktuelni source census nalazi tri custom Edge kredencijala: **`GEMINI_API_KEY`**, **`LOCATIONIQ_ACCESS_TOKEN`** i uslovni **`EXPO_ACCESS_TOKEN`**. Google `external_google_secret` i SMTP `smtp_pass` pripadaju Auth konfiguraciji; FCM V1 privatni JSON pripada Expo credential store-u; `uskoci_edge_worker_key` pripada LAB Vault-u. To nisu dodatna imena koja treba naslepo kopirati u Edge secrets. Runtime `USKOCI_*`/`EXPO_PUSH_*` prekidači ispod jesu konfiguracija, a njihova stvarna trenutna vrednost nije očitana.

## Uslovi svih 11 funkcija

„Zajednički ključevi” znači URL, javni i serverski ključ. Location search zahteva samo URL/javni ključ. Korisnički handleri dodatno proveravaju stvarnu Auth sesiju i pripadajuće SQL vlasništvo.

| Funkcija | Dodatni uslovi | Posledica nedostatka |
| --- | --- | --- |
| `uskoci-ai-interview` | Zajednički ključevi; Gemini/runtime podešavanja; budžet i podoban nalog; typed intake za V2 klasifikaciju | `SERVER_CONFIG_ERROR`, `AI_PROVIDER_NOT_CONFIGURED` ili odbijena rezervacija; bez model poziva |
| `uskoci-worker-interview` | Isto; `LOCATIONIQ_ACCESS_TOKEN` za novo nerazrešeno područje rada | `WORKER_AI_UNAVAILABLE`, `WORKER_AI_NOT_CONFIGURED`, budget odbijanje; područje može vratiti `WORKER_AREA_UNAVAILABLE` |
| `uskoci-publication-evaluate` | Zajednički ključevi; tekstualni Gemini; `USKOCI_GEMINI_PAID_TEST_ENABLED=true`; važeća izvršna publication politika; budžet; image flag za fotografije | `EVALUATOR_UNAVAILABLE`, policy/context NOT_READY ili `PUBLIC_MEDIA_NOT_READY` |
| `uskoci-qa-classify` | Zajednički ključevi; tekstualni Gemini; paid-test i `USKOCI_QA_CLASSIFIER_ENABLED=true`; Q&A politika/budžet | `QA_CLASSIFIER_NOT_ENABLED` / `QA_TEST_BUDGET_NOT_ADMITTED` |
| `uskoci-speech-session` | Zajednički ključevi; Gemini ključ; zajednički runtime prijem; `USKOCI_SPEECH_CONTROLLED_TEST_ENABLED=true`; sopstveni otvoreni razgovor i STT rezervacija | `SPEECH_NOT_READY` ili budget odbijanje; bez upstream socket-a |
| `uskoci-location-search` | URL/javni ključ; važeći `LOCATIONIQ_ACCESS_TOKEN`; prijavljen korisnik i dozvoljena država iz SQL-a | `SERVER_CONFIG_ERROR`, `COUNTRY_NOT_AVAILABLE` ili `PROVIDER_ACTIVATION_BLOCKED` |
| `uskoci-media` | Zajednički ključevi; Storage i stvarni media/voice SQL ugovori; vlasništvo | `MEDIA_UNAVAILABLE` ili odbijeno vlasništvo; ne traži Gemini/poseban voice-provider ključ |
| `uskoci-push-transport` | Važeći interni serverski ključ; URL; push flags; Expo/FCM i prijavljen uređaj | 403 `FORBIDDEN`, `DISABLED` ili neuspešna/nepotvrđena isporuka |
| `uskoci-data-export-worker` | Zajednički ključevi; vlasnik ili interni worker; stvarni export-policy binding i Storage | `EXPORT_UNAVAILABLE`, `EXPORT_NOT_AVAILABLE`, `NOT_READY/POLICY_NOT_READY`; nema posebnog enable env flag-a |
| `uskoci-data-export-download` | Zajednički ključevi; vlasnik, važeći receipt/grant/artifact i integritet fajla | `EXPORT_UNAVAILABLE` / `EXPORT_NOT_AVAILABLE`; nema posebnog enable env flag-a |
| `uskoci-account-closure-worker` | Zajednički ključevi; interni worker; `USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED=true`; stvarna closure/erasure ovlašćenja | 403 `SERVICE_ROLE_REQUIRED`, `DISABLED` ili closure odbijanje; flag ne stvara R10 ovlašćenje |

Trenutni gateway `verify_jwt=false`: Need, Worker, push, export-worker i closure-worker. Preostalih šest izvornih funkcija ima `true`. Need/Worker i dalje proveravaju korisnika unutar handlera; interni worker proverava stvarni serverski ključ. Ove postavke ne menjati naslepo. [Zvanično objašnjenje internog pozivanja](https://supabase.com/docs/guides/functions/auth).

## Gemini: tačna imena i uslovi

Tabela opisuje **uslove posebno kvalifikovanog uključivanja**. Ne predstavlja nalog da se sada pokrenu plaćeni pozivi.

| Podešavanje | Značenje |
| --- | --- |
| `GEMINI_API_KEY` | Postojeći odobreni kredencijal, direktno u dashboard; nikada u APK/chat/git |
| `AI_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.8-flash` | Tačan tekstualni model za Need, Worker, publication i Q&A |
| `USKOCI_TAXONOMY_ALLOWED_PROJECT_REF=fvyqqudqvizjrxaflhex` | Mora odgovarati tačnom HTTPS `SUPABASE_URL`; pogrešan/nedostajući ref zatvara prijem |
| `USKOCI_TAXONOMY_ROLLOUT_SCOPE=DEV` + `USKOCI_GEMINI_PAID_TEST_ENABLED=true` | Razvojna opcija koda odgovara izolovanom LAB-u. Token `LAB` nije podržan. `PROD` zahteva poseban `USKOCI_GEMINI_PRODUCTION_ENABLED=true` i nije potreban ovde |
| `USKOCI_TAXONOMY_DUAL_GEMINI=true` | Istorijsko ime sada bira **jedan odgovor** sa punim katalogom; bez njega nije izabran typed classification put |
| `USKOCI_AI_PREPARED_INPUT_ENABLED=true` | Uključuje postojeći pripremljeni input i njegov oporavak uz upareni SQL. Bez njega običan raniji dispatch ostaje, ali prepared recovery nije dostupan |
| `USKOCI_NEED_MIXED_EXECUTION_ENABLED=true` | Mixed execution predlozi samo uz kvalifikovan upareni SQL/marketplace; nije uslov za običan jedan način rada |
| `USKOCI_QA_CLASSIFIER_ENABLED=true` | Dodatni Q&A uslov |
| `USKOCI_GEMINI_IMAGE_REVIEW_ENABLED=true` | Potrebno za procenu objave sa javnim fotografijama |
| `USKOCI_PUBLICATION_PRE_EVALUATION_ENABLED=true` | Opciona prethodna procena; bez nje SKIPPED, dok završna procena ostaje obavezna |
| `USKOCI_SPEECH_CONTROLLED_TEST_ENABLED=true` | Dodatni uslov diktiranja; njegov model je source-fixed `gemini-3.5-transcribe-live`, nezavisan od `GEMINI_MODEL` |

`USKOCI_GEMINI_CONTEXT_CACHE_ENABLED` i `USKOCI_AI_CATALOG_CONDITIONAL_SNAPSHOT` su opcione optimizacije. `USKOCI_GEMINI_SCHEMA_MODE` važi samo za tačan istorijski DEV URL i nema dejstvo na LAB-u. Ne dodavati povučene `AI_TEST_BUDGET_REQUIRED`, `OPENAI_*`, taxonomy shadow/direct-reply/post-save zastavice: aktuelnih 11 funkcija ih ne čita. Izvori: `_shared/taxonomyRuntimeConfig.mjs`, `_shared/aiTestBudget.ts`, `_shared/preparedAiInput.ts` i odgovarajući `index.ts` fajlovi.

### Budžet i podobnost naloga — aktuelni native nalaz

Read-only agregati iz **21:49:51–52 Beograd**. Reserve RPC ima isti source MD5 na oba projekta: `f0717025d3d0ce880702d6a3b33ee92e`. Čitane su osnovne tabele; nije pozvana reserve/settle/cleanup funkcija.

| Stavka | Rezultat |
| --- | --- |
| LAB budget / rezervacije | 0 / 0 |
| DEV limit | 100.000.000 µUSD = 100 USD |
| DEV `reserved_microusd` | **87.797.216 µUSD** |
| DEV zbir završenih rezervacija | 87.597.216 µUSD |
| DEV nezavršene rezervacije | **1**, rezervisano 200.000 µUSD; zbir završenih + rezervisano = 87.797.216 |
| DEV evidencija | 3.556 redova: 2.284 MEASURED, 293 CONSERVATIVE_ESTIMATE_UNMEASURED, 849 AUDIO_DURATION_AT_PUBLISHED_RATE, 129 FAILED_NO_USAGE, 1 unsettled |
| Aritmetički ostatak limita | **12.202.784 µUSD = 12,202784 USD**; interni prijem, ne račun provajdera |
| Važenje / sprovođenje | enabled=true; reservation_cap_enforced=true; do `2027-01-01T00:00:00Z`, odnosno 01:00 Beograd |

Stari presek 87.472.387 µUSD / 3.551 rezervacija / 0 unsettled više nije aktuelan. Povećanje i otvorena rezervacija pokazuju da DEV granica nije zamrznuta. LAB-u se ne sme jednostavno dodeliti još 12,20 USD nezavisnog prostora dok DEV i dalje ima isti raspoloživi limit. Pre plaćene LAB probe treba dokazati jedan isključivi prijem/odobreni prelazak, ponovo očitati agregate i sačuvati poreklo prenetog zaduženja. DEV se u ovom nastavku ne menja, ništa se ne resetuje i ne stvaraju se izmišljeni settled pozivi. Google obračun ostaje autoritet stvarne naplate.

Aktuelni kod nema test-account allowlist uslov. `private.ai_account_eligible_v1` zahteva potvrđen, neanoniman, neobrisan i nebanovan Auth nalog povezan sa `app_accounts`, bez closure restrikcije. Reserve RPC ne referencira istorijsku `ai_test_accounts_v5` tabelu. Ostaju service role, tačan operation identity, globalni lock, važenje cenovnika i raspoloživi limit. LLM rezervacija je 250.000 µUSD, STT 200.000 µUSD. LAB paid admission ostaje neproveren/neomogućen dok nema kvalifikovanog zajedničkog budžetskog rešenja i odgovarajuće konfiguracije.

## Push, glasovne poruke i Android

- `EXPO_PUSH_TRANSPORT_ENABLED=true` uključuje običan tick. **Single-target ima odvojen uslov:** `EXPO_PUSH_SINGLE_TARGET_ENABLED=true` može dozvoliti `single_target` / `single_target_receipt` i kada je običan tick ugašen.
- `EXPO_PUSH_MESSAGE_TARGET_ENABLED`, `EXPO_PUSH_APPLICATION_TARGET_ENABLED` i `EXPO_PUSH_OPPORTUNITY_TARGET_ENABLED` biraju precizno odredište dodira; bez njih ostaje opšti INBOX. Opportunity se šalje tako samo kroz single-target.
- `EXPO_ACCESS_TOKEN` je opcioni u source-u, ali obavezan ako postojeći Expo projekat koristi enhanced push security. **FCM V1 service-account kredencijal u Expo-u** poseban je uslov. Njegov privatni ključ ne pripada `google-services.json` fajlu ili APK-u. [Expo sigurnost](https://docs.expo.dev/push-notifications/sending-notifications/#additional-security), [FCM podešavanje](https://docs.expo.dev/push-notifications/fcm-credentials/).
- SQL `private.edge_worker_tick_v5` čita Vault imena **`uskoci_edge_base_url`** i **`uskoci_edge_worker_key`**. URL ime postoji, worker-key ime nedostaje. Potrebna URL vrednost je `https://fvyqqudqvizjrxaflhex.supabase.co`; ključ mora biti postojeći odgovarajući serverski ključ ovog LAB-a. Nedostatak daje `NOT_CONFIGURED` / BASE_URL ili WORKER_KEY. Vrednosti nisu čitane; DEV ključ se ne kopira. Worker šalje ključ kroz `apikey`. Ugašeni edge-worker Cron ne uključuje se samo zato što su ostala tri posla aktivna.
- `lab-phone-preview` workflow / `lab-preview` EAS profil čuva `rs.uskoci.preview`, autentični Firebase projekat `uskoci-ed59b`, Expo nalog `sljivas-team`, projekat `uskoci` i EAS ID `1e6cc490-9851-4741-9226-128612122db6`; runtime je `uskoci-v2-lab-r1`, OTA ugašen. Očekivani template-debug SHA-256 je `fac61745dc0903786fb9ede62a962b399f7348f0bb6f899b8332667591033b9c`. Pre zamene uporediti stvarni APK sa instaliranim preview-om. Firebase restrikcije moraju odgovarati stvarnom paketu/potpisu; ne izmišljati novi Firebase identitet.
- Potrebni su fizički uređaj, inicijalizovan Firebase, OS dozvola, važeći Expo token i potvrđena registracija za LAB sesiju. Nedostajući projectId/provider vraća UNCONFIGURED. Običan preview bez push-proof profila namerno gasi Firebase enrollment.
- Glasovne poruke u Dogovoru koriste build flag `EXPO_PUBLIC_VOICE_MESSAGES=1`, mikrofon, `uskoci-media`, privatni Storage i SQL. **Ne koriste Gemini/speech ključ.** Diktiranje u AI razgovoru zaseban je plaćeni tok.

## Bezbedan administrativni pristup: postojeći Dashboard ili scoped Management API token

[Scoped personal access token](https://supabase.com/docs/guides/platform/personal-access-tokens) može biti ograničen samo na LAB, sa kratkim rokom. To je alternativa prijavljenoj administrativnoj sesiji. Običan publishable/anon ili serverski ključ projekta nije Management API token. Postojeći konektor ostaje dovoljan za odobreni SQL/Edge rad koji izlaže; odsutna Auth/secrets operacija ne može se dobiti običnim SQL upitom.

| Potrebna operacija | Management API | Najmanje PAT pravo za tu operaciju |
| --- | --- | --- |
| Potvrda identiteta LAB-a | `GET /v1/projects/fvyqqudqvizjrxaflhex` | Project settings — Read only |
| Provera Auth/SMTP/OAuth konfiguracije | `GET /v1/projects/fvyqqudqvizjrxaflhex/config/auth` | Auth config — Read only |
| Izmena potrebnih Auth polja | `PATCH /v1/projects/fvyqqudqvizjrxaflhex/config/auth` | **Auth config + Project settings — oba Read and write** |
| Provera prisustva Edge tajni | `GET /v1/projects/fvyqqudqvizjrxaflhex/secrets` | Edge function secrets — Read only |
| Upis odobrenih Edge tajni | `POST /v1/projects/fvyqqudqvizjrxaflhex/secrets` | Edge function secrets — Read and write |

Token ne proširuje pravo naloga: za ove administrativne izmene potreban je najmanje Supabase Administrator na odgovarajućem projektu. Auth PATCH izričito zahteva i `auth_config_write` i `project_admin_write`; samo Auth config nije dovoljno. OAuth integracija umesto PAT-a koristi endpoint scope-ove `auth:read/write` i `secrets:read/write`. Izvori: [Auth read](https://supabase.com/docs/reference/api/v1-get-auth-service-config), [Auth update](https://supabase.com/docs/reference/api/v1-update-auth-service-config), [Secrets list](https://supabase.com/docs/reference/api/v1-list-all-secrets), [Secrets create](https://supabase.com/docs/reference/api/v1-bulk-create-secrets), [uloge](https://supabase.com/docs/guides/platform/access-control).

Nema potrebe za organization/billing/branch ovlašćenjima, rotacijom ključeva ili čitanjem API/JWT tajni za opisano podešavanje. Credential se unosi u zaštićeni runtime secret ili direktno u odgovarajuće Dashboard polje, nikada u običnu poruku, Git ili APK. Auth/secrets odgovori mogu imati osetljiva polja: dokaz beleži samo dozvoljene javne vrednosti i prisustvo, bez celog odgovora. Ovaj dokument ne tvrdi da je takav token već dostupan ili da su API upisi izvršeni.

## Jedna objedinjena lista vlasničkih koraka

Prvo pregledati postojeću integraciju i sačuvati njene ostale vrednosti; popunjavati samo potvrđeni nedostatak. Sve Supabase veze u tabeli ciljaju **LAB**. Polja sa kredencijalima navode vrstu, ne izmišljenu vrednost.

| Korak / direktna veza | Tačno polje ili podešavanje | Potrebna vrednost / vrsta kredencijala | Ponovna upotreba i najmanji pristup |
| --- | --- | --- | --- |
| Administrativni pristup: [LAB Dashboard](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex) ili [scoped token](https://supabase.com/dashboard/account/tokens) | Prijavljena sesija ili token ograničen na ovaj project ref | Administrator za konkretne Auth/Secrets izmene; PAT prava iz prethodne tabele | Iskoristiti postojeći nalog. Nije potrebna nova organizacija, novi projekat ili legacy token punog pristupa. |
| Gemini/LocationIQ: [LAB Edge secrets](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/functions/secrets) | `GEMINI_API_KEY`; `LOCATIONIQ_ACCESS_TOKEN`; javni runtime ključevi iz tabele iznad | Postojeći odobreni Gemini API ključ i LocationIQ access token; model/ref/runtime prema stvarnom izvoru | Može se ponovo koristiti odobrena integracija ako njena ograničenja i zajednička kvota to dozvoljavaju. Supabase Administrator / Edge function secrets write. Ne uključivati plaćeni prijem pre budžetske kvalifikacije. |
| Povratne adrese: [LAB URL Configuration](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/auth/url-configuration) | **Redirect URLs** (`uri_allow_list`); **Site URL** (`site_url`) | Dodati tačno `uskociapp://auth?oauth=google`, `uskociapp://auth?form=login`, `uskociapp://oporavak`. Source web fallback je `https://uskoci.rs`; proveriti postojeću vlasničku Site URL vrednost | Dopuniti postojeću allowlist-u bez brisanja drugih odobrenih adresa. Supabase Administrator / oba prava za Auth PATCH. |
| Google: [LAB Google provider](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/auth/providers?provider=Google); [Google Auth Platform clients](https://console.cloud.google.com/auth/clients?project=uskoci-ed59b) | **Enable Sign in with Google**, **Client IDs**, **Client Secret** (`external_google_enabled`, `external_google_client_id`, `external_google_secret`); Google **Authorized redirect URIs** | Postojeći **Web application** OAuth client ID/secret za browser PKCE tok; callback **`https://fvyqqudqvizjrxaflhex.supabase.co/auth/v1/callback`**. Povratak u aplikaciju je zasebna adresa iz prethodnog reda | Proveriti postojeći client pre stvaranja novog. `uskoci-ed59b` je potvrđeni Firebase projekat; stvarni vlasnički OAuth client/projekat nije očitan. Supabase Administrator; Google **OAuth Config Editor** na pravom Google projektu. Ne isključivati nonce/verification zaštite radi ove implementacije. |
| Email: [LAB Custom SMTP](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/auth/smtp); [Email Templates](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/auth/templates) | **Host, Port, Username, Password, Sender email, Sender name** (`smtp_host`, `smtp_port`, `smtp_user`, `smtp_pass`, `smtp_admin_email`, `smtp_sender_name`); confirmation/recovery šabloni | Postojeći SMTP endpoint, send credential i verifikovani pošiljalac; potvrda email-a ostaje uključena (`mailer_autoconfirm=false`) | Postojeći provajder se može koristiti ako verifikovani domen/pošiljalac, ograničenja i kvota dozvoljavaju LAB. Njegova prisutnost u DEV-u nije dokazana ovom proverom i tajne se ne izvlače iz DEV-a. Supabase Administrator + pristup postojećem SMTP send kredencijalu. |
| Android push: [Expo Credentials](https://expo.dev/accounts/sljivas-team/projects/uskoci/credentials); [Firebase service accounts](https://console.firebase.google.com/project/uskoci-ed59b/settings/serviceaccounts/adminsdk) | Android **`rs.uskoci.preview` → Service credentials → FCM V1 service account key**; po potrebi Edge `EXPO_ACCESS_TOKEN` | Ponovo izabrati postojeći FCM V1 service-account credential. Expo token samo ako postojeća enhanced push security integracija to zahteva. Sačuvati EAS ID `1e6cc490-9851-4741-9226-128612122db6` i proveriti stvarni APK paket/potpis | Expo **Developer** upravlja kredencijalima; ako je credentials protection uključena, najmanje **Release Manager**. FCM service account mora imati odgovarajući Firebase Cloud Messaging API Admin pristup. Privatni JSON ostaje u Expo credential store-u; postojeći javni `google-services.json` već je u izvoru. |
| Worker transport: [LAB Vault](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/integrations/vault/secrets) | **Name/Secret**: `uskoci_edge_worker_key`; proveriti već postojeći `uskoci_edge_base_url` | Nedostajući key = postojeći serverski ključ **ovog LAB-a** koji odgovara handleru; očekivani base URL `https://fvyqqudqvizjrxaflhex.supabase.co` | URL ime već postoji, ne praviti duplikat. Vlasnik ga proverava u administrativnom interfejsu. Vault write / odobreni DB administrator; kompletan Edge transport i dozvole moraju biti kvalifikovani pre uključenja ugašenog worker Cron-a. |
| Jedan AI limit: [postojeći LAB SQL pregled](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/sql/new) i sačuvani agregat iz ovog dokumenta | Isključivo ovlašćenje za buduću potrošnju; očuvanje `ceiling_microusd`, `reserved_microusd`, `price_valid_until`, `reservation_cap_enforced` | Potrebna potvrda/bezbedan prelazak istog odobrenog ukupnog limita; trenutni ostatak 12,202784 USD nije novi LAB budžet. Jedna otvorena DEV rezervacija od 200.000 µUSD već je uračunata u zaduženje | Ovo je koordinacija postojećeg limita, ne kupovina ili povećanje. Nakon potvrđenog isključivog prijema razvojni agent priprema i kvalifikuje reproduktivan LAB zahvat; korisnik ne treba naslepo da kopira redove ili resetuje iznos. DEV ostaje read-only u ovoj sesiji. |

Google callback/Client ID/secret ugovor je potvrđen u [zvaničnom Google provider vodiču](https://supabase.com/docs/guides/auth/social-sign-in/auth-google); minimalna Google uloga u [OAuthConfig IAM dokumentaciji](https://docs.cloud.google.com/iam/docs/roles-permissions/oauthconfig). Redirect ugovor je u [Auth Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls). SMTP podešavanje i ograničenja default pošiljaoca su u [Custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp). Expo pravila za [uloge](https://docs.expo.dev/accounts/account-types/), [zaštićene kredencijale](https://docs.expo.dev/eas/protected-resources/) i [FCM V1](https://docs.expo.dev/push-notifications/fcm-credentials/) određuju razliku između ponovnog izbora postojećeg ključa i nepotrebnog stvaranja novog.

Upisan credential, ACTIVE funkcija ili javni provider flag nisu dokaz isporuke. Posle ovih podešavanja slede ograničene stvarne Google/email/Gemini/push probe sa tačno zabeleženim nalogom, buildom i ishodom, u postojećem odobrenom obimu. Preostali R10/privacy i fizički testovi ostaju u centralnom planu; konfiguracioni dokument ih ne proglašava završenim.
