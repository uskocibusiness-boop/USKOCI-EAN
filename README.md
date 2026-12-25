# USKOČI

Mobilni klijent sa Expo Routerom, privatnim Supabase servisima i zajedničkim katalogom usluga. Jedan nalog može tražiti i pružati pomoć. Za Android i iOS postoje [odvojeni ciljevi i provere paketa](docs/izdanja.md).

## Početna, Zadaci i Dogovori

- Na **Početnoj** u širem prozoru mogu da stanu dve kartice jedna pored druge. Veći tekst dobija više redova. Kada se širina promeni, pregledana kartica ostaje vidljiva.
- U **Zadacima** se [mapa i lista](docs/maps.md) na dovoljno širokom ekranu prikazuju jedna pored druge. Zadaci na daljinu prikazuju se na listi.
- Ako ste za isti zadatak izabrali više ljudi, na **Početnoj** i u **Dogovorima** jedna kartica otvara sve dogovore za taj zadatak. Dodir imena ili iznosa otvara dogovor sa tom osobom. Dodir teksta prijave otvara samu prijavu.

Pogledajte kako se menjaju [fotografija profila i galerije](docs/media.md#fotografija-profila-i-galerije) i kako se proveravaju [rotacija i ažuriranje na Androidu](docs/izdanja.md#android).

## Provera izvora

Iz korena čiste kopije pokrenite sledeće komande. Potrebni su Node 24 od verzije 24.14 i Deno 2. Za ovu proveru nisu potrebni nalozi prodavnica, ključevi aplikacije, baza ili emulator.

```sh
npm ci --ignore-scripts --no-audit --no-fund
node scripts/check-sql.mts
deno check --no-config --no-lock --no-remote --cached-only "supabase/functions/*/index.ts"
npm run check
```

`npm run check` pokreće TypeScript i sve Node testove. Za brzu proveru ciljeva izgradnje i broja verzije koristite `node --test tests/client/native-targets.test.mts`. Komanda `deno lint --no-config supabase/functions` zasebno prikazuje upozorenja za Edge. Klijent nema zasebnu komandu za lint.

[Provera rada](.github/workflows/provera-rada.yml) koristi Node 24.18.0 i Deno 2.9.9 pri slanju na `codex/provera-uskoci-24` i za zahteve za spajanje u tu granu. Lint je informativan. Provera ne pravi niti šalje paket. Postojeća izrada probnog Android paketa pokreće se zasebno, samo za odgovarajuću Git oznaku.

## Provera baze

`node scripts/check-sql.mts` proverava imena i jedinstvenost verzija migracija, obuhvat numerisanih testova i osnovne oznake transakcija. SQL se izvršava zasebno na potvrđenoj [izolovanoj lokalnoj instanci](docs/local.md) sa primenjenim migracijama.

- `python -B -X utf8 scripts/local/contracts.py` za svaki slučaj u `tests/database` učitava `00_fixture.sql` i vraća probnu transakciju. Isti postupak obuhvata i trocifrene brojeve testova.
- `supabase/tests/accounts.sql` i `supabase/tests/drafts.sql` su samostalni. Svaki ima sopstvene `begin` i `rollback`. Pokrenite ih pojedinačno u lokalnom `psql` sa `-X -v ON_ERROR_STOP=1 -f <putanja>`. Ne prosleđujte adresu udaljene baze.
- `python -B -X utf8 scripts/local/stack.py test` proverava i lokalnu integraciju sa poštom, skladištem i Realtime vezom.

## Pokretanje na lokalnom Android uređaju

1. Postavite Node 24, JDK 17, Android SDK, Docker Desktop i [lokalni server](docs/local.md). Pokrenite komande iz korena projekta u PowerShell 7. Datoteke lokalnog servera i klijentska konfiguracija ostaju izvan izvornog koda.
2. Na lokalnom serveru primenite migracije i uključite probna tržišta. Izostavite zemlje koje nisu predmet ispitivanja.

```powershell
python -B -X utf8 scripts/local/migrate.py --apply
python -B -X utf8 scripts/local/trial.py --markets RS BA HR SI ME MK AL
python -B -X utf8 scripts/local/stack.py sync
npm run check
```

3. Izaberite instalaciju i izgradite paket. Koristite kratak direktorijum na Windows-u. Primer pretpostavlja istu promenljivu USKOCI_LOCAL_HOME kao u uputstvu za server.

```powershell
$env:USKOCI_TARGET = 'local'
$env:USKOCI_LOCAL_CLIENT = Join-Path $env:USKOCI_LOCAL_HOME 'client.json'
$env:EXPO_NO_DOTENV = '1'
$env:ANDROID_HOME = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$env:NODE_ENV = 'production'
npx expo prebuild --platform android --no-install
Push-Location android
try {
  .\gradlew.bat :app:assembleRelease '-PreactNativeArchitectures=x86_64' --max-workers=3
} finally {
  Pop-Location
}
```

Za telefon sa ARM64 promenite arhitekturu na arm64-v8a. Paketu za probu nije potreban razvojni server za JavaScript. Izmenite oznaku uređaja prema ispisu `adb devices`.

```powershell
adb -s emulator-5554 reverse tcp:57521 tcp:57521
adb -s emulator-5554 install -r android/app/build/outputs/apk/release/app-release.apk
adb -s emulator-5554 shell am start -n rs.uskoci.integral/.MainActivity
```

4. Otvorite nalog sa izmišljenom adresom na domenu `uskoci.test`. Kod stiže u [lokalno sanduče](http://127.0.0.1:57524). U ovoj konfiguraciji nema slanja pošte izvan računara. Posle novog povezivanja uređaja ponovite `adb reverse`.

## Konfiguracija

Ugrađeni klijent dobija isključivo objavljivi ključ. Testni paket `rs.uskoci.integral` koristi adresu 127.0.0.1 preko USB veze ili emulatora. Ciljevi `staging`, `play` i `appstore` traže eksplicitnu konfiguraciju i HTTPS. Za `play` i `appstore` obavezni su naziv verzije i broj izgradnje za odgovarajuću platformu. [Pregled promenljivih i uputstvo za iOS](docs/izdanja.md) obuhvataju i izbor kratke oznake izvora. Za promenu cilja koristite čistu izgradnju. Ne preusmeravajte probnu instalaciju na produkciju. PostgreSQL migracije ostavljaju tržišta zatvorenim. Model ostaje isključen dok njegov naziv i ograničenja nisu odobreni na oba serverska sloja.

## Struktura

- [Podaci po tržištima](docs/regions.md), [gradovi](docs/places.md), [razgovori i usluge](docs/interview.md) i [licence](docs/credits.md).
- Mobilni ekrani su u `src/app`, deljeni elementi u `src/ui`. Privremeno stanje naloga ostaje u memoriji i u zaštićenom skladištu uređaja.
- `supabase/migrations` je uređena istorija baze. SQL provere su u `tests/database` i `supabase/tests`.
- `supabase/functions` sadrži Edge funkcije. Za proveru tipova koristite Deno 2 i lokalne module. Nema potrebe za ključem modela za testiranje osnovnih tokova.
