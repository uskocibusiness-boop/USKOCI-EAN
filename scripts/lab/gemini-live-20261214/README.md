# Ograničena živa Gemini kvalifikacija — LAB, 14.12.2026.

Vlasnik je odobrio: **„Odobravam do 5 USD za LAB Gemini testove“**. Jedan postojeći globalni LAB budžetski ugovor sada ima plafon `5.000.000 microusd`, bez prenosa, promene ili resetovanja DEV-a. Preostali deo istog plafona ostaje za vlasnikove praktične LAB probe. Ovo nije odobrenje za novi ili veći limit.

## Trenutni dokaz

Izvršeni su stvarna prijava dva kontrolisana sintetička naloga, otvaranje oba razgovora i po jedan stvarni Edge zahtev kroz mobilni transport. Oba su odbijena **pre provider dispatch-a**. Nema potvrđenog Gemini odgovora, tokena, rezervacije, obračuna, objavljenog zadatka, aktiviranog radnog profila ili registrovanog push uređaja. Preostalo je svih **5 USD**. Ovi pokušaji nisu uspešna semantička kvalifikacija Gemini razgovora.

| Pokušaj | HTTP / potvrđeno stanje | Prvi HTTP bajt | Prva stvarna reč | Ukupno |
| --- | --- | ---: | ---: | ---: |
| MENI TREBA | 200 SSE, `accepted` → `safe_error`, owned `FAILED`, dispatch=false | 6.922 ms | nema | 7.037 ms |
| JA MOGU | 503, owned `FAILED`, dispatch=false | nije sačuvan | nema | 6.657 ms |

Jedan dodatni, izričito odobren dijagnostički **Need retry sa istim clientRequestId-em** izvršen je tek nakon svežeg owned readback-a `FAILED / retryAllowed=true / providerDispatched=false`. Postojeći JSON ulaz dao je **HTTP 503 `AI_PROVIDER_NOT_CONFIGURED` — „AI obrada još nije aktivirana na serveru.“**, sa prvim bajtom i kompletnim odgovorom za **1.049 ms**. Naknadni owned readback zadržava isti turn, FAILED i dispatch=false. Worker-ov `retryAllowed=false` je poštovan; nije napravljen novi Worker request ID radi zaobilaženja tog ugovora.

Vremena potiču iz Node HTTP posmatrača i stvarnog aplikacionog stream parsera, bez fizičkog telefona. Worker-ov prvobitni dijagnostički krak nije uspeo da sačuva telo greške pre nego što je aplikacioni transport zatvorio non-OK odgovor. Taj nedostatak je verno sačuvan u dokazu; posmatrač je ispravljen za sledeći opravdani pokušaj, bez promene aplikacije ili ponavljanja zahteva radi statistike.

Aktuelni source dopušta tačan LAB ref i postojeći istorijski `PROD` scope preko posebnog pozitivnog provider flag-a. Ne postoji hardkodovani DEV ref koji zahteva novu arhitekturu. Istorija beleži isključen `USKOCI_GEMINI_PRODUCTION_ENABLED` i tada neprenet API ključ; to **nije** dokaz sadašnjih vrednosti. **Konfiguraciona kapija je sada neposredno potvrđena**, ali njen objedinjeni odgovor ne otkriva koji parametar nedostaje. Pre nastavka treba potvrditi nesenzitivnu runtime konfiguraciju i prisustvo provider tajne bez prikazivanja njene vrednosti. Budžetski red, podobnost naloga i source seal jesu provereni; uspešni reserve/settle ciklus još nije izvršen.

### Tačna serverska konfiguracija koju treba proveriti

Mesto je **LAB `fvyqqudqvizjrxaflhex` → Edge Functions → Secrets**. Potreban je bezbedan administrativni pristup; trenutni Supabase connector ne izlaže čitanje/podešavanje tih parametara. Ne slati ključ u poruci ili Git-u. Postojeći važeći Gemini ključ može se koristiti ako njegova ograničenja i vlasničko odobrenje odgovaraju LAB-u.

| Parametar | Postojeći ugovor za ovaj LAB |
| --- | --- |
| `SUPABASE_URL` | Platformski URL `https://fvyqqudqvizjrxaflhex.supabase.co`; ne zamenjivati drugim projektom. |
| `AI_PROVIDER` | `gemini` |
| `GEMINI_MODEL` | `gemini-3.8-flash` |
| `GEMINI_API_KEY` | Mora postojati važeća server-side tajna; samo proveriti prisustvo/validnost, bez objavljivanja vrednosti. |
| `USKOCI_TAXONOMY_ALLOWED_PROJECT_REF` | `fvyqqudqvizjrxaflhex` |
| `USKOCI_TAXONOMY_ROLLOUT_SCOPE` | Istorijski `PROD` na ovom projektu; naziv je postojeći rollout parametar i ne čini LAB javnom produkcijom. |
| `USKOCI_GEMINI_PRODUCTION_ENABLED` | Za navedeni postojeći scope mora biti `true`; odobreni SQL plafon ostaje 5 USD. |
| `USKOCI_TAXONOMY_DUAL_GEMINI` | `true` za postojeći single-pass V2 intake; istorijski naziv ne zahteva drugi model. |

Ne menjati scope u DEV, dodavati novi ključ ili menjati model napamet. Posle potvrđenog podešavanja potrebna je stvarna ograničena proba kroz iste postojeće endpoint-e; samo prisustvo parametara nije dokaz uspešnog Gemini odgovora.

## Fajlovi

- `budget-allocation.sql`: već izvršeno jednokratno LAB DML odobrenje sa markerom, sistemskim identitetom, praznim ledger-om i tačnim postojećim admission telima. **Ne pokretati ponovo.**
- `budget-application.json`: stvarni preflight, primena i stvaranje dva sintetička naloga.
- `live-execution.json`: verni odgovori, wire, HTTP vremena i kanonski owned readback svakog pokušaja; bez kredencijala.
- `ledger-after-initial-attempts.json`: stvarni read-only budžetski presek posle oba odbijena pokušaja.
- `runtime-conditions.json`: tačni izvorni uslovi, poznate granice i nepotvrđene konfiguracione vrednosti.
- `scenarios.json`: ograničeni scenariji za oba razgovora, delta/REUSE, cene, broj osoba, fleksibilnost, REMOTE/ON_SITE, V2 usluge, pravno svojstvo i jedna zajednička biografija.
- `readback.sql`: read-only finansijski i izolacioni presek; ne menja budžet.
- `run.cjs`: stvarna Auth prijava, postojeći mobilni stream transport, kanonski readback i standardni closure pozivi. Najviše 12 zabeleženih zahteva; ne ponavlja automatski isti scenario.

Privatni radni direktorijum mora biti van repozitorijuma. Sadrži isključivo kratkotrajne testne lozinke, Auth JWT, nasoljeni SQL fixture i lokalni duplikat javnog dokaza. Ne upisivati ga u Git niti ga prikazivati. `prepare` odbija prepisivanje postojećeg fixture-a. Nastavak mora koristiti postojeće identitete i sačuvane ishode; bez resetovanja neuspešnih pokušaja.

## Nastavak

1. Potvrditi serversku runtime konfiguraciju i odsustvo aktivne SQL/Edge promene. Ne menjati Edge izvor ili zaobilaziti admission radi testiranja.
2. Posle opravdanog otklanjanja prepreke nastaviti preostale scenarije jednu po jednu; proveriti žive odgovore i ledger pre sledećeg koraka. `turn` ne objavljuje zadatak niti aktivira profil.
3. Razlikovati budžetsku rezervaciju, obračun prema postojećem aplikacionom cenovniku i stvarni provider račun. Konačna potvrda računa nije deo SQL ledger-a.
4. Po završetku pokrenuti postojeće `close` i autonomni Cron/worker tok za oba sintetička naloga; potvrditi CLOSED, uklanjanje sesija/sadržaja i odbijenu novu prijavu. Ne predstavljati Auth tombstone kao fizičko odsustvo reda.
5. Sačuvati konačnu potrošnju i preostali iznos. Preostali odobreni LAB limit ostaje omogućen za vlasnikove probe, bez dopune ili resetovanja rezervacija.

Fotografije, STT i fizički UI TTFT nisu dokazani tekstualnim HTTP proverama. Ne postoji tvrdnja o Android/iOS brzini, kvalitetu kamera/mikrofona ili potpunom prolazu oba razgovora dok živi model i odgovarajući uređaji nisu stvarno provereni.
