# Pretraga mesta i provera pina

Za zadatak u Srbiji autor potvrđuje svaku stanicu zasebno. Mala mapa u razgovoru i uvećana mapa koriste isti pin. **Odobravanje pretrage, potvrda mesta i objava zadatka su tri odvojene radnje.**

## Šta se šalje i kada

[Izbor u razgovoru](../src/interview/map-choice.tsx) važi za jedan nalog na jednom uređaju. Menja se u meniju **Mesto na mapi**. Tok je zajednički za Android i iOS. Dozvola telefona za pristup trenutnoj lokaciji odvojena je od pretrage. Traži se pri izboru sopstvenog položaja. Za traženje adrese iz poruke i ručno biranje mesta GPS nije potreban.

| Izbor | Obrada |
| --- | --- |
| Još nema odluke | Aplikacija nudi izbor pri slanju prepoznate adrese ili odgovora na pitanje o mestu. Pozdrav i uključivanje mikrofona ne upisuju odluku. Samo kucanje i otvaranje izbora ne pokreću pretragu. |
| Ručno označavanje | Grad ili naselje mogu se naći u [lokalnom imeniku](./places.md). Korisnik pomera pin i potvrđuje ga bez automatskog slanja servisu LocationIQ. U uvećanom prikazu može odvojeno odobriti pretragu teksta ili proveru pina. |
| Uključena pretraga | U [razgovoru za zadatak](./interview.md) Google Gemini može dobiti adresu iz tekuće poruke i dozvoljene istorije istog nacrta. Adresu može ponoviti autoru. Opoziv štiti i privatni odgovor koji sadrži mesto. LocationIQ dobija izdvojen naziv ulice ili objekta sa mestom. Kada korisnik promeni pin na maloj mapi, aplikacija po smirivanju mape može poslati nove koordinate na proveru. |
| Radni profil | Korisnik bira imenovana područja ili centre i radijus. Pretraga adrese u razgovoru i mala mapa zadatka nisu deo ovog toka. |

Prikaz [mape](./maps.md) je odvojen od pretrage. MapLibre učitava delove karte iz OpenFreeMap prema vidljivom području. Ručni izbor stoga ne podrazumeva rad čitave mape bez mreže. U sloj sa markerima za prikaz zadatka ne ulaze ulica ni uputstva za dolazak.

## Od predloga do potvrđenog mesta

[Mala mapa](../src/interview/conversation-map.tsx) prati sledeću nepotvrđenu stanicu. Ako je poznat samo grad, razgovor traži bliži podatak. Mogućnost ručnog označavanja ostaje dostupna. Naziv grada nije dokaz da je traženo mesto u njegovom centru.

Za približan prikaz aplikacija koristi [lokalni imenik](../src/interview/pick-area.ts) i, uz odobrenje korisnika, rezultate pretrage. Lokalni imenik obuhvata i ranije upisane delove Novog Sada, gradske opštine i naselja uz odgovarajuću opštinu. Pokrivenost zavisi od podataka. Za kraj koji imenik ne poznaje dovoljan je odgovarajući javni rezultat pretrage u navedenom gradu. Ime kraja ili položaj okvira ne potvrđuju adresu.

- Ako je server već obradio upit, mapa koristi sačuvani ishod po rednom broju stanice. Pretraga pri otvaranju ostaje moguća za stariji nacrt koji ima upit bez rezultata i uključenu pretragu.
- Jedan proveren rezultat nudi pin za pregled. Ako postoji samo područje, mapa prikazuje taj kraj bez potvrđenog pina. Dva do pet različitih pogodaka mogu da se prikažu uz odgovarajuću stanicu. Za izričito navedeno mesto [provera naziva](../supabase/functions/_shared/places/names.ts) važi i u razgovoru i na velikoj mapi. Dodir rezultata menja kadar. Korisnik bira tačku i potvrđuje je.
- Neodređen rezultat, neusklađeni nazivi ili prekid pretrage ostavljaju mogućnost da korisnik dopuni poruku ili sam označi mesto. Redosled potvrda ne čini neuspelu pretragu odredišta uspešnom.
- Promena položaja poništava prethodnu potvrdu tog položaja. [Obrada pomeranja](../src/interview/map-suggestions.ts) čeka 650 ms i zanemaruje zakasneli odgovor pri promeni izbora ili zatvaranju prikaza. Odgovor za susedni objekat ne pomera pin.
- Za rutu od 1 do 12 stanica nepotpun izbor ostaje na uređaju. `drafts.points` šalje sve potvrđene tačke redom uz verziju nacrta. Odabrani pin i provereni naziv imaju prednost nad ranijim predlogom.

## Ugovor

[Edge funkcija geo](../supabase/functions/geo/index.ts) prihvata POST sa JSON telom do 4.096 bajtova. Potrebni su važeća sesija, uključena serverska pretraga i `confirm:true`. [Ista obrada](../supabase/functions/_shared/places/geo.ts) služi i za upit iz razgovora. Svaki odlazni zahtev prethodno prolazi proveru naloga, tržišta i kvote preko `uskoci_geo_step` u koraku `BEGIN`.

| Radnja | Ulaz uz potvrdu | Odgovor |
| --- | --- | --- |
| Pretraga | `mode:"SEARCH"`, `text` od 3 do 200 znakova | Do pet različitih rezultata u `candidates`, sa nazivom i koordinatama. Uz `inline:true` jedini pogodak može odmah imati i `verified`. |
| Provera pina | `mode:"REVERSE"`, brojevi `latitude` i `longitude` | `resolutionId`, `placeId`, izvorne koordinate, `city`, `area` i `label`. Uz `inline:true` može se vratiti i `privateLabel`. |

`label` služi za prikaz rezultata osobi koja traži mesto. Za `city` i `area` koriste se posebna polja naselja i dela naselja. Ulica i broj ili kratak naziv objekta mogu se izdvojiti u `privateLabel`. U koraku `RESOLVE` baza vezuje privremenu potvrdu za vlasnika, tržište, mesto i položaj. [Pri čuvanju](../supabase/migrations/20261220144455_private_confirmed_labels.sql) baza preuzima privatni naziv iz sopstvenog zapisa. Tekst koji klijent sam pošalje u tom polju ne prihvata se kao dokaz. Napomena za dolazak ostaje zasebna.

## Čuvanje i vidljivost

- Privatni nacrt autora može sadržati [upite i predloge](../supabase/migrations/20261220144800_private_map_search.sql) u `facts.mapRequest`, uključujući još nepotvrđene koordinate i kratku adresu. Potvrda svih tačaka, objava ili brisanje nacrta uklanja ovo polje. Izvorna poruka ostaje u ličnoj istoriji do njenog brisanja.
- `previews` čuva samo nazive i položaje za prikaz. [Rok predloga](../supabase/migrations/20261225231001_clear_route_choices.sql) je 55 minuta. Ispravka uklanja upit, rezultat i preglede iste stanice. Zadržan pregled čuva prvobitni rok. Pri novoj pretrazi stare liste se ne kopiraju pod novi rok. Pomoćnik ne dobija odgovore geokodera iz ovog polja.
- [Privremena potvrda](../supabase/migrations/20261220110735_verified_location.sql) važi 60 minuta. Istek potvrde sam po sebi ne briše kopiju predloga u nacrtu. Zakasnela potvrda može zahtevati novu proveru ili ručni izbor. Već sačuvana tačka može se ponovo koristiti uz isti dokaz, mesto i koordinate.
- Javna kartica, pretraga i detalj za druge korisnike prikazuju mesto, deo naselja kada je poznat i [približnu tačku](../supabase/migrations/20261220112609_public_pin_precision.sql). Odstupanje je do 50 m. Tačka može biti vrlo blizu stvarnoj lokaciji. Vlasnik radnog profila vidi spisak usluga, područja i eventualne centre sa radijusom. Za druge korisnike ti podaci izostaju iz odgovora baze.
- Autor vidi tačne tačke u svom zadatku. Izabrani izvršilac ih dobija u [detalju dogovora](../supabase/migrations/20261220102733_agreement_closure_view.sql) dok dogovor traje i pristup je dozvoljen. Sama prijava ne daje to pravo. Posle završetka, prekida ili blokiranja, novo čitanje izvršiocu ne vraća tačnu adresu, pin ni napomenu. Već viđene podatke nije moguće povući sa tuđeg uređaja.
- Lični izvoz obuhvata sopstvene nacrte i sopstvene objavljene tačke. Brisanje istorije ne uklanja potvrđeno mesto objavljenog zadatka. Za [brisanje naloga](./privacy.md) važe i pravila čuvanja dokaza o otvorenom sporu.

## Granice i provere

[Adapter](../supabase/functions/_shared/places/geo-provider.ts) ograničava trajanje pojedinačnog mrežnog zahteva na 6,5 s i odgovor na 128 KiB. Upiti u jednom odgovoru pomoćnika dele rok od 4 s. Samostalni poziv vraća `GEO_RETRY` pri nedostupnosti, `GEO_UNRESOLVED` bez valjanog rezultata ili `RATE_LIMITED` pri prekoračenju kvote. Ne upisivati upite, koordinate ili pune mrežne adrese zahteva u dnevnike.

U [probnom režimu](../supabase/migrations/20261221175501_geo_trial_usage.sql) nema posebne dnevne granice od 100 po korisniku. Ostaju prijavljena sesija, 15 poziva u minutu po nalogu i zajednički budžet od 2 u sekundi, 60 u minutu i 5.000 za poslednja 24 sata po bazi. Pretraga i provera pomerene tačke dele isti budžet. U drugim režimima dnevni prag ostaje. [Lokalna provera](../tests/database/95_geo_trial_usage.sql) koristi lažne podatke i ne poziva servis.

Pre uključivanja sa stvarnim podacima proveriti obaveštenje o obradi lokacije, rokove čuvanja, dozvoljenu upotrebu i navođenje izvora. Aplikacija prikazuje [Search by LocationIQ.com](https://locationiq.com). Lokalne kvote ne potvrđuju kapacitet ugovorenog plana.

[Provere pretrage](../tests/places/geo.test.mts), [male mape](../tests/places/map-suggestions.test.mts) i [predloga iz razgovora](../tests/interview/map-search.test.mts) koriste izmišljene primere. SQL ugovori [60](../tests/database/60_pin_precision.sql), [66](../tests/database/66_private_confirmed_labels.sql) i [67](../tests/database/67_private_map_search.sql) pokrivaju približan pin, prava na adresu i ispravku stanice. Na oba sistema odvojeno proveriti prikaz, prekid veze i povratak u aplikaciju.
