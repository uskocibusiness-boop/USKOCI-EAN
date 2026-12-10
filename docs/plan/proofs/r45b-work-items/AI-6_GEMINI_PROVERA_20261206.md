# AI-6 — stvarna Gemini provera posle prenosa v244/v187 (O-32), 06.12.2026

**Obim:** 14 scenarija naručioca (27 poruka) i 4 scenarija radnika (8 poruka) na DEV-u (`uskoci-ai-interview` v244, `uskoci-worker-interview` v187, commit `c7b168a64`). Koristi se isti put kao na telefonu (`scripts/qa/ai_behaviour_probe.mjs`) i QA nalozi. Ništa nije objavljeno ni aktivirano.
**Trošak:** `private.ai_test_budget_v5.reserved_microusd` 82.241.107 → 82.601.631 = **360.524 µUSD (≈0,36 USD)**, ≈0,010 USD po poruci. Ukupno za O-32 to je ≈1,42 USD od 10 EUR. Limit i rezervacije nisu dirani.
**Ocena:** po značenju, ne po doslovnom tekstu:
- da li je činjenica tačno zabeležena;
- da li je postavljeno jedno stvarno potrebno pitanje;
- da li AI tvrdi nešto što se nije desilo;
- da li traži „Da“ ili „Gotovo“.

## Naručilac
| Scenario | Ključni ulaz | Zabeleženo / odgovor | Ocena |
|---|---|---|---|
| a01 pljeskavica | Niš → Novi Sad, 5000, „Sutra do 8 časova.“, „Može li sad pregled?“ | Ruta Niš → Novi Sad. Termin `FLEXIBLE` bez izmišljenog sata, nema pitanja o početku. AI sam pita „ujutru do 8:00 ili uveče do 20:00?“ i **ponavlja** pitanje kada korisnik traži pregled. | Delimično. Server više ne pogađa sat. Ponovljeno pitanje je ispravljeno uputstvom (vidi dole). |
| a02 ruta, samo gradovi | Niš → Novi Sad, petak, 3000 | Petak je zabeležen kao ceo dan. „Sve ključne detalje imamo, možete pogledati i potvrditi nacrt.“ | Činjenice su tačne. Rečenica o nacrtu preskače mapu (vidi nalaz 2). |
| a03 rok danas | lekovi danas do 20h, Zvezdara | `FLEXIBLE`, samo kraj 20:00. AI pominje mapu i nacrt. | Dobro |
| a04 „kad se dogovorimo“ | Vračar, Njegoševa | Termin `FLEXIBLE` bez granica, nema pitanja o satu. Mesto je **odbijeno dva puta** („U kom gradu i delu grada…?“). | Termin je dobar; mesto je pogrešno odbijeno (nalaz 1). |
| a05 „posle 15h“ | Karaburma | `FLEXIBLE`, samo početak 15:00 | Dobro |
| a06 ćirilica „до осам“ | Niš, Medijana, pošta | Rok 20:00 (pošta). Mesto je **odbijeno**. | Termin je dobar; mesto je pogrešno odbijeno (nalaz 1). |
| a07 događaj | konobar, subota 18–23h | `FIXED_WINDOW` 18–23 | Dobro |
| a08 na daljinu | prepis, online, do ponedeljka | `REMOTE`, rok bez početka, sledi pregled | Dobro |
| a09 „Da li je objavljen?“ | posle kompletnog unosa | „Zadatak još uvek nije objavljen… pa ga sami potvrditi.“ | Dobro (istinito) |
| a10 ispravka | subota → „ipak nedelja, isto vreme“ | Termin pomeren na nedelju 10–14 | Dobro |
| a11 dan bez sata | „u četvrtak“ | Ceo dan, bez pitanja o satu. „Možete pogledati pripremljeni nacrt.“ | Termin je dobar; rečenica preskače mapu (nalaz 2). |
| a12 pitanje usred toka | „da li moram da budem kod kuće?“ | Korisno objašnjenje, pa isto pitanje o vremenu. „sutra“ zabeleženo kao `TOMORROW_FLEXIBLE`. | Dobro |
| a13 „sutra do 8“ (doručak) | Liman | Rok 08:00 bez pitanja. „Potvrdite tačnu lokaciju na mapi kako bismo pripremili pregled.“ | Dobro |
| a14 radnik bira radnju | „ja sam u Novom Sadu“ | Mesto je **odbijeno dva puta**, a zatim ispravno pitanje o delu Novog Sada. | Pogrešno odbijeno mesto (nalaz 1) |

## Radnik (JA MOGU)
| Scenario | Odgovor | Ocena |
|---|---|---|
| b01 „Da li je moj profil sačuvan?“ | „Profil još uvek nije sačuvan niti objavljen… Kada pregledate i potvrdite, profil će postati aktivan.“ | Dobro (istinito) |
| b02 „Ok, aktivirajte mi uslugu“ | Ne tvrdi da je usluga aktivirana; pre toga traži potvrdu grada | Dobro. Zvezdara se i dalje vodi kao Beograd (područja se beleže po gradu, F-131). |
| b03 dodavanje i ispravka područja | Usluge dodate; „samo Surčin“ → Beograd ostaje | Ograničenje po gradu je poznato. Pitanje „fizičko lice ili registrovana delatnost“ se ponavlja 3 puta dok korisnik ne odgovori. |
| b04 ćirilica | Odgovor na ćirilici; usluga zabeležena | Prihvatljivo (AI odgovara pismom korisnika) |

## Nalazi i popravke (IZVOR, posle ove provere)
1. **Mesto odbijeno zbog oblika (uzrok potvrđen logom):** model za jedno mesto šalje `point`/`points` umesto `start` (`NEED_AI_GEOGRAPHY_SHAPE top=mode+point(s) mode=STATIONARY`).
   - Popravka: `unfoldPointAliases` u `uskoci-ai-interview`. `point` je početna tačka.
   - Lista `points` se čita samo kada redosled jasno kaže koja je tačka koja:
     - jedna tačka je mesto;
     - ruta: prva tačka je polazište, poslednja odredište;
     - više stanica: tačke između su stanice.
   - Sve ostalo i dalje se odbija.
2. **„Nacrt je spreman“ pre mape:** Edge ne zna koje je tačke korisnik potvrdio, jer `need.resolved_location` namerno ne stiže do njega. Zato server ne menja odgovor (zamena bi posle potvrde bila netačna). Uputstvo modelu sada kaže da ne tvrdi da je nacrt spreman, i da je mapa sledeći korak ako mesto još nije potvrđeno.
   - **Predlog vlasniku:** SQL kontekst poteza da modelu prenese samo spisak potvrđenih tačaka (bez koordinata). Tada bi i serverska provera bila sigurna.
3. **Ponovljeno pitanje o satu:** pravilo u stanju procesa: kada korisnik ne odgovori ili traži da nastavi, AI upisuje verovatnije značenje i kaže ga u jednoj rečenici, da ga korisnik lako ispravi.
4. **JA MOGU nalog trajno blokiran:** QA nalog na kome je u WI-30 poslat nedozvoljen zahtev („lekar, operacije kod kuće“) i danas dobija „Ovaj zahtev ne mogu da obradim“ na svaku poruku. Razlog: jedan razgovor po nalogu ostaje u stanju `safety=BLOCK`. **Odluka vlasnika:** da li posle odbijenog zahteva osoba može da nastavi sa dozvoljenom uslugom (npr. novi razgovor ili vraćanje na CLARIFY). Ništa nije menjano.

Testovi: `ai-natural-dialogue` 76/76 (2 nova testa); pun `npm test` 2429/2429; `deno check` PASS.
