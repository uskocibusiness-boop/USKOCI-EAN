# Obaveštenja posle objave zadatka

Migracija `20261221161501_publication_alerts` u transakciji objave obrađuje najviše četiri stavke tog zadatka. Ako ostaje posla, potvrda `tasks.publish` uz `id` sadrži `dispatchPending: true`. Ostale potvrde ostaju bez tog polja. Ako je u toku druga obrada, zauzete stavke mogu ostati za kasnije.

Klijent prikazuje uspeh objave bez čekanja na dalju obradu. Samo za oznaku `true` šalje jedan poziv `POST /functions/v1/match-dispatch` sa JSON telom `{"taskId":"<uuid>"}` i trenutnom sesijom autora. Rok klijenta je devet sekundi. Greška ili nedostupnost funkcije ne ponavlja objavu.

Izuzetak je izgubljena potvrda objave. Dok za isti nalog postoji neproverena komanda `tasks.publish`, klijent najpre čita `drafts.get`. Ako je to isti nacrt `NEED` u stanju `PUBLISHED` sa `resultId`, ekran koji razreši zapis šalje jedan signal za taj ID. Redovno otvaranje već objavljenog zadatka ili aktiviranje radnog profila ne šalje signal. Neuspešno čitanje ostavlja komandu za proveru. Ponavljanje neobjavljene komande zahteva radnju korisnika i zadržava isti identifikator zahteva.

## Granice i oporavak

- Funkcija zahteva važeću sesiju. `EdgeRuntime.waitUntil` omogućava odgovor `202 {"accepted":true}` čim funkcija prihvati signal. Odgovor ne potvrđuje isporuku i ne otkriva podatke o zadatku, primaocima ili redu. Ako okruženje nema `waitUntil`, obrada ostaje vezana za zahtev.
- `20261221162201_dispatch_job` izlaže `uskoci_dispatch_job` samo ulozi `service_role`. Svaki paket proverava sesiju i vlasništvo. Zaključavanje u bazi sprečava dvostruku obradu. Prava, podešavanja i prikladnost zadatka ponovo se proveravaju za već izabrane primaoce.
- U jednom prolazu obrađuje se najviše 150 uzastopnih paketa po do 100 stavki, ukupno do 40 sekundi posle provere sesije. Prolaz završava ako nema nastavka, ako nijedna stavka nije obrađena ili ako odgovor nije pouzdan. Nema ponavljanja paketa posle greške.
- Preostale stavke ostaju dostupne za `maintenance` kada bude pozvan. To važi i za starije klijente koji ne šalju signal. Predavanje obaveštenja telefonu i provera potvrda pripadaju odvojenoj funkciji `push`. Ova funkcija ne uključuje periodiku ili slanje na telefon.

## Redosled i lokalne provere

Redosled uvođenja je migracija za objavu, migracija za servisni RPC, funkcija `match-dispatch` sa `verify_jwt = true`, zatim klijent. Testovi ne zahtevaju slanje obaveštenja.

```sh
node --test tests/interview/session.test.mts tests/maintenance/match-dispatch.test.mts
deno check --no-config --no-lock --no-remote --cached-only supabase/functions/match-dispatch/index.ts
```

SQL ugovori su `tests/database/90_publication_alerts.sql` i `tests/database/91_dispatch_job.sql`, svaki sa `00_fixture.sql` u zasebnoj probnoj transakciji sa povratkom promena.
