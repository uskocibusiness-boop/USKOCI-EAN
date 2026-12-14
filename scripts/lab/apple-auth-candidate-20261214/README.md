# Apple prijava — pripremljen, isključen kandidat

Datum: 14.12.2026. Ovo nije LAB primena niti potvrda iOS izdanja.
Apple provider je na poslednjem readback-u isključen. Klijent dodatno drži
`APPLE_AUTH_RELEASE_READY = false`; uključivanje providera u Supabase-u samo
po sebi ne prikazuje dugme i ne dopušta Apple transport. Android APK ne čeka
ovu nezavisnu iOS pripremu.

## Šta je stvarno pripremljeno

Postojeći Google browser S256 PKCE tok sada ima jedan zajednički izvršni
mehanizam za Google i Apple. Sačuvani su izričita potvrda 18+, izolovani
nepersistirani Auth transport, serverski `getUser`, identitet pokušaja i
ekrana, potvrda postojećeg prijemnog RPC-a i tek zatim usvajanje glavne
sesije. Povratni kod vezan je za konkretan provider i memorijski verifier;
hladni povratak ne može obnoviti izgubljeni pokušaj niti se pretvara u email
potvrdu. Nisu dodati SDK, drugi sistem naloga ili automatsko spajanje profila.

Apple forma koristi isti pravni i 18+ korak. Njeno povezivanje provereno je
isključivo u inertnom testu sa eksplicitnom zamenom zatvorenog readiness
uslova. U stvarnom proizvodu nema aktivnog Apple dugmeta. Google tok ostaje
aktivan prema postojećoj serverskoj dostupnosti.

`definitions.sql` je uski kandidat dva postojeća tela:

- Auth creation trigger dozvoljava da potvrđeni Apple provider sačeka isti
  prijemni postupak kao Google. Ne kreira profil iz OAuth predloga.
- Postojeći `rpc_complete_google_registration_v1` prihvata i Auth-potvrđenu
  Apple pripadnost, uz iste provere vlasništva, 18+, email potvrde, zabrane,
  brisanja i closure stanja. Istorijski naziv, potpisi i
  `GOOGLE_ACCOUNT_ADMISSION_V1` receipt ostaju kompatibilni sa Google
  klijentima. `private.initialize_auth_account_v1` ostaje nepromenjen.

`preimage.json` je stvarni read-only LAB izvor ova dva tela i postojećeg
inicijalizatora. `rollback-definitions.sql` sadrži tačan prethodni SQL.
Ovo nisu atomski deployment paketi: ne izvršavati ih direktno na LAB-u ili
PROD-u. Buduća primena zahteva postojeći R10 projection/rebind i native
install/parity naslednik. Tekući kvalifikovani native850 installer ne sadrži
ovaj Apple kandidat.

Expo konfiguracija sada jednoznačno priprema iOS bundle identity
`rs.uskoci.preview`, odnosno `rs.uskoci` za budući odobreni store profil,
uz očuvanje eksplicitnog preview bundle override-a. Nisu registrovani App ID,
sertifikati, APNs ili Apple capabilities. Produkcioni build guard ostaje
zatvoren. Bundle identity nije dokaz potpisanog iOS build-a.

## Zašto Apple još ne sme da se uključi

Apple zahteva opoziv svoje autorizacije pri brisanju naloga. Njegov
`/auth/revoke` traži važeći Apple access/refresh token i serverski client
secret. Supabase provider tokeni nisu trajno sačuvani u projektnoj bazi.
Pregledani Supabase Auth `adminUserDelete` uklanja/rediguje lokalni Auth
nalog, identitete i sesije; ne poziva Apple endpoint. USKOČI postojeći
`closure.ts` pravilno izvršava i proverava Supabase Auth soft-delete, ali
nema Apple token radnju. Postojeći PKCE klijent prihvata samo Supabase
session tokene i ne čuva Apple provider credential. Zato uspešan postojeći
closure dokaz ne dokazuje opoziv Apple autorizacije. Ovo je konkretan
integracioni nedostatak, ne razlog za promenu već kvalifikovanog email
closure ugovora. [Apple TN3194](https://developer.apple.com/documentation/technotes/tn3194-handling-account-deletions-and-revoking-tokens-for-sign-in-with-apple),
[Apple revocation](https://developer.apple.com/documentation/signinwithapplerestapi/revoke-tokens),
[Supabase social sign-in](https://supabase.com/docs/guides/auth/social-sign-in),
[Supabase Auth admin source](https://github.com/supabase/auth/blob/master/internal/api/admin.go).

Za kasniju aktivaciju preporučen je ograničen dodatak postojećem admission i
closure životnom ciklusu: server proverava Apple token, vezuje potvrđeni
Apple subject/client identity za isti Auth nalog, bezbedno i šifrovano
čuva samo credential potreban za opoziv, a postojeći closure worker opoziva
autorizaciju uz svoj generation/attempt/retry ugovor pre uklanjanja tog
credential-a. To mora raditi i kada je nalog povezan sa Google/email
identitetom ili se briše sa drugog uređaja. Token se ne sme prihvatiti samo
na osnovu klijentove tvrdnje o vlasniku niti upisati u javni profil, user
metadata, audit payload ili aplikacione logove. Novi podatak mora biti
uključen u postojeće erasure/source dokaze. Ova infrastruktura trenutno ne
postoji i ovim kandidatom nije uvedena.

Ponovna Apple autentikacija neposredno pri brisanju može smanjiti trajno
čuvanje tokena, ali sama ne rešava nalog obrisan kroz drugi povezani način
prijave ili nedostupan Apple nalog. Apple dozvoljava ručno objašnjenje
opoziva kada stari token nedostaje, uz obavezno izvršenje brisanja podataka;
to nije osnova za namerno odbacivanje credential-a svih novih Apple naloga.
Nije uveden novi sweeper, worker ili periodično Apple polling čitanje.

## Spoljne konfiguracije i završne provere

1. Apple Developer pristup i stvarni App ID sa Sign in with Apple mogućnošću.
   Odvojiti LAB preview od konačnog produkcionog identiteta. Services ID
   za browser OAuth treba registrovati u istom Team-u; predlog naziva
   `rs.uskoci.preview.web` nije tvrdnja da taj ID već postoji.
2. Za LAB web OAuth registrovati domen
   `fvyqqudqvizjrxaflhex.supabase.co` i Apple callback
   `https://fvyqqudqvizjrxaflhex.supabase.co/auth/v1/callback`.
   Supabase redirect allow-list mora sadržati
   `uskociapp://auth?oauth=apple`. Produkcija dobija svoje tačne adrese.
3. Team ID, Key ID, Services ID i `.p8`/client secret podesiti kroz bezbednu
   Apple/Supabase serversku konfiguraciju; ništa ne slati u razgovoru ili
   Git. OAuth client secret zahteva obnavljanje najkasnije na šest meseci.
   Registrovati odgovarajući email domen/pošiljaoca za Apple private relay.
4. Završiti prethodno opisani opoziv i njegove retry/closure provere,
   admission SQL atomic paket i install/parity. Zatim proveriti stvarnu
   Apple prijavu, povratak posle prekida, obnovu sesije, Hide My Email,
   povezani identitet i brisanje na odgovarajućem uređaju.
5. Pre prikazivanja Apple dugmeta zameniti istorijsku ilustraciju zvaničnim
   Apple dugmetom ili zvaničnim preuzetim artwork-om i odobrenim naslovom,
   prema HIG-u. Aktuelni skriveni SVG nije prihvaćen kao dokaz te usklađenosti.
6. I dalje su odvojeno potrebni iOS potpis/entitlements, APNs, dozvole,
   privacy manifest/Required Reason API pregled stvarnog arhiva, Xcode
   build, TestFlight i fizički korisnički tokovi. Nije pokrenuta plaćena
   izgradnja niti javna produkcija.

Supabase podržava Apple OAuth i u Expo/React Native browser toku, uz
preporuku native toka na Apple uređajima. Native SDK nije preduslov za
pripremu ovog postojećeg browser sistema. OAuth ne daje pouzdano puno ime
kao novi obavezni podatak; postojeći profil/onboarding ostaje autoritet.
Isti potvrđeni email može automatski povezati Auth identitete; Apple relay
email ne mora biti isti, pa se dva naloga ne smeju spajati po pretpostavci.
Izvori: [Supabase Apple](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple),
[identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking),
[Apple HIG](https://developer.apple.com/design/human-interface-guidelines/sign-in-with-apple),
[Apple account deletion](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion/).

## Izvršna granica

`scripts/google-auth-flow.test.cjs` i
`scripts/google-auth-route-mounted.test.cjs` proveravaju stvarni klijent i
montiranu formu sa simuliranim browser/Auth granicama.
`scripts/apple-auth-admission-candidate.test.cjs` izvršava stvarna dva SQL
tela i nepromenjeni inicijalizator u PGlite-u, uključujući rollback/replay,
ACL, owner, potpise, search_path i zabrane. Nije izvršena hosted Apple
prijava, provider opoziv ili fizička iOS kvalifikacija. Konačni lokalni
rezultati i hash-evi nalaze se u `manifest.json`.
