# Izbor mesta bez mreže

U `src/places` je 248 tačaka iz sedam zemalja. Hrvatska ima 31, Srbija 78, Bosna i Hercegovina 34, Crna Gora 22, Slovenija 26, Severna Makedonija 35 i Albanija 22. Izbor obuhvata 221 naseljeno mesto i početne tačke za [17 beogradskih](https://www.beograd.rs/lat/gradska-vlast/a88363/O-Gradskoj-vlasti.html) i [10 skopskih opština](https://starportal.skopje.gov.mk/newimg/LokalenEkonomskoLokalenSovet/Strateski%20Plan%20na%20LESS%20Skopje.pdf#page=8). Manja mesta mogu izostati.

`searchPlaces('Врачар', { market: 'RS', limit: 8 })` vraća javne predloge, a `placeLabel(place, 'en')` ispisuje „Vračar, Belgrade, Serbia“. Bez ograničenja zemlje upit „Požega“ nudi i Srbiju i Hrvatsku. Pretraga prepoznaje više pisama i neke lokalne skraćenice. Za sva mesta u Srbiji postoje oblici uz predloge, npr. „u Kruševcu“, „iz Novog Pazara“ i „na Savskom vencu“. Prazno polje predlaže glavne gradove. Podrazumevani limit je 12. `placeById('gn:789128')` pronalazi Kragujevac. Nepoznat ID daje `null`.

Koordinate služe da se mapa otvori u blizini mesta. Korisnik zatim potvrđuje položaj. Tačka sama ne potvrđuje adresu, granicu opštine, prebivalište ni pravo na rad. U pretrazi nema mrežnog poziva, pristupa lokaciji telefona ni slanja teksta upita.

## Izvor i navođenje autora

Podaci o mestima © [GeoNames](https://www.geonames.org/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Preuzeti 20. decembra 2026. iz [izvoza po državama](https://download.geonames.org/export/dump/) u datotekama AL, BA, HR, ME, MK, RS i SI sa nastavkom `.zip`. [Opis polja](https://download.geonames.org/export/dump/readme.txt) objašnjava GeoNames ID, WGS84 koordinate i vrstu zapisa. Napravljen je izbor tačaka, prilagođeni su nazivi, dodati oblici za druga pisma i pretragu i pridružene su opštine matičnim gradovima. Beogradske opštine koriste tačke sedišta, skopske tačke područja.

U aplikaciji uz podatke navesti **Mesta prema podacima GeoNames, prilagođeno · CC BY 4.0** sa vezama na izvor i licencu iz `placeAttribution`. Za druge slojeve mape proveriti zasebne uslove dobavljača.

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

## Usklađivanje

Klijent i serverska obrada koriste iste podatke u `supabase/functions/_shared/places/data.ts` i `supabase/functions/_shared/places/names.ts`. Aplikacija ih ponovo izlaže kroz `src/places`. Izmena naziva za pretragu ne zahteva mrežni poziv. Pri dopuni javnih tačaka dodati novu migraciju za `private.places` i zadržati stabilne ID vrednosti.

Provera `node --test "tests/places/*.test.mts"` poredi lokalne podatke sa početnom migracijom i proverava pronalaženje svakog prikazanog naziva na svih osam jezika i pisama. Kada se uvede sledeća verzija podataka, u testu obuhvatiti i njene promene.
