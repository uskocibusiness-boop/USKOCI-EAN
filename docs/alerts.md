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

## Uključivanje na serveru

1. Primenite istoriju migracija redom prema [lokalnom uputstvu](local.md). Glavna šema je `20261220072337_alerts.sql`. Razgovori uvode prisustvo i proveru prava. `20261220073244_alert_relevance.sql` dodatno isključuje zastarele prilike i izbore. Proverite najnoviji `private.alert_target_allowed` pri svakoj dopuni domena. Bez veze sa ovlašćenim odredištem događaj se ne otvara.
2. Poziv odbacuje blokiranog učesnika. Pre slanja se ponavljaju provere dozvole, registracije, čitanja, vidljivog razgovora, roka i prava na odredište. `SELECTION` ima prednost u redu i odmah otvara Dogovor. Ne zahteva dodatno prihvatanje. Rok predaje push-a ograničen je na šest sati za izbor, dva sata za poruku i sat za ostale događaje. Ako poslovni rok ističe ranije, on ima prednost. Za `REMINDER` pošaljite `expiresAt` sa vremenskom zonom.
3. Uspostavite funkciju `supabase/functions/push` uz `verify_jwt = true`. Funkcija se pokreće samo putem POST-a iz poverljivog serverskog procesa. Zahteva važeće zaglavlje Supabase za mrežni prolaz i posebno zaglavlje `x-uskoci-job` sa tajnom `USKOCI_PUSH_JOB_TOKEN` od najmanje 32 nasumična znaka. `SUPABASE_SERVICE_ROLE_KEY` ostaje unutar servera. Kao transport se koristi samo Expo sa uključenom dodatnom proverom i serverskom tajnom `EXPO_ACCESS_TOKEN`. Aktivacija traži `USKOCI_PUSH_ENABLED=true` i odgovarajući HTTPS Supabase projekat. Podrazumevano je isključena. Lokalna adresa ne može aktivirati slanje.
4. U kontrolisanom okruženju obezbedite jednog vlasnika poziva radnika. Posle transakcije pokrenite ga za dospele odluke i ponavljajte za nove zadatke i potvrde. Za probu su potrebni odobreni Expo projekat, odgovarajuća izgradnja sa potpisom i podešeni FCM za Android ili APNs za iPhone. Testovi u ovom modulu ne uključuju udaljenu isporuku.

## Kada se obrađuju događaji

Objava upisuje kandidate u `private.publication_matches`. Tek ovlašćeni poziv `maintenance` pokreće `tick`, proverava do 100 kandidata i za one koji i dalje ispunjavaju uslove pravi događaje `TASK_MATCH`. Isti prolaz obrađuje dospele podsetnike, prelaze Dogovora i objavljivanje pojedinačne ocene po isteku roka. SQL provera traje najviše devet sekundi na strani klijenta funkcije. Za [dodatno čišćenje](cleanup.md) postoji zaseban prekidač i do 15 sekundi.

Prijava i poruka mogu odmah upisati događaj i red za slanje. Realtime osvežava aplikaciju. Upis u red, postavljanje Edge funkcije i izvršavanje `maintenance` sami po sebi ne pozivaju `push`. Potreban je poseban ovlašćeni poziv i kada u međuvremenu nije pristigao novi događaj. Poruka dospeva najranije posle dve sekunde. Tokom pregleda razgovora ostaje odložena. Ako korisnik izađe bez čitanja, naredna provera može ponovo odobriti slanje.

Jedan prolaz `push` preuzima do 12 poslova slanja i 16 dospelih provera potvrda, sa najviše četiri istovremena zahteva. Jedan tok je rezervisan za potvrde, tri ostala pomažu čim završe slanja. To su gornje granice. Izmerite koliko dugo čeka najstariji dospeli posao u svakom redu i koliko kandidata ostaje posle prolaza `maintenance`.

Ako Expo odgovori na HTTP zahtev statusom 401, 403 ili 429, ovaj prolaz prestaje da preuzima nove poslove i evidentira ishode već preuzetih. Radnik vraća HTTP 503 uz zbirne brojeve i polje `stopped`. Za `CREDENTIALS` prvo proverite ovlašćenja. Za `RATE_LIMIT` sačekajte pre novog poziva. Prekid važi za taj prolaz. Pojedinačna odbijanja u uspešnom HTTP odgovoru obrađuju se po uređaju.

Expo potvrđuje prijem zahteva identifikatorom. Zatim se proverava ishod predaje ka FCM-u ili APNs-u, prvi put posle 15 minuta. Provera bez odgovora može se ponavljati do 23 sata. Uspešna potvrda provajdera još ne dokazuje da je osoba videla poruku. [Expo postupak za zahteve i potvrde](https://docs.expo.dev/push-notifications/sending-notifications/).

Kod jasnog odbijanja zbog brzine postoji do pet pokušaja sa rastućim razmakom i ponovnom proverom prava. Ako je odgovor na slanje izgubljen, ostaje `UNCERTAIN`. Ponovno slanje bi moglo da napravi duplikat. Opoziv tokena važi samo za tačno onu verziju registracije koja je odbijena. Otpremljena obaveštenja se ne mogu pouzdano povući sa drugih uređaja. Podaci za usmeravanje nose jedino `eventId`. Na Androidu se za zamenu obaveštenja iz iste grupe koristi nasumičan `tag`. On ne otkriva oznaku razgovora ili naloga. Grupisanje pre predaje radi u bazi za obe platforme. [Expo polja za isporuku](https://docs.expo.dev/push-notifications/sending-notifications/#message-request-format)

Jedan prolaz ima ukupno do 35 sekundi. Za sledeće preuzimanje mora ostati najmanje 28 sekundi za preuzimanje, predaju provajderu i do dva pokušaja evidentiranja odgovora. Prekid tokom slanja vodi u neizvestan ishod. Posle prekida provere potvrde ista potvrda može ponovo da se proveri.

## Uključivanje na telefonu

Na podržanoj instalaciji aplikacija traži sistemsku dozvolu jednom posle uvoda. Prijava i povratak iz pozadine ne ponavljaju pitanje. Korisnik može promeniti dozvolu u podešavanjima telefona. Registracija za dostavu zahteva aktivan nalog, podržan fizički uređaj, odgovarajuću konfiguraciju i dozvolu. Android od verzije 8 koristi kanal `activity`. Na iPhone uređaju traže se prikaz i zvuk. Privremeno odobrenje `PROVISIONAL` može dati tihu isporuku. [Expo obaveštenja](https://docs.expo.dev/versions/latest/sdk/notifications/) · [Android dozvole](https://developer.android.com/develop/ui/views/notifications/notification-permission).

Migracija `20261221160201_work_task_alerts.sql` uključuje preporuke zadataka za nove naloge, kao i ostale tri vrste obaveštenja. Zatečeni izbori i tihi period postojećih naloga ostaju isti. Preporuka zahteva aktivan odgovarajući radni profil i uključenu kategoriju pri objavi i pri obradi. Korisnik je menja u Podešavanjima pod Obaveštenja → Preporuke zadataka. Bez registrovanog telefona preporuka se i dalje vidi u sandučetu. Isključivanje preporuka ne uklanja odgovarajuće zadatke iz pretrage.

### Tihi sati

U Srbiji se primenjuje vreme `Europe/Belgrade`. Period može da pređe preko ponoći. Za izbor 22–07, događaj u 22 časa odmah je dostupan u sandučetu, dok obaveštenje na telefonu čeka do 7 ujutru. Pri prelasku na letnje vreme nepostojeći završetak u 02.30 prelazi na 03.00. Pri prelasku na zimsko vreme uzima se drugo pojavljivanje 02.30.

Od migracije `20261221163001_quiet_delivery.sql` događaj nastao tokom tišine čuva jednu tada važeću registraciju uređaja. Red ostaje u stanju `SUPPRESSED` sa razlogom `QUIET`. Oznaka `quiet_since` razlikuje nova odlaganja od ranije završenih stavki i događaja bez registrovanog telefona. Naknadna registracija ne pokreće staru dostavu. Promena perioda menja vreme čekanja, a isključivanje vrste obaveštenja ukida odložene isporuke te vrste.

Svako preuzimanje za slanje proverava do 25 dospelih odlaganja. Prvi naredni prolazi funkcije `push` obrađuju samo još važeće i nepročitane događaje. Ponovo proveravaju nalog, sesiju i istu registraciju, prava, blokade, podešavanja i aktivnost zadatka. Rok za pokušaje od kraja tišine je do šest sati za izbor, dva sata za poruke i jedan sat za ostalo. Kraći stvarni rok događaja ostaje na snazi. Ako tišina počne pred ponovni pokušaj nakon izričitog ograničenja provajdera, taj pokušaj takođe čeka. Neizvestan ishod se ne ponavlja.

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
| Proverite prijavu | Odbijanje, povlačenje prijave i otkazivanje zadatka vide se tek u aplikaciji. Sistem ne prikazuje naslov, cenu ili mesto |
| Vaša prijava je izabrana · Izvršilac je prijavio završetak · Autor zadatka je potvrdio završetak | Pregled konkretnog dogovora |
| Proverite Dogovor | Kod problema ili prekida se detalji i odluka vide samo u aplikaciji |
| Nova poruka | Tačan privatni ili grupni razgovor |
| Pitanje o vašem zadatku · Autor je odgovorio na vaše pitanje | Pregled zadatka sa javnim pitanjima |
| Objavljena je ocena saradnje | Pregled dogovora sa dostupnim ocenama |
| Podsetnik iz vašeg rasporeda | Lični unos za dogovor, ili raspored kada nema oznake dogovora |
| Poruka podrške · Novosti o nalogu | Predmet podrške ili profil, bez dodatnog sadržaja na telefonu |

Izvor naslova je `supabase/functions/_shared/alert-copy.ts`. Posle izmene tog modula potreban je i novi paket funkcije `push` i novi klijent. Nikad se ne sledi URL iz sistemskih podataka. Nevažeća odredišta ostaju zatvorena, a pri prekidu veze korisnik može ponovo da izabere obaveštenje iz sandučeta.

### Sanduče i razgovor

Uzastopne nepročitane poruke u istom razgovoru istog naloga, sa razmakom do 45 sekundi, dele jedan red. Za tri nepročitane poruke piše „3 nove poruke“. Kada je deo grupe već pročitan, naslov prikazuje ukupan broj, a oznaka sa strane samo broj preostalih poruka. Klijent ne spaja redove na osnovu teksta ili vremena. Svaki događaj se i dalje zasebno čuva. Pravo čitanja svake poruke proverava se iznova, uključujući blokade i skrivene objave. Ako još nema predaje, isporuka prati najnoviji događaj grupe. Kad je predaja već počela ili je njen ishod neizvestan, sledeća poruka u grupi ne pokreće još jedno slanje.

- `alerts.list` vraća `items`, `hasMore`, `through` i `unread`. Starije stranice koriste `before` poslednjeg reda i nepromenjenu oznaku `through` iz prve stranice. Svaki red sadrži `id`, `kind`, `createdAt`, `count`, `unreadCount`, `read` i `summary`. Ukupan broj nepročitanih grupa u `alerts.unread` ograničen je na 100.
- `alerts.read` potvrđuje grupu do izabranog reda. `alerts.readAll` prima oznaku najnovijeg prikazanog reda. Kasnije pristigle poruke ostaju nepročitane. Otvaranje obaveštenja ne potvrđuje drugoj osobi da je sadržaj razgovora pročitan.
- `messages.focus` vezuje prisustvo za nalog, sesiju, razgovor i nasumičnu oznaku posete. Aplikacija ga produžava na 55 sekundi sa `renew:true`. Zakašnjeli poziv ili `messages.leave` iz starog razgovora ne prepisuje novu posetu. Posle prekida veze prisustvo ističe za 80 sekundi.
- `messages.seen` se šalje tek kad je poslednja poruka zaista prikazana pri dnu liste i prikaz se zadrži 380 milisekundi. Skrolovanje kroz istoriju, meni, uvećana fotografija, spušten panel obaveštenja i pozadina zaustavljaju potvrdu.
- Razlog `VISIBLE` odlaže poruku dok je razgovor otvoren na nekom od uređaja, uključujući trenutak završetka tihih sati. Pri izlasku iz razgovora ili po isteku prisustva radnik pri sledećoj proveri ponovo proverava čitanje, rok, prava, registraciju uređaja, blokade, vrste obaveštenja i tihe sate. Dok razgovor ostaje otvoren, ponovna provera tog posla odlaže se za 20 sekundi. Otvoren drugi razgovor nema uticaja.
- Za prikaz u prvom planu traži se `present:true` iz `alerts.open`, isti aktivni nalog, važeća sesija odabranog uređaja i zatvoren ciljni razgovor. Dodir u pozadini čeka povratak u aplikaciju. Pri odjavi se sklanjaju sistemska obaveštenja i prethodni dodir.

## Izolovane provere

Pokrenite iz korena izdvojenog lokalnog projekta bez poslova koji čekaju isporuku. SQL provere koriste privremene naloge i završavaju se sa `ROLLBACK`.

```powershell
node --test "tests/alerts/*.test.mts" "tests/i18n/*.test.mts"
python -B -X utf8 scripts/local/contracts.py
Get-Content -Raw tests/alerts/queue.sql | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
@('begin;', (Get-Content -Raw tests/database/00_fixture.sql), (Get-Content -Raw tests/alerts/current.sql), 'rollback;') | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
```

Ugovori `36_alert_groups.sql` i `37_alert_delivery.sql` pokrivaju grupisanje, čitanje po stranicama, vidljivost, rokove, promenu uređaja i privatan sadržaj. `86_application_notices.sql` proverava obaveštavanje pri povlačenju prijave i otkazu zadatka. `89_work_task_alerts.sql` prolazi kroz `account.accept`, prvi radni profil, preporuku u sandučetu bez telefona i raniji izbor korisnika. `92_quiet_delivery.sql` proverava tihe sate, promenu vremena i dozvola, dva telefona, odustajanje od isporuke i grupisanje 50 poruka. Testovi transporta koriste lokalne programske odgovore.

Za završnu proveru na telefonu pratite prijem dok je aplikacija otvorena, u pozadini, zatvorena i posle prekida mreže. Proverite i dva korisnika na istom telefonu, sistemsku dozvolu, odbijanje bez ponovljenog pitanja, blokadu pre predaje, brzu promenu razgovora, odjavu, istek akcije, dvostruki dodir, zakasneli odgovor provajdera i sadržaj zaključanog ekrana.
