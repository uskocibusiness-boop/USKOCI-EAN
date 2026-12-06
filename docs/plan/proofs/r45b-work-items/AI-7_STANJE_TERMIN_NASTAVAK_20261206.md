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
