# Tehnički inventar klasa podataka — LAB kandidat

Ovaj paket dopunjava postojeću tabelu `private.retention_data_classes` sa tačno 15 klasa koje već koristi izvršni katalog. Ne objavljuje politiku čuvanja, ne postavlja procesore, ne potvrđuje programski izvor i ne otvara izvoz, brisanje ili automatsko uklanjanje podataka. Status je **lokalno proveren kandidat; nije primenjen u LAB-u ovim paketom**.

## Poreklo i ugovor

Izvor za proveru je `c8e85d42f4def03667911eb7592825275b86f94b`. Klasama i opisima sačuvani su isti bajtovi iz oporavljenog tehničkog kandidata u `docs/plan/proofs/offline-recovery-20261213/r53-activation/`. Ta istorijska kopija ostaje neaktivna i neizmenjena. Njena privremena tabela za prethodno stanje zamenjena je lokalnim promenljivama jednog `DO` bloka.

Aktuelni vlasnik nastavka čuvanja podataka je `scripts/lab/need-retention-20261213/`, uz integralni prenos u `scripts/lab/terminal-retention-integral-20261213/`. Njegov katalog proširuje 126 na 127 relacija i 76 na 78 izvoznih skupova, ali zadržava istih 15 klasa. Nova relacija `private.retention_storage_actions` i oba nova izvozna skupa pripadaju `COMMAND_LEDGERS`. Ova dopuna ne menja katalog, projekciju, SQL006 niti integralni DDL paket.

U svakoj SQL datoteci postoji jedan `DO` blok. Nema `CREATE`, `ALTER`, `DROP`, promene dozvola, privremenih objekata ili dinamičkog izvršavanja SQL-a. Forward ima jedan uslovni `INSERT` u postojeći inventar; rollback ima jedan `DELETE` iz tog inventara. Ova svojstva ne predstavljaju odobrenje za druge zahvate.

## Datoteke i redosled

| Datoteka | Namena |
| --- | --- |
| `reference-preflight.sql` | Transakcija samo za čitanje proverava cilj, ACL, strukturu, oba kataloga, prazne politike i zatvorena povezivanja. |
| `reference-forward.sql` | Jedna transakcija sa lokalnim prethodnim stanjem upisuje tačno 15 redova ako je inventar prazan. |
| `reference-readback.sql` | Zasebna transakcija samo za čitanje vraća tačne redove, brojeve politika i procesora, tri digest vrednosti i četiri povezivanja. |
| `reference-rollback.sql` | Uklanja samo prazan ili potpuno identičan inventar, dok su politike, potvrde izvora i sva povezivanja i dalje zatvoreni. |
| `reference-seed.test.cjs` | Uska reproduktivna lokalna provera sa stvarnim tabelama, katalozima i funkcijama povezivanja. |
| `reference-local-proof.json` | Stvarni rezultat te provere i SHA-256 svih ulaznih SQL datoteka. |
| `manifest.json` | Granica primene, poreklo i hash vrednosti ovog paketa. |

Posle pregleda izvršava se preflight, zatim cela forward transakcija, pa zaseban readback. Nijedan red se ne upisuje između tih SQL izjava van forward transakcije. Pregled i eventualnu primenu sprovodi glavni agent kroz odgovarajući kanal; ovaj paket sam ništa ne prenosi.

## Zaštite i ponašanje pri ponavljanju

Prihvaćen je isključivo PostgreSQL 17, korisnik i baza `postgres`, kao i jedan tačan marker projekta `fvyqqudqvizjrxaflhex` sa namenom `ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION`. Proveravaju se vlasnik tabele, tačan ACL, prinudni RLS, pet očekivanih kolona, odsustvo nasleđivanja i korisničkih trigger-a.

Skup klasa mora biti potpuno jednak i katalogu zatvaranja naloga i trenutnom katalogu izvoza. Prazan inventar dobija 15 redova. Ako tih 15 redova već postoji sa istim opisima i zastavicama, ponovno izvršavanje ništa ne menja i čuva prvobitna vremena. Delimičan ili različit inventar se odbija.

Politike i pravila moraju ostati prazni, obe tabele potvrde izvora prazne, `retention_ai_source_ready()` mora ostati `false`, a sva četiri povezivanja `NULL`. Digest programskog izvora, digest brisanja, digest izvozne projekcije, svi pravni dokumenti, inventar procesora i skupovi mapa procesora moraju biti potpuno jednaki pre i posle izmene. Promena vraća celu transakciju. Tabela klasa je zaključana za konkurentne upise, a tabele politika i pravila za promene tokom provere.

Rollback je namenjen ovoj referentnoj dopuni pre povezivanja politike ili izvora. Ne briše aktivne politike, ne uklanja potvrde i ne zaobilazi njihova ograničenja.

## Izvršeni dokaz i njegova granica

Komanda iz korena repozitorijuma:

```sh
node scripts/lab/final-runtime-20261211/activation/reference-seed.test.cjs
```

Rezultat je `PASS_SCOPED_PGLITE_ONLY`. Dokaz obuhvata umetanje i ponavljanje bez promene vremena, isti inventar sa starim i aktuelnim katalogom, nepromenjene objekte baze, samo čitanje kroz preflight/readback, odbijanje pogrešnog projekta ili ACL-a, različitog inventara, politike, potvrde izvora ili spremnog stanja, odbijanje rollback-a posle povezivanja i vraćanje cele transakcije ako se prethodno stanje promeni.

Lokalni izvršivač je PGlite sa PostgreSQL 18. Kandidati trajno zadržavaju uslov PostgreSQL 17; test najpre dokazuje da se original na PG18 odbija, a zatim menja samo tu jednu verzijsku proveru u memoriji. Tabele, ograničenja, katalozi od 76/78 skupova i četiri funkcije povezivanja su stvarni izvori iz repozitorijuma. Puni digest izvora/projekcije i `readiness=false` imaju izričitu lokalnu zamenu radi izolacije ove provere. Test ne potvrđuje autentičnost njihovih stvarnih LAB vrednosti.

Ovo nije novi dokaz kvalifikacije celog programskog izvora, native PG17/MVCC dokaz, Auth/Storage mrežni scenario, hosted rezultat, potvrda procesorskih uslova niti javni PROD korak. Stvarni LAB preflight/readback ostaju zasebni dokazi ako paket bude primenjen. Već odobreni i objavljeni R53 pravni tekstovi ne traže novu sadržinsku potvrdu zbog ove tehničke dopune.
