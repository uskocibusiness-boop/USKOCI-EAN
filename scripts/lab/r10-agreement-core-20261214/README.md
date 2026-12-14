# AGREEMENT_CORE — postojeći rok od 3 kalendarske godine

Status: drugi povezani run 49241807125 potvrdio je pet od osam CORE scenarija, strukturnu spremnost i ugnježdeni rollback. Tri scenarija pala su na dve konkretne SQL granice opisane ispod. Izvori su precizno ispravljeni; sledeća kvalifikacija još nije izvršena i nema tvrdnje o potpunom CORE runtime PASS-u.

Paket se primenjuje posle tačno pregledanog unfinished-upload izvora sa 827 rutina. Njegov prethodnik od 812 rutina sada je vezan za stvarni uspešni native run 49232904780 iz izvora deb8939ea8dd3b775572206c6c7ed0efa90854b5. Originalni 46-člani artifact, generisani SQL, puna provenance i konfiguracioni source contract sačuvani su u commit-u 7fbfcd3b94252e3c6658fdf5c784f6bcb8bd52f1. Koristi se upravo kvalifikovani owner fixture/transport; isti šestofajlni SQL replay nad 797 ostaje proverljiv. Arhiviranje nije novo izvršenje, a uspeh prethodnika nije tvrdnja o CORE ili unfinished runtime uspehu. Deklariše 17 novih i 21 promenjenu rutinu, ukupno 844, uz istih 170 relacija i 160 tabela. Ne menja zamrznuti Agreement812 paket niti prethodno odobrenih 15 pravila.

## Precizna korekcija prvog preflight-a

CORE proširuje postojeći closure_guard_owned_write za potvrđenu minimizaciju. Prvobitni paket nije osvežio tri stroga body MD5 pina tog trigger-a unutar retention_ai_source_ready, pa je postojeći o10_enable_source ispravno odbio pripremu. Sada produkcioni integracioni izvor menja samo te tri očekivane vrednosti sa f13117fd601dcb82de423b78f25acb4f na b16762632a542275c96ca8153b27c7ce, iz tačnog pregledanog CORE tela. Sve strukturne, ACL i trigger-event provere, kao i stari zatvoreni završni source-digest literal, ostaju identični. Nema oslabljenog fixture-a, trajne aktivacije ili izmene zamrznutog812/827 izvora. Broj 305 potrebnih source potpisa ostaje isti; readiness funkcija ostaje izvan svog digest ciklusa, po postojećem ugovoru.

U istom pregledu pronađen je zaseban ugnježdeni rollback problem: CORE već vrati zatvoreni 827 izvor, pa nasledni restore ne sme drugi put da potroši isti privremeni admission zapis. Eksplicitni sourceAlreadyRestored parametar dopušten je samo uz false readiness i praznu backup tabelu. Podrazumevani restore ostaje isti; nema hvatanja ili skrivanja STRICT greške. Pune katalog provere na svakoj granici 844 → 827 → 812 → 797 ostaju obavezne.

## Precizne korekcije drugog izvršavanja

Originalni run 49241807125 / job 151489885889, izvor b602cd0fb921a3e382f290ca7b212bb18b1c4eee, sačuvan je kroz originalni log f2a3585af75f39c072b078b02307806b968572bd. Dva scenarija naišla su na 42P18: četiri response scope grane koriste samo drugi parametar snapshot upita, pa prvi nije imao SQL tip. Fixture sada izričito zadaje uuid tip prvom parametru, uz svih istih 14 tačnih scope izraza.

Stvarni batch od 100 promena zatim je otkrio nedostajuću schema integraciju: executor vraća WAITING/ROWS_REMAIN, ali nasleđeni last_code CHECK nije dopuštao taj rezultat. CHECK sada dodaje taj jedan kod samo za dataset AGREEMENT_CORE. Svi prethodni kodovi, stvarni limit od 100 izmena, novi pokušaj, idempotentni rezultat i poslovna očekivanja ostaju isti. Ovo nisu izmene očekivanja radi zelenog testa.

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

## Treći stvarni scoped prolaz i tačni klijentski ulazi

Run `49244917251` potvrdio je svih 8 CORE SQL scenarija i TypeScript. Dve Agreement klijentske provere otkrile su nesaglasne testne pretpostavke: kompaktni postojeći RPC nema `needId`/`applicationId`, a test je koristio očekivanja workspace-a; probni proposal ključ imao je tekstualni prefiks, dok stvarni lokalni Agreement journal zahteva UUID. Poređenje sada koristi originalni dokument svake RPC površine, a fixture prosleđuje stvarni UUID još pri prvom SQL upisu. Pozitivni SQL izlazi se ne menjaju niti rekonstruišu. Posebni Application ključ ostaje tekstualan prema njegovom sopstvenom ugovoru. Produkcioni SQL, mapper i journal nisu menjani radi ovih testnih pretpostavki. Novi klijentski PASS tek treba dokazati.
