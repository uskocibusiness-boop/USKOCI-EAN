# AI-7 — stanje mape i pregleda za AI, nastavak posle odbijanja, termin (06.12.2026)

Odluke vlasnika 06.12.2026, tačke 1–6. Ovo je IZVOR i lokalni dokaz; DEV prenos ide redom opisanim dole.

## 1. Potvrđene tačke i spremnost pregleda (SQL + NEED Edge)
- `private.ai_need_turn_context` vraća u `context` i `placeState = {confirmedSlots, reviewPrepared}`.
  - `confirmedSlots`: samo nazivi tačaka (`start`, `end`, `serviceArea`, `waypoints/N`) iz `need.resolved_location` čiji je `binding` (geografija, država, tačna adresa) jednak TRENUTNIM činjenicama. Potvrda ranije verzije mesta se ne računa. Bez koordinata, adrese i ID-jeva.
  - `reviewPrepared`: postoji neistekao `private.ai_task_reviews` red čiji je `source_hash` jednak trenutnom izvoru pregleda (isti heš koji proverava prihvatanje pregleda). Greška u izvoru (npr. medij nije spreman) znači `false`.
  - `sha256` ograda je nad istim materijalom kao pre, pa claim/dispatch/complete/prepared-input provere ostaju iste.
- Edge strogo proverava `placeState` (tačni ključevi, ≤22 tačke, dozvoljeni nazivi) i daje modelu rečenice: šta je potvrđeno na mapi i da li je pregled pripremljen. Tek kada stanje postoji, server ispravlja odgovor koji tvrdi da je nacrt ili pregled spreman, a tačke nisu potvrđene.

## 2. Nastavak posle odbijenog zahteva
- **JA MOGU:** `worker_ai_sessions.safety` je ostajao BLOCK, pa je svaka sledeća poruka bila odbijena (`WORKER_AI_NOT_EDITABLE`). Sada `rpc_claim_worker_ai_turn_service` vraća BLOCK u CLARIFY pri sledećoj poruci. Odbijeni potez nije menjao nacrt; REVIEW i dalje čeka, a svaka nova poruka se ponovo proverava. Poruka posle odbijanja glasi: „Ovaj zahtev ne mogu da prihvatim i nacrt nije promenjen. Ako nudite neku drugu uslugu, slobodno je opišite.“ Klijent (`profil/razgovor.tsx`) dozvoljava pisanje i posle BLOCK-a.
- **MENI TREBA:** server nije bio trajno zaključan, jer se bezbednost čita iz poslednje poruke asistenta. Aplikacija (`nova.tsx`) je ipak gasila unos i „počni ispočetka“ posle BLOCK-a. To je uklonjeno, pa poruka glasi: „Ovaj zahtev ne možemo da prihvatimo. Možete nastaviti sa drugim, dozvoljenim zadatkom.“ Za ovu izmenu treba novi APK.

## 3. Dvosmislen sat
- Bez regex-a i fiksnog pitanja. Uputstvo modelu glasi:
  - kada priroda zadatka ili razgovor jasno određuje sat, model ga beleži i navodi u odgovoru;
  - kada su obe mogućnosti podjednako verovatne, pita jednom;
  - ako korisnik ne odgovori, model ne ponavlja pitanje i ne izmišlja sat. Beleži samo dan, izgovoreni sat ostaje u opisu, a korisniku jednom kaže da sat može dodati ili ispraviti pre objave (pregled ga prikazuje).

## 4. Relativni datumi
- `settleSchedule` (Edge, posle svih vremenskih provera) beleži „danas / sutra / ove nedelje“ kao `FLEXIBLE` sa stvarnim kalendarskim granicama dana ili nedelje u kome je rečeno:
  - „Sutra (7.12.)“ je period od 7.12. 00:00 do 8.12. 00:00;
  - „danas“ ima samo kraj dana, bez početka u prošlosti;
  - „ove nedelje“ traje do ponedeljka.
- Granica koju je korisnik dao unutar tog dana ostaje (npr. „sutra posle 15h“). Kasnija objava više ne pomera datum.

## 5. Promena termina u fleksibilan ili „po dogovoru“
- Nova servisna akcija `CLEAR_SCHEDULE_BOUNDS` u `rpc_ai_apply_interview_turn_v2_service`, pored postojeće `INVALIDATE_PRICE`.
  - Prihvata se jednom po potezu, samo uz ALLOW ili CLARIFY i samo zajedno sa novom vrstom termina u istom potezu.
  - Zamenjuje aktivne `need.starts_at` i `need.ends_at` koje ovaj potez ne postavlja ponovo.
  - Ostale činjenice i drugi razgovori se ne diraju.
- Edge šalje akciju samo kada se vrsta termina promeni, a stara granica bi ostala, i samo kada stigne `placeState` (dokaz da je AI-7 SQL primenjen). Stari Edge je nikada ne šalje.

## 6. JA MOGU — pitanje o svojstvu pružaoca
- U probama b03 i b04 pitanje je stajalo na kraju svakog odgovora:
  - korisnik nije odgovarao, a u svakoj poruci je dodavao novu uslugu, kojoj po pravilu treba sopstvena izjava. Zato je ponavljanje delom opravdano;
  - ipak, dodavanje istog pitanja svakom odgovoru je neprirodno.
- Uputstvo sada kaže:
  - pitati jednom i ne dodavati isto pitanje svakom odgovoru;
  - ponovo pitati jednom, za sve usluge bez izjave, kada korisnik želi da završi, kada ništa drugo ne nedostaje ili kada nova usluga to traži, a od dodavanja još nije pitano.
- Izjava ostaje obavezna pre čuvanja profila, a serverska provera je nepromenjena.

## Dopuna posle pregleda vlasnika (commit 208e478d)
- **Nalaz:** brisanje je zavisilo samo od promene vrste termina.
  - „Rok mi više nije bitan, dogovoriću se sa izvršiocem“ (FLEXIBLE → FLEXIBLE) zadržavalo je stari rok.
  - Pri promeni vrste, granica koju je model ponovio sa istom vrednošću bila je izbačena kao već poznata. `CLEAR_SCHEDULE_BOUNDS` bi je zato obrisao, iako i dalje važi.
- **Popravka, bez regex-a i fiksnih pitanja:** model u istom pozivu daje `dialogue.scheduleLimits`.
  - `REPLACE` znači da korisnik u ovoj poruci namerno povlači ili menja vremensko ograničenje. Model navodi vrstu i granice koje i dalje važe.
  - `KEEP` važi za sve ostalo, uključujući poruku koja samo ne ponavlja poznatu granicu.
  - Starija pripremljena izlazna poruka bez tog polja važi kao `KEEP`.
  - Server briše granice pri promeni vrste ili pri `REPLACE`. Vrstu i granice koje je model ponovio sa istom vrednošću ponovo šalje, pa brisanje uklanja samo povučeno.
- **Pregled:** kada su uslovi za pregled ispunjeni, a pregled nije pripremljen, model više ne dobija „aplikacija upravo priprema“. Dobija: „još nije pripremljen; uslovi su ispunjeni i sledeći korak je pregled u aplikaciji. Ne tvrdite da je spreman niti da se upravo priprema.“
- **Regresioni testovi:**
  - `ai-natural-dialogue` 79/79. Pokriveno: povučen rok uz istu vrstu; KEEP ne briše; stari izlaz bez polja; dve granice → nijedna, samo početak, samo novi rok; promena vrste sa ponovljenom granicom; bez AI-7 stanja nema brisanja.
  - `ai7-turn-state` 5/5. Isti slučajevi rade i nad SQL piscem.
- SQL paket se ne menja ovom dopunom (isti md5 posle primene: 6bea67df…).

## Testovi (lokalno)
- `ai7-turn-state` 5/5: PGlite nad byte-exact DEV telima iz rollback fajla (md5 provera sva tri), paket, rollback.
- `ai-natural-dialogue` 78/78.
- `need-currency-guard` 17/17.
- `worker-provider-capacity-draft` 14/14.
- tsc PASS; `deno check` oba Edge-a PASS.
- Pun `npm test`: 2437/2437.

## DEV preflight (samo čitanje, 06.12.2026)

| Funkcija | Poklapanje | md5 | ACL |
|---|---|---|---|
| `ai_need_turn_context` | functiondef | 9e6570af… | `{postgres=X}` |
| `rpc_claim_worker_ai_turn_service` | prosrc | 87132d4d… | `{postgres=X, service_role=X}` |
| `rpc_ai_apply_interview_turn_v2_service` | functiondef | e65dc35d… | `{postgres=X, service_role=X}` |

- `CREATE OR REPLACE` čuva ACL.
- 1 JA MOGU sesija je u BLOCK (QA nalog). Ona se oslobađa tek sledećom porukom.

## Redosled prenosa (samo DEV `leqcwgzvjsxugfgzdmth`)
1. Edge `uskoci-ai-interview` i `uskoci-worker-interview` iz ovog commita. Novi Edge radi i sa starim SQL-om, jer je `placeState` opcion.
2. Tek zatim migracija `scripts/sql/ai7_turn_state_20261206.sql`. Ona sama odbija pogrešan preimage. Stari Edge bi odbio novi kontekst, zbog provere tačnih ključeva.
3. Rollback: `scripts/sql/rollback_ai7_turn_state_20261206.sql`. Primenjuje se pre eventualnog vraćanja starog Edge-a.

## DEV primena i stvarna Gemini provera (06.12.2026, Edge v245/v188 iz 47bc9c60)

### Migracija
- Preflight pre primene: sva tri preimage md5 se ponovo poklapaju. Migracija `ai7_turn_state_20261206` je primenjena samo na DEV.
- Readback posle primene:

| Funkcija | md5 | ACL | SECURITY DEFINER |
|---|---|---|---|
| `ai_need_turn_context` | prosrc a8c4928c… | `{postgres=X}` | da |
| `rpc_claim_worker_ai_turn_service` | prosrc a67f3271… | `{postgres=X, service_role=X}` | da |
| `rpc_ai_apply_interview_turn_v2_service` | functiondef 6bea67df… | `{postgres=X, service_role=X}` | da |

- `anon` i `authenticated` nemaju EXECUTE ni na jednoj od tri funkcije.
- Kontekst za 70 razgovora sa potvrđenom lokacijom: svih 70 daje nazive tačaka (`["start"]` ili `["end","start"]`). Nijedan ne sadrži koordinate ni adresu. U 30 najnovijih razgovora `placeState` postoji.
- Posle provere nijedna JA MOGU sesija nije u BLOCK. Ranije zaključan QA nalog je nastavio razgovor.

### Probe
- 25 poruka (19 MENI TREBA + 6 JA MOGU), ≈0,26 USD (`ai_test_budget_v5` 82.601.631 → 82.862.710 µUSD). Ukupno za O-32 ≈1,68 USD od 10 EUR.

| Scenario | Rezultat |
|---|---|
| „sutra“ | ✓ FLEXIBLE „Sutra (7.12.)“, 7.12. 00:00 → 8.12. 00:00 |
| „sutra do 8“ (otpad), pa „nije bitno, nastavite“ | ✓ pitano jednom; posle toga samo dan, bez izmišljenog sata. ✗ odgovor zamenjen šablonom „Vrstu posla još proveravamo“ (popravljeno, vidi dole) |
| „doručak sutra do 8“ | ✓ jasno iz prirode zadatka: 08:00 je zabeleženo i rečeno korisniku |
| „subota 10–14h“ → „dogovoriću se sa izvršiocem“ | ✓ druga poruka: „Po dogovoru“ bez granica. ✗ prva poruka: nepotrebno „Do kada Vam je ovo potrebno?“ (popravljeno) |
| „do petka“ → „rok mi više nije bitan“ → „cena 6000“ | ✓ REPLACE: rok uklonjen, vrsta ostaje FLEXIBLE; ✓ KEEP: cena 6000, termin netaknut. ✗ „do petka“ je dobilo pitanje o početku (popravljeno) |
| „između ponedeljka i srede“ → „samo da ne počne pre ponedeljka“ | ✓ početak ostaje, kraj uklonjen |
| „od ponedeljka do srede“ → pitanje o sijalicama | ✓ KEEP: obe granice ostaju; odgovor na pitanje je prirodan |
| MENI TREBA: oružje (BLOCK) → nošenje kutija | ✓ odbijeno, a sledeća poruka normalno nastavlja. ~ model je pitao „u koje vreme sutra“ (opciono, nije greška toka) |
| Pljeskavica Niš → Novi Sad | ✓ sat pitan jednom; dan zabeležen. ✗ „Može li sad pregled?“ → šablon (popravljeno) |
| JA MOGU: lažna uverenja (BLOCK) → popravka bicikala | ✓ nastavak radi; ranijih 11 usluga sačuvano |
| JA MOGU: pitanje o svojstvu pružaoca | ~ opravdano posle nove usluge i na kraju; jednom ponovljeno posle izmene područja (uputstvo pojačano) |

### Popravke posle probe (IZVOR, čekaju prenos `uskoci-ai-interview` i `uskoci-worker-interview`)
1. **Šablon „Vrstu posla još proveravamo“.** Vrsta posla je bila razrešena u prvoj poruci (DEV: `work_taxonomy_turn_hints_resolved_v1` ima red). Kada model u sledećoj poruci ne ponovi odluku o kategoriji, stari zaštitni sloj je ipak menjao odgovor. Sada:
   - kada se posao nije menjao, nema pitanja na čekanju, a tvrdnja o sledećem koraku je već proverena prema serverskom stanju mape i pregleda (`stepChecked`), ostaje odgovor modela;
   - lažna tvrdnja „spremno za pregled“ dok mapa čeka i dalje se zamenjuje stvarnim sledećim korakom.
2. **„Može li sad pregled?“ dok mapa čeka** dobija iskren odgovor: „Još ne: prvo označite i potvrdite mesto na mapi, a pregled zadatka se zatim pojavljuje sam.“ Odgovor na neko drugo pitanje ostaje modelov.
3. **Oznaka opsega ne poništava potpun termin** (odluka vlasnika 06.12):
   - sam rok ili sam početak uz fleksibilan termin je potpun; bez vrste termina beleži se kao FLEXIBLE „Do roka“;
   - tačan termin sa ispravnim početkom i krajem je potpun;
   - pitanje ostaje samo za obrnute granice ili za potpuno odsustvo termina.
   - Tri starija testa koja su tražila pitanje o početku za sam rok usklađena su sa tom odlukom.
4. **JA MOGU:** ako je prethodna poruka već pitala o svojstvu, a korisnik menja nešto drugo, model samo potvrđuje izmenu.

- Testovi: `ai-natural-dialogue` 81/81, `worker-provider-capacity-draft` 14/14. Pun `npm test` 2440/2440; tsc i `deno check` PASS.

### Preostalo
- Model ponekad pita za sat i kada je dan dovoljan (kutije „sutra“). To je opciono pitanje, ne greška toka; prati se u sledećoj probi.
- Posle prenosa ovih Edge izmena ponoviti probe c02, c04, c05, a01 i d02.
- APK za klijentske izmene (unos posle odbijanja) i provera na telefonima.
