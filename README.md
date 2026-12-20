# USKOČI

Mobilni klijent za Android sa Expo Routerom, privatnim Supabase servisima i zajedničkim katalogom usluga. Jedan nalog može tražiti i pružati pomoć.

## Pokretanje na lokalnom uređaju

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

Ugrađeni klijent dobija isključivo objavljivi ključ. Testni paket `rs.uskoci.integral` koristi adresu 127.0.0.1 preko USB veze ili emulatora. Odvojeni ciljevi `staging` i `play` traže eksplicitnu konfiguraciju i HTTPS. Za promenu cilja koristite čistu izgradnju. Ne preusmeravajte probnu instalaciju na produkciju. PostgreSQL migracije ostavljaju tržišta zatvorenim. Model ostaje isključen dok njegov naziv i ograničenja nisu odobreni na oba serverska sloja.

## Struktura

- [Podaci po tržištima](docs/regions.md), [gradovi](docs/places.md), [razgovori i usluge](docs/interview.md) i [licence](docs/credits.md).
- Mobilni ekrani su u `src/app`, deljeni elementi u `src/ui`. Privremeno stanje naloga ostaje u memoriji i u zaštićenom skladištu uređaja.
- `supabase/migrations` je uređena istorija baze. SQL provere u `supabase/tests` izvršavaju se samo na izolovanoj instanci. Zaustaviti pri prvoj grešci, sa `ON_ERROR_STOP=1`.
- `supabase/functions` sadrži Edge funkcije. Za proveru tipova koristite Deno 2 i lokalne module. Nema potrebe za ključem modela za testiranje osnovnih tokova.
