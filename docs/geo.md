# Pretraga mesta i provera pina

`geo` obrađuje jednu izričitu radnju korisnika. Samo lokalna provera naziva i početno usmeravanje mape opisani su u [Mestima](./places.md). Kucanje, pomeranje mape i odobravanje sistemske dozvole za GPS ne pokreću LocationIQ. Aplikacija traži odvojenu potvrdu pre pretrage po tekstu ili provere odabrane tačke. Potvrda slanja nije potvrda čuvanja niti objave zadatka.

## Ugovor

[Edge funkcija](../supabase/functions/geo/index.ts) prihvata samo POST sa JSON telom do 4.096 bajtova. Potrebni su `USKOCI_GEO=enabled` i serverska tajna `LOCATIONIQ_ACCESS_TOKEN`. Bez njih ili bez `confirm:true` nema poziva provajdera. Vrednosti tajni se ne upisuju u repozitorijum, aplikaciju, odgovor ili dnevnik.

| Radnja | Polja tela | Odgovor |
| --- | --- | --- |
| Pretraga | `mode:"SEARCH"`, `confirm:true` i `text` od 3 do 200 znakova | `candidates` sa do pet elemenata `{label,latitude,longitude}` |
| Provera | `mode:"REVERSE"`, `confirm:true` i brojevi `latitude` i `longitude` | `{resolutionId,placeId,latitude,longitude,city,area,label}` |

- Pre mreže ka provajderu, Edge proverava sesiju i poziva `uskoci_geo_step` sa `actor`, `session_key`, `step:"BEGIN"` i `args:{mode}`. Baza proverava pravo i kvotu. Vraća `market` i `language`. Klijent ih ne bira u zahtevu. Nema automatskog ponavljanja poziva kada mreža zakaže.
- Pretraga ne pravi zapis o potvrđenom mestu. Rezultati iz druge zemlje, duplikati položaja i neispravne koordinate se odbacuju. Pretraga koristi [EU servis za tekst](https://docs.locationiq.com/docs/search-forward-geocoding) sa ograničenjem tržišta i pet rezultata. [Parametri pretrage](https://docs.locationiq.com/reference/search)
- Pri [obrnutoj pretrazi](https://docs.locationiq.com/docs/reverse-geocoding) šalje se položaj koji je osoba izabrala. Tačka najbližeg objekta iz odgovora ne pomera pin. Traže se izvorna polja adrese sa `addressdetails=1` i `zoom=18`. Zadržavaju se razlike između naselja, opštine i grada. [Parametri](https://docs.locationiq.com/reference/reverse-api) [Polja adrese](https://docs.locationiq.com/docs/address-details) [Efekat normalizacije](https://docs.locationiq.com/docs/normalize-address)
- `city` dolazi iz potvrđenog naziva mesta, `area` iz dela naselja ako postoji. Nijedno se ne izvodi iz ulice, kućnog broja, punog prikaza adrese ni slobodnog teksta. `step:"RESOLVE"` dobija samo `{market,latitude,longitude,placeId,territoryId,city,area}` i vraća `{resolutionId,placeId}`. SQL bira dostupnu javnu tačku kad mesto nema sopstveni `placeId`. `territoryId` može biti poznat i za manje naselje. Kada je sigurna samo država, ona ostaje granica preporuka. ID provajdera se ne čuva.
- `label` može sadržati ulicu. Koristi se isključivo za lični pregled rezultata. Puno ime adrese, tekst upita, sirov odgovor i ključ nisu deo RPC-a. Pri čuvanju se šalje privremeni identifikator za proveru vlasnika, položaja, važenja i tržišta. Novi pin zahteva novu potvrdu ili ručni izbor.

[Adapter](../supabase/functions/_shared/places/geo-provider.ts) koristi samo `https://eu1.locationiq.com`, bez preusmeravanja, prosleđivanja naloga, zaglavlja klijenta ili kolačića. Rok za HTTP poziv i čitanje je 6,5 s, gornja granica tela 128 KiB. Izostanak valjanog rezultata daje `GEO_UNRESOLVED`, privremena nedostupnost `GEO_RETRY`, a prekoračena kvota `RATE_LIMITED`. [Greške provajdera](https://docs.locationiq.com/docs/errors)

## Pre uključivanja

Provera javne dokumentacije 20. decembra 2026. nije potvrda aktivnog paketa, ugovora ni buduće cene.

- Za komercijalnu upotrebu besplatnog plana istaknuti vezu [Search by LocationIQ.com](https://locationiq.com). Objavljene granice su 2 zahteva u sekundi, 60 u minutu i 5.000 dnevno po nalogu. Jedna pretraga i jedna provera pina troše dva zahteva. U taj zbir ulaze i ostali korisnici istog naloga. [Cenovnik](https://locationiq.com/pricing) [Pravilo o navođenju izvora](https://help.locationiq.com/support/solutions/articles/36000216093-what-is-limited-commercial-use-) [Izvori podataka](https://locationiq.com/attribution)
- Uslovi od 31. marta 2026. razlikuju izlazne podatke od memorisanja para upita i odgovora radi ponovne upotrebe. Za takav keš besplatnog plana granica je 48 sati. Adapter nema takav keš. Trajanje čuvanja lokacije u proizvodu posebno se ograničava prema svrsi obrade. [Uslovi](https://locationiq.com/tos) [Pojašnjenje](https://help.locationiq.com/support/solutions/articles/36000216111-can-i-save-addresses-from-api-output-)
- Pre slanja stvarnih lokacija treba proveriti osnov obrade, obaveštenje o privatnosti, čuvanje, podobrađivače i prenose. Kod evropskog krajnjeg odredišta nije dokazana isključivo evropska obrada. Objavljeni dodatak o obradi u prilogu A navodi prvenstveno podatke naloga ugovarača. Proveriti sa dobavljačem kako konkretan ugovor pokriva adrese i pinove korisnika. [Privatnost](https://locationiq.com/privacy) [Dodatak o obradi](https://locationiq.com/dpa)

[Testovi](../tests/places/geo.test.mts) koriste izmišljene podatke, zamenjen transport i simuliran ugovor baze. Proveravaju potvrdu, kvotu pre poziva, izbor tržišta, zadržavanje originalnog pina, izostanak adrese iz baze, prekid mreže, veličinu odgovora i greške bez otkrivanja poverljivih podataka. Za ove provere nisu korišćene prave adrese, tajne ni servis provajdera.
