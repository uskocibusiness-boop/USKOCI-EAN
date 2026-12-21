# Razgovor za zadatak i radni profil

U oba toka [Edge funkcija](../supabase/functions/interview/index.ts) traži od Google Gemini da protumači novu poruku, izabere usluge i napiše odgovor. Aplikacija prikazuje tekst modela i nudi pregled. **Nacrt je privatan. Objavu zadatka ili aktiviranje profila uvek potvrđuje korisnik.** Uvod, oznake dugmadi, prekid veze, prijava neprimerenog odgovora i provera fotografija pripadaju interfejsu.

## Dve uloge

### Zadatak (`NEED`)

Jedan objavljeni zadatak ima jednu uslugu i jedan način rada. Dok osoba još bira, usluga u nacrtu može ostati bez načina. Gemini pita samo za smislen izbor kod posla koji se može obaviti na oba načina. Naslov i opis treba da sačuvaju predmet posla, obim, materijal i očekivani rezultat. Vreme, broj izvršilaca, cena i mesto imaju posebna polja. Broj predmeta ne određuje broj ljudi. Autor može tražiti ponude ili zadati ukupnu cenu, cenu po osobi ili satnicu po osobi. Satnica zahteva trajanje posla. Iznosi se čuvaju u stotim delovima valute.

[Provera odgovora](../supabase/functions/_shared/interview/response.ts) tumači datume u vremenskoj zoni tržišta. Proverava nepostojeće i ponovljene sate i da li trajanje staje u dogovoreni termin. Fleksibilan termin može imati početnu ili krajnju granicu. Izostanak vremena ili iznosa ostavlja pitanje otvorenim. Gemini tumači izjavu i šalje promene. Za cenu, termin i trajanje nema izdvajanja ili provere citata. Izričito uklanjanje je odvojeno od polja bez odgovora. Model na osnovu potvrđenih podataka i razgovora sastavlja opis.

Za rad na lokaciji autor potvrđuje položaj svake stanice na [mapi](./geo.md). Za rad na daljinu nema pina. Ako je za rad potreban fizički predmet, razjašnjava se slanje ili grad lične predaje. Grad predaje može biti prikazan u zadatku. Ulicu i pristupne podatke treba izostaviti iz tog polja.

### Radni profil (`WORKER`)

Profil može sadržati više usluga, oba načina rada i izričita izuzeća. Svaka usluga nosi izjavljeno svojstvo pružaoca. Rad preko firme je poslovni rad. Status se ne preuzima od druge usluge i ne pretpostavlja iz zanimanja. [Izmena usluga](../supabase/functions/_shared/interview/worker-changes.ts) odnosi se na redosled pre te poruke. Izmena jedne ponude zadržava ostale. Brisanje zahteva izričito označenu stavku. Kratak opis je neobavezan. Profil ne traži broj ljudi, termin ni cenu zadatka.

Usluge na lokaciji dele [područje rada](../supabase/functions/_shared/interview/coverage.ts). Osoba može izabrati Vojvodinu, celu Srbiju ili više pojedinačnih mesta. Registar proverava nazive na tržištu naloga i dodeljuje trajne oznake. Kod mesta istog imena može biti potrebna opština. Radijus od 1 do 500 km koristi se samo kada ga osoba izabere, uz najviše 12 ručno potvrđenih centara. Drugim korisnicima vidljiva su imena područja i eventualni radijus. Tačne centre vidi vlasnik. Profil koji nudi samo rad na daljinu nema područje na mapi.

## Unos i obrada lokacije

Na Androidu i iOS-u važe ista pravila razgovora. [Diktiranje](./dictation.md) prvo popunjava polje koje osoba može ispraviti. Tek slanje pokreće obradu poruke.

1. Aplikacija šalje tekst serveru. Server čuva izvorno pitanje u privatnoj istoriji autora. [Zaštita teksta](../supabase/functions/_shared/moderation/privacy.ts) primenjuje se na sadržaj izdvojen za model. Filter ne može pouzdano prepoznati svaki oblik adrese u slobodnom tekstu.
2. Bez dozvole za pretragu i uvek u radnom profilu filter izostavlja prepoznate adrese. Pri ručnom izboru u zadatku pomoćnik upućuje na mapu. `offerAddress` označava da je izbor otvoren i ne daje dozvolu za pretragu.
3. U zadatku sa uključenom pretragom (`locationAllowed`) model može dobiti ulicu, broj ili orijentir iz tekuće poruke. Filter i dalje uklanja prepoznate telefone, imena, šifre i uputstva za ulazak. Za svaku stanicu Gemini izdvaja naziv za pretragu. Kod srpskih orijentira dopušten je i nominativ istog naziva iz poruke. Broj i nastavak adrese moraju odgovarati izvornom podatku. Provera ne pogađa ime mesta niti samostalno dodaje broj.
4. Uz `inlineLookup` server obrađuje [predloge mesta](../supabase/functions/_shared/interview/map-search.ts) u istom koraku. Servisu LocationIQ šalje se izdvojeni upit sa mestom. Ako nema pouzdanog rezultata ili ih ima više, server može prikazati jedno od pitanja koja je Gemini već napisao u tom odgovoru. Dopuna se vezuje za odgovarajuću nerazjašnjenu stanicu. Za nedostupnu pretragu Gemini može da pozove korisnika da sam označi mesto. Za promašaj ili više mogućih mesta može da traži pojašnjenje. Poruka za pronađenu tačku sme da se prikaže tek po uspešnoj pretrazi. Provera privatnosti važi za odgovor koji zaista ide u razgovor.
5. `mapRequest` i `suggestions` služe za privatni pregled. Sledećem pozivu modela prosleđuju se redni brojevi stanica za razjašnjenje i broj potvrđenih mesta. Dok važe svi predlozi model dobija samo oznaku `PROPOSED`. Posle odluke korisnika dobija `CONFIRMED`. Kod dopune posla pre potvrde Gemini ponovo određuje sledeći korak. Koordinate pina, privatne napomene i sirovi odgovori geokodera nisu polja zahteva za model. Prethodne poruke prolaze ponovnu obradu bez izuzetka za adresu. Korisnik može da pošalje do šest fotografija uz trenutnu poruku o zadatku, i bez teksta. [Čitanje privatnih slika](../supabase/functions/_shared/media/private-jpeg.ts) proverava redosled, veličinu, format i sažetak datoteka iz potvrde baze. Zajedno mogu imati do 12 MiB. Gemini prima slike u istom zahtevu. Stare slike se ne šalju ponovo. Slike za javnu objavu korisnik zasebno bira iz galerije u pregledu. Korisnik vidi obaveštenje pre dodavanja. [Provera za objavu](./photo-review.md) počinje po dodavanju slike u pregled i odvojena je od samog razgovora.

## Pregled i objava

- `ASK` čuva delimične vrednosti. `READY` otvara pregled i kada autor još treba da izabere tačno mesto. Ako je sve ostalo spremno, ručna potvrda pina ne zahteva novu poruku modelu. `BLOCK` i `REVIEW` zadržavaju prethodne podatke bez prihvatanja predloženih izmena.
- Izmena iz pregleda nosi polje i po potrebi indeks usluge ili stanice. Server proverava isti nalog, ulogu i verziju. Promena lokacije vezuje se za odgovarajući par poruka. Naknadna promena cene ne predstavlja izbor novog mesta.
- Za objavu se koriste izričito odabrane fotografije i posebno potvrđene tačke. Javna mapa prikazuje približne lokacije. Potvrđenu adresu i napomenu dobija izabrani izvršilac u detalju aktivnog dogovora, uz važeće pravo pristupa. Sama prijava ili razmena poruka ne daje pristup tim poljima.
- Privatni razgovor o prijavi odvojen je od razgovora sa pomoćnikom. Autor može prvi pisati i pre izbora. Tekst, fotografije i glasovne poruke koje osoba sama pošalje sagovorniku mogu otkriti ono što sadrže. Ne treba ih koristiti za slanje šifara za ulazak ili adresa pre dogovora.

## Katalog i kontekst

[Okidači](../supabase/migrations/20261220121753_interview_snapshot.sql) održavaju potpunu sliku kataloga u transakciji koja menja stablo ili nazive. Nepromenjen sadržaj zadržava broj verzije. [Indeks](../supabase/functions/_shared/interview/catalog.ts) uređuje čvorove po trajnom ID-u. Redni broj koji model koristi važi samo za tu verziju. Početni katalog ima koren, 45 grupa i 323 usluge. Gemini bira jedan čvor putem `ref`. Ako usluga nedostaje, navodi i niz `path` koji počinje odmah ispod tog čvora. Nova grana je predlog do prihvatanja nacrta. Dve istovremene potvrde iste putanje dobijaju isti ID.

[Zahtev za model](../supabase/functions/_shared/interview/gemini.ts) sadrži pravila, ulogu i celo stablo. Promenljivi deo nosi vreme, poznate podatke, najviše osam poslednjih poruka i tekući unos. Kada je zahtev prevelik, prvo se izostavljaju najstarije razmene. Poznati podaci i tekući unos ostaju. Ponovna upotreba stalnog dela beleži se kroz `cachedContentTokenCount` kada je polje dostupno. Ti tokeni se računaju samo jednom.

## Pouzdanost i provera

[Jedan pokušaj](../supabase/migrations/20261220120303_gemini_interview_only.sql) ima najviše jednu rezervaciju i jedno generisanje odgovora. Ako gruba procena po broju bajtova prelazi granicu, moguće je zasebno merenje javnog dela uputstva i stabla. Sadržaj razgovora i fotografije ne idu na merenje. Rezultat se kratko zadržava u memoriji za isti model i istovetno uputstvo. Pretrage mesta imaju zasebnu kvotu. Posle prekida aplikacija proverava ishod istog pokušaja. Novi pokušaj pokreće korisnik. Bez dozvoljenog modela, potpunog kataloga ili ispravnog odgovora nema nove sačuvane poruke pomoćnika. Potvrđena potrošnja se evidentira i kada rezultat ne prođe proveru.

Za rad modela potrebne su serverska konfiguracija i dozvola u `private.model_limits`. Lokalne provere koriste simulirane odgovore. [Testovi razgovora](../tests/interview) obuhvataju i odluku o adresi, dopunu više stanica, ispravke profila i oporavak po prekidu. SQL provere 34, 47, 62, 63, 66 i 67 pokrivaju verzije, obračun, katalog i granice pristupa lokaciji. Pouzdanost stvarnog tumačenja, brzina i potrošnja proveravaju se odvojeno u ovlašćenom okruženju.
