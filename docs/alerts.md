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

Kod jasnog odbijanja zbog brzine postoji do pet pokušaja sa rastućim razmakom i ponovnom proverom prava. Ako je odgovor na slanje izgubljen, ostaje `UNCERTAIN`. Ponovno slanje bi moglo da napravi duplikat. Opoziv tokena važi samo za tačno onu verziju registracije koja je odbijena. Otpremljena obaveštenja se ne mogu pouzdano povući sa drugih uređaja. Na zaključanom ekranu je samo opšti tekst na jeziku naloga. Podaci za usmeravanje nose jedino `eventId`.

## Uključivanje na telefonu

`useAlertRuntime()` iz `@/alerts/runtime` treba pozvati jednom ispod `AccountGate`. Ekran je `/obavestenja`. Prefiks `alerts` koristi delegiranje u `private.read_alerts` i `private.write_alerts`. Uređaj se prijavljuje samo na zahtev korisnika. Android kanal `activity` otvara se pre traženja dozvole. Obaveštenje u prvom planu se ponovo proverava i prigušuje za otvoreni razgovor. Realtime osvežava prikaz bez dodatnog zvuka. Nakon dodira odredište se gradi isključivo iz odgovora `alerts.open` za aktivni nalog. [Expo obaveštenja](https://docs.expo.dev/versions/latest/sdk/notifications/) · [Android dozvole](https://developer.android.com/develop/ui/views/notifications/notification-permission).

`alerts.list` daje stranice, `alerts.unread` broj sa gornjom granicom 100, a `alerts.readAll` prima ID najnovijeg prikazanog zapisa. Kasnije pristigle poruke nisu obuhvaćene tom potvrdom.

## Izolovane provere

Pokrenite iz korena izdvojenog lokalnog projekta bez poslova koji čekaju isporuku. SQL provere koriste privremene naloge i završavaju se sa `ROLLBACK`.

```powershell
node --test "tests/alerts/*.test.mts"
Get-Content -Raw tests/alerts/queue.sql | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
@('begin;', (Get-Content -Raw tests/database/00_fixture.sql), (Get-Content -Raw tests/alerts/current.sql), 'rollback;') | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
```

Testovi transporta koriste lokalne programske odgovore. Za završnu proveru na telefonu pratite prijem dok je aplikacija otvorena, u pozadini, zatvorena i posle prekida mreže. Proverite i dva korisnika na istom telefonu, blokadu pre predaje, brzu promenu razgovora, odjavu, istek akcije, dvostruki dodir, zakasneli odgovor provajdera i sadržaj zaključanog ekrana.
