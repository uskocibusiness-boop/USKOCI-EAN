# Obaveštenja u aplikaciji i na telefonu

## Granice pristupa

`private.notify(recipient,kind,data,dedupe_key)` priključuje se poslovnoj transakciji. Jedinstveni par primaoca i ključa izvora sprečava duplikat. Podaci nose strogo ograničen skup UUID oznaka i po potrebi rok `expiresAt`. Izostaviti tekst, adresu, ime i broj telefona. Isti ključ nikada ne koristiti za dva različita događaja.

| Sloj | Uloga |
|---|---|
| `private.alert_events` | Privatna istorija. Polje `read_at` prati čitanje korisnika |
| `private.preferences` | Vrste dozvoljenih obaveštenja i vreme pauze u zoni tržišta naloga |
| `private.push_devices` | Verzija registracije instalacije vezana za živu sesiju. Jedna instalacija ima jednog vlasnika |
| `private.push_queue` | Jedan posao za događaj, na najskorije prijavljenom važećem uređaju |
| `private.push_attempts` | Redni broj, vreme i ishod pokušaja, uključujući odvojenu potvrdu provajdera |

Tabele nemaju direktan pristup iz mobilne aplikacije. Podatak o instalaciji zaštićen je nasumičnom vrednošću u SecureStore-u. Baza čuva njen sažetak. Posle odjave uklanja se registracija vezana za sesiju. Promena vlasnika ili tokena poništava stare pokušaje. Token je dostupan samo pri ovlašćenoj predaji transportu. Nikada ga ne upisivati u logove, izvoze za korisnike ili analitiku.

### Promena naloga i obnova instalacije

Pre isporuke ovog klijenta potrebna je [migracija za dodelu uređaja](../supabase/migrations/20261221180501_push_assignment.sql). `alerts.device` prima `installationKey`, a aplikacija proverava odgovor na osnovu naloga, sesije i baš te instalacije. Ključ ostaje izvan keša upita. Starijem klijentu ostaje čitanje po sesiji. `alerts.register` i `alerts.unregister` pri uspehu vraćaju `id` naloga i `enabled`.

Na istom telefonu promena naloga menja generaciju registracije i vraća pregled na `SUMMARY`. Ako se isti Expo token pojavi uz drugi ključ instalacije, server obustavlja sporne rute i vraća `{"enabled":false,"error":"DEVICE_UNAVAILABLE"}`. Rezultat se čuva uz zahtev. Ponavljanje istog zahteva ne premešta registraciju. Prethodno predate poruke se ne mogu povući od provajdera.

Obaveštenja ostaju dostupna u aplikaciji. Novi token omogućava oporavak. Ako je nakon ponovne instalacije prethodna sesija i dalje aktivna na korisnikovom nalogu, korisnik može otvoriti „Aktivne sesije“. Opcija „Završite ostale sesije“ odjavljuje taj nalog sa svih drugih uređaja i traži zasebnu potvrdu. Po uklanjanju prethodne registracije korisnik može ponovo uključiti obaveštenja na ovom telefonu. Raniji događaji se ne prenose na novu registraciju. Poruka o neuspehu ne prikazuje podatke drugih korisnika.

## Uključivanje na serveru

1. Primenite istoriju migracija redom prema [lokalnom uputstvu](local.md). Glavna šema je `20261220072337_alerts.sql`. Razgovori uvode prisustvo i proveru prava. `20261220073244_alert_relevance.sql` dodatno isključuje zastarele prilike i izbore. Proverite najnoviji `private.alert_target_allowed` pri svakoj dopuni domena. Bez veze sa ovlašćenim odredištem događaj se ne otvara.
2. Poziv odbacuje blokiranog učesnika. Pre slanja se ponavljaju provere dozvole, registracije, čitanja, vidljivog razgovora, roka i prava na odredište. `SELECTION` ima prednost u redu i odmah otvara Dogovor. Ne zahteva dodatno prihvatanje. Rok predaje push-a ograničen je na šest sati za izbor, dva sata za poruku i sat za ostale događaje. Ako poslovni rok ističe ranije, on ima prednost. Za `REMINDER` pošaljite `expiresAt` sa vremenskom zonom.
3. Postavite `push` uz `verify_jwt = true`. Zadržite `SUPABASE_SERVICE_ROLE_KEY` samo u funkciji. Slanje zahteva odgovarajući HTTPS projekat i izričito uključivanje u jednom od dva režima. Za podešavanje kroz okruženje funkcije postavite `USKOCI_PUSH_ENABLED=true`. Za upravljanje kroz bazu pogledajte [jednokratni poziv](#jednokratni-poziv-iz-baze).
4. Podrazumevani Expo režim traži `EXPO_ACCESS_TOKEN`. Samo ako ste proverili da povezani Expo projekat radi bez dodatne autorizacije, možete izričito postaviti `USKOCI_PUSH_AUTH=standard` bez tog tokena. Nesaglasna podešavanja zaustavljaju preuzimanje. Proverite FCM za Android i APNs za iPhone po paketu i potpisu. [Uputstvo za Expo](https://docs.expo.dev/push-notifications/sending-notifications/).
5. Direktni poziv radnika radi uz posebno zaglavlje `x-uskoci-job` sa tajnom `USKOCI_PUSH_JOB_TOKEN` od najmanje 32 nasumična znaka i važeće ovlašćenje za mrežni prolaz. Za izdvojeni rad iz baze izaberite [jednokratni poziv](#jednokratni-poziv-iz-baze). Oba načina traže POST bez parametara i prazno telo ili `{}`.

## Kada se obrađuju događaji

Objava upisuje kandidate u `private.publication_matches`. Prva četiri se proveravaju odmah u transakciji objave. Ako ostane posla, odgovor sadrži `dispatchPending:true`. Klijent može zatražiti nastavak preko `match-dispatch`, koji obrađuje do 150 grupa od po 100 kandidata za istu objavu, unutar 40 sekundi. Događaj `TASK_MATCH` nastaje samo za primaoca koji i dalje ispunjava uslove.

Ovlašćeni poziv `maintenance` pokreće `tick` koji proverava do 100 preostalih kandidata, dospele podsetnike, prelaze Dogovora i objavljivanje pojedinačne ocene po isteku roka. SQL provera traje najviše devet sekundi na strani klijenta funkcije. Za [dodatno čišćenje](cleanup.md) postoji zaseban prekidač i do 15 sekundi.

Prijava i poruka mogu odmah upisati događaj i red za slanje. Realtime osvežava aplikaciju. Za isporuku na telefon treba zasebno pozvati `push`, uključujući provere potvrda i izlazak iz tihih sati. Poruka dospeva najranije posle dve sekunde. Dok je razgovor otvoren, ostaje odložena.

### Jedan pokretač po Expo projektu

1. Popišite sva okruženja i procese koji dele isti Expo projekat. Dodelite pokretanje samo jednom poverljivom serverskom procesu. Probni i produkcioni projekti treba da imaju odvojene registracije i pristupne podatke.
2. Na strani pokretača ograničite broj istovremenih izvršavanja na jedan po projektu. Ako postoji više izvršilaca, koristite zajedničko zaključavanje prema oznaci projekta. Drugi izvršilac treba da preskoči poziv dok traje prvi. Zaključavanje u memoriji jedne Edge instance ne obuhvata druge instance. SQL rezervacija štiti svaki događaj zasebno, a ukupan broj poruka po projektu zavisi od svih pošiljalaca.
3. Sačekajte završetak prethodnog HTTP poziva i ostavite najmanje sekundu razmaka pre narednog. Pri izgubljenom odgovoru izbegnite odmah ponovljen poziv. Računajte sa rokom radnika od 35 sekundi i rokom rezervacije od 60 sekundi od preuzimanja pojedine grupe. Pri prebacivanju na drugi proces isključite stari izvor poziva, sačekajte završetak tekućeg rada i tek tada predajte ovlašćenje. Kada ishod nije poznat, konzervativan razmak je 95 sekundi od poslednjeg pokretanja.
4. Proverite da se izvršavanja ne preklapaju preko zbirnih vremena početka i kraja i broja odgovora. Merite starost najstarije dospele stavke za slanje i potvrdu. Izostavite tela zahteva, tokene, identifikatore događaja i tikete. Spoljni pokretači se moraju međusobno isključiti i kad koriste različite baze.

### Jednokratni poziv iz baze

[SQL signal](../supabase/migrations/20261222014355_rs_worker_signals.sql) koristi postojeći minutni prolaz za zaostala slanja, potvrde i izlazak iz tišine. Kada se upiše spreman događaj, [pg_net](https://supabase.com/docs/guides/database/extensions/pg_net) šalje zahtev posle potvrđene transakcije. Ako aplikacija pošalje više poruka u istom trenutku, jedan poziv preuzima dospele grupe. Kratko čekanje radi grupisanja novih poruka je u funkciji. I dalje važe provera pročitane poruke, otvorenog razgovora, identiteta, dozvole i roka pri preuzimanju. Gubitak poziva ostavlja red za oporavak.

Migracija ne uključuje nijedno odredište. Posle provere imena projekta, aplikacije, saglasnosti uređaja i redova uključite samo jedan izvor po Expo projektu. U Vault-u je pod `uskoci_wake_anon` isključivo javni anonimni JWT istog projekta. Putanja servera je fiksna i izvodi se iz proverene oznake projekta. Kroz red pg_net nikada ne prolaze servisno ovlašćenje, trajna tajna radnika ili sadržaj obaveštenja.

Ovlašćeni operater posebno uključuje red `private.rs_worker_routes` za `push` sa `project_ref` i `enabled`. Za svaku putanju izaberite samo jedan režim.

- Kada podešavate okruženje funkcije, ostavite `activation` u bazi prazno (SQL `NULL`) i postavite `USKOCI_PUSH_SIGNALS=true` uz gore navedeno uključivanje i Expo pristup.
- [Podešavanje kroz bazu](../supabase/migrations/20261222021301_worker_activation.sql) namenjeno je isključivo potvrđenom Expo režimu bez dodatnog tokena. Ovlašćeni operater upisuje `activation='standard'` u taj privatni red. U okruženju tada moraju izostati `USKOCI_PUSH_ENABLED`, `USKOCI_PUSH_SIGNALS`, `USKOCI_PUSH_JOB_TOKEN`, `USKOCI_PUSH_AUTH` i `EXPO_ACCESS_TOKEN`. Svaka od tih postavki isključuje upravljanje iz baze, uključujući prazan niz i izričito isključivanje. Pre prelaska na dodatnu Expo autorizaciju zaustavite red i koristite prvi režim. Pristupni tokeni se ne upisuju u red.

U oba režima za jednokratni poziv direktni pozivi ostaju zatvoreni. Samo servis može da potvrdi jednokratni poziv u roku od 45 sekundi, jednom i samo za tu radnju. Završna potvrda koristi drugu oznaku. Oporavak čuva ranije rezervacije. Posmatrajte zbirne brojeve `offered`, `started`, `succeeded`, `failed`, `missed` i vremena. Uspešan poziv ne dokazuje da je telefon prikazao poruku. Pri promeni načina rada prvo ugasite odgovarajući red i sačekajte završetak posla. Bez proglašavanja uređaja nevažećim ako je posredi greška davalačke veze.

### Grupno slanje i potvrde

Pre postavljanja novog radnika potrebna je [migracija za grupe](../supabase/migrations/20261221165501_push_batches.sql). Jedan prolaz ima dva nezavisna toka i najviše dva istovremena zahteva. `send_batch` preuzima najviše 10 grupa po 100, a `receipt_batch` do 12 grupa po 100 zbog kasnijih provera. Preskočene stavke takođe zauzimaju mesto. Potvrde se odnose na ranije poslata obaveštenja.

Expo prima do 100 zasebnih poruka istog projekta u jednom zahtevu i do 1.000 oznaka u zahtevu za potvrde. Radnik zadržava grupe od najviše 100 i za potvrde jer toliko SQL može da rezerviše i razreši odjednom. Pre nove grupe za slanje čeka da od početka prethodne predaje prođe najmanje 250 ms. To daje do 400 poruka u sekundi po radniku. Expo ograničava projekat na 600 u sekundi. [Expo zahtevi i odgovori](https://docs.expo.dev/push-notifications/sending-notifications/) i [ograničenje po projektu](https://docs.expo.dev/push-notifications/faq/).

Svaka poruka ima jedan uređaj, svoj jezik, dozvoljeni prikaz i rok. Redosled tiketa mora odgovarati redosledu zaista poslatih poruka. Ako se broj ne slaže, radnik upisuje `UNCERTAIN` za poslate stavke. Neispravan ili ponovljen tiket pogađa samo odgovarajuće pozicije. Provere se povezuju isključivo po oznaci tiketa. Nepostojeća potvrda ostaje `PENDING`. Prva provera dospeva nakon 15 minuta, a naknadne do 23 sata. Prijem kod FCM-a ili APNs-a ne dokazuje prikaz na telefonu. [Expo potvrde](https://docs.expo.dev/push-notifications/sending-notifications/#push-receipts).

`finish_batch` vraća ishod po rezervaciji. Ako odgovor izostane, radnik može jednom ponoviti isti upis ishoda. Izgubljeni odgovor na slanje ostaje `UNCERTAIN`. Kada izostane odgovor za celu grupu, radnik zaustavlja preuzimanje novih slanja u tom prolazu. Pri prekidu samog radnika isteklu rezervaciju slanja SQL takođe prevodi u `UNCERTAIN`, dok se provera ranijeg tiketa može ponoviti. Opoziv tokena važi samo za odbijenu verziju registracije.

Ako Expo vrati HTTP 401, 403 ili 429, oba toka prestaju da preuzimaju nove poslove i evidentiraju ishode započetih grupa. Radnik pri uspešnom evidentiranju vraća HTTP 503 uz zbirne brojeve i `stopped`. Za `CREDENTIALS` proverite ovlašćenja. Za `RATE_LIMIT` sačekajte pre novog poziva. Pojedinačna greška u uspešnom odgovoru obrađuje se po uređaju. Posle izričitog odbijanja zbog brzine SQL dopušta ukupno do pet pokušaja sa rastućim razmakom i novom proverom prava.

Jedan prolaz ima do 35 sekundi. Nova grupa traži još 15 sekundi za preuzimanje, predaju i dva eventualna upisa ishoda, uz rezervu od 250 ms za završetak. Dok vremena ima, SQL poziv dobija do šest sekundi, a predaja do deset. Preostale stavke čekaju sledeći prolaz. Zbirni odgovor sadrži `tickets` za evidentirane prijeme kod Expo, `receipts` za potvrđene predaje, `skipped` za preskočene stavke i `deferred` za ostale ishode. Poslednji broj obuhvata i konačna odbijanja, pa ne predstavlja veličinu reda.

Otpremljena obaveštenja se ne mogu pouzdano povući s drugih uređaja. Podaci za usmeravanje nose jedino `eventId`. Android koristi nasumičan `tag` za zamenu obaveštenja iz iste grupe bez otkrivanja oznake razgovora ili naloga. Grupisanje pre predaje radi u bazi za obe platforme. [Expo polja](https://docs.expo.dev/push-notifications/sending-notifications/#message-request-format)

## Uključivanje na telefonu

Za Android postavite `USKOCI_GOOGLE_SERVICES` na putanju do klijentskog JSON-a, relativnu u odnosu na koren projekta ili apsolutnu, uključujući privremenu EAS datoteku. Pre nativne pripreme `app.config.ts` proverava da lista Android klijenata sadrži tačan paket `rs.uskoci.staging` za probu ili `rs.uskoci` za Play. Datoteka samo za `.preview` i privatni ključ servisnog naloga ne prolaze. Probni paket bez datoteke i dalje radi sa sandučetom u aplikaciji.

Za stvarni prijem prethodno proverite da `USKOCI_EAS_PROJECT_ID` pripada odgovarajućem Expo projektu sa FCM v1 ovlašćenjem za isti Firebase projekat. Provera naziva paketa ne utvrđuje tu vezu. Posle promene konfiguracije ponovite nativnu pripremu za isti cilj. Serverska ovlašćenja ostaju van mobilnog paketa.

Na podržanoj instalaciji aplikacija traži sistemsku dozvolu jednom posle uvoda. Prijava i povratak iz pozadine ne ponavljaju pitanje. Korisnik može promeniti dozvolu u podešavanjima telefona. Registracija za dostavu zahteva aktivan nalog, podržan fizički uređaj, odgovarajuću konfiguraciju i dozvolu. Android od verzije 8 koristi kanal `activity`. Na iPhone uređaju traže se prikaz i zvuk. Privremeno odobrenje `PROVISIONAL` može dati tihu isporuku. [Expo obaveštenja](https://docs.expo.dev/versions/latest/sdk/notifications/) · [Android dozvole](https://developer.android.com/develop/ui/views/notifications/notification-permission).

Migracija `20261221160201_work_task_alerts.sql` uključuje preporuke zadataka za nove naloge, kao i ostale tri vrste obaveštenja. Zatečeni izbori i tihi period postojećih naloga ostaju isti. Preporuka zahteva aktivan odgovarajući radni profil i uključenu kategoriju pri objavi i pri obradi. Korisnik je menja u Podešavanjima pod Obaveštenja → Preporuke zadataka. Bez registrovanog telefona preporuka se i dalje vidi u sandučetu. Isključivanje preporuka ne uklanja odgovarajuće zadatke iz pretrage.

### Tihi sati

U Srbiji se primenjuje vreme `Europe/Belgrade`. Period može da pređe preko ponoći. Za izbor 22–07, događaj u 22 časa odmah je dostupan u sandučetu, dok obaveštenje na telefonu čeka do 7 ujutru. Pri prelasku na letnje vreme nepostojeći završetak u 02.30 prelazi na 03.00. Pri prelasku na zimsko vreme uzima se drugo pojavljivanje 02.30.

Od migracije `20261221163001_quiet_delivery.sql` događaj nastao tokom tišine čuva jednu tada važeću registraciju uređaja. Red ostaje u stanju `SUPPRESSED` sa razlogom `QUIET`. Oznaka `quiet_since` razlikuje nova odlaganja od ranije završenih stavki i događaja bez registrovanog telefona. Naknadna registracija ne pokreće staru dostavu. Promena perioda menja vreme čekanja, a isključivanje vrste obaveštenja ukida odložene isporuke te vrste.

Pri preuzimanju grupe od 100, SQL proverava do četiri puta po 25 dospelih odlaganja. Kratka grupa zato ne dokazuje da su sva odlaganja obrađena. Naredni prolazi funkcije `push` obrađuju samo još važeće i nepročitane događaje. Ponovo proveravaju nalog, sesiju i istu registraciju, prava, blokade, podešavanja i aktivnost zadatka. Rok za pokušaje od kraja tišine je do šest sati za izbor, dva sata za poruke i jedan sat za ostalo. Kraći stvarni rok događaja ostaje na snazi. Ako tišina počne pred ponovni pokušaj nakon izričitog ograničenja provajdera, taj pokušaj takođe čeka. Neizvestan ishod se ne ponavlja.

Za niz poruka u istom razgovoru prikazuje se jedno obaveštenje na telefonu za najnoviju dostupnu nepročitanu poruku, čak i kada poruke u sandučetu čine više grupa. Drugi razgovori ostaju nezavisni. Za stvarnu dostavu potrebno je pokretanje radnika `push`. Sama migracija ne zakazuje njegovo pokretanje.

`useAlertRuntime()` iz `@/alerts/runtime` povezuje se jednom ispod `AccountGate`. Ekran je `/obavestenja`. Prefiks `alerts` koristi delegiranje u `private.read_alerts` i `private.write_alerts`. Obaveštenje u prvom planu se ponovo proverava i prigušuje za otvoreni razgovor. Realtime osvežava prikaz bez dodatnog zvuka. Nakon dodira odredište se gradi isključivo iz odgovora `alerts.open` za aktivni nalog.

### Pregled poruke na uređaju

Migracija `20261220090824_alert_groups.sql` dodaje podešavanje za pojedinačni telefon. `alerts.device` vraća `enabled` i `preview`. `alerts.preview` prima samo `installationKey` i jednu od tri vrednosti za `preview`. Server traži istog vlasnika, sesiju i instalaciju. Pri promeni te veze vraća se podrazumevani sažetak. Isključivanje i ponovno prijavljivanje uređaja počinje iznova. Telefon može dodatno da sakrije sadržaj prema sistemskim podešavanjima. Ograničenje pregleda odnosi se na sva sistemska obaveštenja, uključujući otključan ekran. Unutar aplikacije korisnik vidi podatke za koje još ima pravo pristupa.

| Izbor | Sadržaj |
|---|---|
| `SUMMARY` · Samo vrsta obaveštenja | Podrazumevano ime aplikacije i kratak opis događaja |
| `TASK` · Zadatak i javna cena | Proveren naslov ili sistemska kategorija. Oglašeni iznos se prikazuje samo uz novi odgovarajući zadatak, pristiglu prijavu, javno pitanje ili odgovor |
| `PLACE` · Zadatak, javna cena i mesto | Isti izbor uz naziv mesta iz imenika, ako je zadatak otvoren i na lokaciji |

Server ponovo proverava pristup pri preuzimanju posla. Bez dozvoljenog naziva izostaju i iznos i mesto. Kada objava traži ponude, prikazuje se „Traže se ponude“. Kod satnice stoji „po satu po osobi“. Iznos iz objave ostaje izvan privatnog razgovora, ponude, izbora, dogovora, ocene i podsetnika, uključujući sanduče.

Ime učesnika, poruka, korisnička beleška, privatna cena, tačna lokacija i adresa ne ulaze u ove podatke. Sumnjiv naslov sa brojem, kontaktom, adresnim izrazom ili vezom zamenjuje se kategorijom ili izostavlja. Filter ne može prepoznati svako ime ili adresu napisanu samo rečima. Zato podrazumevani prikaz uopšte ne koristi naslov.

### Događaj i odredište

| Primer na telefonu | Šta se otvara nakon provere prava |
|---|---|
| Novi zadatak za vašu uslugu · Krečenje stana · 7.500 RSD ukupno · Kragujevac | Zadatak. Ovaj primer traži `PLACE` |
| Nova prijava za vaš zadatak · Nova ponuda za vaš zadatak | Pojedinačna prijava `/prijava/[id]`. Isti ekran radi za autora i izvršioca |
| Proverite prijavu | Odbijanje, povlačenje, otkazivanje i nedostupnost zadatka ili prijave vide se tek u aplikaciji. Sistem ne prikazuje naslov, cenu ni mesto |
| Vaša prijava je izabrana · Izvršilac je prijavio završetak · Autor zadatka je potvrdio završetak | Pregled konkretnog dogovora |
| Proverite Dogovor | Kod problema ili prekida se detalji i odluka vide samo u aplikaciji |
| Nova poruka | Tačan privatni ili grupni razgovor |
| Pitanje o vašem zadatku · Autor je odgovorio na vaše pitanje | Pregled zadatka sa javnim pitanjima |
| Objavljena je ocena saradnje | Pregled dogovora sa dostupnim ocenama |
| Podsetnik iz vašeg rasporeda | Lični unos za dogovor, ili raspored kada nema oznake dogovora |
| Poruka podrške · Novosti o nalogu | Predmet podrške ili profil, bez dodatnog sadržaja na telefonu |

Izvor naslova je `supabase/functions/_shared/alert-copy.ts`. Posle izmene tog modula potreban je i novi paket funkcije `push` i novi klijent. Nikad se ne sledi URL iz sistemskih podataka. Nevažeća odredišta ostaju zatvorena, a pri prekidu veze korisnik može ponovo da izabere obaveštenje iz sandučeta.

### Sanduče i razgovor

U prijavljenom sandučetu uz vreme može stajati ime druge strane (`otherName`). Ono razlikuje prijave i dogovore za isti zadatak. Kod ocene označava sa kim je korisnik sarađivao. Server ga dodaje u red prilikom čitanja dostupnog odnosa. U javnim pitanjima, grupnim razgovorima i nedostupnim odnosima ime se izostavlja. Ovo polje ne ulazi u sačuvani događaj, `summary` ni poruku za telefon.

Uzastopne nepročitane poruke u istom razgovoru istog naloga, sa razmakom do 45 sekundi, dele jedan red. Za tri nepročitane poruke piše „3 nove poruke“. Kada je deo grupe već pročitan, naslov prikazuje ukupan broj, a oznaka sa strane samo broj preostalih poruka. Klijent ne spaja redove na osnovu teksta ili vremena. Svaki događaj se i dalje zasebno čuva. Pravo čitanja svake poruke proverava se iznova, uključujući blokade i skrivene objave. Ako još nema predaje, isporuka prati najnoviji događaj grupe. Kad je predaja već počela ili je njen ishod neizvestan, sledeća poruka u grupi ne pokreće još jedno slanje.

- `alerts.list` vraća `items`, `hasMore`, `through` i `unread`. Starije stranice koriste `before` poslednjeg reda i nepromenjenu oznaku `through` iz prve stranice. Svaki red sadrži `id`, `kind`, `createdAt`, `count`, `unreadCount`, `read` i `summary`. Ukupan broj nepročitanih grupa u `alerts.unread` ograničen je na 100.
- `alerts.read` potvrđuje grupu do izabranog reda. `alerts.readAll` prima oznaku najnovijeg prikazanog reda. Kasnije pristigle poruke ostaju nepročitane. Otvaranje obaveštenja ne potvrđuje drugoj osobi da je sadržaj razgovora pročitan.
- `messages.focus` vezuje prisustvo za nalog, sesiju, razgovor i nasumičnu oznaku posete. Aplikacija ga produžava na 55 sekundi sa `renew:true`. Zakašnjeli poziv ili `messages.leave` iz starog razgovora ne prepisuje novu posetu. Posle prekida veze prisustvo ističe za 80 sekundi.
- `messages.seen` se šalje tek kad je poslednja poruka zaista prikazana pri dnu liste i prikaz se zadrži 380 milisekundi. Skrolovanje kroz istoriju, meni, uvećana fotografija, spušten panel obaveštenja i pozadina zaustavljaju potvrdu.
- Razlog `VISIBLE` odlaže poruku dok je razgovor otvoren na nekom od uređaja, uključujući trenutak završetka tihih sati. Pri izlasku iz razgovora ili po isteku prisustva radnik pri sledećoj proveri ponovo proverava čitanje, rok, prava, registraciju uređaja, blokade, vrste obaveštenja i tihe sate. Dok razgovor ostaje otvoren, ponovna provera tog posla odlaže se za 20 sekundi. Otvoren drugi razgovor nema uticaja.
- Za prikaz u prvom planu traži se `present:true` iz `alerts.open`, isti aktivni nalog, važeća sesija odabranog uređaja i zatvoren ciljni razgovor. Dodir u pozadini čeka povratak u aplikaciju. Pri odjavi se sklanjaju sistemska obaveštenja i prethodni dodir.

## Izolovane provere

[SQL provera 96](../tests/database/96_push_assignment.sql) pokriva promenu naloga na istom uređaju, sporni token dve instalacije, ranije odobrenu predaju, zakašneli odgovor provajdera i oporavak. [Provera klijenta](../tests/alerts/native.test.mts) koristi simulirane Android i iOS dozvole, sesije i odgovore servera.

Pokrenite iz korena izdvojenog lokalnog projekta bez poslova koji čekaju isporuku. SQL provere koriste privremene naloge i završavaju se sa `ROLLBACK`.

```powershell
node --test "tests/alerts/*.test.mts" "tests/i18n/*.test.mts"
python -B -X utf8 scripts/local/contracts.py
Get-Content -Raw tests/alerts/queue.sql | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
@('begin;', (Get-Content -Raw tests/database/00_fixture.sql), (Get-Content -Raw tests/alerts/current.sql), 'rollback;') | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
```

Ugovori `36_alert_groups.sql` i `37_alert_delivery.sql` pokrivaju grupisanje, čitanje po stranicama, vidljivost, rokove, promenu uređaja i privatan sadržaj. `86_application_notices.sql` proverava obaveštavanje pri povlačenju prijave i otkazu zadatka. `89_work_task_alerts.sql` prolazi kroz `account.accept`, prvi radni profil, preporuku u sandučetu bez telefona i raniji izbor korisnika. `92_quiet_delivery.sql` proverava tihe sate, promenu vremena i dozvola, dva telefona, odustajanje od isporuke i grupisanje 50 poruka. Testovi transporta koriste lokalne programske odgovore.

[SQL provera 93](../tests/database/93_push_batches.sql) pokriva rezervacije, ovlašćenja i nezavisne ishode u grupi. [Provera transporta](../tests/alerts/transport.test.mts) koristi simulirani SQL i Expo, sa stvarnim vremenskim razmacima. Za 1.037 spremnih slanja i 1.000 starijih potvrda proverava 10 grupnih predaja, 10 grupnih provera i 41 SQL poziv uključujući poslednju praznu proveru. U redu ostaje 37 slanja. Za zasebnih 1.234 provere ostaju 34. Lokalno trajanje meri raspored i obradu, bez stvarnog vremena mreže, SQL-a ili isporuke.

Za završnu proveru na telefonu pratite prijem dok je aplikacija otvorena, u pozadini, zatvorena i posle prekida mreže. Proverite i dva korisnika na istom telefonu, sistemsku dozvolu, odbijanje bez ponovljenog pitanja, blokadu pre predaje, brzu promenu razgovora, odjavu, istek akcije, dvostruki dodir, zakasneli odgovor provajdera i sadržaj zaključanog ekrana.
