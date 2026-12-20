# Razgovor za zadatak i radni profil

U oba toka [Edge funkcija](../supabase/functions/interview/index.ts) poziva Gemini za svaku novu prihvaćenu poruku. Gemini vodi razgovor, tumači izmene i bira usluge. Rezultat sadrži tačan tekst za prikaz, stanje razgovora i promene polja. Ni aplikacija ni server ne sastavljaju odgovor umesto modela. Uvod, oznake dugmadi, prekid veze, prijava neprimerenog odgovora i provera fotografija pripadaju interfejsu.

## Ceo katalog i dva nivoa keširanja

Baza pri početku koraka poredi broj verzije sa onim koji je Edge već učitao. [Okidači](../supabase/migrations/20261220121753_interview_snapshot.sql) održavaju potpunu sliku čvorova i sinonima u istoj transakciji. Nepromenjen sadržaj zadržava broj. Svaki poziv drži svoju sliku do kraja. Sporiji prethodni odgovor ne može da pregazi noviju sliku.

[Indeks](../supabase/functions/_shared/interview/catalog.ts) uređuje sve čvorove po trajnom ID-u. U [sistemski deo zahteva](../supabase/functions/_shared/interview/gemini.ts) ulaze zajednička pravila, sva uputstva za trenutnu ulogu i svaki čvor sa rednim brojem, roditeljem, vrstom, nazivom i načinima rada. Redni broj važi samo u toj slici. Stalni ID-evi i registar dodatnih naziva ostaju na serveru. Potpun početni katalog ima koren, 45 grupa i 323 usluge. Nova grana ulazi posle prihvatanja nacrta, odmah za oba toka.

Stalni deo može se ponovo koristiti kroz [implicitni Gemini keš](https://ai.google.dev/gemini-api/docs/caching). Ne pravimo zaseban plaćeni objekat za čuvanje razgovora. Promenljivi deo sadrži vreme, prethodne činjenice, najviše osam poslednjih poruka i tekuću poruku, uz zaštitu kontakata i privatnih podataka. Za fotografije i potvrđene tačke prosleđuju se brojevi. Modelu za razgovor se ne šalju ulične adrese, putanje fotografija ni koordinate pina. Provera sadržaja slike je zaseban postupak sa saglasnošću.

Google prijavljuje stvarno ponovo iskorišćene ulazne tokene u `cachedContentTokenCount`. Izostanak polja čuvamo kao nepoznat ishod. Keširani tokeni ulaze u ukupan broj ulaznih tokena samo jednom.

## Tok i nadležnosti

- Uloga `NEED` priprema jedan zadatak. Vreme koje model navede tumači se u zoni tržišta, sa proverom lokalnih datuma, praznina i ponovljenih sati. Mesto se potvrđuje na mapi. Potvrda može promeniti naselje iz razgovora. Iznos se čuva u stotim delovima valute.
- Uloga `WORKER` može izabrati više usluga, isključiti uže grane i uneti imenovana područja ili radijus. Registar dodeljuje ID samo izričito izabranom području. Nova usluga je predlog sa roditeljem i putanjom. Dve istovremene potvrde iste putanje dobijaju isti ID.
- `ASK` može sačuvati delimične vrednosti. `READY` otvara pregled. Osoba potvrđuje objavu, izbor fotografija ili aktiviranje profila. Odgovori `BLOCK` i `REVIEW` čuvaju prethodne podatke bez dodavanja predložene grane.
- Izmena iz pregleda nosi polje i po potrebi indeks usluge ili stanice. Server traži isti nalog, ulogu i reviziju. Promena lokacije beleži se na odgovarajućem paru poruka, bez traženja imena naselja u kasnijem tekstu.

## Pouzdanost i provera

[Jedan zahtev](../supabase/migrations/20261220120303_gemini_interview_only.sql) ima samo jednu rezervaciju i jedan poziv dobavljaču. Pri prekidu se čita status istog pokušaja. Novi pokušaj pokreće korisnik. Bez dozvoljenog modela, punog kataloga ili važećeg odgovora nema sačuvane poruke pomoćnika. Važeća potrošnja se evidentira i kada rezultat ne prođe proveru. Starije nepotvrđene odgovore čuvamo za istoriju i prijave, izvan aktivnog razgovora i konteksta.

Za probni udaljeni projekat potrebni su serverski `GEMINI_API_KEY`, `USKOCI_INTERVIEW_MODEL` i odgovarajući omogućeni zapis u `private.model_limits`. Lokalna baza ne šalje poruke spoljnom dobavljaču. `npm run check` proverava ugovor na simuliranim odgovorima. `node tests/interview/catalog-race.mts` proverava oba redosleda konkurentnog upisa u izdvojenom kontejneru. SQL provere 34, 47, 62 i 63 obuhvataju verzije, obnavljanje, obračun i promene kataloga. Tačnost klasifikacije, stvarna brzina i upotreba Google keša mere se odvojeno na ovlašćenom serveru.
