# LAB APK: konkretne konfiguracione i pristupne granice

Pregled: 13.12.2026. Izvorni Git HEAD tokom pregleda: `23e9628ca8c73d41f9f428bc92e5d3226bcfa2e6`, sa tekućim nekomitovanim radom drugih agenata. Samo čitanje; nijedan hosted upis, OAuth pokušaj, slanje emaila, plaćeni Gemini poziv ili tajna nisu korišćeni.

## Glavni nalaz

Novi LAB APK može da se izgradi postojećim GitHub Actions putem. Za taj interni Android APK nije utvrđen nedostatak EAS naloga, novog budžeta ili dodatnog signing pristupa. Preostali problemi su stvarna LAB konfiguracija pojedinih funkcija, pravilno povezivanje novih SQL/Edge/klijentskih verzija i konačna provera na telefonu. Stari APK612 koristi stariji Home ugovor; nije odgovarajući artefakt za sadašnji LAB.

`.github/workflows/uskoci-qa-apk.yml` dopušta `workflow_dispatch` sa `target=lab-phone-preview` na postojećoj grani `work/codex-integral-resume-20261212`. Za običan push namerno ne pravi APK. Izvorni selektor `scripts/android-test-candidate.cjs`, `app.config.js`, `scripts/build-contract.cjs` i `eas.json` vezuju taj cilj za LAB, `rs.uskoci.preview`, ugrađeni JavaScript i isključen OTA. Workflow proverava stvarni APK, potpis, ABI, target SDK, ugrađeni bundle i javni Firebase klijent. Ne koristi plaćeni EAS build servis. Ovo je provera izvora, ne tvrdnja da je u ovom podzadatku proizveden APK ili potvrđen slobodan GitHub Actions kapacitet.

## Najmanji skup stvarnih ulaza i nedostajućih potvrda

| Tok | Šta je stvarno utvrđeno | Šta tačno još treba |
|---|---|---|
| Izgradnja internog LAB APK-a | Postojeći GitHub workflow i javni LAB build profil već imaju odgovarajući put. | Povezan i pregledan checkpoint koji root integriše, pokretanje postojećeg workflow-a i njegov uspešan stvarni izlaz. Nije potreban novi vlasnički proizvodni zahtev. |
| Live Gemini i STT | LAB 19:31:40 UTC ima 0 budget redova i 0 aktivno primljenih AI test naloga. Aktuelni globalni rezervacioni guard time ne može odobriti poziv. | Već pripremljena konkretna raspodela postojećeg limita zahteva izričit uski izuzetak od sadašnje zabrane DEV upisa: prvo zatvoriti nove DEV rezervacije i smanjiti DEV ceiling na već rezervisani iznos, pa tek posle potvrđenog readback-a preneti preostalih 12.202784 USD u LAB. Zbir ostaje 100 USD; to je aplikacioni limit, ne Google faktura. Zatim primiti odobrene LAB test naloge i proveriti efektivnu provider konfiguraciju. Bez izuzetka ne upisivati DEV niti dvostruko aktivirati isti ostatak u LAB-u. |
| Google prijava | Javna LAB Auth podešavanja 19:30:57 UTC vraćaju `external.google=false`. Postojeći klijent ispravno poštuje tu vrednost. | Operativni pristup stvarnoj LAB Auth konfiguraciji i odgovarajućem Google OAuth projektu, radi podešavanja postojećeg browser/PKCE toka i proverene redirect liste. Tek posle toga stvarni login/registracija/return dokaz. Nije dokazano da Google klijentski ID ili tajna ne postoje; njihov efektivni sadržaj nije čitan. |
| Email registracija, potvrda i oporavak | Email=true, signup dozvoljen, mailer autoconfirm=false. Public endpoint ne dokazuje SMTP isporuku niti dozvoljene redirect adrese. | Readback relevantne hosted konfiguracije i kontrolisana isporuka do odobrenih test sandučića, zatim stvarni povratak u APK. Nema osnova da se bez tog dokaza tvrdi da SMTP ne postoji ili ne radi. |
| Push na telefonu | LAB ima 0 `push_runtime_readiness` redova, a `uskoci_edge_workers` Cron je neaktivan. Javni Firebase Android klijent postoji u izvoru. | Readback efektivnih transport flagova i serverske FCM/Expo veze, zatim dozvoljena aktivacija već postojećeg runtime-a i stvarni prijem na telefonu. Javni Firebase JSON nije dokaz serverskog FCM pristupa; odsustvo tajne nije utvrđeno. Ne uvoditi novi plaćeni servis. |
| Novi izvoz, zatvaranje i povezani mediji | U svežem read-only LAB rezultatu sva četiri pravna binding-a su NULL, a `retention_ai_source_ready=false`. Root SQL006 preflight 19:33:50 UTC nezavisno potvrđuje isto. | Završiti povezani pregledani SQL006 → WI70 → retention izvor, tačan R53 metadata/binding i odgovarajući Edge deploy/readback. R53 ZIP je dostavljen i odluke postoje; ne tražiti ponovo isti pravni tekst ili isto vlasničko odobrenje. Ovo je nezavršeno izvršenje, ne automatski novi zahtev za pristup ili budžet. |
| Grupni photo/voice prilozi | `EXPO_PUBLIC_GROUP_MEDIA=1` je trenutno odbijen build ugovorom kao `USKOCI_GROUP_MEDIA_NOT_QUALIFIED`. Disabled put ne učitava native picker/player. | Završiti odgovarajuću hosted Auth→Storage→Edge→R10 i uređajsku kvalifikaciju, pa usaglasiti postojeću build granicu. Samo dodavanje env promenljive ne može ispravno otvoriti funkciju i nije stvarni nedostajući vlasnički ulaz. Privatni glas ostaje zaseban aktivan Android tok; njegov ranije trajno uključen prekidač već je povučen. |
| Više naloga i uređaj | Lokalni/native dokazi nisu dokaz spoljnog providera ili vlasnikovog telefona. | Odobreni LAB test nalozi sa kontrolisanim sandučićima i fizički Android uređaj za relevantne scenarije; za grupu su potrebni zasebni učesnici. Lozinke/tokene ne unositi u dokazne datoteke niti tražiti njihovo javno ispisivanje. Dostupnost tih pristupa nije utvrđena ovim čitanjem. |

## Google dugme: nema potvrđenog izvornog kvara

`src/data/authAvailabilityClientService.ts` postavlja Google dostupnost samo kada je platforma native i `external.google === true`. `src/app/auth.tsx` prosleđuje `onGoogle` samo kada je `methods.google` istinito, a sama akcija ponovo zahteva svežu `availability.current()?.google`. Početni fallback `src/ui/auth/authMethods.ts` ne uključuje Google. Za trenutno potvrđeni LAB odgovor Google ulaz zato nije omogućen. Nije napravljena izmena koja bi samovoljno sakrila funkciju.

Postojeći mounted testovi pokrivaju native povratak i vlasništvo PKCE pokušaja, ali nisu stvarni Google provider dokaz. Potencijalno ponašanje poslednjeg poznatog prikaza tokom foreground osvežavanja nije u ovom pregledu reprodukovano kao korisnički kvar; ne navodi se kao potvrđen bug.

## Dostupnost zvaničnog konfiguracionog API-ja

Registar dostupnih Supabase MCP metoda nema Auth-config ili secrets metode. Zvanični Supabase Management API dokumentuje:

- GET `/v1/projects/{ref}/config/auth`: https://supabase.com/docs/reference/api/v1-get-auth-service-config
- GET `/v1/projects/{ref}/secrets`: https://supabase.com/docs/reference/api/v1-list-all-secrets
- MCP obuhvat: https://supabase.com/docs/guides/ai-tools/mcp

Ove zvanične stranice proverene su kroz Supabase `search_docs`. Nije korišćen neposredni Management API, pretraživane lokalne pristupne vrednosti ili zaobilažen konektor. Sledeći konfiguracioni korak traži legitimni operativni pristup Dashboard-u/Management API-ju, uz čitanje samo potrebnih nesenzitivnih podešavanja i bez ispisivanja vrednosti tajni.

## Dokazi i granica tvrdnje

- `apk-auth-public-settings.json`: svež HTTP 200 odgovor sa samo dozvoljenim konfiguracionim poljima, bez API ključa.
- `apk-runtime-readiness.json`: sveži agregatni LAB rezultat, bez ličnih podataka.
- `scripts/lab/ai-budget-allocation-20261213/proposal.json`: već postojeći tačan neizvršen predlog raspodele postojećeg limita; u ovom pregledu nije menjan.
- Read-only pregledani izvori: `eas.json`, `app.config.js`, `scripts/check-eas-preview.cjs`, `scripts/build-contract.cjs`, `scripts/android-test-candidate.cjs`, `.github/workflows/uskoci-qa-apk.yml`, `.github/workflows/dev-ai-benchmark-preflight.yml`, Auth availability/PKCE/route i group-media entry/service.

Nijedan metadata rezultat u ovom dokumentu nije DEVICE_PASS, potvrda kvalitetnog AI razgovora, funkcionalnog push-a, isporuke emaila ili spremnosti za javni PROD. Nije pokrenut novi opšti audit, ponovljen zatvoren nalaz ili tražen novi budžet.
