# Ograničena živa Gemini kvalifikacija — LAB, 14.12.2026.

Vlasnik je odobrio: **„Odobravam do 5 USD za LAB Gemini testove“**. Jedan postojeći globalni LAB budžetski ugovor sada ima plafon `5.000.000 microusd`, bez prenosa, promene ili resetovanja DEV-a. Preostali deo istog plafona ostaje za vlasnikove praktične LAB probe. Ovo nije odobrenje za novi ili veći limit.

## Noviji zajednički LAB presek — 19:32:33 UTC

[ledger-current-20261214.json](ledger-current-20261214.json) čuva nezavisno read-only stanje nakon kasnijih testova drugog razvojnog toka: **8 provider usage zapisa, 0,246376 USD obračunato, dve otvorene rezervacije ukupno 0,500000 USD i 4,253624 USD slobodno** u istom odobrenom plafonu 5 USD. `budgetMatchesLedger=true`. Model je `gemini-3.8-flash`, 312.392 ulazna i 3.221 izlazni token. Ovo nije Google račun, dokaz cache storage troška, semantičkog kvaliteta ili UI brzine. Otvorene rezervacije nisu menjane.

Prvobitna greška konfiguracije i nulta potrošnja ispod važe za završeni prvi ciklus do17:35 UTC, ne za noviji ceo LAB. Budžet se ne dopunjava/resetuje i ne odobrava ponovo. Pre naredne plaćene ili telefonske probe pročitati isti aktuelni ledger.

## Završen prvi ciklus — do17:35 UTC

Izvršeni su stvarna prijava dva kontrolisana sintetička naloga, otvaranje oba razgovora i po jedan stvarni Edge zahtev kroz mobilni transport. Oba su odbijena **pre provider dispatch-a**. Nema potvrđenog Gemini odgovora, tokena, rezervacije, obračuna, objavljenog zadatka, aktiviranog radnog profila ili registrovanog push uređaja. Preostalo je svih **5 USD**. Ovi pokušaji nisu uspešna semantička kvalifikacija Gemini razgovora.

**Završno čišćenje je potvrđeno:** postojeći Cron/worker je bez servisnog ubrzavanja zatvorio Worker nalog u 17:34:03 UTC, Need nalog u 17:35:03 UTC. Oba imaju CLOSED, 99/99 verifikovanih koraka, nula Auth sesija i odbijenu stvarnu ponovnu password prijavu. Auth tombstone redovi ostaju sa praznim password-om, metapodacima i identity payload-om. AI poruke su uklonjene; zadržani Worker candidate sadrži samo `{"erasedBy":"AF-D22"}`, provider declarations su prazne, prepared input je null. Retenirani identifikatori razgovora i turnova nisu predstavljeni kao fizički obrisani redovi. Ephemeral lozinke, JWT i privatni fixture uklonjeni su iz lokalnog radnog prostora posle provere zatvaranja.

| Pokušaj | HTTP / potvrđeno stanje | Prvi HTTP bajt | Prva stvarna reč | Ukupno |
| --- | --- | ---: | ---: | ---: |
| MENI TREBA | 200 SSE, `accepted` → `safe_error`, owned `FAILED`, dispatch=false | 6.922 ms | nema | 7.037 ms |
| JA MOGU | 503, owned `FAILED`, dispatch=false | nije sačuvan | nema | 6.657 ms |

Jedan dodatni, izričito odobren dijagnostički **Need retry sa istim clientRequestId-em** izvršen je tek nakon svežeg owned readback-a `FAILED / retryAllowed=true / providerDispatched=false`. Postojeći JSON ulaz dao je **HTTP 503 `AI_PROVIDER_NOT_CONFIGURED` — „AI obrada još nije aktivirana na serveru.“**, sa prvim bajtom i kompletnim odgovorom za **1.049 ms**. Naknadni owned readback zadržava isti turn, FAILED i dispatch=false. Worker-ov `retryAllowed=false` je poštovan; nije napravljen novi Worker request ID radi zaobilaženja tog ugovora.

Vremena potiču iz Node HTTP posmatrača i stvarnog aplikacionog stream parsera, bez fizičkog telefona. Worker-ov prvobitni dijagnostički krak nije uspeo da sačuva telo greške pre nego što je aplikacioni transport zatvorio non-OK odgovor. Taj nedostatak je verno sačuvan u dokazu; posmatrač je ispravljen za sledeći opravdani pokušaj, bez promene aplikacije ili ponavljanja zahteva radi statistike.

Aktuelni source dopušta tačan LAB ref i postojeći istorijski `PROD` scope preko posebnog pozitivnog provider flag-a. Ne postoji hardkodovani DEV ref koji zahteva novu arhitekturu. Istorija beleži isključen `USKOCI_GEMINI_PRODUCTION_ENABLED` i tada neprenet API ključ; to **nije** dokaz sadašnjih vrednosti. **Konfiguraciona kapija je u tom prvom ciklusu neposredno potvrđena**, ali njen objedinjeni odgovor ne otkriva koji parametar nedostaje. Pre nastavka treba potvrditi nesenzitivnu runtime konfiguraciju i prisustvo provider tajne bez prikazivanja njene vrednosti. Budžetski red, podobnost naloga i source seal jesu provereni; uspešni reserve/settle ciklus još nije izvršen.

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
- `ledger-current-20261214.json`: noviji agregatni read-only presek19:32:33 UTC, sa kasnijim provider usage-om i ukupnim zajedničkim ostatkom.
- `ledger-final.json`: istorijski konačan presek prvog ciklusa posle dijagnostičkog retry-a i čišćenja: potrošeno/rezervisano 0 USD, preostalo 5 USD, enabled=true, bez tuđih rezervacija.
- `closure-readback.sql` i `closure-final.json`: tačan read-only dokaz oba CLOSED ishoda, Cron vremenske linije, 99/99 koraka, Auth i AI redakcije.
- `runtime-conditions.json`: tačni izvorni uslovi, poznate granice i nepotvrđene konfiguracione vrednosti.
- `scenarios.json`: ograničeni scenariji za oba razgovora, delta/REUSE, cene, broj osoba, fleksibilnost, REMOTE/ON_SITE, V2 usluge, pravno svojstvo i jedna zajednička biografija.
- `readback.sql`: read-only finansijski i izolacioni presek; ne menja budžet.
- `run.cjs`: stvarna Auth prijava, postojeći mobilni stream transport, kanonski readback i standardni closure pozivi. Najviše 12 zabeleženih zahteva; ne ponavlja automatski isti scenario.

Privatni radni direktorijum mora biti van repozitorijuma. Tokom probe sadrži isključivo kratkotrajne testne lozinke, Auth JWT, nasoljeni SQL fixture i lokalni duplikat javnog dokaza. Ne upisivati ga u Git niti ga prikazivati. `prepare` odbija prepisivanje postojećeg fixture-a. Ovaj ciklus i oba identiteta su sada završeni; za sledeću autorizovanu kvalifikaciju treba izdvojiti nove kontrolisane sintetičke identitete i sačuvati ovaj dokaz neizmenjen. Ne vraćati zatvorene naloge niti resetovati neuspešne pokušaje ili globalni budžet.

## Nastavak

1. Potvrditi serversku runtime konfiguraciju i odsustvo aktivne SQL/Edge promene. Ne menjati Edge izvor ili zaobilaziti admission radi testiranja.
2. Posle opravdanog otklanjanja prepreke izvršiti scenarije jednu po jednu na novim kontrolisanim testnim nalozima; proveriti žive odgovore i postojeći isti ledger pre sledećeg koraka. `turn` ne objavljuje zadatak niti aktivira profil. Ovaj sačuvani ciklus ostaje neuspešna semantička kvalifikacija sa potvrđenom infrastrukturnom preprekom.
3. Razlikovati budžetsku rezervaciju, obračun prema postojećem aplikacionom cenovniku i stvarni provider račun. Konačna potvrda računa nije deo SQL ledger-a.
4. Po završetku pokrenuti postojeće `close` i autonomni Cron/worker tok za oba sintetička naloga; potvrditi CLOSED, uklanjanje sesija/sadržaja i odbijenu novu prijavu. Ne predstavljati Auth tombstone kao fizičko odsustvo reda.
5. Sačuvati konačnu potrošnju i preostali iznos. Preostali odobreni LAB limit ostaje omogućen za vlasnikove probe, bez dopune ili resetovanja rezervacija.

Fotografije, STT i fizički UI TTFT nisu dokazani tekstualnim HTTP proverama. Ne postoji tvrdnja o Android/iOS brzini, kvalitetu kamera/mikrofona ili potpunom prolazu oba razgovora dok živi model i odgovarajući uređaji nisu stvarno provereni.
