# AI bezbednosni trag: vremenski ograničen REVIEW/BLOCK

Status: **zaseban source kandidat, lokalni relational RED/GREEN potvrđen; nije primenjen na LAB/DEV/PROD**. Ovaj segment se sastavlja sa legal-consent promenom u jedan zajednički R10 paket nad stvarno kvalifikovanim izvorom 795. Samostalni `forward.sql`, nova politika, attestation ili Cron nisu napravljeni.

## Potvrđen problem

Stvarni native run `49173065999`, source commit `637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98`, kvalifikovao je 795 funkcija. Njegov originalni `isolated-candidate-application.sql` ima SHA256 `45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68`. Tri pogođene funkcije byte-identične su ranije kvalifikovanom C8/797 izvoru.

Na tom izvoru stvarni `guard_retention_ai_child` pri upisu obične AI poruke sa `safety=REVIEW` ili `BLOCK` nepovratno postavlja `retention_unbound_origin=false`. Uz to `retention_ai_candidate` odbija takvu poruku bez vremenskog uslova. Zato ni poruka stara 91 dan u razgovoru napuštenom pre 31 dan ne stiže do postojeće komande za brisanje. Uklanjanje konkretnog hold-a to ne popravlja.

Autoritet je postojeći odobreni R53 dokument, arhiva `docs/plan/proofs/legal-r53-source-20261213/USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip`, SHA256 `e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c`, `legal/politika-privatnosti.html`, §6: bezbednosni trag ima 90 dana. Isti rok od `7776000` sekundi već postoji u kvalifikovanom `retention_need_row_blocker` za konkretne REVIEW/BLOCK poruke vezane za zadatak. Ovaj segment uklanja trajnu iznimku istog podtipa iz postojećeg nevezanog AI adaptera; ne uvodi novi opšti rok za sve relacije klase `AUDIT_SECURITY_LOGS`.

## Tačan opseg izvora

| Funkcija | Promena | Očuvana granica |
|---|---|---|
| `private.guard_retention_ai_child()` | Sama classifier oznaka prestaje da znači nepovratnu poslovnu vezu. | `proposed_fact_ids`, činjenice, predlozi, ownership, roditeljski lock, closure capability i svaki naknadni upis u ABANDONED razgovor ostaju isti. |
| `private.retention_ai_candidate(uuid)` | REVIEW/BLOCK blokira kandidata dok poruka ne navrši 90 dana. | Postojeći 30-dnevni rok od serverski utvrđenog napuštanja, oba vlasnika, sve durable command/review/media veze, struktura roditelja i ograničenje atomskog volumena ostaju isti. |
| `private.retention_ai_source_ready()` | Tri trigger MD5 vrednosti izvode se iz tačnog novog child guard-a. | Ceo strukturalni guard i završni source digest literal ostaju nepromenjeni; proizvodna readiness ostaje `false`. |

Nema dodavanja funkcija, tabela, kolona, policy redova, hold tipova ili javnog RPC-a. Vlasnik izvršenja ostaje `marketplace_tick → retention_maintenance → claim_retention_job / execute_retention_job`. U njemu su postojeći account/conversation hold, shared closure fence, parent lock, ponovna provera policy/source/roka, nepromenljiva potvrda rezultata i kontrolisana promena attempt-a.

Postojeći `retention_unbound_origin=false` redovi se **ne podižu ponovo na true**. Iz praznih današnjih referenci ne može se dokazati da razgovor ranije nije bio vezan za stvarnu poslovnu radnju. Ovaj source segment popravlja čuvanje porekla za nove dozvoljene upise. Takva istorijska klasifikacija ostaje zasebna, nepretpostavljena granica.

## Stvarna lokalna reprodukcija

`runtime.test.cjs` koristi isti, neizmenjen skup šest assertions u oba moda. Postojeći full relational fixture učitava qualified771, tačan C8 need-retention overlay i tačan SQL004 overlay. Pre bilo kog scenarija poredi svih **795** business body-ja sa originalnim novim native795 SQL-om. Za tri promenjene funkcije dodatno poredi potpuno `pg_get_functiondef`, vlasnika i ACL. GREEN sme promeniti samo tri navedena imena, sa tačnim SHA iz manifest-a; svi ostali izvori, vlasnici i ACL ostaju isti.

Originalni RED nastao je **pre promene produkcijskih definicija**:

- `proofs/baseline-attempt-01.tap`: 3 PASS / 3 FAIL; ordinary positive control radi, aged REVIEW/BLOCK i recovery posle hold release-a ostaju `NONE` umesto `CLAIMED`.
- `proofs/candidate-attempt-01.tap`: 6 PASS / 0 FAIL nad istim assertions i novim segmentom.
- Prateći JSON fajlovi sadrže samo bezbedne rezultate i granice. Nema stvarnih korisnika, tokena, privatnih payload-a ili plaćenog AI poziva.

Potvrđeno je stvarno `public.rpc_claim_retention_job → public.rpc_execute_retention_job` brisanje i stabilan replay, ne samo rezultat čistog candidate helper-a. Pokriveni su REVIEW i BLOCK nakon oba roka; bezbednosni trag mlađi od 90 dana; napuštanje mlađe od 30 dana; nepovezani razgovor/profili drugog naloga; scope hold-a; hold postavljen posle claim-a; recovery kroz novu stvarnu komandu claim; odbijanje starog attempt-a; realan cancelled media receipt; nepovratno false poreklo i promena izvora nakon claim-a.

Istorijski sadržaj je izričito sintetički lokalni fixture. AI poruke prolaze stvarne triggere. Privremena promena samo dve serverske clock assignment pozicije omogućava istorijski ABANDONED prelaz, a tačno telo vraća se pre claim/execute. Postojeći source helper menja samo jedan digest literal za lokalni qualified catalog i proverava sve stvarne strukturalne predikate. Ne zamenjuje se `readiness` sa `true`. Posle svakog scenarija transakcioni rollback i potpuni source/owner/ACL readback potvrđuju identičnih 795 definicija i zatvorenu readiness.

Managed Auth/Storage i nedostupni PostGIS imaju već dokumentovane PGlite platform seam-ove. Ovo je relational/PLpgSQL dokaz, **nije** novo native izvršenje, konkurentni MVCC dokaz, stvarna klasifikacija AI modelom ili hosted primena.

## Reprodukcija i sastavljanje

```bash
python scripts/lab/ai-security-retention-20261213/build.py --check
USKOCI_AI_SECURITY_MODE=BASELINE node --test scripts/lab/ai-security-retention-20261213/runtime.test.cjs
USKOCI_AI_SECURITY_MODE=CANDIDATE node --test scripts/lab/ai-security-retention-20261213/runtime.test.cjs
```

BASELINE namerno vraća neuspešan test status za tri potvrđena problema. Test traži originalni native795 artifact na repo putanji iz `preimage.json`; dok se njegova canonical arhiva prenosi, `USKOCI_AI_SECURITY_795_SQL` može navesti drugu lokalnu putanju, ali SHA se ne može promeniti. `USKOCI_AI_SECURITY_PROOF` služi za novi lokalni izveštaj, bez prepisivanja originalnih dokaza.

Finalni integralni builder mora u jednoj kohorti potvrditi stvarni795 preimage, uključiti ovaj tačan `definitions.sql` i legal-consent segment, izvesti ceo source/erasure inventory, sačuvati policy/source gate-ove i ponoviti odgovarajuću native kvalifikaciju. `rollback-definitions.sql` vraća samo izvor; obrisani lični sadržaj se ne rekonstruiše. Zasebna mapa preostalih odobrenih podtipova nalazi se u `coverage.md`.
