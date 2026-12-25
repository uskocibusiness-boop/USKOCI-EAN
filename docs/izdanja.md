# Priprema i provera paketa

## Cilj i verzija

[Konfiguracija](../app.config.ts) čita `USKOCI_TARGET`. Izaberite cilj u čistoj radnoj kopiji pre pripreme nativnog projekta. Za svaki cilj pokrenite zaseban proces jer učitana konfiguracija može ostati u memoriji. Iste vrednosti moraju važiti tokom pripreme i izgradnje. Odvojeno potvrdite identitet servisa, namenu tržišta i važeće dokumente. Naziv cilja određuje tehničke parametre paketa. Isti identifikator aplikacije može se koristiti i za internu probu.

| Cilj | Platforma i identifikator | Verzija i broj |
| --- | --- | --- |
| `local` (podrazumevano) | Android i iOS, `rs.uskoci.integral` | Razvojne vrednosti ako nisu zadate |
| `staging` | Android i iOS, `rs.uskoci.staging` | Razvojne vrednosti ili zadati broj probnog paketa |
| `play` | Samo Android, `rs.uskoci` | Obavezno `USKOCI_APP_VERSION` i `USKOCI_VERSION_CODE` |
| `appstore` | Samo iOS, `rs.uskoci` | Obavezno `USKOCI_APP_VERSION` i `USKOCI_IOS_BUILD_NUMBER` |

- [Naziv verzije i broj izgradnje](https://docs.expo.dev/build-reference/app-versions/) imaju različite uloge. Naziv ima tri brojčana dela, na primer `1.2.3`. Android broj je ceo broj od 1 do 2100000000. Za iOS je prvi deo od 1 do 9999, uz najviše još dva dela sa po jednom ili dve cifre. Pre izgradnje proverite poslednji upotrebljeni broj za izabranu platformu. Provera formata ne proverava zauzetost broja u prodavnici.
- Opcioni `USKOCI_SOURCE_SHA` prihvata 7–12 ili 40 heksadecimalnih znakova. U čistoj kopiji možete postaviti `$env:USKOCI_SOURCE_SHA = git rev-parse HEAD` u PowerShell-u. Za kopiju sa nezabeleženim izmenama izostavite oznaku. U [javnoj konfiguraciji klijenta](https://docs.expo.dev/versions/latest/sdk/constants/) i pod **O aplikaciji** vidi se najviše 12 znakova. Oznaka se ne preuzima automatski iz Git-a ili okruženja za automatizaciju.
- U privatnoj evidenciji povežite punu reviziju izvora, cilj, identifikator aplikacije, verziju, broj, potvrđeno okruženje, potpis i SHA-256 gotovog paketa. Na uređaju uporedite oznaku iz aplikacije i izvorni broj iz instaliranog paketa. Sačuvajte rezultat čiste instalacije i nadogradnje odvojeno.

## Klijentske postavke

Lokalni cilj koristi [lokalni server](local.md). Za ostale ciljeve obavezni su `USKOCI_API_URL` sa HTTPS adresom odgovarajućeg projekta i njegov `USKOCI_PUBLISHABLE_KEY`. Pri izradi izričito postavite `EXPO_NO_DOTENV=1`. Držite klijentske datoteke van repozitorijuma. Serverski ključevi i nalozi servisa ne pripadaju mobilnom klijentu.

Za oba prodajna cilja obavezan je `USKOCI_EAS_PROJECT_ID`. Android za Play zahteva i `USKOCI_GOOGLE_SERVICES` sa putanjom do klijentskog Firebase JSON-a za tačan paket. Za probni Android sa obaveštenjima podesite obe vrednosti za odgovarajući projekat. Za iOS probni cilj konfigurisan projekat uključuje razvojni APNs. Cilj `appstore` koristi produkcioni APNs. Uobičajena prijava i opcije `USKOCI_GOOGLE_SIGNIN` i `USKOCI_APPLE_SIGNIN` proveravaju se odvojeno. Za dodatne opcije važe vrednosti `0` i `1`, podrazumevano su isključene.

## Android

1. Počnite od [lokalne provere](../README.md). Na konačnom paketu proverite potpis, oznaku verzije, broj, dozvole i ugrađene biblioteke. Za [stranice od 16 KB](https://developer.android.com/guide/practices/page-sizes) proverite poravnanje ELF i APK izvedenog iz AAB-a. Zatim na odgovarajućem uređaju proverite `adb shell getconf PAGE_SIZE`, pokretanje, prikaz mape, zvuk i priloge.
2. Za [Google Play Data safety](https://support.google.com/googleplay/android-developer/answer/10787469) uporedite konačni paket i tokove podataka ispod, uključujući sve aktivne varijante. Izuzeće za isključivo interni kanal ne obuhvata zatvoreni test. Proverite i [zahtev za brisanje u aplikaciji i na vebu](https://support.google.com/googleplay/android-developer/answer/13327111).
3. Pripremite [uputstvo za pregled na engleskom](https://support.google.com/googleplay/android-developer/answer/15748846). Na novoj instalaciji proverite ponovljiv pristup iz druge lokacije sa izmišljenim sadržajem za obe uloge. Odvojite nalog za proveru brisanja. Podatke za prijavu čuvajte odvojeno.

### Promena veličine prozora

Android koristi sistemsku postavku orijentacije. Proverite stvarnu širinu i visinu prozora aplikacije posle rotacije. Ako je prikaz ostao uspravan, ponovite probu sa uključenom automatskom rotacijom. Na uskom telefonu povećajte tekst na 200 % i proverite da li su naslov, iznos i dugme za potvrdu čitljivi i dostupni. U niskom prozoru otvorite tastaturu i proverite da li možete završiti unos.

Na rasklopivom uređaju menjajte širinu bez izlaska iz aplikacije. Ponovite promenu za karticu na Početnoj, [pregled zadatka na mapi](maps.md#lista-i-izbor-zadatka) i [fotografiju u galeriji](media.md#fotografija-profila-i-galerije). Proverite da li je svaki put sačuvan izbor. Promena dimenzija u emulatoru proverava raspored. Prelazak između dva fizička ekrana proverite na samom uređaju.

### Interni test verzije 1.0.26 (71)

Za kandidata 71 potvrdite dostupnost na internom kanalu kroz Google Play. Odvojeno proverite čistu instalaciju i prelazak sa 1.0.24 (69). Ponudu za prelazak prikazuje instalirana verzija 69. Posle ažuriranja proverite broj 71 u instaliranom paketu i oznaku izvora pod **O aplikaciji**.

Novi [prikaz ažuriranja](../src/updates/play-notice.tsx) proverite na uređaju sa verzijom 71 kada Google Play ponudi sledeće izdanje.

1. Posle uvoda ostanite na Početnoj. Listajte kartice dok čekate ponudu. Tek dodir dugmeta **Ažurirajte** pokreće postupak. Ako Play dopušta trenutno ažuriranje, ono ima prednost. Ako dopušta samo preuzimanje u pozadini, po završetku zasebno potvrdite ponovno pokretanje.
2. Na ekranu **O aplikaciji** proverite ponudu za preuzimanje u pozadini kada je dostupna. Napustite ekran dok Play proverava zahtev. Zakasneli odgovor ne sme otvoriti dijalog na sledećem ekranu.
3. U zasebnoj probi odložite ponudu na Početnoj sistemskim tasterom **Nazad** i proverite da li možete nastaviti rad.

Iz korena projekta pokrenite proveru prikaza, stanja i izvora Android modula. Ovi testovi koriste simulirane odgovore i ne pokreću Google Play.

```sh
node --test tests/client/play-notice.test.mts tests/client/play-session.test.mts tests/client/play-native.test.mts
```

## iPhone

[iOS konfiguracija](../scripts/ios-policy.cjs) zadržava uspravni prikaz na iPhone-u i za probne pakete.

1. Na računaru bez Apple naloga proverite konfiguraciju komandom `node --test tests/client/native-targets.test.mts`. Za nativnu probu na Mac-u sa Xcode-om i CocoaPods-om, u zasebnoj čistoj kopiji sa instaliranim zavisnostima pokrenite sledeće komande za [lokalni simulator](https://docs.expo.dev/guides/local-app-development/).

   ```sh
   export USKOCI_TARGET=local EXPO_NO_DOTENV=1
   npx expo prebuild --platform ios --no-install
   (cd ios && pod install)
   npx expo run:ios
   ```

2. Za funkcionalnu probu povežite simulator sa lokalnim servisom i podesite `USKOCI_LOCAL_CLIENT` pre pripreme. Proverite identifikator, povratak iz pregledača, lokalizovane opise dozvola, mapu i prekid snimanja. Minimalni iOS u projektu je 16.4. Za predaju posebno proverite [važeće zahteve za Xcode i SDK](https://developer.apple.com/support/upcoming-requirements/).
3. Ako se za primarni nalog nudi prijava preko Google-a, proverite ekvivalentnu opciju ili primenljiv izuzetak po [Apple 4.8](https://developer.apple.com/app-store/review/guidelines/#login-services). Ako je ponuđen Apple, proverite i [opoziv pri brisanju naloga](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion). Proverite prekid i ponovljen povratak za svaki uključeni način prijave.
4. Za pripremljenu arhivu proverite App ID, profil, potpis, dozvole, [manifeste privatnosti i potpise primenljivih SDK-ova](https://developer.apple.com/support/third-party-SDK-requirements/). Uporedite zbirni izveštaj privatnosti iz Xcode-a i [App Privacy](https://developer.apple.com/app-store/app-privacy-details/) sa stvarnim prenosima. Zabeležite zasebne ishode validacije arhive i instalacije na iPhone-u. Proba simulatora ne obuhvata registraciju ovog klijenta za obaveštenja na fizičkom uređaju.

## Tokovi podataka za obe platforme

Proverite [nalog, izvoz i brisanje](privacy.md), [poruke i priloge](media.md), [pomoćnika](interview.md), [diktiranje](dictation.md), [fotografije](photo-review.md), [javna pitanja](questions.md), [lokaciju i pretragu adrese](geo.md), [prikaz mape](maps.md), [podršku](support.md) i [obaveštenja](alerts.md). Za svaki tok zabeležite svrhu, primaoca, obaveznost, čuvanje i brisanje. Pored dozvoljene radnje proverite odbijanje, prekid, opoziv i promenu naloga. Za obaveštenje odvojite potvrdu provajdera, pojavljivanje na telefonu, dodir i prikaz odredišta. Koristite sintetičke podatke i kontrolisane primaoce.
