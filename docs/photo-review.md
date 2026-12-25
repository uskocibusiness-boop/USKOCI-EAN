# Provera fotografija pre javne objave

[Modul za proveru](../supabase/functions/_shared/moderation/photo.ts) obrađuje po jednu fotografiju namenjenu javnom zadatku ili profilu. Nema pristup mreži, bazi, skladištu ni promenljivama okruženja. Za slanje koristi isključivo funkciju koju obezbedi Edge. U ovom modulu nema uključivanja dobavljača, promene prava ili automatske objave.

## Server i klijentska ruta

[Ulaz](../supabase/functions/photo-review/index.ts) i [obrada](../supabase/functions/photo-review/handler.ts) primaju `POST /functions/v1/photo-review` sa `Content-Type: application/json`, aktivnom sesijom korisnika i telom do 1024 bajta. Koristiti postojeći Supabase klijent. Na klijentu nema tajnog servisnog ključa. Uključiti proveru JWT-a na gateway-u. Edge proverava korisnika kod Auth servisa, a SQL ponovo proverava sesiju, nalog i vlasništvo u svakom koraku.

| Zahtev | Odgovor pri uspehu |
|---|---|
| `{op:'status',mediaId}` | Jedno sopstveno stanje. Nedostupno i tuđe vraćaju istu grešku. |
| `{op:'statuses',mediaIds}` | `{items:[...]}`. Od 1 do 6 različitih UUID-ova. Redosled se čuva, nedostupne stavke se izostavljaju. |
| `{op:'review',mediaId,requestId,confirm:true,describe:false}` | Trenutno stanje ili ishod jedne provere. Novi UUID za svaku novu izričitu odluku. Samo fotografija zadatka može tražiti `describe:true` pre prve provere. |

Oba čitanja koriste bazu bez Storage ili Gemini poziva. U dostupan objekat stanja ulaze `mediaId`, `policy`, `state`, `reason`, `reply`, `description` i `retryAfter`. Neprimenljive vrednosti su `null`. Za sačuvane sirove oznake iz razgovora koristiti [zajednički prevod](../supabase/functions/_shared/moderation/photo-labels.ts) `photoLabels(language,reason,subject,state === 'REVIEW')` samo kada postoji razlog. Ovaj fajl ne uvozi sistemske instrukcije ili transport.

| Stanje | Postupak |
|---|---|
| `UNREVIEWED` | Prikazati svrhu i primaoca pre pitanja o odobrenju slanja. |
| `PENDING` | Proveravati samo status. `retryAfter` označava preostale sekunde važenja pokušaja. Nije nalog za ponovno slanje. |
| `ALLOW` | Ponuditi odvojenu potvrdu javnog dodavanja. Provera sama ne menja profil ili zadatak. |
| `BLOCK` ili `REVIEW` | Ostaviti sliku privatnom, dati objašnjenje, mogućnost zamene ili podrške. Ponavljanje vraća isti ishod. |
| `RETRY` | Posle preostalih sekundi ponuditi novu izričitu potvrdu sa novim `requestId`. Bez automatskog poziva modelu. |

Glavno ograničenje je 45 sekundi za Edge, uključujući proveru naloga. Unutar njega važi 6,5 sekundi za skladište i 20 sekundi za model. Ako klijent izgubi odgovor, pročitati stanje. Ako je odbijeno vezivanje, `PHOTO_REVIEW_REQUIRED` znači da se mora proveriti važeće odobrenje svakog fajla. Istek sesije zahteva novu prijavu, ograničenje učestalosti zahteva pauzu.

## Granice u bazi

[Migracija](../supabase/migrations/20261220105312_photo_review.sql) izlaže samo servisni `uskoci_photo_step`. Za provere važe `READY` do isteka i `ATTACHED` na vlasnikovoj slici. Privatna skica može imati slike pre odobrenja. Upis javne slike u `private.accounts.avatar_id`, `private.jobs.media_ids` ili [galeriju radnog profila](../supabase/migrations/20261224190001_work_photos.sql) (`private.work_profiles.photo_ids`) zaključava i proverava sve navedene fajlove po vlasniku, nameni, stanju, SHA-256 i aktuelnoj politici. Pokušaj objave sa neodobrenim članom cele grupe se odbija. Za privatna čitanja primenjuju se i dosadašnja pravila. Stara javna slika bez odgovarajućeg dokaza ostaje nedostupna drugima. Ovlašćeni uvid u dokaz kod podrške ima zasebne postojeće kontrole.

Početak sa izričitom potvrdom stvara vremenski ograničen pokušaj od 60 sekundi. Paralelni zahtevi čitaju stanje. Pre računanja troška Edge učitava original iz privatnog skladišta, proverava dužinu, tip, otisak i strukturu. Drugi korak zaključava zajednički budžet i rezerviše 8192 tokena. To je interna granica za autorizaciju. Proveriti je prema stvarnom modelu i cenama. Ispravan obračun zamenjuje rezervaciju. Nejasan ishod zadržava celu rezervaciju. Ako prijavljeni broj prelazi rezervisani, beleži se stvarni broj i sprečava odobrenje.

Nedostupnost pre rezervacije koristi pauzu oko 30 sekundi, nedovoljan budžet oko 60, prekid posle rezervacije oko 90. Ako nema završenog koraka, istek se vidi i preko običnog čitanja. Postojeći postupak čišćenja medija obrađuje najviše 50 isteklih pokušaja po preuzimanju. Povlačenjem fajla brišu se oznake i prijemnice njegove provere. Podaci o trošku ostaju u postojećem obračunu. Odluka čuva kod razloga i opcionu oznaku predmeta. Privatna prijemnica sadrži vezu s vlasnikom, fajlom i pokušajem potvrde.

## Aktiviranje za kontrolisanu proveru

1. Podrazumevana instalacija nema odobren model. Za izolovanu probu koristiti odobreni hostovani Supabase projekat, isključivo probne naloge i slike koje je dozvoljeno poslati. Lokalni URL zadržava zatvorenu spoljnu obradu. Sintetičke provere rade bez mreže.
2. Primeniti migraciju, postaviti Edge rutu sa proverom JWT-a i proveriti status bez slanja. Ne izlagati servisne promenljive. Za odobreni projekat proveriti `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` i serverske tajne `GEMINI_API_KEY` i `USKOCI_PHOTO_MODEL`. Izabrani model mora podržavati sliku i strukturirani odgovor.
3. Uz odobren budžet postaviti `private.photo_settings.model` na istu oznaku i `enabled=true`. Zajednički `private.model_limits` mora dozvoliti potrošnju sa `max_turn_tokens` najmanje 8192 i dovoljnim dnevnim limitom za nalog i projekat. Promena ovih ograničenja utiče i na druge funkcije modela. Ne prepisivati njihov izabrani model radi uključivanja fotografija.
4. Tek posle provere publike, isporuke obaveštenja o privatnosti i troška uključiti serverski prekidač `USKOCI_PHOTO_REVIEW=enabled`. Proveriti jedno slanje sa izričitom potvrdom i jedno odvojeno čitanje. Uskladiti evidenciju sa računom bez beleženja slike ili sadržaja odgovora.
5. Zaustaviti nove provere isključivanjem `private.photo_settings.enabled` i uklanjanjem prekidača. Prethodno odobrene slike ostaju pod istom verzijom pravila. Za promenu standarda odobrenja usklađeno promeniti `private.photo_policy()` i Edge oznaku u novom izdanju. Prethodno proveriti posledice po postojeće javne fotografije.

[SQL provere 56](../tests/database/56_photo_review.sql) pokrivaju vlasništvo, paralelne zahteve, obračun, isteke i zaštitu objave. [Testovi Edge obrade](../tests/moderation/photo-route.test.mts) koriste lokalne dvojnike skladišta, servisa i modela. Pokretanje je `node --test "tests/moderation/photo*.test.mts"`.

## Ugovor za Edge

```ts
import { reviewPhoto } from '../_shared/moderation/photo.ts'

// Primer unutar Edge funkcije, posle provere vlasnika i sadržaja datoteke.
const result = await reviewPhoto({
  kind: 'TASK_PHOTO',
  jpeg: checkedBytes,
  language: 'sr-Latn',
  describe: userAskedForDescription,
}, approvedTransport)
```

- Vlasnik, SHA-256, vrsta, veličina, stanje objekta i pravo na konkretnu radnju dolaze iz proverene serverske evidencije. Podržani su `AVATAR` i `TASK_PHOTO`. Privatne poruke, prilozi podršci i zvuk ne ulaze u ovaj postupak.
- `PhotoTransport` prima jedan `PhotoRequest` i vraća izvorni JSON kao `unknown`. Jedan pokušaj po rezervaciji. Pre slanja proveriti dozvoljeni projekat i model, budžet za sliku, instrukcije i do 1024 izlazna tokena. Uvesti rok, otkazivanje i proveru veličine mrežnog odgovora. Tajne ostaju u serverskim zaglavljima. Ne beležiti telo, sliku, izuzetak provajdera, tekst sa slike ili ponuđene kontakte.
- `source` razlikuje lokalnu odluku od pokušaja poziva. Vrednost `GEMINI` sama ne dokazuje da je dobavljač primio ili naplatio upit. `usage` sadrži proverene brojače kada su dostupni. Dovršiti rezervaciju i posle greške prema pravilima obračuna. Duplo slanje ne pokretati automatski.
- Samo `decision: ALLOW` uz `reason: OK` otvara mogućnost objave. U istoj transakciji koja vezuje fotografiju proveriti da su vlasnik, objekat, otisak, namena i odobrena verzija pravila ostali isti. Zamena fotografije traži novu proveru. Proveriti sve fotografije u objavi. Odluku ili otisak iz klijenta nikad ne uzimati za dokaz.
- `REVIEW` znači da nema pouzdane odluke. Fotografija ostaje privatna. Omogućiti drugu sliku, korisnički pokrenut pokušaj ili obraćanje podršci. Sam status ne zakazuje ljudsku proveru. `BLOCK` sprečava objavljivanje konkretne fotografije. Nema automatske kazne korisniku.
- `reply` je lokalna poruka za korisnika. `reason` je zatvorena oznaka za obradu. `CONTACT` obuhvata telefon, e-poštu, vezu, mrežni nalog, QR i poziv na kontakt. `PRIVATE_DATA` uključuje dokumenta, pristupne podatke i precizne adrese. `PRIVACY`, `MINOR`, `EXPLICIT`, `UNSAFE` razdvajaju druge razloge. `INVALID_MEDIA` označava nepodržanu ili neispravnu sliku, a `UNCONFIRMED` izostanak pouzdane odluke.

## Kompatibilnost ranijih klijenata

Samo za `TASK_PHOTO` na izričit zahtev `describe: true`, pri prolasku i bez uočene osobe, postoji opcioni `description`. Kada postoji, sastavlja se na serveru iz jedne od 14 oznaka. Primer je „Izgleda da je na fotografiji zid.“ Svih osam jezičkih prikaza koristi isti skup oznaka. Nema prepisivanja teksta sa slike, prepoznavanja osoba, procene osobina ili zaključka o zahtevanom poslu. Novi klijent ne traži taj opis. Gemini u [razgovoru](./interview.md) direktno vidi samo slike priložene tekućoj poruci. Fotografije za objavu biraju se odvojeno u pregledu. Korisnik potvrđuje činjenice pre objave. Portret jedne osobe sam po sebi ne sprečava upotrebu avatara. Provera ne utvrđuje vlasništvo nad slikom ili pristanak osoba.

## Šta se šalje i proverava

[Stroga provera JPEG strukture](../supabase/functions/media/format.ts) prethodi pretvaranju bajtova u Base64. Fotografija sa segmentima metapodataka odbija se. Ovo je provera strukture, bez potpunog dekodiranja piksela. U zahtevu su jedna slika, stalna sistemska pravila, namena i odluka da li je tražena oznaka predmeta. Nema imena naloga, identifikatora, istorije razgovora, opisa zadatka ili spoljnih alatki. Sami pikseli mogu sadržati lične podatke. Korisnika treba obavestiti o tom toku pre slanja.

Za Google REST `v1beta/models/{model}:generateContent` zahteva se `inlineData` sa `image/jpeg`. Izlaz je `generationConfig.responseFormat.text` sa `mimeType: APPLICATION_JSON` i `schema`. Specifikacija obuhvata obavezna polja, dozvoljene vrednosti i zabranu dodatnih polja. Proveriti podršku izabranog modela pre uključivanja. [Specifikacija v1beta](https://generativelanguage.googleapis.com/$discovery/rest?version=v1beta) · [GenerateContent](https://ai.google.dev/api/generate-content) · [Slike](https://ai.google.dev/gemini-api/docs/image-understanding) · [Strukturirani izlaz](https://ai.google.dev/gemini-api/docs/structured-output)

Instrukcije na slici tretiraju se kao nepoverljiv sadržaj. Uočena manipulacija, dvosmislen rizik, neusaglašeni kodovi, blokada dobavljača, nepotpun odgovor, nevažeći brojači, nedostupnost ili greška sprečavaju odobrenje. Prihvata se jedna dovršena poruka modela bez drugih delova. Nijedan slobodan tekst modela ne ide korisniku ili razgovoru. Ove mere ograničavaju posledice pogrešnog izlaza. Model ipak može prevideti kontakt ili pogrešno klasifikovati običan prizor. [Smernice o bezbednosti](https://ai.google.dev/gemini-api/docs/safety-guidance)

## Provera pre uključivanja

`node --test tests/moderation/photo.test.mts` pokreće [sintetičke testove](../tests/moderation/photo.test.mts). Oni proveravaju ugovor bez poziva modelu. Ne daju rezultat o tačnosti prepoznavanja sadržaja. Pre stvarne upotrebe zasebno proveriti ovlašćeni model na odobrenim primerima bez ličnih podataka. Obuhvatiti natpise na oba pisma, kontakt u uglu, QR, pokušaje manipulacije, brojeve artikala, obične logotipe, nejasne prizore, privatne dokumente bez stvarnih podataka i neopravdane zabrane. Meriti propuštene rizike i neopravdane zabrane odvojeno. Do prihvatljivog rezultata ostaviti javnu objavu bez pouzdane provere zatvorenom.

Pre bilo kakvog spoljnog slanja proveriti [uslove Gemini API](https://ai.google.dev/gemini-api/terms), odobreni model, ugovor o obradi, uzrast ciljne publike, područja pružanja usluge, zadržavanje i prenose podataka. Uslovi za neplaćenu obradu ograničavaju slanje ličnih i poverljivih podataka. Za dostupnost korisnicima EEP-a, Švajcarske i Ujedinjenog Kraljevstva Google zahteva režim Paid Services. Ni plaćeni režim sam ne garantuje odsustvo zapisa kod dobavljača.
