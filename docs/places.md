# Izbor mesta bez mreže

U `src/places` je 248 tačaka iz sedam zemalja prema GeoNames. Hrvatska ima 31, Srbija 78, Bosna i Hercegovina 34, Crna Gora 22, Slovenija 26, Severna Makedonija 35 i Albanija 22. Izbor obuhvata 221 naseljeno mesto i početne tačke za [17 beogradskih](https://www.beograd.rs/lat/gradska-vlast/a88363/O-Gradskoj-vlasti.html) i [10 skopskih opština](https://starportal.skopje.gov.mk/newimg/LokalenEkonomskoLokalenSovet/Strateski%20Plan%20na%20LESS%20Skopje.pdf#page=8). Za Srbiju su dodata još 92 opštinska središta iz Adresnog registra. Tako za svaku od 168 zastupljenih opštinskih jedinica postoji izbor na mapi.

`searchPlaces('Врачар', { market: 'RS', limit: 8 })` vraća javne predloge, a `placeLabel(place, 'en')` ispisuje „Vračar, Belgrade, Serbia“. Bez ograničenja zemlje upit „Požega“ nudi i Srbiju i Hrvatsku. Pretraga prepoznaje više pisama i neke lokalne skraćenice. Za 78 izvornih mesta u Srbiji postoje oblici uz predloge, npr. „u Kruševcu“, „iz Novog Pazara“ i „na Savskom vencu“. Prazno polje predlaže glavne gradove. Podrazumevani limit je 12. `placeById('gn:789128')` pronalazi Kragujevac. Nepoznat ID daje `null`.

Koordinate služe da se mapa otvori u blizini mesta. Korisnik zatim potvrđuje položaj. Tačka sama ne potvrđuje adresu, granicu opštine, prebivalište ni pravo na rad. U pretrazi nema mrežnog poziva, pristupa lokaciji telefona ni slanja teksta upita.

## Izvor i navođenje autora

Podaci o mestima © [GeoNames](https://www.geonames.org/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Preuzeti 20. decembra 2026. iz [izvoza po državama](https://download.geonames.org/export/dump/) u datotekama AL, BA, HR, ME, MK, RS i SI sa nastavkom `.zip`. [Opis polja](https://download.geonames.org/export/dump/readme.txt) objašnjava GeoNames ID, WGS84 koordinate i vrstu zapisa. Napravljen je izbor tačaka, prilagođeni su nazivi, dodati oblici za druga pisma i pretragu i pridružene su opštine matičnim gradovima. Beogradske opštine koriste tačke sedišta, skopske tačke područja.

U aplikaciji uz podatke navesti **Mesta prema podacima GeoNames, prilagođeno · CC BY 4.0** sa vezama na izvor i licencu iz `placeAttribution`. Za druge slojeve mape proveriti zasebne uslove dobavljača.

## Početni prikazi naselja u Srbiji

[Početni prikazi za 4.719 naselja](../src/places/rs-settlement-views.ts) i [92 dopunske tačke za opštine](../src/places/rs-municipal-anchors.ts) izvedeni su iz javnih osa ulica. Izvor je Republički geodetski zavod, Adresni registar, Ulice, preuzeto 22.12.2026. sa [Portala otvorenih podataka](https://data.gov.rs/sr/datasets/adresni-registar/) kao [CSV sa geometrijom javnih ulica](https://download.geosrbija.rs/download-api/opendata-proxy/export?category=ar&layer=ulica_ar&geometry=true&fileName=ulica_csv&format=csv). Primenjuje se [Srpska licenca za otvorene podatke](https://www.ite.gov.rs/extfile/sr/2974/Uredba-o-nacinu-rada-portala-otvorenih-podataka-c.pdf#page=3).

Za svako naselje odabrana je sredina obuhvata ulice najbliža medijanama koordinata. Za opštinu bez ranije tačke prednost ima istoimeno naselje, a inače reprezentativna ulica opštine. Iz državne projekcije EPSG 8682 koordinate su prenete u geografsku širinu i dužinu i zaokružene na tri decimale. Mapa se otvara lokalno, bez slanja teksta radi centriranja. Samo otvaranje mape i promena uvećanja ostavljaju tačku nepotvrđenom. Za konkretnu adresu i pomeranje pina ostaje odvojeno određivanje naziva mesta.

Pri ručnom izboru, npr. „Bukovac, Novi Sad“, naselje ostaje vezano za svoju opštinu. Kada više mesta deli ime, potreban je dodatni podatak. U profilu se razlikuju naselje i celo područje. Baza pri objavljivanju koristi opštinu potvrđenog naselja za filter mesta, uključujući i tačke potvrđene ranijim klijentom. U pretrazi nema dodatnog računanja najbližeg grada za svaki zadatak.

## Orijentiri u Novom Sadu

[Trinaest orijentira](../supabase/functions/_shared/places/anchor.ts) koristi postojeći ID Novog Sada `gn:3194360`. Izvor je **Republički geodetski zavod, Adresni registar, Ulice**, preuzeto 20.12.2026. sa [Portala otvorenih podataka](https://data.gov.rs/sr/datasets/adresni-registar/) kao [CSV sa geometrijom javnih ulica](https://download.geosrbija.rs/download-api/opendata-proxy/export?category=ar&layer=ulica_ar&geometry=true&fileName=ulica_csv&format=csv). Srpska licenca za otvorene podatke omogućava prilagođavanje i komercijalnu upotrebu uz navođenje izvora, datuma, adrese preuzimanja i učinjenih izmena. U aplikaciji za to koristiti `neighborhoodAttribution`. [Uredba o načinu rada Portala otvorenih podataka, član 5](https://www.ite.gov.rs/extfile/sr/2974/Uredba-o-nacinu-rada-portala-otvorenih-podataka-c.pdf#page=3)

Odabrane su javne ulice bez kućnih brojeva. Za svaku je uzeta sredina obuhvatnog pravougaonika ose i preračunata iz državne projekcije SRB_ETRS89/UTM u geografsku širinu i dužinu. Kod više ulica upotrebljen je prosek. Rezultat je zaokružen na tri decimale. Orijentiri su prilagođeni za otvaranje mape. Poluprečnici su samo grube procene za poređenje udaljenosti i ne utvrđuju granice naselja. [RGZ, državna projekcija](https://www.rgz.gov.rs/content/Datoteke/Dokumenta/02%20Pravilnici/Pravilnik%20o%20podeli%20na%20listove%20karata%20i%20planova%20-%2020.01.2012.pdf#page=2)

Matični broj svake od izabranih ulica počinje sa `802824`. U tabeli je preostalih šest cifara.

| Orijentir | Ulice u RGZ | Provera smeštaja |
| --- | --- | --- |
| Detelinara, Stara i Nova | Cela 000293, 000195, 000083. Stara 000083. Nova 000195. | [Plan generalne regulacije, zone 4 i 5](https://www.nsurbanizam.rs/sites/default/files/1847-PGR-Sl-2011-40.pdf#page=2) |
| Jugovićevo | 002233, 002234, 002232 | [JP Urbanizam](https://nsurbanizam.rs/sites/default/files/SKBNS5_2018_Text.pdf#page=42) |
| Liman, I, II, III i IV | Ceo 000653, 000147, 000828, 000042. I 000653. II 000147. III 000828. IV 000042, 000906. | [JP Urbanizam, Limani](https://nsurbanizam.rs/sites/default/files/SKBNS1_Limani_2014_Text_0.pdf#page=33) |
| Telep | 000699, 000199 | [Grad Novi Sad](https://novisad.rs/lat/linija-12-privremena-izmena-trase-na-telepu) |
| Podbara | 000164, 000672, 000561 | [Grad Novi Sad](https://novisad.rs/lat/ulica-marka-miljanova-otvorena-za-saobracaj) |
| Salajka | 000518, 000186, 000551 | [Grad Novi Sad](https://novisad.rs/lat/node/32832) |
| Sajlovo | 001838 | [Grad Novi Sad](https://novisad.rs/lat/pocela-izgradnja-nove-osnovne-skole-na-jugovicevu) |

[Klijentski modul](../src/places/anchor.ts) nudi `anchorFor('na Detelinari','RS')` za početno centriranje i `assessPin(anchor, point)` za lokalnu procenu razdaljine. Ne pokreće mrežni poziv ili upozorenje i nema ovlašćenje da promeni izbor korisnika. Potvrđeni pin i naziv dobijen na osnovu njega imaju prednost. Ručno uneta adresa sa kućnim brojem ne razrešava se orijentirom. Dva naselja zadržavaju dve zasebne stanice. Sam grad u istom opisu ne dodaje treću.

## Gde korisnik radi

U radnom profilu korisnik može da izabere celu zemlju naloga, potvrđena područja ili proizvoljan skup poznatih mesta. „Radim na celoj teritoriji Vojvodine“ bira pokrajinu. „U celoj Srbiji“ bira tržište RS. „Beograd, Novi Sad, Kikinda i Prokuplje“ čuva četiri mesta. Za izbor celog gradskog područja sa okolnim naseljima može da kaže „na teritoriji grada Novog Sada“. Futog pripada tom području. Samo mesto Novi Sad ima uži obuhvat. Za istoimena naselja traži se opština, recimo „Bukovac (Novi Sad)“.

[Obrada razgovora](../supabase/functions/_shared/interview/coverage.ts) čuva uparena polja `territoryIds` i `areas` istim redom. Prihvataju se isključivo poznati parovi ID-ja i naziva sa istog tržišta. Ponovljena mesta i naselja unutar već izabranog područja spajaju se. Izuzimanje dela šire teritorije zahteva precizniji izbor. Za izričit domet, poput „Novi Sad, do 15 km“, zadržavaju se `radiusKm` i potvrđeni centri. Samo rad na daljinu briše oba oblika pokrića. Razgovor za druga polja dobija broj sačuvanih mesta. Aplikacija [prikazuje poslate nazive](../src/places/territories.ts) iz dobijenih podataka, uz oznaku za celo područje.

[Registar](../supabase/functions/_shared/places/territories.ts) i [migracija](../supabase/migrations/20261220104106_work_territories.sql) čuvaju 5.127 jedinica. Veze među njima određuju obuhvat. Geometrija administrativnih granica nije uključena. `resolveTerritory(market,address)` koristi oznaku zemlje i polja već potvrđene lokacije. Bez potvrde zemlje ili uz neslaganje tržišta nema rezultata. Ako adresa pouzdano identifikuje samo širu jedinicu, ona ne dokazuje pripadnost određenom manjem naselju. Naziv ulice i najbliži gradski centar nisu dokazi pripadnosti. Za Kosovo* i druge jedinice van dokumentovanih tržišta nema posebnog izbora ni automatskog pripisivanja drugoj zemlji.

Za preporuke se gleda potvrđeno prvo mesto zadatka. `private.covers_place` proverava pripadanje izboru korisnika preko `private.territory_members`. Za starije tačke bez `territory_id` koristi prethodni `place_id`. Ručna prijava ostaje moguća i van preporuka. Privatni pregled profila vraća `territoryIds` i `territories` sa poljima `id`, `name` i `kind`. Teritorije se izvoze kao `WORK_TERRITORY` i brišu se sa radnim profilom. [Provera baze 55](../tests/database/55_work_territories.sql) obuhvata i prelazak između dva načina izbora.

### Podaci i granice pokrivenosti

- Iz istog izvoza [RGZ, Adresni registar, Ulice](https://data.gov.rs/sr/datasets/adresni-registar/) od 20. decembra 2026. izdvojeni su nazivi i šifre 4.719 naselja i 168 opštinskih jedinica. [Prilagođeni spisak](../supabase/functions/_shared/places/settlements.ts) izostavlja ulice, kućne brojeve i geometriju, ujednačava pisma i dodaje opštinu kada se ime ponavlja. U navodu iznad kod izmena dodati i izbor naziva i šifara naselja i opština. Izvor je adresni sloj, pa mesta izvan njegovog obuhvata mogu izostati. [RGZ, opis prostornih jedinica](https://www.rgz.gov.rs/registar-prostornih-jedinica)
- [Administrativne veze](../supabase/functions/_shared/places/administration.ts) potiču iz gore navedenih izvoza GeoNames, CC BY 4.0. Odabrani su nivoi, prilagođeni nazivi i povezane šifre. Za Novi Sad i Sevojno pregledani su i [karta RZS](https://publikacije.stat.gov.rs/G2022/Pdf/G202213049.pdf#page=7) i [Zlatiborska oblast](https://www.stat.gov.rs/media/4264/zlatiborska.pdf#page=1). Pod Vojvodinom je sedam okruga, 45 opštinskih jedinica i 467 naselja. [Pokrajinska vlada](https://www.vojvodina.gov.rs/vojvodina/o-vojvodini)
- Hrvatska ima 21 jedinicu regionalnog nivoa uključujući Grad Zagreb, BiH tri sa Distriktom Brčko, a Albanija 12. Za Sloveniju, Crnu Goru i Severnu Makedoniju postoje izbor cele zemlje i ranije navedene javne tačke. Pokrivenost sitnijih mesta izvan RS je ograničena. [Provera usklađenosti](../tests/places/territories.test.mts) poredi svaki naziv, ID, roditelja i tržište sa SQL zapisima i proverava svih osam jezika.

## Usklađivanje

Klijent i serverska obrada koriste iste podatke u `supabase/functions/_shared/places/data.ts` i `supabase/functions/_shared/places/names.ts`. Aplikacija ih ponovo izlaže kroz `src/places`. Izmena naziva za pretragu ne zahteva mrežni poziv. Pri dopuni javnih tačaka dodati novu migraciju za `private.places` i zadržati stabilne ID vrednosti.

Provera `node --test "tests/places/*.test.mts"` poredi lokalne podatke sa početnom migracijom i [dopunom za Srbiju](../tests/places/manual-coverage.test.mts) i proverava pronalaženje svakog prikazanog naziva na svih osam jezika i pisama. Kada se uvede sledeća verzija podataka, u testu obuhvatiti i njene promene.
