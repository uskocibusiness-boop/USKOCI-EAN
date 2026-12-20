# Podrška i prijave

## Kako se koristi

U podešavanjima otvorite „Pomoć i podrška“. Odaberite temu, opišite problem i po želji dodajte jednu fotografiju. Za sadržaj otvorite prijavu iz konkretnog zadatka, profila, dogovora, poruke, pitanja, odgovora ili ocene. Za sopstveni sadržaj izaberite „Privatnost i moja prava“. Predmet ima broj, status, poruke i istoriju odluka. Tokom obrade moguće su dopune. Podnosilac može jednom uložiti žalbu na prvu odluku, čak i posle zatvaranja.

Podrška nije služba za hitne intervencije. U porukama izostavite lozinke, verifikacione kodove, tuđe lične podatke i druge nepotrebne detalje. Fotografija može sadržati prepoznatljive podatke i posle uklanjanja metapodataka.

## Ulaz iz aplikacije

`/podrska` prikazuje lične predmete. `/podrska/[id]` otvara jedan predmet tek posle provere prijavljenog naloga. Ne postoji javna stranica predmeta. Za obrazac je dozvoljen jedan cilj iz sledeće tabele.

| Parametar | Provera na serveru |
|---|---|
| `taskId` | Zadatak je dostupan podnosiocu |
| `personId` | Osoba ima aktivan profil i nije blokirana |
| `agreementId` | Podnosilac je učesnik dogovora |
| `messageId` | Pristup razgovoru i baš toj poruci |
| `questionId` | Dostupno pitanje i autor pitanja |
| `answerId` | Ista oznaka pitanja, postoji dostupan odgovor autora zadatka |
| `reviewId` i `authorId` | Dogovor i tačan autor ocene. Važi javnost ocene ili sopstveni zahtev za privatnost |

Primeri su `/podrska?taskId=<uuid>`, `/podrska?reviewId=<uuid>&authorId=<uuid>` i `/podrska?topic=PRIVACY&personId=<uuid>`. Cilj podrazumeva temu `REPORT`. Moguće su i teme `SERVICE`, `TECHNICAL`, `SAFETY` i `PRIVACY`. Samostalna prijava sadržaja zahteva cilj. Klijent iz veze ne prihvata ulogu, ime podnosioca, poruku ili odluku. Server ponovo proverava sva prava pri slanju.

## Ovlašćenja podrške

1. Primenite migracije redom po [lokalnom uputstvu](local.md). `20261220074554_support.sql` uvodi privatni domen. `20261220074619_detailed_search.sql` ga povezuje sa `uskoci_read`, `uskoci_commit`, pravima za [medije](media.md) i [obaveštenjima](alerts.md). Posle `20261220075857_agreements.sql` primenite `20261220081412_support_effects.sql` za stvarno izvršavanje mera i samostalnu žalbu pogođene osobe. Za fotografije i glasovne poruke potrebna je i lokalna funkcija `media`.
2. Uloge se ne dodeljuju instalacijom. Ovlašćeni administrator baze u kontrolisanom postupku dodeljuje konkretnom aktivnom nalogu red u `private.support_agents` za svaku potrebnu temu `scope`. Urediti `granted_at`, obavezni `expires_at` i posebni `can_appeal`. Za opoziv postaviti `revoked_at`. Promena ovlašćenja menja `grant_id` i zahteva novu evidenciju pristupa. Za nezavisnu žalbu potreban je drugi korisnik ovlašćen za tu temu i žalbe. Bez njega predmet ostaje na čekanju.
3. Operater se prijavljuje običnim nalogom u aplikaciju. Posebni „Radni red“ sadrži samo minimalan opis, broj, vreme i status. Važeća uloga na drugoj temi ne daje pristup. Autor prijavljenog sadržaja i podnosilac ne mogu da obrađuju isti predmet. Operater preuzima slobodan predmet ili predmet čijem prethodnom operateru više ne važi pristup. Uloga za žalbu ne dozvoljava reviziju sopstvene odluke.
4. Otvaranje preko `support.view` beleži prikaz u `private.support_views`. Čitanje teksta i fotografija za operatera zahteva istog korisnika, sesiju, važeće ovlašćenje, dodelu, verziju i pristup evidentiran u poslednja dva minuta. Aplikacija proverava otvoreni prikaz posle 75 sekundi. Promena verzije ili prestanak prava zaustavlja naredno čitanje. Zatvoren predmet ostaje dostupan podnosiocu. Već viđene podatke ili tuđe kopije nije moguće povući.
5. Tabele imaju uključen RLS i ukinut neposredan pristup za `anon`, `authenticated` i `service_role`. Nema mobilne operacije za dodelu ili izmenu prava. Administrativne izmene i pristup evidenciji zahtevaju odvojeno upravljanje nadležnostima na serveru. U aplikaciji nema servisnog ključa. Obaveštenje za podnosioca nosi samo `caseId`. Prijavljena osoba ne dobija podatke podnosioca, njegove navode, priloge ni vezu ka izvornoj prijavi. Sama mera može ukazati na konkretan događaj, posebno kada su u dogovoru samo dve osobe.

## Operacije i granice

- `support.inbox` i `support.queue` vraćaju do 30 predmeta, sa sledećom stranicom preko `before`. `support.get` čita do 30 događaja po stranici preko `caseId`, `version` i opcionog `beforeVersion`.
- `support.create` prima `topic`, cilj, `text` i opcioni `mediaId`. Početna poruka i žalba traže bar pet znakova. Svaka poruka ima najviše 3.000 znakova. Za prilog se prihvata samo sopstveni provereni `SUPPORT_PHOTO` u stanju `READY`. Vezivanje se potvrđuje u istoj transakciji. Naknadna dopuna može biti samo fotografija.
- `support.claim`, `support.reply`, `support.request`, `support.decide`, `support.appeal` i `support.close` traže važeći `caseId` i `version`. Podaci se proveravaju pod zaključavanjem predmeta. Potvrda zahteva sadrži samo oznaku i verziju. Ponovljeni zahtev sa istim identifikatorom vraća istu potvrdu. Promena podataka zahteva novu proveru pre potvrde.
- Po nalogu su dozvoljena do 6 otvaranja u satu, 20 dnevno, 24 izmene u 10 minuta i 120 pregleda u 10 minuta u fiksnim vremenskim intervalima. Važe i opšte granice servisa. Ne može se otvoriti još jedna prijava iste osobe za isti sadržaj pre prve odluke.
- Odluka sadrži `outcome`, `reason` i razumljivo obrazloženje od najmanje 12 znakova. Za `ACCEPTED` postoje `RESOLVED`, `PRIVACY` i `RULE_BREACH`. Za `REJECTED` postoje `NO_BREACH` i `INSUFFICIENT`. Kod `RULE_BREACH` predmet mora imati cilj i temu `REPORT` ili `SAFETY`. Odluka po žalbi upućuje na prethodnu pomoću `prior_id`.
- Prilikom izvoza koristiti samo sopstvene predmete, javni deo njihovih događaja i odluka. Izostaviti interne identitete operatera, ovlašćenja, evidenciju pregleda, `target_excerpt`, `material_ids` i `material_digest`. Interna tabela `private.support_measures` povezuje dva predmeta. Izostaviti je iz korisničkog izvoza. Za zasebno obaveštenje autora izostaviti i `target_id` izvornog sadržaja.

## Postupak za odluku i žalbu

1. Otvorite „Radni red“ i preuzmite predmet za koji ste ovlašćeni. Pristup ima smisla samo dok radite na predmetu. Uz izdvojeni tekst operater može videti tačne priloge prijavljenog sadržaja u trenutku podnošenja. U slučaju poruke to je samo njen prilog. Nema prava na ostatak privatnog razgovora. Korisnik sa ličnom blokadom prema učesniku ne može da obrađuje njegov predmet.
2. Ako nedostaju činjenice, izaberite „Zatražite dopunu“. Podnosilac vidi svaku poruku i obrazloženje koje pošaljete u njegov predmet. Izostavite podatke drugih ljudi. Ako se materijal promenio, server odbija uvođenje mere sa `TARGET_CHANGED`. Stare predmete bez otiska materijala ne koristiti za automatsku primenu mere.
3. Kod utvrđenog kršenja pravila odaberite jednu kategoriju koju će autor videti. Dostupne su uznemiravanje, privatni podaci, neželjene poruke, bezbednost i obmana. Pročitajte prikaz posledice, unesite obrazloženje podnosiocu i potvrdite odluku. Server za `RULE_BREACH` traži `confirmed: true` i `basis` iz skupa `ABUSE`, `PERSONAL_DATA`, `SPAM`, `DANGER`, `DECEPTION`. Autor dobija zaseban predmet bez navoda podnosioca, sa vrstom sadržaja, opštim razlogom, posledicom i sopstvenim izdvojenim sadržajem ako je primenljivo.
4. Žalba autora ide na nezavisan pregled u oblasti `SAFETY`. Prvobitni podnosilac i lica koja su već postupala u izvornom predmetu ne mogu učestvovati. Za ukidanje mere operater bira „Ukinite ograničenje“ (`RESOLVED`). Za zadržavanje bira „Zadržite ograničenje“ (`INSUFFICIENT`). Odluka u oba slučaja zahteva obrazloženje. Poništavanje jedne mere ne poništava druge mere, blokade ili već sakrivene stavke.

| Cilj | Dejstvo odluke |
|---|---|
| Profil | Ime i avatar se skrivaju u javnim prikazima. Tuđi pregled radnog profila je nedostupan. Sopstveni nalog i dalje radi |
| Zadatak | Oglas nestaje sa mape i iz pretrage. Nove prijave i izbor se zaustavljaju. Naslov, opis, lokacije i prilozi se uklanjaju iz prikaza ugovorenog posla. Postojeći dogovori ostaju |
| Poruka | Uklanjaju se poruka, prilog, pregled poslednje poruke i njen doprinos broju nepročitanih poruka |
| Pitanje ili odgovor | Skriveno pitanje uklanja i prateći odgovor. Skriven odgovor ne uklanja pitanje |
| Ocena | Samo ocena konkretnog autora izlazi iz javnog prikaza i proseka |
| Dogovor | `private.contact_restricted` ograničava kontakt u oba smera za par korisnika. Čuva se mogućnost završetka, prigovora i prekida po pravilima dogovora. Slobodan tekst iz perioda ograničenja ostaje zaštićen i kasnije |

`private.support_effect(decision_id)` izvršava se sa odlukom u istoj transakciji. Izvorni sadržaj ostaje u bazi. Prihvaćeni zahtev `PRIVACY` sa potvrdom može sakriti samo sopstveni ciljni sadržaj. Opšti zahtev ili zahtev za tuđi sadržaj traži zasebno postupanje. Postupak brisanja, rokovi zadržavanja dokaza, izuzeci i kanal za osobe bez aktivnog naloga moraju biti razjašnjeni pre javnog rada.

## Lokalna provera

Komande se pokreću iz korena proizvoda na izolovanom lokalnom okruženju. Sva tri skupa SQL provera koriste privremene korisnike i završavaju se poništavanjem transakcije.

```powershell
node --test "tests/support/*.test.mts"
foreach ($file in 'tests/support/cases.sql','tests/support/gateway.sql','tests/support/effects.sql') {
  @('begin;', (Get-Content -Raw tests/database/00_fixture.sql), (Get-Content -Raw $file), 'rollback;') |
    docker --context desktop-linux exec -i supabase_db_uskociproizvod psql -X -w -qAt -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres
  if ($LASTEXITCODE -ne 0) { throw "Provera nije prošla za $file" }
}
```

Prvi SQL test proverava ciljeve, sukob interesa, ograničenja, razdvajanje odluka i opoziv. Drugi koristi javne RPC pozive kao uloga `authenticated`, proverava ponovljene zahteve, izolaciju predmeta, pristup prilogu i prekid sesije. Treći proverava posledice za svaki cilj, dve istovremene mere, blokadu, privatnost, žalbe i životni ciklus dogovora. Fotografija u ovim testovima predstavlja provereni red u bazi. Stvarni prenos bajtova i čišćenje testiraju se posebno prema [uputstvu za medije](media.md).
