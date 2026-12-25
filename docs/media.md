# Privatne fotografije i glasovne poruke

## Lokalno pokretanje

Koristite [uputstvo za čist klon](local.md). Posle `stack.py up` iz korena proizvoda primenite migracije po redosledu. Proverite da su prisutni `20261220065423_media.sql` i kasnija registracija grane `media` u funkcijama `private.read_domain` i `private.write_domain`.

```powershell
python -B -X utf8 scripts/local/migrate.py
python -B -X utf8 scripts/local/migrate.py --apply
python -B -X utf8 scripts/local/stack.py sync
python -B -X utf8 scripts/local/trial.py --markets RS
node --test tests/media/files.test.mts
Get-Content -Raw tests/media/roles.sql | docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
python -B -X utf8 scripts/local/media.py test
python -B -X utf8 tests/media/local.py
```

Aktivaciju RS za probu koristite samo u izdvojenom lokalnom okruženju. Test prava se završava sa `ROLLBACK`. HTTP proba koristi dva privremena korisnika, generisanu JPEG sliku i jednu sekundu sintetičkog tona iz Windows AAC enkodera. Za ton se koristi ugrađeni Windows PowerShell sa medijskim komponentama. Proba u završnom koraku proverava vlasništvo i uklanja samo svoje objekte i korisnike. Prekid procesa može ostaviti probne podatke.

Proširena proba `tests/media/local.py` proverava da su lokalni Edge izvori usaglašeni sa projektom. Otvara tri zasebne probne sesije. Za članstvo u razgovoru unosi privatni popunjeni zadatak i dogovor bez javne objave ili obaveštavanja postojećih korisnika. Fotografiju zadatka vezuje unutar iste transakcije. Čitanje, slanje i ponavljanje slanja fotografije i glasa u razgovoru, opoziv i blokadu proverava kroz lokalni API. Proba obuhvata i slučaj kada je Storage već primio objekat, a baza još čeka potvrdu.

Proveru fizičkog brisanja pokrenite kada nema drugih dospelih stavki za čišćenje. Test koristi nepromenjiv snimak baze da proveri red i ubrzava rok samo za svoje povučene priloge. Ako postoji drugi posao, preskače zajedničko preuzimanje, čisti samo svoje privremene podatke i prijavljuje nepotpunu proveru. Za ovu probu nemojte pokretati opštu komandu `purge --apply`. Sva tri naloga i test dijalog su kratkotrajni. Proba ne zahteva ADB, mikrofon ili fotografije sa uređaja.

Za drugo kontrolisano okruženje potrebni su ista istorija migracija, cela funkcija `supabase/functions/media`, postavka `verify_jwt = true` i sistemske vrednosti URL-a, anonimnog i servisnog ključa dostupne samo serveru. Uređaj koristi svoj objavljivi ključ i važeću sesiju. U ovom koraku nije izvršena udaljena primena. Pre nje ponovite proveru blokade i gubitka članstva u konkretnim domenima.

## Životni ciklus priloga

1. Kada osoba odabere fotografiju, sistemski birač predaje kopiju aplikaciji. Aplikacija je smanji i ponovo kodira. Iz JPEG-a uklanja dodatne odeljke, uključujući EXIF i koordinate. Zvučni snimak se pravi u privatnom privremenom direktorijumu. Lokacijski i drugi odeljci sa metapodacima u M4A zamenjuju se praznim prostorom kako se pomeraji audio paketa ne bi promenili. [Expo birač](https://docs.expo.dev/versions/latest/sdk/imagepicker/) · [Expo obrada](https://docs.expo.dev/versions/latest/sdk/imagemanipulator/) · [Expo Audio](https://docs.expo.dev/versions/latest/sdk/audio/).
2. `commit('media.prepare', {kind, mime, bytes, sha256})` vraća samo `{id}`. Vlasnik može imati do 20 nedovršenih priloga. Važenje je 24 sata. Isti zahtev sa istim identifikatorom može vratiti staru potvrdu, ali prijem i čitanje ponovo proveravaju važeća prava.
3. Klijent šalje binarno telo na `POST /functions/v1/media` uz `x-media-op: upload` i `x-media-id`. Server proverava sesiju, tačne bajtove, format, granice i odsustvo dodatnih metapodataka. Upis u privatni `uskoci-media` ne dopušta prepisivanje. Potvrdu kroz `uskoci_media_service` može zatražiti samo servis. Tek posle provere podataka u Storage-u stanje prelazi iz `PENDING` u `READY`.
4. Domen proverava ovlašćenje i poziva `private.attach_media(actor, media_id, expected_kind)` u istoj transakciji kao slanje poruke ili potvrda objave. Isti prilog nije dozvoljeno vezati dvaput. Izmena avatara koristi `commit('media.avatar',{ mediaId, version })`. Vrednost `null` uklanja avatar. Pri uklanjanju već vezanog priloga domen u istoj transakciji poziva `private.retire_media(media_id)`.
5. Preuzimanje ima isti POST put i `x-media-op: download`. Prava se čitaju pre pristupa Storage-u i ponovo pre povratka bajtova. Čitanje u stanju `ATTACHED` zahteva aktivne učesnike, odsustvo blokade i `private.media_visible(actor,media_id)`. Prva migracija dozvoljava samo vlasnika. Svaki dodatni domen proširuje ovu funkciju proverom trenutno važeće veze sa roditeljskim zapisom i članstva. Odgovor nosi `no-store`. Klijenti ne mogu direktno preuzimati, potpisivati, zamenjivati ili popisivati te objekte. [Supabase pravila pristupa Storage-u](https://supabase.com/docs/guides/storage/security/access-control).

| Vrsta | Format | Granica |
|---|---|---|
| AVATAR | JPEG | do 768 px po strani |
| TASK_PHOTO, MESSAGE_PHOTO, SUPPORT_PHOTO | JPEG | aplikacija do 1.920 px po strani, server do 2.048 px |
| MESSAGE_VOICE | AAC-LC mono u M4A | do 120 s i 4 MiB |

Za sve JPEG datoteke granica je 5 MiB. Za zvuk se proveravaju i trajanje, broj paketa i pomeraji u datoteci. Provera strukture nije kompletno dekodiranje ili moderacija sadržaja. Uklanjanje metapodataka ne uklanja lokaciju vidljivu na samoj fotografiji ili izgovorenu u snimku.

## Fotografija profila i galerije

**Fotografija profila.** Ekrani mogu deliti već učitanu sliku u istoj sesiji. [Privremena kopija](../src/media/portrait.ts) je ograničena po veličini i vezana za sesiju. Pre prikaza kopije sa diska aplikacija ponovo proverava pravo čitanja. Posle potvrđene zamene ili uklanjanja [osvežavanje prikaza](../src/data/requests.ts) uklanja staru sliku i iz sažetih kartica. One prikazuju zamenu tek kada je server vrati.

**[Moji radovi](../src/account/work-photos.tsx).** Za radni profil izaberite do šest fotografija. Za [proveru novih fotografija](photo-review.md) preko Google Gemini-ja izaberite **Dozvoljavam proveru**. Ako izostane odgovor i pojavi se **Proverite ishod**, tim dugmetom proverite postojeći zahtev. Posle odobrenja novih slika na aktivnom profilu izaberite **Objavite radove**. Na pauziranom profilu izaberite **Sačuvajte izmene**. Sačuvani radovi postaju vidljivi drugima kada aktivirate profil.

**Provera galerije.** Otvorite drugu fotografiju zadatka preko celog ekrana. Promenite širinu prozora i vratite se na manji prikaz. Ista fotografija treba da ostane izabrana. Ponovite u odeljku **Moji radovi** sa dve već sačuvane slike. Uklonite trenutno prikazanu sliku i izađite bez čuvanja. Kada ponovo otvorite odeljak, proverite da je sačuvana galerija ostala ista.

## Kontrole na telefonu

Iz `@/media` koristite `PhotoButton` sa argumentima `kind`, `onReady(id)` i po potrebi `compact`, `label`, `disabled` i `onBusyChange(busy)`. `VoiceRecorder` prihvata `onReady(id)`, `disabled` i `onBusy(busy)`. U oba slučaja privremeno zaustavite slanje dok traje priprema. Kada stigne ID, prilog je spreman za narednu potvrdu korisnika. Nemojte automatski slati poruku pri izlasku iz razgovora. Za prikaz služe `MediaPhoto` sa `mediaId`, `label`, `style` i mogućim `fallback`, i `VoicePlayer` sa `mediaId` i opciono `durationMs`. Za pregled cele fotografije, uključujući dokaze u prijavama, koristite `fit="contain"`.

Dozvola za mikrofon traži se na zahtev za snimanje. Gubitak fokusa prekida snimanje. Promena naloga i prekid rada odbacuju nezavršenu lokalnu operaciju. Svako novo pokretanje reprodukcije ponovo proverava ovlašćenje. Privremene lokalne datoteke uklanjaju se nakon upotrebe. Nije moguće povući već viđene bajtove ili tuđe kopije. Posle nasilnog gašenja aplikacije Android može privremeno zadržati fajl u njenom kešu. Probu mikrofona, sistemskog dijaloga, prekida pozivom i zvučnika na stvarnom telefonu voditi posebno.

Preuzimanje i prijem imaju zajedničku granicu od 40 sekundi po zahtevu. Prekid poziva zaustavlja čitanje toka i sprečava sledeći pristup skladištu. Ako je raniji upis stigao na server, potvrda za postojeći objekat traži iste bajtove i važeće pravo. Za vreme zatvaranja naloga izuzetak od uobičajene vidljivosti je samo odgovarajući dokaz u otvorenom predmetu za [proverenog operatera](privacy.md).

## Napušteni prilozi

Za odustajanje pre potvrde pozovite `discardMedia(id)`. Serverski pristup prestaje odmah. Istekli nepotvrđeni zapisi takođe gube pristup. Pregled reda je bez izmene.

```powershell
python -B -X utf8 scripts/local/media.py purge
```

Naredba sa dodatkom `--apply` obeležava do 50 isteklih zapisa i uklanja do 20 ranije dospelih objekata. Posle isteka ili uklanjanja postoji pet minuta zaštitnog razmaka. Svaka tura dobija jednokratnu potvrdu za konkretne putanje. Neuspešan pokušaj postaje dostupan sledećoj turi posle pet minuta. Naknadno pristigla datoteka za već uklonjen zapis ponovo ulazi u proveru. Fizičko uklanjanje koristi [Storage API](https://supabase.com/docs/guides/storage/management/delete-objects). Završetak se potvrđuje tek kada objekat više nije među aktivnim zapisima skladišta.

[Privatni servis za održavanje](cleanup.md) prati isti redosled servisnih poziva `claim`, uklanjanje vraćenih putanja isključivo iz `uskoci-media`, pa `purged` sa vraćenim parovima putanja i jednokratnih oznaka. Lokalna skripta ne podržava udaljene ciljeve. Rokove čuvanja vezanih priloga treba usaglasiti sa pravilima po tržištima, posebno za prijave problema i podršku.
