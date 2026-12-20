# Razgovori „Meni treba“ i „Ja mogu“

`runInterview(input, transport?)` u [zajedničkom modulu](../supabase/functions/_shared/interview/index.ts) vraća podatke za nacrt. [Tipovi](../supabase/functions/_shared/interview/types.ts) opisuju ceo ugovor. Server šalje poslednje sačuvane činjenice istog razgovora, važeći jezik i tržište, trenutno vreme i rezultat `private.interview_catalog()`. Kada je iskaz jasan, nema poziva modelu.

## Primeri za integraciju

Oba primera koriste `{ market: 'RS', language: 'sr-Latn', currency: 'RSD', timeZone: 'Europe/Belgrade', now: '2026-12-20T09:00:00Z', catalog }`. Prikazani su delovi odgovora za proveru, bez vezivanja klijenta za tačan tekst poruke.

```ts
const need = await runInterview({
  ...context, role: 'NEED',
  text: 'Treba mi krečenje zidova u Novom Sadu, sutra, želim ponude.'
})
// status READY, source LOCAL, missing []
// facts.services = [{id:'a1300000-0000-4000-8000-000000000005', label:'Krečenje zidova', modes:['ON_SITE']}]
// facts.people = 1, facts.locations = ['Novi Sad'], facts.priceMode = 'OFFERS'
// facts.schedule = {kind:'FLEXIBLE', startsAt:'2026-12-20T23:00:00.000Z', endsAt:'2026-12-21T23:00:00.000Z'}

const worker = await runInterview({
  ...context, role: 'WORKER',
  text: 'Nudim molerske radove privatno u Novom Sadu, do 15 km.'
})
// status READY, source LOCAL, missing []
// facts.services = [{id:'a1300000-0000-4000-8000-000000000004', label:'Molerski radovi', modes:['ON_SITE'], capacity:'PRIVATE'}]
// facts.areas = ['Novi Sad'], facts.radiusKm = 15
```

`READY` znači da je razgovor prikupio podatke za pregled. Geokodiranje, potvrda tačaka na mapi, provera sadržaja, prihvatanje i objava ostaju zasebne odluke. `ASK` čuva prihvaćene činjenice i vraća pitanje za sledeći korak. `REVIEW` i `BLOCK` zaustavljaju prihvatanje.

Novi posao ulazi u nacrt sa `id: null`, poznatim `parentId` i nizom `path` do krajnje usluge. Pri prihvatanju **server** razrešava svaku stavku pozivom `private.resolve_service(plan jsonb)` u istoj transakciji u kojoj se čuva zadatak ili profil. Trajno se koristi vraćeni UUID. Za proveru ponude služi `private.service_matches(requested uuid, offered uuid, mode text, excluded uuid[] default '{}')`. U ovom primeru širi molerski profil pokriva krečenje, osim ako je navedeno izuzeće.

## Šta ostaje na serveru

1. Učitati poslednju reviziju nacrta za prijavljeni nalog i ulogu. Klijent dostavlja poruku i identitet pokušaja. Za završni upis važe činjenice iz sačuvane revizije. Ne prihvatati niz usluga ili odluku o spremnosti sa uređaja.
2. Ako je pitanje „Gde treba da se uradi posao?“, odgovor „Novi Sad“ dopunjuje isti nacrt. Ispravka „Ipak 6.500 RSD ukupno“ zadržava mesto, termin i broj ljudi. „Želim ponude“ uklanja prethodni iznos i osnovicu. Ispravka datuma uz poznat termin zadržava lokalno vreme. Za vreme koje se ponavlja ili izostaje pri prelasku na letnje računanje traži se razjašnjenje.
3. Jedan zadatak koristi jednu uslugu i jedan način rada. Kod više ljudi proveriti da li je cena ukupna, pojedinačna ili po satu po osobi. Sačuvati iznos u stotim delovima valute tržišta, bez automatske konverzije. Kod ukupne cene iznos mora da bude dovoljan za bar jedan najmanji novčani deo po osobi. Za rad po satu sačuvati i trajanje. „Oko sat vremena“ je procena. Ako je poznat samo početak fiksnog termina, traži se vreme završetka.
4. Za uslugu u profilu potreban je izričit izbor privatnog ili poslovnog rada. Zajednička izjava važi za tada navedene usluge. Ako se doda nova, traži se njen izbor. Jedan profil može obuhvatiti oba načina rada. Na terenu se predlažu mesta i radijus od 1 do 500 km. Za fizički predmet kod rada na daljinu potvrditi zemlju slanja ili grad i zemlju za predaju. Kod primene proveriti presek mogućnosti obe strane.
5. Pre prihvatanja ponovo proveriti vlasnika, sadržaj i verziju, važeće tržište i pravila, način rada, svojstvo, vreme, obe granice fiksnog termina, cenu, broj ljudi od 1 do 50 i potvrđene tačke redom. Za odredišta koristiti geokoder i korisnikov izbor. Ovaj modul prepoznaje nazive i padeže i nema pristup koordinatama. Moderacija javnog sadržaja i dozvola objave su posebna provera.

## Izmene sa pregleda

Izmena prolazi kroz isti `POST /functions/v1/interview` i isti razgovor. Dodaje se samo `focus`. Indeksi kreću od nule, u odnosu na poslednju serversku verziju nacrta. Primer menja drugu stanicu i zadržava početnu.

```json
{
  "requestId": "6122c85d-dd0d-46f2-818d-e293db184a0a",
  "draftId": "70000000-0000-4000-8000-000000000001",
  "role": "NEED",
  "version": 4,
  "focus": { "field": "places", "placeIndex": 1 },
  "text": "Subotica"
}
```

| Uloga | Polja |
| --- | --- |
| Obe | `service`, `mode`, `handoff`, `places` |
| Zadatak | `title`, `description`, `people`, `time`, `duration`, `price` |
| Profil | `bio`, `capacity`, `radius` |

`serviceIndex` bira uslugu za izmenu, način rada, svojstvo ili predaju. Za više usluga na profilu birajte tačan indeks. Ako polje `service` nema indeks, nova usluga dopunjuje profil. `placeIndex` se koristi samo uz `places`. Bez tog indeksa dobija se ceo novi spisak mesta. „Uklonite“ uz indeks uklanja izabranu stavku. Uklanjanje podvrste dok se nudi šira usluga čuva izuzeće te podvrste. Naknadno izričito vraćanje usluge uklanja njeno izuzeće.

Klijent ponavlja isti `requestId` samo sa istom porukom, istim poljem, indeksima, ulogom, nacrtom i verzijom. Promena cilja pri ponavljanju dobija `REQUEST_REUSED`. Posle osvežavanja ponovo pronađite izabrani red u aktuelnom pregledu. [Provera opsega izmene](../supabase/migrations/20261220072503_interview_focus.sql) koristi zaključanu reviziju. [Pravila za potvrđene tačke](../supabase/migrations/20261220074112_draft_controls.sql) vraćaju nagoveštaje za neizmenjene stanice na istom mestu u nizu.

Prirodne ispravke rade i bez `focus`. Na primer, „Ipak u sredu umesto utorka“ zadržava satnicu, a „do 13:00“ dopunjuje već poznat početak. „Neka bude 1.500 po osobi“ koristi valutu tržišta. Predlog opisa čuva prepoznate količine, materijal i način rukovanja. Suptilne izjave i izmene ranije ručno sastavljenog opisa treba proveriti u samom pregledu. Za izgovorenu poruku važe [pravila diktiranja](dictation.md).

Ponovljen jasan odgovor pod novim identifikatorom može zadržati istu vrednost bez slanja modelu. „Samo molerski radovi“ čuva ranije izabrano svojstvo uz tu uslugu. „Dve do tri osobe“ zahteva tačan broj, uz zadržavanje prethodne vrednosti. Nejasna pitanja ostaju za razjašnjenje.

Pri [obnovi prekinutog razgovora](../src/interview/recovery.ts) aplikacija može iskoristiti svež nacrt sa istorijom ako poslednja poruka jednoznačno odgovara lokalnom zahtevu, ulozi, tekstu, stanju i verziji. Čuva ceo snimak sa slikama i tačkama. Inače proverava `drafts.turn` po identifikatoru zahteva. Sama obnova nikad ne šalje poruku ponovo.

[Istorija izmena](../supabase/migrations/20261220085228_draft_focus_history.sql) za izabrano polje čuva i vraća `focus` sa indeksom počev od nule i `version` nacrta pri slanju. Ako je poslednja takva izmena prekinuta na drugom uređaju, „Nastavite izmenu“ vraća tekst u isto polje samo dok je verzija ista. Korisnik zasebno bira slanje. Na novijoj verziji stari indeks se ne prenosi. Stariji nacrti i obične poruke zadržavaju prethodni oblik bez ovih ključeva. [SQL provera](../tests/database/34_draft_focus.sql) prati granicu od 60 poruka, podatke o mestu i profilu, istek pokušaja i pristup vlasnika.

Razgovor prepoznaje nazive, padeže i pisma iz [zajedničkog spiska mesta](places.md) zasnovanog na podacima [GeoNames](https://www.geonames.org/) pod licencom [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Tako „у Крушевцу“ i „na Savskom vencu“ daju odgovarajući naziv kao predlog. Redosled polazišta i odredišta ostaje očuvan. Naziv sam po sebi ne određuje državu, identifikator mesta ni koordinate. Korisnik proverava i potvrđuje tačnu lokaciju na mapi. Posebno proveriti istoimena mesta, poput Požege u Srbiji i Hrvatskoj, i nazive koji se koriste i kao obične reči.

Samo zanimanje ne bira uslugu. Na primer, „Ja sam moler iz Kragujevca, privatno do 20 km“ vodi do izbora između svih molerskih radova i konkretne usluge. „Samo krečenje“ zadržava grad, radijus i izričito navedeno svojstvo. „Sve“ važi samo kao neposredni odgovor na odgovarajuće pitanje o obimu ponude. Samo „da“ ne uključuje celu oblast. Ovo lokalno usmeravanje trenutno pokriva molere, vodoinstalatere i krojače u osam jezičkih varijanti.

Količina predmeta i trajanje posla ne određuju broj izvršilaca. I za podatak dobijen od modela proverava se da navod ima odgovarajuću jedinicu. Kod „dve osobe, tri sata, 1500 na sat po osobi“ osnovica je sat rada jedne osobe, a „1500 za oboje“ znači ukupno 1500. Satnica za celu grupu traži pojašnjenje pre potvrde.

## Katalog i istovremeni upisi

[Migracija](../supabase/migrations/20261220062128_catalog.sql) sadrži jedan koren, 45 grupa, 323 početne usluge i 458 dodatnih naziva. Snimak se obnavlja pri promeni stabla. Ugrađeni `seedCatalog` pokriva izolovane lokalne probe. U aplikaciji proslediti živi snimak da bi tek prihvaćene usluge odmah bile dostupne. Za model se iz indeksa reči i izraza biraju do 28 redova. Brojevi redova u tom zahtevu nemaju trajno značenje.

„Servis dronova“ u obe uloge daje isti naziv i putanju. Kada se usluga prihvati, zaključava se jedan red kataloga, ponovo se proveravaju normalizovani nazivi i upisuje samo nov deo putanje. Ponovni upis istog predloga vraća postojeći UUID. Već postojeća usluga s dozvoljenim načinom rada prolazi bez zaključavanja pisca. Kod `SERVICE_BRANCH_CONFLICT` osvežiti katalog i pregled. Ako se željeni naziv u međuvremenu pojavio u drugoj grani, sledeći potez prikazuje važeći naziv i ID pre nove potvrde. Nepodudarni načini ili nerešena predaja ostavljaju otvoreno pitanje.

Profil s molerskim radovima obuhvata krečenje i njegove buduće podvrste. Izuzeće krečenja uklanja i te podvrste, a zadržava gletovanje. Za preporuku dodatno proveriti da izabrani profil zaista nudi traženi način rada, da pokriva lokaciju ili predaju i da je dostupan. Proširenje načina rada u katalogu ne proširuje samo od sebe profil.

## Poziv modelu

U lokalnom Supabase okruženju Edge radi bez slanja teksta spoljnom modelu i bez rezervacije troška. Za udaljeni poziv potrebni su odgovarajući HTTPS host u Supabase oblaku, podešen `USKOCI_INTERVIEW_MODEL`, serverski ključ i odobrenje modela i budžeta u bazi.

Transport dobija telo za Gemini `generateContent` i vraća neizmenjeni JSON odgovor. Edge bira model i pre poziva proverava rezervaciju. [Zajednički transport](../supabase/functions/_shared/interview/transport.ts) ograničava trajanje i dopušta samo jedan pokušaj. Samo izdvajanje činjenica nema pristup promenljivama okruženja. U jednom potezu može obraditi ispravke usluga, mesta, opisa, broja ljudi, trajanja, cene i kalendara. Prosleđuje ograničen izbor iz kataloga, sažete činjenice i najviše četiri kratka isečka iz istorije. Ne šalje identifikatore naloga ili usluga, stare adrese i potvrđene tačke.

Za novi podatak traži se doslovni trag u tekućoj poruci. Model može pogrešno protumačiti i tačan citat. Konačno značenje proverava osoba na pregledu. Nevažeći odgovor, prekid ili izostanak modela ostavljaju lokalno prepoznate činjenice. Za nejasan posao ostaje pitanje. Oznaka `source: 'GEMINI'` znači da je pozvan transport. Ako nema valjanih podataka o tokenima, polje `usage` izostaje. Odsustvo obračuna ne dokazuje da zahteva ili troška nije bilo.

## Provera

`node --experimental-strip-types --test "tests/interview/*.test.mts"` koristi simulirani transport. [Provere](../tests/interview/) obuhvataju početne identitete i nazive, 784 potpuna lokalna razgovora kroz oba toka i sve dozvoljene načine rada, osam jezika, sedam tržišta, ispravke i greške modela. Veštački sastavljene poruke pokazuju pokrivenost kataloga. Preciznost na slobodnom tekstu i stvarni trošak modela zahtevaju odvojeno merenje.

U izolovanom PostgreSQL 17.12 bez mreže osam istovremenih pokušaja upisa iste nove podvrste na oba pisma dalo je jedan UUID i jednu promenu verzije. Provereni su obnovljen snimak, izuzeća, nepodržani načini, lažni naziv uz poznati ID i uskraćen pristup klijentskim ulogama. Provera živog Gemini servisa nije rađena.
