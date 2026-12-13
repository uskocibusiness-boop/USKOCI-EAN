# O-10 — terminalni zadatak bez Dogovora

## Stvarni obuhvat

Ovaj paket implementira **relacionu 30-dnevnu retention putanju za CANCELLED/EXPIRED zadatak koji nikada nije imao Dogovor**. Nastavlja postojeći `retention_maintenance → claim_retention_job → execute_retention_job` owner. Nema nove tabele, Cron-a, Edge worker-a, dodatnog pravnog roka, javne objave ili novog R10 seala.

Osnova je stvarni kvalifikovani izvor iz CI **49140327354**, posle SQL006 i WI70: **771 rutina, 169 relacija**. Kompozicija je **SQL006 → WI70 → ovaj paket**. Izmenjeno je 13 postojećih rutina, dodato pet privatnih pomoćnih rutina, jedna kolona zadatka, tri kolone postojećeg job ledger-a i tri kolone postojećeg scan cursor-a. Nove rutine su postgres-only; postojeći service RPC potpisi i prava ostaju isti. Konačan broj rutina je 776. Novi indeksi služe globalnom i account-scoped terminalnom keyset skenu.

O-10 od 04.12. i O-09 od 05.12. su potvrđeni postojeći izvori rokova/pravnog obuhvata. Referenca: `docs/plan/proofs/r45b-work-items/22_ODLUKE_VLASNIKA.csv`, aktuelni vrh centralnog plana i oporavljeni R53 pravni izvor. Istorijsko `UNRESOLVED` iz matrice 29–30.11. nije nova vlasnička blokada task-exclusive komandi i distribucije. Ovaj paket ne aktivira dokumenta, policy set, export ili account closure.

**Nije ceo O-10 završen.** Task fotografije/Storage, posebni rokovi Dogovora i poruka, samostalni napušteni nacrti sa složenim vezama, support/security rokovi i konačna pravna/runtime aktivacija ostaju otvoreni. Paket precizno odbija zadatak sa medijima uz `MEDIA_REQUIRES_STORAGE_CLEANUP`. U 771 izvoru nema običnog task-media cleanup ownera; postoji account-closure pipeline. SQL brisanje `storage.objects` nije fizičko brisanje bajtova i nije dodato kao prečica.

## Poslovni trenutak i autoritet

`needs.retention_terminal_at` postavlja postojeći `guard_need_write` pri stvarnom serverskom ulasku u završno stanje. Korisnik ne može da ga pomeri unazad ni da novim `updated_at` pomeri početak roka. DRAFT i aktivni zadaci nemaju taj trenutak. Stari terminalni redovi dobijaju konzervativan trenutak opažanja tokom backfill-a; datum kreiranja, poslednje izmene i planirani termin nisu zamena za dokazani terminalni događaj. Redovi ograničenog/zatvaranog naloga ostaju u postojećoj closure odgovornosti.

Automatski izbor obuhvata samo **CANCELLED/EXPIRED**. COMPLETED/ARCHIVED nisu bez dodatnog poslovnog dokaza uključeni u 30-dnevno brisanje. Bilo koji istorijski Agreement, selekcija, activation, selection command, agreement media snapshot ili grupna istorija isključuje zadatak, nezavisno od trenutnog statusa Dogovora.

Rok je tačno **2.592.000 sekundi** od terminalnog trenutka; računanje ne zavisi od DST ili session timezone. To je postojeća 30-dnevna odluka, a ne novi proizvoljni limit. Postojećih 100 kandidata po skenu, 25 poslova po maintenance pozivu, 120 s lease i pet tehničkih pokušaja ostaju tehnički ugovori postojećeg ownera.

Novi dataset se uključuje samo eksplicitnim, hash-vezanim dodatkom u postojeći `retention_execution`. Bez tog dodatka važi postojeći AI-only ugovor. Novi ugovor i dalje zahteva objavljenu važeću Privacy verziju, celu potrebnu policy matricu, obaveznu NEED_PUBLIC klasu i **neizmenjeni `retention_ai_source_ready()`**. Ovaj paket ne podiže taj gate.

```json
{
  "taskRetention": {
    "schemaVersion": 1,
    "dataset": "NEED_TERMINAL_NO_AGREEMENT",
    "action": "DELETE",
    "trigger": "OBSERVED_TERMINAL_WITHOUT_AGREEMENT",
    "retentionSeconds": 2592000
  }
}
```

Ovo je opis opcione strukture unutar budućeg pregledanog policy objekta, **nije izvršna aktivaciona komanda**. Postojeći hash obuhvata i ovaj dodatak. Aktuelni strogi klijentski decoder zadržava isti AI projection; server dodatno vraća odvojenu `taskRetention` capability sa `mediaSupported=false`.

## Graf podataka, hold i transakcija

`relation-inventory.json` je jedan deterministički spisak **51 relacije** i tačnih predikata. Isti spisak služi fingerprint-u, zaključavanju i redosledu brisanja. Nema razlike između povoljnijeg testnog spiska i izvršnog DELETE programa.

Obuhvaćeni su zadatak, privatna lokacija i prethodna geo kopija, prijave/verzije/task-only capacity snapshot-i, pitanja/odgovori, task-only receipts i odluke, AI razgovori/fakti/predlozi/pin sidecar-i, task review/admission/binding kopije, distribucija i obaveštenja. Roditelji se uklanjaju posle dece. Audit/security, support, zajednički katalog, radni profili, worker sposobnosti i druga pravna istorija nisu delovi ovog DELETE spiska.

Pre claim-a i pre izvršenja proveravaju se:

- Account i conversation hold, uključujući učesnike čije se prijave/pitanja/obaveštenja uklanjaju, kao i primaoce preostalih opportunity/membership redova i vlasnike/peer naloge task journal-a. Nezavisni pregled je reprodukovao propušten hold primaoca bez prijave/event-a; taj propust je otklonjen i ponovljen nad ispravljenim izvorom.
- Safety report i konkretne support task/review reference; njihova zaštita se ne preinačuje u obični 30-dnevni rok.
- Deljeni razgovori/fakti/review-i i worker reference; npr. STABLE_PROFILE fakt blokira brisanje task grafa umesto da se neprimetno obriše.
- Aktivni AI/QA/publish poslovi i živi push lease.
- Closure stanje svih zahvaćenih učesnika, tačna policy/source slika i istekao job lease.

Svaki red ulazi celim sadržajem u hash, a job čuva samo digest. Privatni payload se ne zapisuje u dokazne fajlove ili audit rezultat. Roditelj i svi postojeći ciljni redovi se zaključavaju; dodatne account/retention brave uzimaju se try-lock putem da ne nastane obrnuti wait graph. Nepotpuno zaključan ili promenjen graf ne briše se.

Publication decision je jedina postojeća DELETE immutable prepreka. Njeno usko izuzeće zahteva CLAIMED task posao, isti backend PID i transaction ID, tačan need ID i važeći lease/rok. Marker se piše samo u postgres-owned postojeći ledger, u istoj transakciji kao izvršenje, i uklanja se pre završetka. Javne session promenljive ili account-closure sertifikati ne daju ovu dozvolu.

Stvarni response/delivery i taxonomy batch DELETE trigger-i stvaraju dispatch tombstone redove. Task-specific vrste 13/14 i samo tačni NEED_SERVICE batch ključevi vrste 7 uklanjaju se nakon tih trigger-a. Worker/capability/pair činjenice i druga task istorija ostaju.

Greška bilo gde u brisanju vraća **svu decu i roditelja** kroz podtransakciju; zatim se beleži generički tehnički ishod. Završni rezultat je idempotentan za isti attempt. Zastareli attempt se odbija. Jedan scope cursor naizmenično daje priliku starom AI dataset-u i novom task dataset-u, pa stalni backlog jednog ne blokira drugi.

## Postojeće zatvaranje naloga i izvoz

Nove kolone pripadaju istim postojećim closure/export vlasnicima. `closure_redaction_scope_v5` i `closure_redaction_patch_v5` obuhvataju task pokazivač globalnog kursora preko vlasnika zadatka ili postojećeg retention job-a kada je zadatak već obrisan. Closure čisti samo pokazivače koji pripadaju nalogu koji se zatvara. AI pokazivač drugog naloga ostaje sačuvan, kao i task pokazivač drugog naloga u obrnutom slučaju. Sopstveni account-scoped cursor i dalje se briše kroz postojeću naredbu; ne nastaje alternativni erasure program.

`data_export_snapshot` i njegov postojeći dataset katalog uključuju `needs.retentionTerminalAt` i sopstvene `terminalAt`, `needId`, `lastDataset`. Globalni cursor nije deo ličnog izvoza. Postojeći projection hash automatski obuhvata ove pune definicije; ni projection seal ni legal binding nisu unapred podignuti ili kopirani iz testnog runtime-a. WI70 multipart ponašanje i ostale postojeće projekcije ostaju u preimage definicijama ovog paketa.

## Reprodukcija i granica dokaza

```sh
python scripts/lab/task-retention-20261213/build.py
node --test scripts/lab/task-retention-20261213/task-retention.test.cjs
```

Test izvršava stvarne PostgreSQL funkcije u **PGlite-u**. Tabele/default-i/ključevi dolaze iz tačnog 771 izvora. Uključeno je svih **57 ulaznih FK veza** ka brisanim relacijama i svih 13 stvarnih DELETE trigger-a na tom grafu, sa njihovim pravim guard/capture helper-ima. Test obuhvata stvarni publication immutable guard, SQL policy validator, shared referencu, zadržan worker batch/fakt, 30-dnevnu granicu, server clock, hold/policy/source/lease promenu, rollback pri kasnom padu, staru i novu attempt identifikaciju, prava i naizmenični AI/task claim. Dodatno izvršava ceo stvarni guarded rollback/replay nad sintetičkim podacima i originalni export snapshot sa 19 postojećih helpera, kao i closure scope/patch nad globalnim kursorom pre i posle brisanja zadatka.

Eksplicitni fixture seam-ovi: geografija je tekstualni stub jer retention ne računa geometriju; Auth identitet, closure readback i R10 readiness su kontrolisani fixture izvori; interval se ne čeka 30 dana, nego se sat istorijskih sintetičkih redova postavlja u fixture-u. Export proba ima praznu minimalnu Storage metadata tabelu radi parsiranja postojeće projekcije; ne simulira HTTP ili fizičko brisanje objekata. Gornji dokaz nije Supabase Auth/Storage HTTP, paralelni native PG dokaz, kompletan R10 seal, hosted apply, telefon ili masovni load rezultat. Postojeći source nema potpune indekse za sve nove task-scope čitanja (naročito event entity, bound conversation i stare facts/receipt kopije). Native kvalifikacija pre aktivacije mora izmeriti task-scope planove na realističnom obimu, pa dodati samo dokazane nedostajuće indekse; dva terminalna indeksa ovog paketa sama nisu dokaz masovnog kapaciteta.

Tačni završni rezultati nalaze se u `test-results.tap` i `local-proof.json`. Novi scenario i izvršni native harness su u `native/README.md`; lokalni dokazi u toj fascikli ne predstavljaju već završen native CI.

## Izolovana native i kasnija hosted integracija

Primarni sledeći korak je postojeći owned fresh runner sa scenarijem `retention-candidate`, na trenutnoj grani i markeru `Qualify isolated task retention candidate 20261213`. On prvo stvarno kvalifikuje SQL006/WI70 na 771, zatim O-10 na 776 i ne zahteva izmišljeni hosted 771 readback. Detalji i granice su u `native/README.md`.

Sledeće tačke važe tek kada parent kasnije ima stvarno dopušten hosted apply i potvrđen 771 LAB preimage; nisu zaobilaženje zasebne MCP potvrde:

1. Potvrditi SQL006 → WI70 live readback, 771 rutinu i zatvoren R10. `capture-preimage.sql` daje read-only metadata bez PII. Sačuvati rezultat kao `hosted-preimage.json`, uz stvarni identitet i vreme readback-a, pa ponovo pokrenuti builder. Bez tog fajla `forward.sql` namerno odbija primenu sa `O10_HOSTED_771_PREIMAGE_NOT_CAPTURED`. CI-native digest-i ostaju istorijski dokaz, ne prepisuju se kao hosted seal.
2. Izvršiti neizmenjeni preflight: LAB marker, isti native preimage digest-i, rutina/owner/ACL/potpis/source pinovi, bez živog retention lease-a ili aktivne retention konfiguracije. Ovaj paket ne dozvoljava DEV ili javni PROD.
3. U spoljašnjoj native transakciji sačuvati stvarne metadata/digest-e i redove potrebne za restore proveru, napraviti savepoint, zatim izvršiti celo telo kandidata. Native harness mora ukloniti samo spoljašnji `BEGIN`/`COMMIT` wrapper iz `forward.sql` i `rollback.sql`, a sačuvati sve guard-ove i SQL; u suprotnom bi njihov `COMMIT` zatvorio spoljašnju dokaznu transakciju. Izvorni samostalni apply fajlovi zadržavaju svoje wrappere. R10 mora ostati false i binding NULL.
4. Izvršiti guarded rollback telo u istoj dokaznoj transakciji. Odbija bilo koji novi task job ili task policy stanje; ništa se ne briše radi prolaska rollback-a. Proveriti starije definicije/ACL/constraints. `ROLLBACK TO SAVEPOINT` zatim vraća i fizički katalog/attnum, jer ADD/DROP kolona inače ostavlja dropped slot.
5. Ponovo izvršiti isti kandidat, proveriti native scenario sa svim stvarnim trigger-ima, hold race i zaključavanjima, pa tek odgovorno potvrditi commit. Poseban read-only readback mora potvrditi 776 rutina, isti broj relacija, očekivane pune definicije/ACL, timestamp/indekse i zatvorene binding-e. Regenerisanje konsolidovanog source-a i fresh CI pripada parent integraciji.

**Posle ove integracije mediji ostaju otvoreni.** Potrebno je povezati postojeći fizički Storage lifecycle sa ordinary task retention-om, sa shared/evidence proverom, čitljivim zakašnjelim upload ishodom i potvrđenim odsustvom svakog objekta. Ne uvoditi paralelni worker niti glumiti account closure za ovaj posao.
