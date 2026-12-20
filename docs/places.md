# Izbor mesta bez mreže

U `src/places` je 248 tačaka iz sedam zemalja. Hrvatska ima 31, Srbija 78, Bosna i Hercegovina 34, Crna Gora 22, Slovenija 26, Severna Makedonija 35 i Albanija 22. Izbor obuhvata 221 naseljeno mesto i početne tačke za [17 beogradskih](https://www.beograd.rs/lat/gradska-vlast/a88363/O-Gradskoj-vlasti.html) i [10 skopskih opština](https://starportal.skopje.gov.mk/newimg/LokalenEkonomskoLokalenSovet/Strateski%20Plan%20na%20LESS%20Skopje.pdf#page=8). Manja mesta mogu izostati.

`searchPlaces('Врачар', { market: 'RS', limit: 8 })` vraća javne predloge, a `placeLabel(place, 'en')` ispisuje „Vračar, Belgrade, Serbia“. Bez ograničenja zemlje upit „Požega“ nudi i Srbiju i Hrvatsku. Pretraga prepoznaje više pisama i neke lokalne skraćenice. Za sva mesta u Srbiji postoje oblici uz predloge, npr. „u Kruševcu“, „iz Novog Pazara“ i „na Savskom vencu“. Prazno polje predlaže glavne gradove. Podrazumevani limit je 12. `placeById('gn:789128')` pronalazi Kragujevac. Nepoznat ID daje `null`.

Koordinate služe da se mapa otvori u blizini mesta. Korisnik zatim potvrđuje položaj. Tačka sama ne potvrđuje adresu, granicu opštine, prebivalište ni pravo na rad. U pretrazi nema mrežnog poziva, pristupa lokaciji telefona ni slanja teksta upita.

## Izvor i navođenje autora

Podaci o mestima © [GeoNames](https://www.geonames.org/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Preuzeti 20. decembra 2026. iz [izvoza po državama](https://download.geonames.org/export/dump/) u datotekama AL, BA, HR, ME, MK, RS i SI sa nastavkom `.zip`. [Opis polja](https://download.geonames.org/export/dump/readme.txt) objašnjava GeoNames ID, WGS84 koordinate i vrstu zapisa. Napravljen je izbor tačaka, prilagođeni su nazivi, dodati oblici za druga pisma i pretragu i pridružene su opštine matičnim gradovima. Beogradske opštine koriste tačke sedišta, skopske tačke područja.

U aplikaciji uz podatke navesti **Mesta prema podacima GeoNames, prilagođeno · CC BY 4.0** sa vezama na izvor i licencu iz `placeAttribution`. Za druge slojeve mape proveriti zasebne uslove dobavljača.

## Usklađivanje

Klijent i serverska obrada koriste iste podatke u `supabase/functions/_shared/places/data.ts` i `supabase/functions/_shared/places/names.ts`. Aplikacija ih ponovo izlaže kroz `src/places`. Izmena naziva za pretragu ne zahteva mrežni poziv. Pri dopuni javnih tačaka dodati novu migraciju za `private.places` i zadržati stabilne ID vrednosti.

Provera `node --test "tests/places/*.test.mts"` poredi lokalne podatke sa početnom migracijom i proverava pronalaženje svakog prikazanog naziva na svih osam jezika i pisama. Kada se uvede sledeća verzija podataka, u testu obuhvatiti i njene promene.
