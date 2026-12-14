# R10 — otkazani Dogovori, stvarni članovi grupe i zatvaranje potrage

Ovaj paket je nastavak postojećeg `AGREEMENT_MESSAGES` izvršioca. Vlasnik je14.12.2026. izričito odobrio: **„Odobravam jednu godinu od otkazivanja, uz postojeća pravila za sporove“.** Odobrenje se primenjuje kao jedna kalendarska godina UTC od kanonskog završetka ili otkazivanja. Nema novog workera, rasporeda, tabele, reda poslova ili paralelnog čitanja.

## Potvrđeni problem i promena

Prethodni kandidat skenirao je sve istorijske Dogovore zadatka. Zato je čak i Dogovor otkazan pre nastanka grupnog razgovora, bez članstva i pristupa njegovom sadržaju, trajno blokirao periodično čišćenje stvarnih učesnika. `../cancelled-nonmember-reproduction.json` beleži početnu reprodukciju. Nakon nove odluke vlasnika isti adapter obuhvata i kanonski otkazane privatne/grupne razgovore.

Privatni sadržaj koristi `agreement_execution.completed_at` za COMPLETED, odnosno postojeći `cancelled_at` i dozvoljeni `cancelled_at_source` za CANCELLED. Vreme otkazivanja se ne izmišlja iz `updated_at`, trenutka migracije ili datuma posmatranja. Nepoznata istorija ostaje zatvorena za automatsko uklanjanje.

Grupni sadržaj čeka terminalni zadatak i sve relevantne saradnje. Dogovor CANCELLED bez ikakvog članstva u toj grupi ne produžava njen rok. Sadašnji i istorijski stvarni članovi ostaju u opsegu. Rok počinje od **najkasnijeg** dokazanog završetka ili otkazivanja relevantnog učesnika. Aktivni Dogovor, nepoznat/neispravan datum, nepodudarna verzija, postojeći hold, spor/evidence ili closure granica i dalje sprečavaju neovlašćeno čišćenje. Postojeći izvršilac obrađuje sadržaj po vlasniku; tuđe poruke i dokazi imaju sopstveni opseg.

Dodatno je reprodukovan pogrešan redosled stanja: završena saradnja, otkazana druga saradnja, pa zatvaranje preostale potrage ostavljali su zadatak u SELECTION. Postojeći `rpc_close_remaining_search` sada poziva postojeći `private.sync_need_completion` pre konačnog čitanja i snimanja idempotentnog rezultata. Aktivni rad ostaje aktivan. Nula izvršenih saradnji ne postaje izmišljeni COMPLETED zadatak; kada su svi Dogovori otkazani, postojeća stvarna akcija otkazivanja zadatka daje odgovarajuće terminalno stanje.

## Tačno osam postojećih tela

| Rutina | Promena |
|---|---|
| `private.retention_agreement_binding()` | Strogo priznaje vlasnički odobreni terminalni adapter, jednu godinu UTC. |
| `private.retention_agreement_candidate(uuid,uuid,uuid)` | Kanonski završetak/otkazivanje, pravi grupni opseg i najkasniji rok. |
| `private.retention_agreement_lock(uuid,uuid,uuid)` | Zaključava isti autorizovani opseg Dogovora iz kandidata. |
| `private.claim_agreement_retention_job(uuid)` | Postojeće otkrivanje kandidata obuhvata i kanonski otkazane roditelje. |
| `private.retention_agreement_maintenance(integer)` | Istinita oznaka proširenog opsega. |
| `private.retention_maintenance(integer)` | Istinita zbirna oznaka uklanjanja medija. |
| `public.rpc_get_retention_execution_status()` | Isti V7, novi message scope/storage opis; CORE ostaje completed-only3 godine. |
| `public.rpc_close_remaining_search(uuid,integer,text,text)` | Poziva postojeći terminalni autoritet pre snimanja rezultata. |

Potpisi, owner, ACL, SECURITY DEFINER i search_path/TimeZone ostaju sačuvani. Hosted paket dodatno menja jedino postojeći source-readiness literal i postojeći event-erasure pečat, koristeći izmerene tačne hash-eve. `preimage.json` sadrži izvor neposredno pročitan sa LAB-a; `manifest.json` beleži sve pre/post MD5 vrednosti. Ne kopirati hosted readiness u praznu instalaciju.

## LAB politika c9 i pravni dokumenti

`policy.cjs` priprema naslednika **R53-O10-LAB-20261214-c9**, ID `6b5a9c22-6121-5e14-a93c-20261214c901`, u istim postojećim tabelama. Stari c8 i svih njegovih15 pravila ostaju sačuvani. Kopira se15 pravila, uz izričitu promenu samo `AGREEMENT_MESSAGES` i `MEDIA_OBJECTS`. Export konfiguracija i ostalih13 pravila ostaju isti. Postojeći account-closure execution ostaje SQL NULL, bez izmišljenog novog pravnog atesta. Menja se aktivna politika u istoj atomskoj transakciji sa izvorom, tako da ranije completed čišćenje ne ostane ugašeno.

Audit izričito beleži vlasnički osnov, LAB-only primenu, odsustvo tvrdnje o nezavisnom stručnom pravnom savetu i odsustvo javne objave Privacy1.1. Aktivna LAB veza prema stvarno objavljenom R53 1.0 ostaje tačna. Ovaj paket **ne menja** `legal_document_versions`, istorijska prihvatanja, javni sajt niti njihov hash. Nova javna1.1 verzija i njen zaseban immutable zapis pripadaju pripremi izdanja.

Tačan postojeći javni pasus za dopunu je u originalnom R53 ZIP-u, `legal/politika-privatnosti.html`, §6, red „Poruke, fotografije i glasovne poruke u Dogovoru — 1 godina od završetka.“ Predlog teksta: **„1 kalendarska godina od završetka ili otkazivanja Dogovora. Za zajednički grupni razgovor rok počinje od poslednjeg završetka ili otkazivanja saradnje učesnika tog razgovora. Konkretno potrebni podaci za sporove ostaju zaštićeni postojećim pravilima i ograničenjem pristupa.“** Root priprema novu verziju; ovaj paket ne tvrdi da je ona već javno objavljena.

## Kvalifikacija i bezbedan postupak

- `behavior.test.cjs` koristi postojeći operational850 PGlite fixture i stvarne RPC-ove/triggere. `local-qualification.json` i `local-tests.log` beleže11/11 prolaza, uključujući privatni i grupni foto/glas, otkazivanje i sporazumni prekid, prestupnu godinu, nepoznatu istoriju, hold, stvarni owner cleanup, oba redosleda završetka/potrage, replay i c9 apply/rollback/replay. Istorijski datumi su izričiti sintetički fixture ulazi; nema tvrdnje o hosted Storage HTTP brisanju.
- `projection.sql` je SELECT-only forecast kroz postojeće digest funkcije, sa tačno osam zamenjenih prosrc hash-eva. `projection.json` sadrži stvarni read-only LAB odgovor.
- `preflight.sql` je read-only gate; `hosted-preflight.json` potvrđuje odgovarajući LAB i postojeći izvor. Ovo nije primena.
- `native-rehearsal.sql` vrši apply, rollback i replay unutar jedne transakcije sa završnim ROLLBACK. Root vodi izvršenje i čuva dokaz.
- `forward.sql` je atomska LAB primena; `rollback.sql` vraća izvor i aktivni c8, ali čuva nastalu c9 istoriju. Ponovni forward nakon takvog rollback-a ponovo aktivira isti provereni c9. Već stvarno očišćeni korisnički sadržaj se ne vraća.

Pokretanje lokalne provere iz korena repozitorijuma:

```sh
node --test scripts/lab/r10-agreement-content-20261214/cancelled-nonmember/behavior.test.cjs
node scripts/lab/r10-agreement-content-20261214/cancelled-nonmember/build.cjs --check
```

**Završni status:** sačuvani `hosted-application-20261214.json` potvrđuje stvarni native rehearsal sa završnim ROLLBACK-om i atomski forward, sa postflight-om19:12:33 UTC. `hosted-attempt-readback.json` dodatno potvrđuje isti c9, sva9tela/ACL i source/schema/erasure pečate nezavisnim strogim čitanjem19:27:37 UTC; prekinuti alatni poziv nije proglašen uspešnim. Paket je već primenjen i ne ponavlja se. Nova native15-body kvalifikacija završena je u run-u49349761978 na bab26d6, uz oba očišćena prazna stack-a i puni object parity. Ovaj R10 postupak nije pozivao AI providera.

## Izvršena postojeća privacy-clean-install integracija

Postojeći `scripts/lab/fresh-install-20261211/privacy_successor.py` uključuje ovaj `definitions.sql` kao treći strogo hashovan paket, uz osam odgovarajućih pre/post body hash-eva iz manifesta. Postojećih5 privacy +2 pin +ovih8 daju **15 promenjenih postojećih tela**, i dalje850 rutina/170 relacija/160 tabela. Odgovarajući testovi i qualification opis su usaglašeni,59/59Python PASS. Reference, bucket hash-evi, managed Realtime overlay i postojeći generator ostaju isti. Konačni kvalifikovani SQL i manifest su u `../../fresh-install-20261211/ci/run-49349761978/`.

Prazna instalacija treba da koristi samo `definitions.sql`, uz nepromenjeni closed readiness i bez LAB policy ID-jeva, korisnika, tajni ili hosted pečata. Konačni source/schema/erasure digest mora se izmeriti u novom projektu. Stvarni produkcioni policy/pravni dokumenti objavljuju se zasebno kada vlasnik odobri taj korak. Integracija i postojeći `privacy-clean-install` CI su izvršeni; `../../fresh-install-20261211/ci/run-49349761978/manifest.json` vezuje jednu konačnu SQL datoteku, sažete originalne dokaze i nepromenjene reference, bez nove ugnježdene arhive.
