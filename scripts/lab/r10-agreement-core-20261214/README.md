# AGREEMENT_CORE — postojeći rok od 3 kalendarske godine

Status: izvor pripremljen za povezanu kvalifikaciju; u trenutku čuvanja nije izvršen i nema tvrdnje o runtime PASS-u.

Paket se primenjuje posle tačno pregledanog unfinished-upload izvora sa 827 rutina. Deklariše 17 novih i 20 promenjenih rutina, ukupno 844, uz istih 170 relacija i 160 tabela. Ne menja zamrznuti Agreement812 paket niti prethodno odobrenih 15 pravila.

## Izvršno ponašanje

Samo kanonski COMPLETED Dogovor, njegova tekuća verzija i konačan, ne-budući completed_at mogu da odrede UTC godišnjicu od tri godine. CANCELLED i nepoznat datum ostaju izvan ovog pravila.

Postojeći retention_jobs dobija zaseban AGREEMENT_CORE subjekt. Vlasnik je kanonski naručilac; jedinstveni ključ uključuje dataset, pa isti nalog i Dogovor mogu imati i MESSAGE i CORE potvrdu. Postojeći dispatcher, izvoz i maintenance ostaju jedini izvršni put.

Fiksni postupak uklanja uslove, objašnjenja, precizne lokacije, lične termine, deljenja pristupa, nepotrebne medijske i Application snapshot kopije. Cena izabrane prijave postaje SQL NULL samo pod tačnim potvrđenim rednim certifikatom; redovni upisi i dalje odbijaju NULL. Minimalni identiteti, konačni ishod, pokrivena mesta, ocene i neophodni anti-replay ključevi ostaju. Nema cascade brisanja Dogovora.

Stari calendar payload iz dispatch_match_facts uklanja se istim postupkom, ali postojeći publication/GC fence i nezavršena audience obrada mogu da odlože samo tu preostalu kopiju. Živ sibling Dogovor, zajednički Need i još potrebna medijska referenca ostaju. Postojeći hold, konkretan aktivan slučaj/žalba i izvršavanje zatvaranja naloga imaju prednost. CLOSED nije trajno izuzeće od odobrenog roka.

Terminski tombstone od početka ima prazan scope_note, tako da postojeća AF-D22 provera autorstva i kasnije zatvaranje naloga ostaju primenljivi. Payload-i redova, proizvoljan GUC i nečiji korisnički nalog ne daju pravo na minimizaciju: autoritet je tačan živi posao, pokušaj, izvor, politika, proces/transakcija i puna preimage/postimage potvrda.

## Korisnički i izvozni ugovor

Istorija zadržava needId/applicationId kao osnovne receipt identitete za postojeće grupisanje. Kanonski marker coreRetention ima tačno šest polja: schemaVersion, state, calendarYears, calendarZone, completedAt, coveredSlots. Null detalji važe samo uz stvarno minimiziran COMPLETED/SELECTED zapis.

Workspace, liste Dogovora i grupa, Moje prijave i command reader koriste isti serverov projector. Originalni request-hash se proverava pre terminalnog AGREEMENT_CONTENT_EXPIRED / 55000 odgovora; uklonjeni uslovi se ne konstruišu iz novog retry payload-a. Postojeći RLS readCommand zadržava minimalnu potvrdu predloga izmene.

Izvoz dodaje coreRetention postojećim Agreement/response skupovima i čuva njihove tačne vlasničke filtere. Ukupan runtime katalog ostaje 78 dataset-a. Source scope i mutation certificate nisu korisnički izvozni podaci. Retention status prelazi na V6 sa šest izvršnih dataset ugovora.

## Povezana kvalifikacija

Redosled sedam SQL izvora, preimage i potpuni potpisi nalaze se u review-input.json.

behavior.test.cjs ima osam smislenih scenarija: autoritet/ACL/cene, kanonski UTC sat, integralna minimizacija i aktivan sibling, konkretne zaštite, pogrešan pokušaj/izvor/certifikat, stvarnih 100 izmena i nastavak, 100 zaštićenih roditelja i nezavisan kasniji subjekt, te MESSAGE/CORE/AF-D22/CLOSED životni ciklus.

Isti postojeći prepareWithDatabase bootstrap omogućava PGlite ili nezavisno vlasnički potvrđen native transport; nema nove biblioteke ili DB protokola. Izlaz USKOCI_AGREEMENT_CORE_PROOF sadrži stvarne rezultate, originalne workspace/page/group/RLS/application odgovore, oba originalna expired error-a, izvoz i potvrđen rollback 844 → 827 → 812 → 797. Klijentski testovi čitaju te originalne odgovore, bez sintetičkog pozitivnog rekonstruisanja.

Primer:
    USKOCI_AGREEMENT_CORE_PROOF=/tmp/agreement-core.json node --test --test-reporter=tap scripts/lab/r10-agreement-core-20261214/behavior.test.cjs

Ovaj paket ne poziva hosted servise, ne aktivira produkciju ili trajni source seal i ne tvrdi fizičko brisanje Storage bajtova. Budući konsolidovani izvor, export digest i konfiguracija vezuju se tek za stvarne rezultate kvalifikacije.
