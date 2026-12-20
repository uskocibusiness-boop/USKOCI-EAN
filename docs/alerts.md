# Obaveštenja i isporuka na Androidu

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
4. U kontrolisanom okruženju obezbedite jednog vlasnika poziva radnika. Posle transakcije pokrenite ga odmah za nove odluke i ponavljajte za dospele zadatke i potvrde. Jedan prolaz ima do 12 predaja i četiri provere potvrda. Pri većem obimu posebno merite zaostatak i učestalost odgovora 429. Ovde nije postavljen udaljeni raspored niti pozvan Expo. Za fizičku probu su potrebni odobreni Expo projekat, Android paket, Firebase nalozi za isporuku, odgovarajući potpis i uređaji.

Expo potvrđuje prijem zahteva identifikatorom. Zatim se proverava ishod predaje ka FCM-u, prvi put posle 15 minuta. Provera bez odgovora može se ponavljati do 23 sata. Uspešna potvrda provajdera još ne dokazuje da je osoba videla poruku. [Expo postupak za zahteve i potvrde](https://docs.expo.dev/push-notifications/sending-notifications/).

Kod jasnog odbijanja zbog brzine postoji do pet pokušaja sa rastućim razmakom i ponovnom proverom prava. Ako je odgovor na slanje izgubljen, ostaje `UNCERTAIN`. Ponovno slanje bi moglo da napravi duplikat. Opoziv tokena važi samo za tačno onu verziju registracije koja je odbijena. Otpremljena obaveštenja se ne mogu pouzdano povući sa drugih uređaja. Podaci za usmeravanje nose jedino `eventId`. Za zamenu obaveštenja iz iste grupe koristi se nasumičan `tag`. On ne otkriva oznaku razgovora ili naloga.

Jedan prolaz ima ukupno do 35 sekundi. Pre sledećeg preuzimanja mora ostati vremena za predaju provajderu i evidentiranje odgovora. Prekid tokom slanja vodi u neizvestan ishod. Posle prekida provere potvrde ista potvrda može ponovo da se proveri.

## Uključivanje na telefonu

`useAlertRuntime()` iz `@/alerts/runtime` treba pozvati jednom ispod `AccountGate`. Ekran je `/obavestenja`. Prefiks `alerts` koristi delegiranje u `private.read_alerts` i `private.write_alerts`. Uređaj se prijavljuje samo na zahtev korisnika. Android kanal `activity` otvara se pre traženja dozvole. Obaveštenje u prvom planu se ponovo proverava i prigušuje za otvoreni razgovor. Realtime osvežava prikaz bez dodatnog zvuka. Nakon dodira odredište se gradi isključivo iz odgovora `alerts.open` za aktivni nalog. [Expo obaveštenja](https://docs.expo.dev/versions/latest/sdk/notifications/) · [Android dozvole](https://developer.android.com/develop/ui/views/notifications/notification-permission).

### Pregled poruke na uređaju

Migracija `20261220090824_alert_groups.sql` dodaje podešavanje za pojedinačni telefon. `alerts.device` vraća `enabled` i `preview`. `alerts.preview` prima samo `installationKey` i jednu od tri vrednosti za `preview`. Server traži istog vlasnika, sesiju i instalaciju. Pri promeni te veze vraća se podrazumevani sažetak. Isključivanje i ponovno prijavljivanje uređaja počinje iznova. Telefon može dodatno da sakrije sadržaj prema podešavanjima Androida.

| Izbor | Sadržaj |
|---|---|
| `SUMMARY` · Samo sažetak | Podrazumevano ime aplikacije i vrsta događaja. Odbijanje prijave, prigovor i predlog prekida vide se samo kao novost o prijavi ili dogovoru |
| `TASK` · Zadatak i cena | Proveren javni naslov otvorenog zadatka ili dostupna sistemska kategorija. Javni iznos sa jedinicom ili „Po dogovoru“ |
| `PLACE` · Zadatak, cena i mesto | Još i naziv mesta iz imenika za otvoren zadatak na lokaciji |

Server ponovo proverava pristup pri preuzimanju posla. Sažetak sklapa iz aktuelnih podataka. Za podršku i nalog nema dodatnih detalja. Izostavljeni su sadržaj razgovora, privatna ponuda ili dogovorena cena, ime osobe, tačna lokacija, adresa i beleška. Sumnjiv naslov sa brojem, adresnim izrazom ili vezom zamenjuje se kategorijom ili izostavlja. Filter teksta ne može prepoznati svako lično ime ili adresu napisanu samo rečima. Podrazumevani prikaz zato ne preuzima korisnički tekst. `supabase/functions/_shared/alert-copy.ts` ograničava prikaz na dozvoljena polja i prevodi vrstu događaja i cenu za svih osam jezika.

### Sanduče i razgovor

Uzastopne nepročitane poruke u istom razgovoru istog naloga, sa razmakom do 45 sekundi, dele jedan red. Svaki događaj se i dalje zasebno čuva. Pravo čitanja svake poruke proverava se iznova, uključujući blokade i skrivene objave. Ako još nema predaje, isporuka prati najnoviji događaj grupe. Kad je predaja već počela ili je njen ishod neizvestan, sledeća poruka u grupi ne pokreće još jedno slanje.

- `alerts.list` vraća `items`, `hasMore`, `through` i `unread`. Starije stranice koriste `before` poslednjeg reda i nepromenjenu oznaku `through` iz prve stranice. Svaki red sadrži `id`, `kind`, `createdAt`, `count`, `unreadCount`, `read` i `summary`. Ukupan broj nepročitanih grupa u `alerts.unread` ograničen je na 100.
- `alerts.read` potvrđuje grupu do izabranog reda. `alerts.readAll` prima oznaku najnovijeg prikazanog reda. Kasnije pristigle poruke ostaju nepročitane. Otvaranje obaveštenja ne potvrđuje drugoj osobi da je sadržaj razgovora pročitan.
- `messages.focus` vezuje prisustvo za nalog, sesiju, razgovor i nasumičnu oznaku posete. Aplikacija ga produžava na 55 sekundi sa `renew:true`. Zakašnjeli poziv ili `messages.leave` iz starog razgovora ne prepisuje novu posetu. Posle prekida veze prisustvo ističe za 80 sekundi.
- `messages.seen` se šalje tek kad je poslednja poruka zaista prikazana pri dnu liste i prikaz se zadrži 380 milisekundi. Skrolovanje kroz istoriju, meni, uvećana fotografija, spušten panel obaveštenja i pozadina zaustavljaju potvrdu.
- Samo privremeni razlog `VISIBLE` može vratiti odloženu poruku u red. Pri izlasku iz razgovora ili po isteku prisustva radnik pri sledećoj proveri ponovo proverava čitanje, rok, prava, registraciju uređaja, blokade, vrste obaveštenja i tihe sate. Dok razgovor ostaje otvoren, ponovna provera tog posla odlaže se za 20 sekundi. Otvoren drugi razgovor nema uticaja.
- Za prikaz u prvom planu traži se `present:true` iz `alerts.open`, isti aktivni nalog, važeća sesija odabranog uređaja i zatvoren ciljni razgovor. Dodir u pozadini čeka povratak u aplikaciju. Pri odjavi se sklanjaju sistemska obaveštenja i prethodni dodir.

## Izolovane provere

Pokrenite iz korena izdvojenog lokalnog projekta bez poslova koji čekaju isporuku. SQL provere koriste privremene naloge i završavaju se sa `ROLLBACK`.

```powershell
node --test "tests/alerts/*.test.mts" "tests/i18n/*.test.mts"
python -B -X utf8 scripts/local/contracts.py
Get-Content -Raw tests/alerts/queue.sql | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
@('begin;', (Get-Content -Raw tests/database/00_fixture.sql), (Get-Content -Raw tests/alerts/current.sql), 'rollback;') | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
```

Ugovori `36_alert_groups.sql` i `37_alert_delivery.sql` pokrivaju grupisanje, čitanje po stranicama, vidljivost, rokove, promenu uređaja i privatan sadržaj. Testovi transporta koriste lokalne programske odgovore. Za završnu proveru na telefonu pratite prijem dok je aplikacija otvorena, u pozadini, zatvorena i posle prekida mreže. Proverite i dva korisnika na istom telefonu, blokadu pre predaje, brzu promenu razgovora, odjavu, istek akcije, dvostruki dodir, zakasneli odgovor provajdera i sadržaj zaključanog ekrana.
