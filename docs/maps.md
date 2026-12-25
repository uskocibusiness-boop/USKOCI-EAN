# Mapa zadataka i potvrda mesta

[TaskMap](../src/map/TaskMap.tsx) zauzima raspoloživi prostor roditelja. Ekran određuje visinu, filtere, sadržaj liste, dozvoljeno područje i dugme za potvrdu. [Tipovi](../src/map/types.ts) su izvezeni iz `@/map`. Svi razmaci su u logičkim jedinicama prikaza.

| Režim | Šta proslediti | Šta ekran dobija |
|---|---|---|
| `browse` | Javne, već približno određene tačke sa servera. Svaki zapis ima `id`, `latitude`, `longitude`, opciono formatiranu cenu `price` i broj zadataka `count`. | `onSelect(id)` za pojedinačni zadatak. Dodir grupe različitih tačaka približava kadar. Za nerazdvojivu grupu ili jedan zbirni zapis `onCluster(ids)` daje ključeve za spisak. |
| `preview` | Jednu ili više tačaka kojima korisnik sme pristupiti. Za polazište i odredište `role` je `start` ili `end`. | Izbor tačke uz očuvanje izvornog redosleda na ekranu. Nema proračuna putanje. Za mali pregled bez pomeranja koristiti `interactive={false}`. |
| `pick` | Početni kadar i po potrebi `pinRole="end"`. | Dodir ili pomeranje karte daje lokalni predlog kroz `onPick(point)`. Tek korisnikova potvrda na ekranu može pokrenuti čuvanje. |

Tačka ima imenovana polja za geografsku širinu i dužinu. Za javni prikaz pripremiti samo dozvoljenu geometriju. Komponenta nema pristup podacima naloga da bi mogla da odlučuje o pravu na privatnu adresu. Zadaci na daljinu nemaju oznaku na karti. Lista ostaje dostupan način izbora svakog zadatka i kada se oznake preklapaju.

## Lista i izbor zadatka

U užem prozoru [lista zadataka](../src/discovery/screen.tsx) podiže se preko mape. Kada je spuštena, dodirnite **Lista** da ponovo vidite rezultate. U širokom prikazu lista ima sopstvenu kolonu. Promena širine sama ne bira novo područje za pretragu.

Otvorite pregled preko oznake na mapi pa ga zatvorite. Mapa se vraća na prethodni kadar. Ako ste je u međuvremenu pomerili, zadržava vaš novi kadar. Pri ulasku direktnom vezom nema vraćanja na prethodni kadar.

Izaberite grad, pomerite mapu i odmah otvorite filtere. Dodirnite **Obrišite izbor**, zatim **Prikažite zadatke**. Kada ponovo otvorite filtere, proverite da li je područje ostalo prazno.

## Kamera

Početni `initialCamera={{ center, zoom: 12 }}` koristi se pri otvaranju. Za izričit izbor grada proslediti `command={{ key, center, zoom: 12 }}` sa novim ključem. Za pregled rute koristiti `command={{ key, fit: [start, end], maxZoom: 17 }}`. Po `onCommandHandled(key)` ukloniti iskorišćenu komandu, posebno pre vraćanja iz drugog ekrana. Taj događaj označava predaju zahteva. Konačan kadar stiže kroz `onCamera`.

`insets={{ top, bottom }}` opisuje pokriveni deo mape od gornje i donje ivice. Posle prihvaćenog položaja liste dostaviti nove razmake. Promena razmaka, rezultata ili izabrane kartice sama ne pokreće kameru. U stanju ekrana lokalno sačuvati `center` i `zoom` zajedno sa filterima i položajem liste. Pri povratku ih proslediti kao `initialCamera`. Za različite korisnike i odvojene sesije praviti nezavisne prikaze.

`onCamera(viewport, reason)` daje vidljivi centar, uvećanje, `bounds` vidljivog dela i `frame` cele mape. Samo razlozi `gesture` i `cluster` označavaju radnju na karti. Ekran može ponuditi „Pretražite ovde“. `initial`, `command` i `layout` ne potvrđuju novu pretragu. Kada za kartu ostane manje od 48 jedinica po bilo kojoj osi, nema novog vidljivog područja. Pri `onMoving(true)` i statusu koji nije `ready` sačekati sa potvrdom. Smanjeno kretanje isključuje animaciju kamere.

## Odobrenje lokacije i mreža

`readDeviceLocation()` pozvati tek posle korisnikovog izbora. Traži dozvolu za korišćenje u prvom planu i jedan položaj. Uspeh daje `point` i prijavljenu preciznost u metrima ili `null`. Kod `denied`, `disabled` i `unavailable` ostaviti mogućnost ručnog odabira. Rok za čekanje položaja je 15 sekundi. Istek odbacuje kasni rezultat. Očitavanje nije pretplata na promene. Plava oznaka `me` traje samo dok je ekran prosleđuje. Položaj ne treba slati, beležiti niti koristiti za automatski izbor posla.

Stil je deo aplikacije. [MapLibre](https://maplibre.org/maplibre-style-spec/) prikazuje vektorske pločice i fontove sa javne infrastrukture [OpenFreeMap](https://openfreemap.org/quick_start/). Za imena se bira dostupno polje na željenom jeziku i pismu, zatim odgovarajući lokalni oblik. Objekti, brojevi i nazivi zavise od podataka u [šemi OpenMapTiles](https://openmaptiles.org/docs/schema/). Tačan ulaz proverava korisnik. Nema spoljnog geokodiranja, slanja teksta zadatka ili parametara profila dobavljaču karte.

[Pravila privatnosti od 17. decembra 2026.](https://openfreemap.org/privacy/) navode da zahtevi otkrivaju IP adresu, vreme, URL i mrežna zaglavlja. Iz pločica se vidi područje prikaza, što može otkriti približnu lokaciju ako je mapa na nju centrirana. Hyperknot Software Kft. nastupa kao nezavisan rukovalac. Za isporuku koristi Cloudflare, a za servere i zapise Hetzner u Nemačkoj i Finskoj. Pristupni zapisi nemaju IP i URL, dok ih zapisi grešaka mogu sadržati. Redovni rok je sedam dana, za bezbednosni incident do trideset dana.

Javna usluga nema garantovanu raspoloživost. Ugradnja podrazumeva da su ispunjeni [uslovi dobavljača od 19. decembra 2026.](https://openfreemap.org/tos/) za punoletstvo i ovlašćenje integratora. Aplikacija ne preuzima područja za vanmrežnu upotrebu. Za eventualno posebno preuzimanje uslovi navode najviše 3.000 pločica i 50 MB po izričito pokrenutom paketu, identifikaciju aplikacije i ograničenja paralelnih zahteva. Pri prekidu mreže ponuditi ponovni pokušaj i listu.

Na vidljivom delu karte su oznake [© OpenStreetMap](https://www.openstreetmap.org/copyright) i [© OpenMapTiles](https://openmaptiles.org/). Dodir otvara veze ka izvorima i licencama i [OpenFreeMap](https://openfreemap.org/). Podaci OpenStreetMap su pod ODbL. Za šemu OpenMapTiles važi CC BY.

## Provera

`node --test "tests/map/*.test.mts"` proverava vidljivi kadar, povratak bez promene uvećanja, grupe i cene, testne odgovore uređaja i validnost stila za osam jezika i pisama. Koristi instaliranu MapLibre specifikaciju i sintetičke koordinate. Ne učitava pločice niti pravu lokaciju.

Za promene rasporeda, povratak sa pregleda i primenu filtera pokrenite `node --test tests/discovery/map-shortcut.test.mts tests/discovery/pin-return.test.mts tests/discovery/editor.test.mts`.

Na Android emulatoru B 20. decembra 2026. upoređeni su OpenGL i Vulkan sa MapLibre React Native 11.3.10 i MapLibre Native 13.2.0. Uz OpenGL su se videle tačke gradova i putevi, a nazivi i oznake zadataka su izostajali iako ih je `queryRenderedFeatures` uredno prijavljivao. Problem se javio i sa `surface` i sa `texture`. [Prijava u projektu MapLibre](https://github.com/maplibre/maplibre-native/issues/3648) opisuje isti simptom na emulatoru.

Razvojni APK za emulator sa opcijom Gradle `-Porg.maplibre.reactnative.nativeVariant=vulkan` prikazao je na istoj podlozi Novi Sad, nazive ulica, originalnu oznaku i cenu 9.000 RSD. Provereno je i „Za mene“ uz oba načina rada. Provera na fizičkim telefonima ostaje zaseban korak. Za uređaje bez Vulkana uzeti u obzir [razlike Android izdanja biblioteke](https://github.com/maplibre/maplibre-native/blob/main/platform/android/docs/artifacts.md).

Na uređaju uporediti isti kadar oko Sava centra u tri položaja liste. Proveriti da li su čitljivi pin, cena, oznake izvora, naziv ulice i brojevi kada postoje. Izabrati grad, ručno pomeriti mapu, otvoriti zadatak i vratiti se. Proveriti jednu grupu na istom mestu, odvojene markere, potvrdu tačke uvećane karte, odbijanje dozvole i prekid mreže. Provera tipova i stila sama ne potvrđuje stvarne piksele na Androidu.
