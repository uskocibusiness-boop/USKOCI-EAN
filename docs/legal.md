# Verzije uslova i obaveštenja o privatnosti

Klijent prikazuje javni tekst sa servera na jeziku koji korisnik odabere. U repozitorijumu nema izdanja za javnu upotrebu. `20261220094000_legal_documents.sql` uvodi skladište i provere. Ne uključuje zemlju, poslovne naloge ili automatsko prihvatanje.

## Izdanje za jednu zemlju

1. Odgovorno lice van izvornog koda arhivira odobreni običan UTF-8 tekst, jezik, zemlju, kontakt, datum početka važenja i dokaz revizije. Pravna i jezička provera obuhvataju i kratak tekst koji se prikazuje pre slanja registracije. Za probu koristiti isključivo izmišljene podatke.
2. Svaka izmena teksta zahteva novu oznaku verzije. Oznaka ima 1–64 ASCII slova, cifre, tačke, donje crte ili crtice i počinje slovom ili cifrom. Oznaka `trial.1` je rezervisana. Za sve prevode istog izdanja važi isti par verzija. Ako se ispravlja samo jedan prevod, pripremiti i ostale prevode za novu oznaku pre zamene.
3. Vlasnik baze učitava odobrene parametre iz privatnog izvora kroz kontrolisan postupak. Sledeći obrazac koristi vezane parametre jednog SQL upita. Ne upisivati vrednosti u migracije, komandnu istoriju, javne dnevnike ili klijentske promenljive. Pre izvršavanja proveriti i podešavanja beleženja parametara na serveru.

```sql
insert into private.legal_documents
  (market, language, kind, version, content, notice, review_id)
values
  ($1, $2, 'TERMS', $3, $4, null, $5),
  ($1, $2, 'PRIVACY', $6, $7, $8, $5)
returning market, language, kind, version, digest;
```

Parametri su zemlja, jezik, verzija uslova, tekst uslova, UUID stvarnog odobrenja, verzija privatnosti, puna politika privatnosti i kratko obaveštenje. Ako se menja samo jedna verzija, dodati samo novi red. Puni tekst ima najviše 100.000 znakova, obaveštenje najviše 640. Ne koristiti nevidljive kontrole, HTML, preostale oznake nacrta ili nepotvrđene podatke. Tekst se prikazuje bez izvršavanja HTML-a i skripti.

4. U istoj transakciji uporediti vraćene SHA-256 otiske sa nezavisnim obračunom nad odobrenim UTF-8 bajtovima. Redosled je obaveštenje ili prazan niz, jedan bajt `0x1f` i tekst. Ne menjati razmake, normalizaciju ili završetke redova između provere i upisa. Prekinuti transakciju za svako odstupanje. Sam UUID revizije ne potvrđuje stručnu proveru.
5. Proveriti komplet `private.legal_pairs` za sve obavezne jezike ciljne zemlje. Zadržati `private.markets.state='CLOSED'` do odluke o dostupnosti. Pre uključivanja rešiti i operatera, prava na rad, potrošačke tokove, potrebne jezike, javnu kopiju za čuvanje, kanale podrške i brisanja van prijavljenog naloga. Za promenu aktivnog izdanja pripremiti najavu, dostavu kopija i plan za nedovršene dogovore pre promene. Zaključati ciljni red zemlje i promeniti `terms_version` i `privacy_version` zajedno u odobrenom trenutku. Odluka o `LIVE` i `business_enabled` je odvojena. Baza sama ne proverava pravnu spremnost tih odluka.
6. Proveriti `uskoci_markets()` i `uskoci_documents(market,language)` kao neprijavljen posetilac, zatim registraciju, prethodno prijavljenog korisnika i vlasnika nedovršenog posla. Verzije, prikazani jezik i otisci moraju se poklopiti sa odobrenjem. Izostavljeni prevod izbacuje se iz izbora za prihvatanje. Ako nema nijednog kompletnog para, zemlja u stanju `LIVE` više se ne nudi.

## Isporuka i pristup

Dve nezavisne radnje potvrđuju najmanje 18 godina i prihvatanje uslova. U prijavi za RS TRIAL sažetak je na početku Politike privatnosti. Obe veze u izjavi samostalno otvaraju dokumente i ne menjaju izbor. Izjava o čitanju pripada korisniku. U režimu LIVE aplikacija prikazuje sažetak neposredno uz potvrde i postavlja oznaku `privacySeen` po raspoređivanju tog prikaza. To je signal klijenta o prikazu dokumenta. Ne dokazuje čitanje, stvarni uzrast ili slobodan pristanak za druge svrhe. Odvojene dozvole uređaja i drugi neophodni izbori vode se zasebno.

Pre slanja registracije klijent ponovo dobavlja važeće izdanje. Dok korisnik potvrđuje e-poštu, lokalno zaštićeno stanje čuva referencu i otiske. Tekst se ne šalje u Auth metapodatke. Posle prijave `account.accept` proverava državu, jezik, obe verzije, otiske i potvrde u transakciji, čak i pri ponavljanju zahteva. Vreme u `private.acceptance_proofs` označava prijem na serveru. Ranije i probne potvrde ne dobijaju naknadno izmišljene dokaze. Promena jezika profila ne menja postojeći dokaz.

Posle zamene izdanja korisnik može promeniti jezik prikaza i ponovo potvrditi uslove. Tokom obnove, suspenzije ili povlačenja zemlje prijavljenom vlasniku ostaju dostupni izvoz i zahtev za gašenje. Aktivni dogovor i dalje sprečava gašenje. Za taj slučaj pre objave odrediti kanal za rešavanje posla kada korisnik ne može u redovne ekrane. Prava drugih učesnika i izdvojeni dokazi u sporu ostaju zaštićeni.

Ranije kopije korisnik otvara iz sopstvene istorije u podešavanjima. `account.documents` zahteva njegov zapis o istom izdanju i jeziku. Kod redovne zamene verzija sačuvati stare redove. Za izuzetno povlačenje nedozvoljenog sadržaja vlasnik ažurira samo `withdrawn_at` za tačno određen red. To trajno povlači i istorijske kopije koje se oslanjaju na taj red. Sačuvani dokaz potvrde ostaje prema pravilima naloga. Prikaz može kratko ostati u već otvorenom ekranu. Opoziv ne briše prethodno preuzete kopije. Ispravku uvesti kao novu verziju.

## Lokalna provera

Pripremiti odvojeni [lokalni stack](local.md). Proveriti plan migracija pre njihove primene u lokalnom okruženju. Nakon primene pokrenuti sledeće provere iz korena projekta.

```powershell
npm run typecheck
node --test tests/account/documents.test.mts tests/account/rights.test.mts
python -B -X utf8 scripts/local/contracts.py
```

SQL provere `45_legal_documents.sql`, `46_legal_rights.sql`, `59_trial_documents.sql` i `75_trial_document_pair.sql` koriste sintetičke primerke i završavaju vraćanjem transakcije. U izolovanom okruženju za Srbiju uz `TRIAL` i `trial.1` može se učitati poseban [paket probnih dokumenata](../web/legal/README.md) sa javnim tekstom i kontaktima sa sajta, bez podataka probnih korisnika ili potvrde pravne revizije. Probni prikaz nije deo odobrenih izdanja i ne daje dokaz prihvatanja stvarnih uslova.
