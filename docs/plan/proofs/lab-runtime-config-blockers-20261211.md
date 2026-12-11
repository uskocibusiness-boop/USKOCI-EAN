# USKOČI LAB — preostala serverska podešavanja

**Provera 11.12.2026, 19:54–19:58, Europe/Belgrade. Projekat: `fvyqqudqvizjrxaflhex`.** Pročitani su izvorni kod, agregati budžeta i metapodaci funkcija/Cron-a. Vrednosti tajni, podešavanja Auth-a, SMTP-a i Expo naloga nisu čitana. Nije bilo poziva provajderima, slanja poruka, izmene budžeta ili podešavanja.

## Šta je stvarno potvrđeno

- Svih **11 aktuelnih izvornih Edge funkcija** postavljeno je kao ACTIVE, verzija 12. Dva dodatna istorijska sluga, `uskoci-taxonomy-postsave-worker` v12 i `cf-inject-qz3qzv` v3, jesu vidljiva u hosted listi, ali su potvrđeni **410 stubovi**. Ne predstavljaju dodatne aktivne poslovne tokove.
- Koordinacioni agent je potvrdio uspešan native publication probe `77ad3272…`, zatim trajni forward `b4e5917c…` i readback stvarnog publisher tela `cc7ee2fe2ba623045fb2e5c93c6f50d5`. Stvarni Prepare → Accept → Publish → replay i odbijanje nepotpisanog draft-a prošli su; tekući CORE + CONFIG digesti očuvani su. To nije dokaz poziva Gemini-ju ili isporuke na telefon.
- LAB ima **0 redova budžeta i 0 rezervacija**. Sam Gemini ključ ne omogućava plaćeni poziv: rezervacija zahteva singleton koji nedostaje.
- `uskoci_edge_workers`, `uskoci_marketplace_tick` i istorijski `uskoci_taxonomy_postsave_tick_prod` imaju raspored `* * * * *`, ali su sva tri **active=false**. Zastavica u Edge okruženju sama ne pokreće raspored. Povučeni taxonomy posao ostaje ugašen.
- Stvarno prisustvo custom tajni, Auth/SMTP podešavanja i Expo kredencijala ostaje **neprovereno**. Dostupni konektor nema upravljanje Edge tajnama ili Auth podešavanjima; za taj deo potrebna je prijavljena dashboard sesija.

## Zajednički Supabase uslovi

Handleri koriste `SUPABASE_URL` i zajednički čitač ključeva. Prednost imaju JSON mape **`SUPABASE_PUBLISHABLE_KEYS.default`** i **`SUPABASE_SECRET_KEYS.default`**. Samo kada moderna mapa ne postoji, dozvoljeni su `SUPABASE_ANON_KEY` / `SUPABASE_SERVICE_ROLE_KEY`, i to ako `USKOCI_LEGACY_SUPABASE_KEYS_ENABLED` nije postavljen ili je tačno `true`. Neispravna prisutna moderna mapa zatvara pristup, bez tihog povratka na stari ključ.

`SUPABASE_*` su **rezervisana imena koja platforma sama postavlja**; ne unositi ih kao custom secrets. U ovom poslu ne treba rotirati ili ukidati ključeve. Moderni serverski ključ ide kroz `apikey`, ne kroz Bearer JWT. Izvor: `supabase/functions/_shared/supabaseKeys.mjs` i [zvanična dokumentacija](https://supabase.com/docs/guides/functions/secrets).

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

Read-only provera u **19:54:27–28 Beograd**: reserve RPC ima isti source MD5 na oba projekta, `f0717025d3d0ce880702d6a3b33ee92e`.

| Stavka | Rezultat |
| --- | --- |
| LAB budget / rezervacije | 0 / 0 |
| Postojeći DEV limit | 100.000.000 µUSD = 100 USD |
| Postojeće DEV zaduženje | 87.472.387 µUSD; tačno odgovara agregatu evidencije rezervacija |
| DEV evidencija | 3.551 red; 0 unsettled; 2.280 MEASURED i 293 CONSERVATIVE_ESTIMATE_UNMEASURED reda |
| Aritmetički ostatak | 12.527.613 µUSD = 12,527613 USD; interni prijem, ne račun provajdera |
| Važenje / sprovođenje | enabled=true; reservation_cap_enforced=true; do `2027-01-01T00:00:00Z`, odnosno 01:00 Beograd |

**Aktuelni kod nema test-account allowlist uslov.** `private.ai_account_eligible_v1` zahteva potvrđen, neanoniman, neobrisan i nebanovan Auth nalog povezan sa `app_accounts`, bez closure restrikcije. Reserve RPC ne referencira `ai_test_accounts_v5`; ne treba puniti tu istorijsku tabelu. Ostaju service role, tačan operation identity, globalni lock, važenje cenovnika i raspoloživ limit. LLM rezervacija je 250.000 µUSD, STT 200.000 µUSD. Nedostajući LAB singleton prekida rezervaciju pre odobrenja poziva.

**Predlog očuvanja, bez primene:** pripremiti izričito ugašen LAB carry-forward istog limita, zaduženja i važenja, uz datiran dokaz porekla i hash. Ne počinjati zaduženje od nule, ne brisati DEV istoriju, ne praviti izmišljene settled pozive i ne povećavati limit. Preneto zaduženje mora ostati razlikovano od buduće LAB potrošnje. Pre uključenja mora biti dokazano isključivo trošenje/prelazak: dve baze sa po 12,53 USD preostalog prostora nisu jedan zajednički limit. DEV ostaje read-only; ovaj audit ne može potajno gasiti njegovo trošenje niti tvrditi da je prelazak već izvršen. Na stvarnom preseku ponovo pročitati brojače; do tada paid admission ostaje ugašen. Google račun ostaje autoritet stvarne naplate.

## Push, glasovne poruke i Android

- `EXPO_PUSH_TRANSPORT_ENABLED=true` uključuje običan tick. **Single-target ima odvojen uslov:** `EXPO_PUSH_SINGLE_TARGET_ENABLED=true` može dozvoliti `single_target` / `single_target_receipt` i kada je običan tick ugašen.
- `EXPO_PUSH_MESSAGE_TARGET_ENABLED`, `EXPO_PUSH_APPLICATION_TARGET_ENABLED` i `EXPO_PUSH_OPPORTUNITY_TARGET_ENABLED` biraju precizno odredište dodira; bez njih ostaje opšti INBOX. Opportunity se šalje tako samo kroz single-target.
- `EXPO_ACCESS_TOKEN` je opcioni u source-u, ali obavezan ako postojeći Expo projekat koristi enhanced push security. **FCM V1 service-account kredencijal u Expo-u** poseban je uslov. Njegov privatni ključ ne pripada `google-services.json` fajlu ili APK-u. [Expo sigurnost](https://docs.expo.dev/push-notifications/sending-notifications/#additional-security), [FCM podešavanje](https://docs.expo.dev/push-notifications/fcm-credentials/).
- SQL `private.edge_worker_tick_v5` čita Vault imena **`uskoci_edge_base_url`** i **`uskoci_edge_worker_key`**. URL mora biti LAB; ključ mora biti postojeći serverski ključ ovog LAB-a. Nedostatak daje `NOT_CONFIGURED` / BASE_URL ili WORKER_KEY. Vrednosti nisu čitane; DEV ključ se ne kopira. Worker šalje ključ kroz `apikey`.
- `lab-phone-preview` čuva `rs.uskoci.preview`, autentični Firebase klijent i EAS projekat `1e6cc490-9851-4741-9226-128612122db6`; runtime je `uskoci-v2-lab-r1`, OTA ugašen. Očekivani template-debug SHA-256 je `fac61745dc0903786fb9ede62a962b399f7348f0bb6f899b8332667591033b9c`. Pre zamene uporediti stvarni APK sa instaliranim preview-om. Firebase restrikcije moraju odgovarati stvarnom paketu/potpisu; ne izmišljati novi Firebase identitet.
- Potrebni su fizički uređaj, inicijalizovan Firebase, OS dozvola, važeći Expo token i potvrđena registracija za LAB sesiju. Nedostajući projectId/provider vraća UNCONFIGURED. Običan preview bez push-proof profila namerno gasi Firebase enrollment.
- Glasovne poruke u Dogovoru koriste build flag `EXPO_PUBLIC_VOICE_MESSAGES=1`, mikrofon, `uskoci-media`, privatni Storage i SQL. **Ne koriste Gemini/speech ključ.** Diktiranje u AI razgovoru zaseban je plaćeni tok.

## Konkretni koraci posle dashboard prijave

1. Izabrati **LAB `fvyqqudqvizjrxaflhex`**, zatim [Edge Function Secrets](https://supabase.com/dashboard/project/fvyqqudqvizjrxaflhex/functions/secrets). Prvo potvrditi da paid/transport prekidači ostaju ugašeni dok nisu ispunjeni njihovi uslovi. Uneti postojeće odobrene `GEMINI_API_KEY` i `LOCATIONIQ_ACCESS_TOKEN`; `EXPO_ACCESS_TOKEN` samo prema postojećem Expo security podešavanju. Evidentirati samo imena/prisustvo. Save odmah deluje, bez redeploy-a.
2. Potvrditi tačne nesenzitivne runtime vrednosti iz tabele. Ne koristiti nepodržani token `LAB`, ne uključivati production admission i ne menjati platformom postavljene Supabase ključeve. Promena Edge tajni zahteva Owner/Administrator pristup.
3. **Authentication → URL Configuration:** proveriti postojeći vlasnikov Site URL i dodati tačno **`uskociapp://auth?form=login`** i **`uskociapp://oporavak`**. Pregledani source kao web fallback koristi `https://uskoci.rs`; stari DEV-only skript se ne izvršava na LAB-u. [Zvanični redirect ugovor](https://supabase.com/docs/guides/auth/redirect-urls).
4. **Authentication → Sign In / Providers:** proveriti Email/password i nameravani signup status. U **Custom SMTP** i **Email Templates** podesiti postojeći odobreni pošiljalac/provajder i šablone za potvrdu/oporavak. Ne gasiti potvrdu email-a da bi se prikrio nepodešen pošiljalac. SMS traži sopstvenog provajdera samo ako se uključuje telefonska prijava. [Mapa Auth podešavanja](https://supabase.com/docs/guides/auth/general-configuration).
5. **Google/Apple prijava nije implementirana u aktuelnom klijentu.** `authAvailabilityClientService.ts` izlaže implementirani email/password/SMS; nema OAuth ili native Google/Apple poziva. Samo uključivanje Google provajdera u Supabase-u ne dodaje funkcionalan tok. Ne izmišljati OAuth client ID ili kredencijale; postojeći APK koristi implementiranu email/password prijavu.
6. U postojećem **Expo projektu → Project settings → Credentials → Android → `rs.uskoci.preview`** proveriti/ponovo koristiti FCM V1 kredencijal. Firebase restrikcije proveriti prema stvarnom APK potpisu. Sačuvati postojeći EAS projekat i izvorni native klijent.
7. U LAB **Vault** interfejsu uneti dva postojeća worker podešavanja iz LAB kredencijala. Tek posle kvalifikovanog transporta/SQL prijema i registracije uređaja uključuje se pregledani marketplace/edge-worker raspored. Istorijski taxonomy Cron ostaje ugašen; ne stvarati dodatni paralelni scheduler.
8. Posle konfiguracije i kvalifikovanog budžetskog prelaska izvršiti posebno odobren ograničen korisnički tok. Upisana tajna, ACTIVE funkcija, SQL probe ili napravljen APK nisu sami dokaz isporučenog email-a, model odgovora, push prijema ili instalacije.

Nijedan nedostajući pravni/export/erasure binding nije izmišljen da bi rezultat izgledao spreman.
