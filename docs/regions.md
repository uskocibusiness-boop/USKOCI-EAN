# Jezik, tržište i Dogovor

Telefon uvozi [regionalni modul](../src/region/index.ts), a serverska funkcija [isti izvor](../supabase/functions/_shared/region/index.ts) ili njegove pojedinačne datoteke. Modul je čist TypeScript bez mrežnih poziva i pristupa uređaju.

`selectMarket(available, selected)` prihvata izbor samo sa liste koju server dozvoljava za konkretnu radnju. Jedino ponuđeno tržište bira se automatski samo kad nema prethodnog izbora. Nedostupan sačuvani izbor vraća `null`. `markets` navodi formate i pozivne brojeve. Dozvole za objavu, prijavu i rad proverava server.

`selectLanguage(deviceLanguages, explicit, fallback)` poštuje izričit izbor, zatim redosled jezika uređaja. Poslednja opcija je prosleđeni jezik ili srpska latinica. U podešavanjima koristiti `languageNames`, u izboru države `marketName(code, language)`. Za svaki prikaz mogu se dodati mali rečnici.

```ts
const ui = createTranslator({
  'Mesto zadatka': { 'sr-Cyrl': 'Место задатка', bs: 'Mjesto zadatka', hr: 'Mjesto zadatka', en: 'Task location' },
  'Za {ime}': { 'sr-Cyrl': 'За {ime}', bs: 'Za {ime}', hr: 'Za {ime}', en: 'For {ime}' },
})
ui('en', 'Za {ime}', { ime: 'Mina' })
```

Izvorni tekst na srpskoj latinici je ključ i rezerva kada prevod nedostaje. `ui.missing(language)` navodi šta još treba prevesti. Polja u vitičastim zagradama ostaju ista na svim jezicima. Podaci korisnika se ne prepisuju u drugo pismo.

Za ekrane se koristi `useT()` ili `useLocale().t` iz [src/i18n](../src/i18n/index.tsx). Izdvojiti punu rečenicu, npr. `t('Novi kod za {n} s', { n: retryIn })`. Održavati svih sedam prevoda u pripadajućoj datoteci [strings](../src/i18n/strings). Novi skup izvesti kao objekat tipa `satisfies FeatureStrings` i dodati u `sections` u [catalog.ts](../src/i18n/catalog.ts). Za uslovni izbor svaka grana treba da ima svoj tekst. Ime, adresu, opis zadatka i ostale korisničke podatke proslediti kao vrednosti ili neposredan prikaz, nikada kao ključ za prevod.

`node --test "tests/i18n/*.test.mts"` proverava ključeve u pozivima, potpunost jezika i polja. Nepoznat ili dinamički ključ prijavljuje s putanjom i redom koda. Zasebno proveriti čitljivost na uređaju, izgovor čitača ekrana i tačnost teksta sa izvornim govornicima. Prevodi dokumenata probnog okruženja važe za lokalnu probu.

U [quantities.ts](../src/i18n/quantities.ts) `countText('task', 22, 'sr-Latn')` daje „22 zadatka“. Prihvata i `application`, `message`, `person`, `place` za mesto u zadatku i `review` za objavljenu ocenu. Broj mora biti nenegativan ceo broj. Oblici za samostalne brojače prate [Unicode CLDR](https://www.unicode.org/cldr/charts/49/supplemental/language_plural_rules.html). Za ugradnju u rečenicu prvo proveriti padež.

`timeAgo(iso, language, timeZone, now)` računa protekle minute, sate pa dane. Posle sedam dana prikazuje datum u zoni zadatka. Pomak sata unapred manji od minuta daje „upravo sada“, a veći ili jednak minutu daje datum. Neispravan trenutak daje crticu. Vreme se računa pri pozivu, bez periodičnog osvežavanja u pozadini. Lokalni testovi upoređuju sve oblike sa ICU u Node okruženju.

## Novac

`Money` čuva `minor` i `currency`. Za RSD, BAM, EUR, MKD i ALL jedinica se deli na sto delova. `parseMoney('10,50', 'EUR', 'hr')` daje 1050 najmanjih jedinica. Neispravan unos vraća `null`. Decimalni znak je zarez, a za engleski tačka. Grupisanje mora pratiti jezik ili koristiti razmake. `formatAmount` daje broj za polje za unos, `formatMoney` uključuje valutu. Za prekogranični prikaz izabrati `'code'` radi jasnog razlikovanja BAM i kilometara.

- Ponuda je od 1 do 99.999.999.999 najmanjih jedinica. Za ukupnu cenu `isPriceMinor(minor, people)` zahteva najmanje po jednu za svako od 1 do 50 mesta.
- `splitMoney` deli **ceo** budžet po izvornom redosledu mesta. Za 100 jedinica i tri mesta daje 34, 33 i 33. Sabirati udele konkretnih mesta. Pre izbora ponovo proveriti slobodna mesta, cenu i verziju na serveru.
- `multiplyMoney` množi celom količinom. Satnica za više ljudi ostaje satnica. `totalsByCurrency` razdvaja valute. Za već izvedeni zbir važi granica bezbednog celog broja, a pri predaji nove ponude ponovo proveriti poslovni limit. Neispravna aritmetika baca `RangeError`.

## Sat i telefon

`resolveLocalTime('2027-10-31', '02:30', 'Europe/Sarajevo')` vraća `ambiguous` sa dva izbora po vremenskom redosledu. Prikazati oba sa pomakom. Kod `gap` ponuditi drugo vreme. Kod `invalid` proveriti datum, sat ili zonu. Za `unique` i izabranu pojavu čuvati lokalni datum, vreme, IANA zonu i `instant` u UTC. `formatDateTime` automatski prikazuje pomak u ponovljenom satu. `localDateTime` daje datum i vreme do sekunde. Obe funkcije prihvataju ISO trenutak sa sekundama i oznakom zone, `Date` ili milisekunde, a nevažeći trenutak odbijaju sa `RangeError`.

Za „sutra“ koristiti `shiftLocalDate(localDateTime(now, zone).date, 1)`. `localDayRange` vraća interval koji uključuje početak dana i isključuje sledeću ponoć. Kada ponoć nije jednoznačna ili datum nije ispravan, vraća `null`. Rezultati zavise od podataka o zonama u izvršnom okruženju.

`normalizePhone(text, localMarket)` koristi zemlju iz polja telefona. Međunarodni unos sa `+` ili `00` ima prednost. Za lokalni broj iz sedam tržišta prihvata 7–9 cifara bez izlazne nule. Ova provera oblika ne utvrđuje dodeljenost broja, uslugu, identitet ni prebivalište. SMS potvrda i dostupnost po operateru ispituju se odvojeno.

Provere su u [tests/region](../tests/region). Pokretanje iz korena je `node --experimental-strip-types --test "tests/region/*.test.mts"`. Koriste samo sintetične ulaze.
