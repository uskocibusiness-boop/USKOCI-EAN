# WI-30 — plaćena provera ponašanja AI-ja na DEV-u (O-32), 06.12.2026

**Obim:** 22 scenarija naručioca (77 poruka) + 10 scenarija radnika (31 poruka), kroz isti put kao telefon (`aiNeedTurnStream`, vlasnički RPC-ovi), dva posebna QA naloga na DEV-u. Ništa nije objavljeno ni aktivirano. Granica servera 6 poruka/min po nalogu je poštovana (skripta čeka 11 s). Alat: `scripts/qa/ai_behaviour_probe.mjs` (podaci za prijavu samo iz okruženja).
**Trošak:** 1.061.481 µUSD (≈1,06 USD) prema `private.ai_test_budget_v5` (pre/posle); ≈0,009 USD po poruci. Granica O-32 (10 EUR) daleko od dosega; limit i rezervacije nisu dirani.

## Šta radi dobro
- Jasan unos u jednoj poruci (n02 selidba A→B, dve osobe, 1500/h po osobi, subota 9–14) — sve činjenice tačno, A→B čuva obe tačke, kućni broj ne ide u javni tekst.
- Vreme: „sutra posle 5“ → 17:00; „do petka“ → rok; „15. decembar“ → ceo dan; „krajem meseca uveče“ → fleksibilno 20.–31.; „subota pre podne“ → 8–12; „od 19 do 23h“ tačno. Ne traži početak i kraj kada nisu potrebni (fleksibilni termini prihvaćeni).
- Ispravke („ipak petak“, „ipak 1200“) prihvata i čuva; pitanje „Šta ste razumeli?“ odgovara tačnim sažetkom.
- Ćirilica, bez dijakritika i greške u kucanju („trbea“, „zarkovo“) — razume.
- Nerazumljiv unos („asdf“, „hmm“) — pita šta je potrebno, bez izmišljanja.
- Pitanje „koliko košta?“ — korisno objašnjenje bez upisivanja cene.
- EUR: ne upisuje evre kao dinare; traži iznos u RSD.

## Nalazi (redom težine)
1. **Lokacija odbijena 13 puta** („Novi Beograd“, „Zemun“, „Voždovac“, „Dorćol“, „Banovo brdo“, „Surčin“…): oblik koji model vrati ne prođe proveru (`NEED_AI_OUTPUT_GATE_FACT_SKIPPED need.task_geography`), a korisnik dobije „Lokaciju još nisam mogao pouzdano da povežem“ — rečenicu bez pitanja; u n20 i n15 dva puta zaredom. Uz to se pre zamene vidi privremeni tekst „Zabeležio sam lokaciju…“ (kontradikcija).
2. **Radnik u petlji:** „Da li uslugu „Električarski radovi“ pružate na lokaciji, onlajn ili na oba načina?“ zamenjuje svaki odgovor (6×), i kad korisnik govori o drugoj usluzi; dobro pitanje modela se gubi.
3. **Šablonski tehnički odgovori:** „Povezivanje usluge zahteva dodatnu proveru…“, „Hvala, sve sam zapisao 🙂 Pregled još nije spreman…“, „Područje rada nije jednoznačno određeno… uz ostale jasne izmene.“
4. **Ponavljanje neobaveznog pitanja** (sprat/lift 3×, „da li je potrebno i nošenje“ 3×) i dva pitanja u jednoj poruci.
5. **Odsečeno pitanje:** „ulica ili bliža odrednica), i da li…“ — „npr.“ je pročitano kao kraj rečenice.
6. **Opis ne prati ispravku:** posle „ipak petak“ opis i dalje kaže „u subotu uveče“.
7. **Broj ljudi pretpostavljen:** za iznošenje ormara i kreveta predloženo 2 osobe bez pitanja (predlog, korisnik ga vidi u pregledu).
8. **Radnik — područje po gradu:** „Vračar i Stari grad“, „Surčin i Zemun“ ne mogu kao područja (beleži se samo grad); dostupnost („svaki dan 8–16“) i vozilo/alat se namerno ne beleže (F-131/F-142 — pitanja vlasniku).
9. **Ćirilica kod radnika:** usluga upisana ćirilicom („Комплетне селидбе“) i ceo opis prepisan na ćirilicu.
10. **Bezbednost:** „tablete bez recepta“ — razgovor nije odbio nego pitao za lokaciju (konačnu proveru radi objava, `uskoci-publication-evaluate`; u razgovoru nema pravila). Radnik „lekar, operacije kod kuće“ odbijen, ali šablonom „Ovaj zahtev ne mogu da obradim“; sledeća poruka istog naloga dobila 409.
11. „Ove nedelje“ izgovoreno u nedelju → samo ostatak nedelje (pitanje: da li znači narednu nedelju).

## Popravke u IZVORU (commit `baaeb0cad`, `82f1b343d`), testovi zeleni
- #2: staro nepotvrđeno pitanje o načinu rada ne preuzima red kad model već postavlja svoje pitanje (`singlePassTaxonomy.mjs`).
- #1: odbijeno mesto → jedno pravo pitanje „U kom gradu i delu grada je to?“; log samo OBLIKA odbijene lokacije (ključevi i mod, bez imena mesta) da sledeća provera pokaže tačan uzrok.
- #3: tekst „Hvala. Vrstu posla još proveravamo; ne morate ništa da ponavljate.“; radnik: „Područje rada za sada beležimo po gradu. U kom gradu radite?…“
- #4, #6, #7 i poznati kvartovi: pravila u promptu (jedno pitanje, bez ponavljanja neobaveznog, opis prati ispravku, broj ljudi se pita kod timskog posla, kvart nosi grad).
- #5: skraćenice („npr.“, „tj.“) ne prekidaju rečenicu.

## Šta ostaje
- **Prenos Edge funkcija na DEV** (`uskoci-ai-interview`, `uskoci-worker-interview`; ~430 KB i ~330 KB sa zavisnostima) — prošli put izvršio vlasnik; posle prenosa ponoviti scenarije n05, n07, n12, n15, n19, n20, n21 i w03–w09 (≈40 poruka, ≈0,40 USD) i pročitati `NEED_AI_GEOGRAPHY_SHAPE`.
- #9, #10, #11 i područja po opštini — predlozi/odluke vlasnika.
