# R10 — povezan životni ciklus Dogovora, otpremanja i tehničkih zapisa

Izvor povezuje potvrđeni Agreement812 sa unfinished827, CORE844 i operational850, uz postojeći klijent. Tačan sadržaj je u `reviewed-sources.json`. Status pri čuvanju: **SOURCE_PREPARED_NOT_RUNTIME_QUALIFIED**. Novi rezultat određuje samo stvarni Actions run za taj manifest.

## Poslovno ponašanje

Nezavršeni PROCESSING/STAGED prenosi koriste postojeće poslove i Storage radnik. Posle odobrena 24 sata originalni zahtev postaje terminalan; kasni stage/dispatch/settle ga ne oživljava. READY sadržaj nema taj rok. Lični metapodaci se umanjuju tek nakon potvrđene odsutnosti objekta, uz postojeće hold/evidence/closure i zajedničke reference.

AGREEMENT_CORE koristi tri UTC kalendarske godine od dokazanog kanonskog COMPLETED završetka. Cena, privatni uslovi, lokacije, termini i nepotrebne kopije uklanjaju se povezano; minimalni identitet saradnje, učesnici, pokrivena mesta, završetak, reputacija i nužne potvrde radnji ostaju. CANCELLED ne dobija novo pravilo.

Klijent prihvata samo strogi serverov MINIMIZED marker. Istorija nema izmišljenu cenu nula ili ponavljanje stare komande. Nepoznat transportni ishod čuva lokalnu potvrdu. Istovremeno su sačuvana četiri nova originalna owner koda odbijenog otkazivanja, pa takvo potvrđeno odbijanje više ne postaje UNKNOWN.

Operativni naslednik primenjuje odobrene rokove na završene tehničke zapise:30 dana za ograničene export/retention događaje i transport obaveštenja,90 dana za ograničene evidencije pristupa podrške i blokiranja. Slučajevi, odluke, dokazi i poslovne potvrde nisu obuhvaćeni tim tehničkim podtipovima. Minimalna autorizacija i hash prvobitnog slanja ostaju radi bezbednog oporavka. Već završeni minimalni push zapisi ne ulaze ponovo u isti periodični scan.

## Tačan obim dokaza

Ovaj posao izvršava31 ciljani test:8 CORE SQL,4 Agreement/status/recovery,3 Application/journal,9 operativnih SQL,2 V7 statusa,2 originalne V5 projekcije kroz novi V7 klijent i3 originalne provere otkazivanja. Proverava i TypeScript celog aktivnog klijenta.

Nepromenjenih10 unfinished SQL provera preuzima se isključivo iz originalnog uspešnog koraka run-a49241807125/sourceb602cd0f. ZIP identitet, SHA256, veličina, run/job/korak, inventar i svi relevantni izvorni pinovi moraju odgovarati. Originalni JSON/TAP bajtovi se ne rekonstruišu. Završni dokaz zasebno prikazuje31 novo izvršenje i10 nasleđenih provera, ukupno41. Prethodni run kao celina ostaje FAILED.

Puni rollback pokriva850→844→827→812→797, zatvoreno privremeno vezivanje izvora i tačno poređenje kataloga. Ovaj scoped posao ne predstavlja native HTTP, hosted primenu, plaćeni AI poziv ili APK.

## Aktuelni LAB i integracija

Nezavisno očitavanje LAB-a u08:24:19Z potvrdilo je812 rutina/170 relacija/160 tabela. Vlasnička grana d430c31b već sadrži standardnu812 migraciju i tri prenete Edge funkcije. Njihova primena se ne ponavlja. Source readiness ostaje false i binding-i su NULL.

Sledeća puna native kvalifikacija mora proizvesti čist850 instalacioni SQL, zaista ga instalirati u novom praznom owned stack-u i tek tamo potvrditi konfiguraciju i HTTP/Auth/Storage. Nedostajući stvarni LAB worker ključ i postojeći neaktivan raspored ostaju konkretne konfiguracione zavisnosti. Konačni UI i telefonski dokaz ostaju deo završnog proizvoda.
