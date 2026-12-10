# USKOČI — ROOT MASTER komanda i dopune (doslovan tekst vlasnika)

Trajni izvršni nalog vlasnika. Ovaj fajl čuva **doslovan** tekst komande i svih dopuna, hronološki; ne menja se osim dodavanjem novih dopuna. Stanje realizacije svake tačke vodi se isključivo u `docs/plan/CODEX_PLAN_RADA.md` (jedini plan). Svaka dopuna je sastavni deo naloga, osim kada vlasnik izričito promeni raniju odluku.

---

## ROOT MASTER komanda (osnovni tekst) — 2026-12-09 09:39 UTC

USKOČI — ROOT MASTER IZVRŠNA KOMANDA ZA KONTINUIRANO INTEGRALNO ZAVRŠAVANJE, RACIONALIZOVANJE, ČIŠĆENJE, OPTIMIZACIJU, USAVRŠAVANJE I KONAČNU KVALIFIKACIJU CELOKUPNOG PROIZVODA

1. Neposredni izvršni nalog vlasnika

Nastavi stvarni razvoj postojeće aplikacije USKOČI od najnovijeg legitimnog GitHub checkpointa.

Repozitorijum:

"uskocibusiness-boop/USKOCI-EAN"

Radna grana:

"work/ai12-retired-profile-cleanup-20261207"

Poslednji nezavisno provereni checkpoint:

"3d8b226040dc66dc97ff16187a046e0eb9effc87"

Obavezno proveri najnovije stanje GitHub repozitorijuma, stvarni HEAD radne grane, sve naknadne commitove, otvorene razvojne promene, CI rezultate i relevantno stanje DEV okruženja.

Centralni dokument:

"docs/plan/CODEX_PLAN_RADA.md"

Koristi AGENTS.md, sve relevantne WI planove, prethodne vlasničke odluke, AI razvojne faze, R06, R10, V2 arhitekturu, SQL migracije, Edge funkcije, testove, prethodne forenzičke nalaze i dokaze stvarne implementacije.

Pročitaj stvarne sadržaje relevantnih dokumenata i izvornog koda. Ne oslanjaj se samo na nazive fajlova, prethodne sažetke i pretpostavke o tome kako je nešto implementirano.

Ova komanda predstavlja objedinjenu vlasničku smernicu za završavanje celokupnog proizvoda.

Ne predstavlja zahtev za:

- Novi plan razvoja.
- Novu aplikaciju.
- V3 arhitekturu.
- Novo stablo.
- Novi matching.
- Paralelne poslovne sisteme.
- Novi beskonačni razvojni projekat.
- Analizu koja se završava bez implementacije.
- Izveštaj o tome šta bi moglo da se uradi.

Želim stvarnu implementaciju, čišćenje, optimizaciju, usaglašavanje, racionalizaciju, usavršavanje i završavanje postojećeg sistema.

Najveći neposredni prioritet predstavljaju AI razgovori, klasifikacija, V2 stablo i njihov uticaj na sve ostale poslovne tokove.

Međutim, zadatak nije završen kada se popravi samo klasifikacija.

Potrebno je da celokupna aplikacija funkcioniše kao jedna smislena, međusobno povezana, jednostavna, optimizovana i profesionalna celina.

Radi u najvećem raspoloživom izvršnom kapacitetu, kroz velike, dubinske i međusobno povezane razvojne celine.

Ne zaustavljaj izvršavanje dobrovoljno nakon jedne popravke, jednog uspešnog testa, jednog commita ili jedne završene WI stavke.

---

I. OSNOVNA FILOZOFIJA FINALNOG SISTEMA

2. Jednostavnost ima prednost

Najjednostavnije ispravno rešenje ima prednost nad složenijim rešenjem koje pokušava unapred da predvidi svaki hipotetički problem.

Ne uvoditi nove mehanizme, slojeve, funkcije, validacije, zaštite, dodatne RPC pozive i poslovne kontrole bez stvarnog opravdanja.

Ne zadržavati istorijske mehanizme samo zato što su nekada uvedeni.

Ako je određena kontrola postala nepotrebna u novoj arhitekturi, treba je ukloniti.

Ako dve ili više funkcija obavljaju istu odgovornost, treba ih racionalno objediniti.

Ako postoji jednostavan autoritativni podatak, nema potrebe svaki put ponovo dokazivati njegovo postojanje kroz deset istorijskih zapisa.

Ne praviti nove sisteme radi rešavanja problema nastalih zbog prevelike složenosti prethodnih sistema.

Prvenstveno uklanjati uzroke složenosti.

Ne uvoditi preventivna ograničenja samo zato što bi teoretski nekada mogao nastati problem.

Ako postojeće jednostavno rešenje pouzdano izvršava poslovnu odgovornost, zadržati ga.

Cilj nije najveći mogući broj kontrola, funkcija i tehničkih mehanizama, već najmanji potreban broj međusobno usaglašenih mehanizama koji pouzdano izvršavaju celokupnu poslovnu logiku.

3. Neophodne zaštite ostaju

Pojednostavljivanje ne znači ukidanje:

- Autentifikacije.
- Autorizacije.
- Vlasništva.
- RLS politika.
- Privatnosti.
- Referencijalnog integriteta.
- Neophodnih poslovnih potvrda.
- Atomskih transakcija.
- Zaštite od duplih poslovnih radnji.
- Zakonskih i bezbednosnih zabrana.
- Ograničenja potrebnih za sprečavanje zloupotreba i nekontrolisanih troškova.

Ali ne mešati stvarne zaštite sa nepotrebnim semantičkim kontrolama, dupliranim proverama, zastarelim pravilima i hipotetičkim problemima.

Neophodna zaštita treba da bude postavljena na odgovarajućem autoritativnom mestu, a ne ponavljana kroz više slojeva bez stvarne potrebe.

4. Način rešavanja problema

Za svaki stvarni problem:

1. Razumeti celokupan poslovni tok.
2. Utvrditi stvarni uzrok.
3. Pronaći sve povezane funkcije, podatke i ekrane.
4. Proveriti da li već postoji odgovarajuće rešenje.
5. Ukloniti uzrok, a ne samo simptom.
6. Usaglasiti sve zavisne delove.
7. Izvršiti relevantnu regresiju.
8. Dokazati stvarni rezultat.
9. Nastaviti dalje.

Ne praviti zakrpe koje samo omogućavaju prolazak jednog testa, dok problem ostaje u drugom sloju sistema.

Ne posmatrati pojedinačni fajl, funkciju ili ekran kao izolovanu celinu ako predstavlja deo šireg poslovnog procesa.

Pre izmene razumeti šta funkciju poziva, šta ona poziva, koje podatke menja, koje poslovne odluke izvršava i koje posledice proizvodi kroz ostatak aplikacije.

---

II. KONKRETNA GREŠKA KOJU TREBA FORENZIČKI ISTRAŽITI

5. Neuspešan razgovor MENI TREBA

Conversation ID:

"f266be19-e0e0-4017-b9ca-11b28a4b8639"

Datum: 09.12.2026, približno 08:11–08:14 po vremenu Srbije.

Korisnik je tražio ukrašavanje prozora za Novu godinu.

Lokacija: Novi Beograd.

Termin: 11.12.2026.

Ukupna cena: 6.500 dinara.

Lokacija je naknadno potvrđena na mapi.

Gemini je ispravno razumeo korisnika i strukturirao naziv, opis, kategoriju, lokaciju, datum i cenu.

Ipak, klasifikacija nije završena.

Nijedan odgovarajući klasifikacioni predlog nije sačuvan, a svih pet pripremljenih pregleda imalo je stanje "PENDING_CLASSIFICATION".

Utvrdi zašto korisnik koji je jasno rekao šta želi i potvrdio potrebne poslovne podatke nije mogao da završi jednostavan zadatak.

6. Stvarni logovi

- 07:12:09 UTC — "TAXONOMY_DECISION_REJECTED RETRYABLE_PROVIDER PROVIDER_INVALID_DECISION"
- 07:12:23 UTC — "NEED_TAXONOMY_HINT_CAPTURE PAYLOAD_UNAVAILABLE"
- 07:12:38 UTC — "TAXONOMY_DECISION_REJECTED RETRYABLE_PROVIDER PROVIDER_INVALID_DECISION"
- 07:13:39 UTC — "AI_PROVIDER_FAILED UNKNOWN"

Katalog verzije 42 bio je dostupan i keširan.

Tokom nezavisne provere aktivne Edge funkcije bile su:

- "uskoci-ai-interview" v247.
- "uskoci-worker-interview" v190.

Proveri stvarno trenutno stanje.

Originalni sadržaj odbijenih Gemini klasifikacionih odluka nije pronađen u dostupnim logovima.

Nemoj izmišljati koju uslugu ili novu putanju je Gemini zaista predložio.

7. Obavezna forenzička reprodukcija

Utvrdi:

- Šta je Gemini stvarno razumeo.
- Šta je pokušao da klasifikuje.
- Da li je izabrao postojeći ID.
- Da li je predložio novu uslugu.
- Da li je predložio novu granu.
- Koji naziv i načine rada je poslao.
- Koji format je server očekivao.
- Gde je predlog odbijen.
- Zašto je odbijen.
- Da li je problem nastao u Edge ili SQL sloju.
- Da li su različite greške posledica istog ili različitih uzroka.

Ako istorijski odgovor nije moguće pronaći, kontrolisano reprodukuj problem sa stvarnim Geminijem.

Razlikuj istorijski dokaz od reprodukovanog rezultata.

Poštuj postojeći AI budžet.

Pre plaćenih Gemini proba izvrši lokalnu proveru stvarnih parsiranja, validacija, Capture funkcija i SQL ugovora, kako se budžet ne bi nepotrebno trošio na već poznate tehničke prepreke.

Ne predstavljaj uspešno izvršavanje sintetičkog JSON-a kao dokaz da je stvarni Gemini razgovor kvalifikovan.

8. Već reprodukovani problemi

Nezavisnim izvršavanjem stvarnih validacionih funkcija iz aktivnog Edge paketa v247 potvrđeno je:

- Validan postojeći ID prolazi.
- Validna nova usluga prolazi Edge.
- Validna nova grana prolazi Edge.
- Različito formulisani nazivi mogu izazvati "PROVIDER_INVALID_DECISION".
- Nepodudaranje načina rada može izazvati istu grešku.
- Nova usluga koja generalno podržava oba načina rada, dok korisnik zahteva jedan, može biti odbijena.
- Neispravno formirana roditeljska putanja takođe može izazvati neuspeh Capture plana.

Ovo su stvarno reprodukovani tehnički mehanizmi, ali nije dokazano koji je izazvao konkretan istorijski neuspeh.

Svaki od navedenih mehanizama zasebno pregledati, razumeti i usaglasiti sa konačnim vlasničkim odlukama, bez obzira na to da li je upravo on izazvao konkretan istorijski neuspeh.

Ne završavati rad samo pronalaženjem prve greške ako kroz isti izvršni lanac postoje druge prepreke koje bi se aktivirale nakon njenog otklanjanja.

---

III. KONAČNA KONCEPCIJA STABLA USLUGA

9. Stablo nije katalog zadataka

Ovo je jedna od najvažnijih vlasničkih odluka.

USKOČI stablo predstavlja zajedničku mrežu stvarnih ljudskih usluga i sposobnosti.

Ne predstavlja pojedinačne zadatke korisnika.

Zadatak nije novi čvor stabla.

Zadatak je zaseban poslovni objekat koji se povezuje sa odgovarajućim SERVICE čvorom preko njegovog stvarnog identifikatora.

Isto važi za sposobnost izvršioca.

Korisnički profil ne treba da bude čvor stabla.

On sadrži potvrđene sposobnosti povezane sa odgovarajućim SERVICE identifikatorima.

Na jedan SERVICE čvor može biti povezano neograničeno mnogo različitih zadataka i odgovarajućih izvršilaca, u okviru stvarnih tehničkih kapaciteta sistema.

Ne dopisivati svaki novi zadatak ispod postojeće usluge kao novu katalošku stavku.

Ne praviti stablo koje raste proporcionalno broju objavljenih zadataka.

Stablo treba da raste kada se pojavi stvarno nova sposobnost koju postojeće stablo ne predstavlja dovoljno dobro.

Zadaci i radni profili mogu se neograničeno razvijati kao poslovni podaci povezani sa smisleno organizovanim katalogom.

10. Praktičan primer

Korisnici mogu objaviti sledeće zadatke:

- Ukrašavanje prozora za Novu godinu.
- Ukrašavanje vrata za praznike.
- Postavljanje ukrasa na terasu.
- Ukrašavanje izloga.
- Postavljanje prazničnih dekoracija u kancelariji.

Ako svi zahtevaju istu sposobnost, dovoljno je da budu povezani sa odgovarajućom uslugom, na primer „Praznično ukrašavanje“.

Naziv pojedinačnog zadatka ostaje naziv zadatka.

Opis pojedinačnog zadatka ostaje opis zadatka.

Ne kreirati novu uslugu za svaki predmet rada, objekat, praznik ili formulaciju.

Navedeni primer ne predstavlja nalog da se automatski kreira baš ta usluga.

Gemini treba da sagleda postojeće stablo i utvrdi da li već postoji odgovarajući čvor.

Ako već postoji dovoljno odgovarajuća usluga, koristiti njen stvarni ID.

11. Smislena veličina kataloga

Stablo treba da sadrži onoliko čvorova koliko je potrebno da predstavlja stvarne sposobnosti i omogući kvalitetan matching.

Ni više ni manje.

Ne težiti povećanju broja čvorova kao pokazatelju inteligencije sistema.

Bolje je imati jednu kvalitetnu i višekratno primenljivu uslugu nego deset mikrousluga koje predstavljaju isti posao.

Nova usluga je opravdana kada njeno razlikovanje stvarno menja vrstu kompetencije koja je potrebna za izvršavanje posla.

Na primer:

- Krečenje dnevne sobe.
- Krečenje hodnika.
- Krečenje spavaće sobe.

Ovo najčešće predstavlja jednu sposobnost.

Ali specijalizovana dekorativna tehnika može predstavljati stvarno drugačiju sposobnost.

Gemini treba da razume tu razliku.

Isti princip primeniti na fizičke poslove, zanatske usluge, digitalne usluge, obrazovanje, pomoć u kući, dostavu, kreativne poslove, IT, obradu fotografija, izradu prezentacija i sve ostale postojeće i buduće oblasti.

Ne uvoditi hardkodovana jezička pravila za svaki od ovih primera. Oni predstavljaju objašnjenje željenog semantičkog ponašanja.

12. REUSE je prvenstveno ponašanje

Ako postoji dovoljno precizna i odgovarajuća usluga, Gemini koristi njen postojeći ID.

Ne kreirati novu stavku zbog:

- Sinonima.
- Grešaka u kucanju.
- Drugačije formulacije.
- Drugačijeg reda reči.
- Lokacije.
- Cene.
- Termina.
- Broja ljudi.
- Količine.
- Veličine.
- Običnih detalja konkretnog zadatka.

Ne zahtevati izbor najdubljeg mogućeg čvora ako postojeća šira usluga već dovoljno precizno predstavlja potrebnu sposobnost.

Istovremeno, ne birati preširoku uslugu kada postoji stvarna odgovarajuća specijalizacija koja bitno utiče na matching.

REUSE ne treba da bude samo tekstualna instrukcija u promptu, već dosledno podržano ponašanje kompletnog postojećeg sistema.

13. Racionalna dubina

Poželjna dubina je najčešće dva do tri smislena nivoa ispod korena.

Dodatni nivoi dozvoljeni su kada predstavljaju stvarne i korisne razlike između sposobnosti.

Ne uvoditi fiksno ograničenje dubine.

Ne zahtevati da sve grane imaju isti broj nivoa.

Ne razvijati svaku postojeću uslugu dalje samo zato što tehnički može imati potomke.

Stablo treba da se zaustavi na nivou na kojem postoji dovoljno precizna, smisleno generalizovana i višekratno upotrebljiva usluga.

Poželjna dubina predstavlja semantičku smernicu za Gemini, a ne novu serversku prepreku.

14. Stvarno stanje kataloga

Nezavisnom DEV proverom utvrđeno je:

- 384 aktivna čvora.
- 1 ROOT.
- 45 GROUP.
- 338 SERVICE.

Raspodela:

- Nivo 1: 13 grupa.
- Nivo 2: 30 grupa i 47 usluga.
- Nivo 3: 2 grupe i 224 usluge.
- Nivo 4: 67 usluga.

Pregledaj da li postoje nepotrebno usitnjene stavke.

Ne vršiti masovno brisanje ili premeštanje bez semantičkog opravdanja i provere svih poslovnih referenci.

Prvenstveno sprečiti buduće nepotrebno usitnjavanje.

Ako postoje stvarni semantički duplikati ili neopravdane mikrousluge, utvrditi njihove poslovne veze, postojeće zadatke, profile, potvrde i matching posledice pre racionalizacije.

Ne narušavati postojeće potvrđene korisničke sposobnosti.

Proveri trenutno stanje kataloga, jer navedene brojke predstavljaju prethodno nezavisno utvrđeno stanje, a ne pretpostavku o trenutnom stanju.

15. ROOT, GROUP i SERVICE

Zadržati postojeću V2 tipizaciju.

ROOT je jedinstveni koren.

GROUP je organizaciona grupa ili podgrupa.

SERVICE je stvarna sposobnost za koju se mogu vezati zadaci i potvrđene ponude izvršilaca.

SERVICE može imati potomke, ali ne mora.

Ne praviti potomka samo zato što se pojavio novi konkretan zadatak.

Ne pretvarati stvarnu širu sposobnost u običnu organizacionu grupu ako ona predstavlja uslugu koju korisnik može ponuditi.

GROUP ne treba tretirati kao potvrđenu korisničku sposobnost samo zato što je organizaciono široka.

16. Smisleno proširivanje

Gemini može predložiti:

- Novu uslugu.
- Novu podgrupu sa uslugom.
- Novu stvarnu užu sposobnost.
- Novu širu sposobnost sa opravdanim potomkom.
- Višeslojnu putanju.
- Potpuno novu glavnu granu ispod postojećeg ROOT čvora.

Ali samo kada postojeća struktura zaista nije dovoljna.

Predložiti najmanju potrebnu strukturu.

Ne praviti dodatne nivoe radi samog proširivanja.

Ne razvijati pojedinačne zadatke kao čvorove.

Ne izmišljati postojeće ID-jeve.

Server dodeljuje stvarne ID-jeve novim čvorovima.

Nakon uspešnog stvaranja nove usluge, njen stvarni ID i postojeća kataloška struktura treba da budu dostupni narednim relevantnim klasifikacionim odlukama.

Ne zahtevati poseban novi sistem za prepoznavanje prethodno kreiranih usluga ako postojeći katalog i Gemini kontekst mogu pouzdano izvršiti tu odgovornost.

---

IV. NAČINI RADA

17. Tri nezavisna podatka

Razdvojiti:

1. Moguće načine rada kataloške usluge.
2. Traženi ili prihvatljivi način rada konkretnog zadatka.
3. Potvrđene načine rada konkretnog izvršioca.

Kataloška usluga generalno može podržavati:

- ON_SITE.
- REMOTE.
- Oba načina.

Konkretan zadatak koristi način koji je naručilac zahtevao ili prihvatio.

Izvršilac koristi načine koje stvarno nudi.

Ova tri podatka imaju različito poslovno značenje i ne smeju biti tretirana kao jedan isti podatak.

18. Gemini slobodno određuje moguće načine rada

Ako korisnik traži čas matematike uživo, Gemini i dalje može kreirati uslugu „Časovi matematike“ sa ON_SITE i REMOTE mogućnostima.

Nije potrebno da konkretan korisnik zahteva oba načina.

Ako korisnik nudi prevođenje samo na daljinu, katalog može imati oba načina, ali njegova ponuda ostaje REMOTE.

Ne prenositi automatski kataloške mogućnosti u korisnički profil.

Korisnički potvrđeni način rada mora biti podržan odgovarajućom uslugom, ali nije potrebno da bude identičan kompletnom skupu mogućih kataloških načina rada.

19. Stvarno stanje načina rada

Aktivni DEV katalog prema prethodnoj proveri ima:

- 201 uslugu samo ON_SITE.
- 68 usluga samo REMOTE.
- 69 usluga sa oba načina.

Baza već podržava željenu koncepciju.

Ne praviti novu arhitekturu načina rada.

Proveriti trenutnu implementaciju i iskoristiti postojeće autoritativne strukture.

20. Problematično ograničenje

Pronađena je instrukcija:

"Every novel SERVICE and mode must have its own reviewed decision. Never add an unrequested mode."

U "singlePassCapturePlanV2", "reviewedPaths" i odgovarajućim SQL funkcijama svaki novi SERVICE i svaki njegov mogući način rada moraju imati zasebnu odluku povezanu sa trenutnim korisničkim zahtevom.

Ukloniti ovu nepotrebnu zavisnost.

Kreiranje kataloške strukture nije isto što i aktiviranje korisničke sposobnosti.

Gemini može definisati sve smislene mogućnosti nove usluge.

Konkretan korisnik dobija samo ono što stvarno zahteva ili nudi.

Pregledati kompletan lanac koji proizlazi iz ove instrukcije, uključujući prompt, izlazni format, parsiranje, korelaciju, Capture, potpisivanje, SQL validaciju i završni upis.

Nije dovoljno ukloniti samo tekst instrukcije ako SQL i dalje zahteva prethodno ponašanje.

21. REMOTE i ON_SITE

REMOTE nije nužno isključivo onlajn rad.

Sačuvati postojeću definiciju rada bez odlaska izvršioca na lokaciju naručioca, uključujući odgovarajuće radionice i handoff mehanizme.

Ne praviti dve kataloške usluge samo zato što jedna sposobnost može imati dva načina realizacije.

Sačuvati postojeću logiku mešovitih zadataka.

Usaglasiti isto značenje kroz Gemini razgovore, katalog, radni profil, zadatak, prijavu, matching i Dogovor.

---

V. GEMINI I SERVER

22. Gemini je centralna semantička inteligencija

Gemini treba da:

- Razume prirodni govor.
- Razume greške u kucanju.
- Razume kontekst.
- Prepozna stvarnu potrebu.
- Prepozna potrebnu sposobnost.
- Razume ponuđenu sposobnost izvršioca.
- Sagleda celo odgovarajuće stablo.
- Izabere postojeći ID.
- Predloži novu uslugu samo kada je potrebna.
- Predloži odgovarajući roditeljski čvor.
- Odredi realne moguće načine rada.
- Vodi prirodan razgovor.
- Postavi pitanje kada postoji stvarna nejasnoća.

Server ne treba da pokušava da razume prirodni jezik bolje od Geminija.

Ne praviti dodatni paralelni semantički klasifikator kroz SQL, regularne izraze, liste ključnih reči ili proizvoljna tekstualna poređenja.

23. Server je autoritativni tehnički izvršilac

Server treba da:

- Proveri format.
- Proveri stvarne identifikatore.
- Proveri vlasništvo i prava.
- Proveri integritet putanje.
- Spreči stvarne duplikate i cikluse.
- Zaštiti korisničke potvrde.
- Izvrši potrebne atomske transakcije.
- Sačuva poslovne podatke.
- Vrati stvarni rezultat.

Ne praviti dodatni semantički klasifikator na serveru.

Ne zahtevati nepotrebno tekstualno poklapanje različitih formulacija istog posla.

Gemini izlaz ostaje tehnički nepoverljiv ulaz dok ne prođe potrebne provere formata, dozvola i integriteta.

Ali tehnička validacija ne treba da se pretvara u drugi sistem semantičkog odlučivanja.

24. Konkretna Edge prepreka

U "backgroundTaxonomyArchitect.mjs" pronađeno je:

"decisions.filter(d => d.service === item.service && d.mode === item.mode)"

Pregledati stvarnu svrhu korelacije.

Naziv konkretnog zadatka i kanonski naziv usluge ne moraju biti isti.

Za MENI TREBA, gde se klasifikuje jedna efektivna usluga, preispitati potrebu dupliranja naziva radi tehničkog povezivanja.

Za JA MOGU, gde može biti više sposobnosti, koristiti odgovarajuće postojeće stabilne identitete stavki ili drugi jednostavan i pouzdan korelacioni mehanizam.

Ne dozvoliti pogrešno povezivanje različitih sposobnosti.

Ali ne koristiti prirodni naziv kao nepotrebnu prepreku validnoj klasifikaciji.

Proveriti kako se ista korelacija koristi prilikom izmene, ponavljanja zahteva, promene načina rada i pripreme pregleda.

25. Konkretna SQL prepreka

U funkciji:

"private.taxonomy_apply_reviewed_capture_v2"

postoji kontrola koja zahteva da završni naziv nove usluge bude normalizovano identičan nazivu "service".

U suprotnom vraća:

"CATALOG_V2_NEW_SERVICE_NOT_REVIEWED"

Potrebno je ukloniti zavisnost koja sprečava stvaranje opšte usluge različitog naziva od konkretnog zadatka.

Ne rešavati samo Edge sloj.

Usaglasiti kompletan lanac od Geminija do autoritativnog SQL upisa.

Sačuvati pouzdanu korelaciju odluke sa odgovarajućom poslovnom stavkom, integritet putanje i sprečavanje neovlašćenih promena.

26. Jednostavan klasifikacioni ugovor

Za postojeću uslugu dovoljan je odgovarajući stvarni ID i potrebna korelacija sa poslovnom stavkom.

Za novu uslugu potreban je smislen naziv, roditeljski ID, potrebna tipizovana putanja i mogući načini rada.

Server dodeljuje nove identifikatore.

Iskoristi postojeći V2 ugovor.

Ne uvoditi novi paralelni format bez potrebe.

Ukloniti nepotrebna ponavljanja istih podataka.

Između Geminija, Edge i SQL sloja treba da postoji jedan usaglašen, jednostavan i precizan ugovor, sa jasnim odgovornostima svakog sloja.

---

VI. UKLANJANJE SISTEMA KOJI NEPOTREBNO KOČE RAD

27. Integralni pregled kontrola

Pregledaj stvarne aktivne kontrole kroz:

- Gemini instrukcije.
- Parsiranje.
- Guard funkcije.
- Strukturirane činjenice.
- Klasifikaciju.
- Capture.
- SQL prijem.
- Pripremu pregleda.
- Potvrdu.
- Save.
- Publish.
- Binding.
- Matching.
- Dispatch.
- Naknadne poslovne tokove.

Za svaku kontrolu utvrdi šta tačno sprečava i da li je to opravdano.

Ne podrazumevati da je svaki istorijski mehanizam i dalje potreban.

Posebno tražiti situacije u kojima različiti slojevi zahtevaju međusobno neusklađene podatke ili uslove koje Gemini ne može istovremeno da ispuni.

28. Kriterijumi za uklanjanje

Za relevantne kontrole utvrditi:

- Stvarnu namenu.
- Stvarne pozive.
- Poslovnu opravdanost.
- Bezbednosnu opravdanost.
- Postojanje dupliranja.
- Uticaj na semantičke odluke.
- Uticaj na prirodnost razgovora.
- Uticaj na performanse.
- Uticaj na troškove.
- Zavisnosti drugih funkcija.
- Mogućnost jednostavnijeg rešenja.

Doneti odluku: zadržati, pojednostaviti, objediniti, ukloniti ili zameniti preciznom dijagnostikom.

29. Posebni prioriteti

Preispitati i ukloniti nepotrebne zavisnosti koje se odnose na:

- Identične prirodne nazive.
- Ponovljeno parsiranje istog JSON-a.
- Zasebnu odluku za svaki kataloški način rada.
- Zasebnu korisničku odluku za svaki novi SERVICE predak.
- Zamrznuti obuhvat budućih potomaka.
- Globalno zastarevanje nepovezanih odluka.
- Nasleđena leksička pravila.
- Nepotrebno prepisivanje Gemini odgovora.
- Ponovljeno čitanje konteksta.
- Višestruko dokazivanje već potvrđenog poslovnog stanja.
- Proizvoljna ograničenja korisničkih sposobnosti.
- Zastarele V1 izvršne putanje.

Ne gasiti neophodne sigurnosne i transakcione kontrole.

30. V1 mehanizmi

U bazi i dalje postoje brojni V1 admission, capture, binding, resolve i post-save mehanizmi.

Aktivna je i "uskoci-taxonomy-postsave-worker" v23 prema prethodnoj proveri.

Utvrdi koje se zaista koriste.

Pregledaj Edge pozive, SQL pozivni graf, Cron, triggere, outbox i prava pristupa.

Ako je mehanizam nepotreban u V2 i nema aktivne poslovne zavisnosti, povuci ga.

Naziv V1 sam po sebi nije dokaz da je funkcija zastarela.

Ne gasiti pouzdanu obradu poslovnih događaja i obaveštenja bez odgovarajuće zamene ili dokaza da nije potrebna.

Ne održavati V1 kao automatsku rezervnu poslovnu putanju ukoliko ona može ponovo aktivirati već odbačenu semantičku logiku.

31. Nasleđena jezička pravila

U "private.taxonomy_risk_triage_v1" postoje hardkodovani izrazi koji mogu izazvati NEEDS_CLARIFICATION.

Primeri uključuju digitalne usluge, kućne usluge, zanatske usluge, fizičke poslove, ručni rad, klimu i nameštaj.

Razdvojiti stvarnu bezbednosnu kontrolu od semantičkog procenjivanja naziva.

Organizaciona grupa „Digitalne usluge“ nije isto što i nejasan korisnički opis „Radim digitalne usluge“.

Gemini treba da proceni stvarnu nejasnoću.

Zadržati opravdane zakonske i bezbednosne zabrane.

Ne koristiti zastarele jezičke heuristike kao drugi klasifikacioni sistem.

---

VI-A. OBAVEZNA DUBINSKA RACIONALIZACIJA, POVLAČENJE ZASTARELIH MEHANIZAMA, ČIŠĆENJE I RASTEREĆIVANJE CELOKUPNOG SISTEMA

Ovo poglavlje predstavlja obavezujući način izvršavanja kompletnog razvoja, a ne zasebnu opcionu fazu čišćenja.

Njegove smernice primenjivati tokom svih narednih razvojnih celina.

31A. Najnovije stvarno stanje ima prednost

Pre početka implementacije utvrdi najnoviji legitimni GitHub checkpoint, pročitaj kompletne promene izvršene nakon poslednjeg nezavisno potvrđenog checkpointa i sagledaj njihovu stvarnu namenu, kvalitet, međuzavisnosti i rezultate.

Ne podrazumevaj da su prethodno implementirana rešenja ispravna samo zato što postoje u kodu, imaju uspešan commit ili prolaze postojeće testove.

Uporedi stvarno ponašanje sa kompletnim vlasničkim odlukama, centralnim CODEX planom, WI stavkama i ovom ROOT MASTER komandom.

Ako je novije rešenje nepotrebno komplikovano, međusobno suprotstavljeno ili predstavlja odstupanje od željenog proizvoda, racionalizuj ga.

Ne vraćaj automatski starije verzije sistema.

Ne poništavaj već urađene ispravke bez razumevanja njihovog stvarnog razloga.

Ako postoje paralelne novije promene, usaglasi ih sa najnovijim legitimnim stanjem umesto da ih neprimetno pregaziš.

31B. Potpuno razumevanje prethodnih i poslednjih grešaka

Pre konačnog zatvaranja problema rekonstruiši kompletan izvršni lanac razgovora o ukrašavanju prozora.

Prati stvarne podatke od korisničke poruke, Gemini instrukcija, strukturiranih činjenica i klasifikacione odluke, preko Edge validacije, Capture mehanizma i SQL funkcija, do pripremljenog pregleda.

Utvrdi sve prepreke koje mogu odbiti inače semantički ispravnu odluku.

Razlikuj neposredan uzrok konkretnog istorijskog neuspeha od drugih nezavisno reprodukovanih nedostataka.

Ako originalna odluka nije dostupna, nemoj je izmišljati. Izvrši kontrolisanu reprodukciju u okviru odobrenog AI budžeta.

Ne završavaj popravku otklanjanjem samo prve pronađene prepreke.

Pregledaj da li su iste kontrole ili međuzavisnosti uzrok prethodnih neuspeha drugih MENI TREBA i JA MOGU razgovora.

Kada postoji sistemski uzrok, reši ga sistemski.

Ne dodavati poseban izuzetak za ukrašavanje prozora, praznike ili određenu konkretnu uslugu.

31C. Kompletan izvršni graf

Za svaku značajnu funkcionalnu celinu prati stvarne međuzavisnosti kroz:

- Aplikaciju i ekrane.
- Navigaciju.
- Hook-ove i klijentske servise.
- Klijentsko stanje.
- Edge handlere i zajedničke module.
- RPC funkcije.
- Privatne SQL funkcije.
- Tabele, poglede i indekse.
- Triggere i Cron.
- Outbox, dispatch i retry mehanizme.
- RLS i prava izvršavanja.
- Poslovne potvrde.
- Lokalno skladište i keš.
- Testove i dijagnostiku.

Utvrdi šta je stvarno aktivno, šta predstavlja autoritativnu poslovnu putanju, šta je duplikat, šta je zastarelo i šta predstavlja neophodnu infrastrukturu.

Ne pravi poseban novi sistem za svaku pronađenu grešku.

Ne posmatraj samo direktne reference u izvornom kodu.

Proveri i indirektne pozive, dinamičke RPC pozive, triggere, Cron rasporede, pozadinske radnike, poslovne događaje, mobilne verzije i serverske zavisnosti.

Posebno vodi računa da stara funkcija koja više nije pozvana iz novog ekrana i dalje može biti aktivirana preko drugog poslovnog toka.

31D. Stvarno povlačenje zastarelih mehanizama

Kada je dokazano da je određeni mehanizam nepotreban ili zamenjen:

1. Pronađi sve njegove aktivne pozive i zavisnosti.
2. Uskladi sve legitimne korisnike njegove funkcionalnosti.
3. Ukloni nepotrebne pozive.
4. Povuci zastarele izvršne putanje.
5. Ukloni nepotrebne triggere, Cron poslove, Edge pozive i prava izvršavanja, kada je bezbedno i opravdano.
6. Očisti mrtav kod, neupotrebljene module, zastarele konfiguracije i nepotrebne importe.
7. Povuci neupotrebljene tabele, kolone, funkcije, indekse, poglede i druge objekte samo nakon provere referenci, poslovnih podataka i mogućnosti bezbedne migracije.
8. Uskladi testove i dokumentaciju.
9. Dokaži da legitimni poslovni tokovi i dalje funkcionišu.

Ne ostavljaj stari sistem aktivnim samo zato što je novi sistem dodat preko njega.

Ne zadržavaj zastarele mehanizme kao nepotrebne rezervne putanje koje mogu ponovo proizvesti ranije otklonjene greške.

Ne prepravljaj istorijske primenjene migracije i ne briši potrebnu istoriju, evidencije i poslovne podatke.

Ako je za postojeće mobilne verzije privremeno potrebna kompatibilnost, zadržati samo minimalnu potrebnu kompatibilnu putanju i jasno evidentirati njenu namenu i uslov konačnog povlačenja.

Ne dozvoliti da kompatibilnost postane trajni paralelni poslovni sistem.

31E. Razlikovanje gašenja, povlačenja i brisanja

Gašenje nepotrebnog izvršavanja nije isto što i fizičko brisanje svih istorijskih podataka.

Kada se utvrdi da je određeni mehanizam zastareo, odabrati odgovarajući način povlačenja:

- Uklanjanje nepotrebnog poziva.
- Prekid izvršavanja zastarele grane.
- Gašenje nepotrebnog Cron posla.
- Povlačenje zastarelog Edge handlera.
- Uklanjanje nepotrebnog prava izvršavanja.
- Objedinjavanje dupliranih funkcija.
- Uklanjanje mrtvog izvornog koda.
- Bezbedna migracija postojećih podataka.
- Fizičko uklanjanje zastarelog objekta kada više nema zavisnosti i kada je to opravdano.

Ne gasiti zajednički mehanizam koji i dalje izvršava druge legitimne poslovne odgovornosti.

Ako se stari mehanizam koristi i za potrebne i za nepotrebne funkcije, razdvojiti stvarne odgovornosti i ukloniti samo nepotrebni deo.

31F. Minimalan broj autoritativnih mehanizama

Za svaku poslovnu odgovornost utvrdi najjednostavniji postojeći autoritativni izvor podataka i izvršavanja.

Ne održavaj više paralelnih mehanizama koji nezavisno utvrđuju istu poslovnu činjenicu.

Posebno racionalizuj:

- Klasifikaciju.
- Potvrđene sposobnosti.
- Matching.
- Lokacije.
- Pinove.
- Popunjenost zadataka.
- Statuse prijava.
- Statuse Dogovora.
- Predloge izmena.
- Otkazivanja.
- Sporazumna otkazivanja.
- Osvežavanje ekrana.
- Obaveštenja.

Istorijski zapisi mogu biti potrebni za reviziju i dokazivanje, ali ne moraju predstavljati dodatnu prepreku svakoj redovnoj poslovnoj radnji ako je trenutno autoritativno stanje pouzdano.

Razlikovati istorijski dokaz od podatka koji treba koristiti za redovno poslovno izvršavanje.

Ako je potvrđena sposobnost već pouzdano evidentirana, matching ne treba nepotrebno da rekonstruiše kompletnu istoriju razgovora iz kojeg je nastala.

31G. Neophodne kontrole i nepotrebne prepreke

Razlikuj:

- Bezbednosne i autorizacione kontrole.
- Kontrole integriteta podataka.
- Neophodne poslovne potvrde.
- Tehničke validacije formata.
- Semantičke kontrole koje dupliraju Gemini inteligenciju.
- Istorijske kontrole koje više nemaju opravdanu svrhu.
- Ponovljene provere istog autoritativnog stanja.

Prve četiri kategorije zadrži i racionalizuj gde je opravdano.

Poslednje tri ukloni kada je potvrđeno da su nepotrebne.

Ne uvodi novi sloj zaštite kao zamenu za uklonjeni nepotrebni sloj, osim ako postoji konkretan dokaz stvarnog problema.

Posebno preispitati mehanizme koji su nekada bili potrebni tokom eksperimentalnog razvoja V1, prelaska na V2 ili privremene stabilizacije, ali više ne predstavljaju potrebnu odgovornost konačnog sistema.

31H. Jednostavan i usaglašen klasifikacioni ugovor

Razdvoji identitet korisničkog zahteva, kanonski naziv kataloške usluge, moguće kataloške načine rada i stvarne korisničke načine rada.

Korelacija između Gemini odluke i korisničke stavke ne sme zavisiti od identičnosti prirodnih naziva.

Potvrđeni korisnički načini rada moraju biti podržani odgovarajućom kataloškom uslugom, ali katalog može imati šire mogućnosti od pojedinačnog korisničkog zahteva.

Ne zahtevaj zasebnu korisničku potvrdu za svaki organizacioni čvor i svaki mogući kataloški način rada.

Sačuvaj stvarnu korisničku saglasnost za poslovne podatke i sposobnosti koje se aktiviraju.

Uskladi isti princip kroz Gemini, Edge, SQL, pregled, Save, Publish, direktno dodavanje usluga i matching.

Ne ostavljati međusobno neusaglašene ugovore u različitim slojevima.

31I. Racionalizacija bez degradacije proizvoda

Čišćenje ne sme rezultirati gubitkom legitimnih funkcionalnosti.

Posebno proveri da pojednostavljivanje klasifikacije ne narušava:

- Profile.
- Zadatke.
- Lokacije.
- Mape.
- Pinove.
- Prijave.
- Izbor kandidata.
- Broj izvršilaca.
- Dogovore.
- Izmene.
- Otkazivanja.
- Sporazumna otkazivanja.
- Poruke.
- Obaveštenja.
- Ocenjivanje.
- Privatnost.

Proveravaj pozitivne i negativne poslovne scenarije.

Ne uklanjaj legitimnu zaštitu samo zato što je tehnički složena. Prvo utvrdi može li se ista odgovornost izvršiti jednostavnije.

Ne zadržavaj nepotrebnu složenost samo zato što je za nju napisano mnogo prethodnih testova.

Testovi treba da štite odobreno poslovno ponašanje, a ne istorijski način implementacije.

31J. Stvarno rasterećenje sistema

Izmeri i racionalizuj:

- Broj mrežnih poziva po poslovnom toku.
- Broj SQL i RPC izvršavanja.
- Ponavljanje čitanja i obrade istih podataka.
- Veličinu Gemini konteksta.
- Broj dodatnih AI pokušaja.
- Vreme klasifikacije.
- Vreme do prvog korisniku vidljivog odgovora.
- Vreme pripreme pregleda.
- Save i Publish.
- Matching i dispatch.
- Opterećenje baze.
- Nepotrebne pozadinske procese.
- Učitavanje i renderovanje aplikacije.

Ne predstavljaj pretpostavljeno poboljšanje kao izmerenu optimizaciju.

Uporedi stvarno stanje pre i posle izmene u uporedivim uslovima.

Ne meriti samo brzinu uspešnog pojedinačnog poziva.

Meriti koliko stvarnih poziva, pokušaja, čekanja i izvršavanja je potrebno da korisnik završi kompletan poslovni tok.

Jednostavan sistem koji uspešno završi radnju iz prvog pokušaja može biti znatno efikasniji od pojedinačno brzih funkcija koje izazivaju ponovljene pokušaje i međusobne konflikte.

31K. Jedan sistem kroz sve ekrane

Nakon svake veće logičke izmene proveri njene posledice kroz sve povezane ekrane, server, bazu, obaveštenja i poslovna stanja.

Ne završavaj određenu funkcionalnost samo zato što radi izolovano.

Završen zadatak, izmenjen profil, povučena prijava, promenjen pin ili otkazan Dogovor moraju imati konzistentno značenje kroz celu aplikaciju.

Proveri da stari klijentski keš, zastarela lokalna kopija ili paralelni proračun statusa ne poništavaju ispravno autoritativno serversko stanje.

Koristi postojeće mehanizme osvežavanja gde su odgovarajući.

Ne graditi novu infrastrukturu osvežavanja samo zato što pojedinačni ekran nije pravilno povezan.

31L. Smislene razvojne celine

Radi u velikim, smislenim, međusobno povezanim razvojnim celinama.

Ne praviti novu WI stavku za svaku sitnu grešku, pojedinačni import, funkciju, pomoćni test ili mali tehnički detalj.

Grupiši povezane probleme prema njihovom stvarnom sistemskom uzroku i poslovnoj odgovornosti.

Na primer, neusaglašena korelacija naziva, načina rada i Capture ugovora predstavlja povezanu razvojnu celinu koju treba rešiti kroz Gemini, Edge i SQL, a ne niz međusobno nezavisnih zakrpa.

Kada završiš jednu celinu, izvrši potrebnu regresiju, evidentiraj stvarno stanje i nastavi sledeću celinu prema centralnom planu i vlasničkim prioritetima.

Ne zaustavljaj rad dobrovoljno posle pojedinačne popravke, jednog testa ili jednog commita.

Ako postoji stvarna tehnička prepreka, pokušaj da je otkloniš u okviru postojećih ovlašćenja.

Ako to nije moguće, precizno evidentiraj prepreku i nastavi druge nezavisne legitimne radove u raspoloživom izvršnom kapacitetu.

Ne predstavljaj nedostupno okruženje, neizvršeni test ili neprimenjenu migraciju kao završen posao.

31M. Jedinstvena ažurirana evidencija

Kontinuirano usklađuj postojeći centralni CODEX plan i pripadajuće WI evidencije.

Za značajne zahvate evidentiraj:

- Stvarni problem.
- Stvarni uzrok.
- Relevantne međuzavisnosti.
- Uklonjene mehanizme.
- Ugašene mehanizme.
- Objedinjene mehanizme.
- Racionalizovane kontrole.
- Zadržane neophodne kontrole.
- Izmenjene poslovne putanje.
- Dokaze regresije.
- Rezultate merenja.
- Preostale prepreke.

Ne stvaraj nove paralelne planove koji će kasnije biti neusaglašeni sa postojećim centralnim planom.

Evidencija mora omogućiti nastavak rada od tačnog checkpointa bez ponavljanja već završenih analiza i implementacija.

Ne trošiti nesrazmerno mnogo vremena na pravljenje novih izveštaja umesto stvarne implementacije.

Dokumentacija treba da prati izvršeni rad, a ne da ga zamenjuje.

31N. Konačna kvalifikacija racionalizovanog sistema

Pre proglašenja aplikacije spremnom za izdanje proveri kompletnu izvornu implementaciju, CI, DEV, stvarne Gemini razgovore, integralne poslovne tokove, ponašanje na uređajima, potrebne dozvole, prijavu i odjavu, privatnost, brisanje naloga, medije, obaveštenja, navigaciju, R46 animaciju i Expo SDK 58.

Razlikuj implementirano od stvarno kvalifikovanog.

Finalni APK i AAB predstavljaju završetak kvalifikovanog proizvoda, a ne zamenu za kvalifikaciju.

Krajnji rezultat treba da bude jednostavniji, čistiji, brži, stabilniji i smislenije povezan USKOČI sistem, bez nepotrebnih paralelnih mehanizama i bez gubitka stvarne poslovne funkcionalnosti ili neophodne bezbednosti.

Ne širiti projekat bez razloga.

Ne komplikovati postojeći proizvod.

Završiti, očistiti, rasteretiti, optimizovati, usaglasiti i kvalifikovati postojeći USKOČI.

---

VII. ŠIRE SPOSOBNOSTI I DINAMIČKI MATCHING

32. Potvrđena šira usluga

Ako korisnik stvarno potvrdi širu sposobnost, ona obuhvata odgovarajuće postojeće i buduće potomke.

Nema potrebe da naknadno potvrđuje svaki smisleno dodati uži SERVICE čvor.

Ako korisnik nudi samo užu sposobnost, ona ne postaje automatski šira.

Nasleđivanje mora biti semantički smisleno i jednosmerno.

Sačuvati izričita izuzeća, potvrđene načine rada i ostale poslovne uslove.

Na primer, ako korisnik stvarno nudi podučavanje svih odgovarajućih oblasti matematike, njegova potvrđena šira sposobnost treba da obuhvati odgovarajuće uže matematičke oblasti, uključujući smisleno dodate buduće potomke.

Ako nudi samo podučavanje određene uže oblasti, to ga ne čini automatski predavačem svih oblasti matematike.

Gemini treba da razume stvarni obuhvat korisnikove ponude, a matching treba deterministički da koristi odgovarajuću potvrđenu hijerarhijsku sposobnost.

33. Zamrznuti scopeWitness

Pregledaj:

- "taxonomy_review_scope_witness_v2"
- "taxonomy_service_path_witness_v2"
- "taxonomy_scope_fit_v2"
- "taxonomy_commit_signed_capture_v2"

Aktuelni sistem pri potvrđivanju šire sposobnosti evidentira postojeće potomke.

Matching kasnije zahteva da konkretna tražena usluga bude obuhvaćena ranije sačuvanim scopeWitness zapisom.

To može sprečiti matching sa budućim potomkom.

Nalaz je potvrđen pregledom aktivnog SQL koda.

Izvršiti stvarni poslovni test i uskladiti ponašanje sa dinamičkim nasleđivanjem.

Ne praviti novi sistem stalnog potvrđivanja svih potomaka.

Ne dozvoliti da premeštanje ili promena značenja postojećeg čvora neopravdano proširi korisničku ponudu.

Razlikovati legitimno dodavanje novog potomka postojeće sposobnosti od stvarne promene značenja, obuhvata ili identiteta potvrđene sposobnosti.

34. Matching koristi autoritativne podatke

Matching treba da koristi:

- Potrebni SERVICE ID.
- Potvrđene sposobnosti izvršioca.
- Stvarnu hijerarhiju.
- Način rada.
- Područje rada.
- Lokaciju.
- Termin.
- Postojeća izuzeća.
- Ostale važeće poslovne uslove.

Ne pokretati novi AI poziv za svako poređenje izvršioca i zadatka.

Gemini uspostavlja semantički identitet.

Server nad tim identitetima izvršava deterministički matching.

Ne razvijati novi paralelni matching sistem.

Racionalizovati i usaglasiti postojeći.

35. Rasterećenje matching-a

"taxonomy_scope_fit_v2" trenutno koristi brojne veze sa istorijskim Save, Review, Binding, Batch i drugim potvrdama.

Utvrdi koje su potrebne.

Ako se određeno stanje već pouzdano održava kao autoritativno, preispitaj potrebu za stalnim ponovnim dokazivanjem kroz istorijske podatke.

Ne uklanjati neophodne provere naslepo.

Izmeriti planove izvršavanja i ponašanje pri većem broju korisnika.

Posebno proveriti kako matching koristi postojeće indekse, hijerarhijske relacije, aktivne sposobnosti, načine rada i poslovne filtere.

Ne uvoditi dodatnu denormalizaciju, keš ili novi materijalizovani sistem bez stvarnog dokaza potrebe.

---

VIII. VERZIJE KATALOGA

36. Nepovezane promene ne treba da blokiraju razgovor

U "taxonomy_lock_bound_catalog_v2" i "taxonomy_review_candidate_projection_v2" postoji zahtev za globalno podudaranje verzije i fingerprint-a kataloga.

Ako drugi korisnik proširi nepovezanu granu, postojeća klasifikacija može zastareti.

Potrebno je uskladiti ponašanje tako da validan postojeći ID i nepromenjena relevantna struktura ne budu nepotrebno odbačeni zbog promene druge grane.

Globalna verzija može služiti osvežavanju kataloga i keša.

Ne treba podrazumevano da poništava sve nepovezane poslovne predloge.

Sačuvati potrebne provere stvarne promene relevantnog identiteta, roditeljske putanje, statusa čvora i podržanih načina rada.

Ne uvoditi još jedan globalni sistem verzionisanja kao zamenu za nepotrebnu globalnu zavisnost.

37. Paralelni upisi

Dokazati bezbedno ponašanje kada više korisnika istovremeno:

- Predloži istu novu uslugu.
- Predloži različite usluge.
- Proširi nepovezane grane.
- Priprema pregled dok drugi korisnik proširuje katalog.

Sprečiti stvarne duplikate i transakcione konflikte.

Koristiti najjednostavnije postojeće tehničke mehanizme.

Ne praviti globalno blokiranje sistema zbog lokalne promene.

Ako konkurentna transakcija u međuvremenu kreira odgovarajuću identičnu uslugu, proveriti mogućnost korišćenja stvarnog postojećeg ID-ja umesto nepotrebnog stvaranja duplikata ili trajnog zaglavljivanja korisničkog toka.

Ne poistovećivati tehnički duplikat sa semantičkim sinonimom. Tehnički integritet obezbeđuje server, dok semantičko razumevanje ostaje odgovornost Geminija.

---

IX. MENI TREBA I JA MOGU

38. Nezavisni AI razgovori

Zadržati nezavisnost MENI TREBA i JA MOGU.

Zajedničko je stablo i osnovna semantička inteligencija.

Poslovne činjenice, namere, istorija i nacrti ostaju odvojeni.

Ne prenositi sadržaj jednog razgovora u drugi.

Ne vraćati mehanizme automatskog prebacivanja između dva razgovora koji su prethodno odbačeni.

39. MENI TREBA — kompletan tok

Sagledati celinu od prvog korisničkog zahteva do objavljenog zadatka.

Proveriti:

- Prirodni razgovor.
- Razumevanje zadatka.
- Naziv i opis.
- Klasifikaciju.
- Način realizacije.
- Lokaciju.
- Mapu.
- Pinove.
- Termin.
- Broj ljudi.
- Cenu.
- Fotografije.
- Pregled.
- Potvrdu.
- Save.
- Publish.
- Matching.
- Obaveštenja.

Korisnik ne treba da poznaje kategorije, ID-jeve i unutrašnju strukturu stabla.

Gemini vodi prirodan razgovor.

Server pouzdano čuva činjenice i izvršava potvrđene radnje.

Ne zahtevati od korisnika da rešava tehničke klasifikacione probleme sistema.

40. JA MOGU — kompletan radni profil

Sagledati:

- Prirodni razgovor.
- Prepoznavanje sposobnosti.
- Više različitih sposobnosti.
- Šire i uže usluge.
- Načine rada po usluzi.
- Područja rada.
- Svojstvo pružaoca po usluzi.
- Biografiju.
- Pregled.
- Potvrdu.
- Save.
- Aktivaciju.
- Izmenu.
- Dodavanje.
- Uklanjanje.
- Direktno dodavanje usluge.
- Matching.
- Obaveštenja.

Korisnik može nuditi više različitih sposobnosti.

Ne nametati proizvoljno ograničenje od 12 usluga bez stvarnog opravdanja.

Razlikovati tehničku veličinu pojedinačnog zahteva od ukupnog broja sposobnosti korisnika.

Prethodno otkriveni problem sa 14 usluga u nacrtu i ograničenjem čitača na 12 mora biti sistemski rešen bez ponovnog zaglavljivanja.

Proveriti ograničenja na svim povezanim mestima, uključujući Gemini izlaz, JSON čitače, validacije, SQL patch, pregled, Save, prikaze profila i direktno dodavanje.

Ne rešavati problem samo povećanjem jednog ograničenja ako drugi sloj zadržava staro ponašanje.

41. Svojstvo pružaoca

Sačuvati postojeću vlasničku odluku o PRIVATE, BUSINESS i UNKNOWN svojstvu po usluzi.

Ne ponavljati pitanje ako je odgovor već validno utvrđen i nije došlo do stvarne promene.

Ne menjati korisnikovu pravno značajnu izjavu automatski.

Svojstvo pružaoca ne treba koristiti kao neopravdani filter semantičkog matching-a.

Usaglasiti AI razgovor, pregled, profil i relevantne poslovne tokove.

UNKNOWN ne predstavlja potvrđenu izjavu koja može automatski aktivirati sposobnost.

Ne mešati pravnu izjavu o svojstvu pružaoca sa semantičkom klasifikacijom usluge.

42. Očuvanje postojećih činjenica

Ako korisnik promeni jednu stavku, ne smeju nestati sve prethodno potvrđene stavke.

Koristiti delta izmene.

Razlikovati KEEP, ADD, REMOVE i REPLACE.

Ne vraćati obrisane sposobnosti.

Ne poništavati validnu klasifikaciju kada korisnik menja samo cenu, termin, adresu ili broj ljudi.

Ako se stvarna sposobnost promeni, Gemini donosi novu odluku.

Koristiti postojeće autoritativne klasifikacione potvrde i "classificationInputDigest".

Proveriti šta stvarno ulazi u digest i da li su uključene činjenice koje ne menjaju semantički identitet.

Ne dozvoliti nepotrebno ponovno klasifikovanje zbog promena nepovezanih poslovnih podataka.

---

X. PROFILI I CELOKUPAN IDENTITET KORISNIKA

43. Jedan nalog, dve uloge

USKOČI korisnik može istovremeno biti naručilac i izvršilac.

Ne praviti dva odvojena korisnička identiteta.

Radni profil predstavlja potvrđene sposobnosti i poslovne podatke izvršioca unutar istog korisničkog naloga.

Javni profil i reputacija ostaju usaglašeni sa prethodnim vlasničkim odlukama.

44. Javni profil

Proveriti prikaz:

- Fotografije.
- Imena.
- Opisa.
- Zajedničke reputacije.
- Prosečne ocene.
- Broja ocena.
- Komentara.

Ne izlagati privatne adrese, nepotrebne lične podatke ili istoriju zadataka.

Proveriti da li se izmene profila ispravno prikazuju na svim ekranima.

Ne održavati više neusaglašenih izvora istog podatka.

45. Radni profil i aktivne sposobnosti

Proveriti da su potvrđene sposobnosti, načini rada i područja pravilno povezani sa stvarnim kataloškim čvorovima.

Proveriti:

- Aktivaciju.
- Deaktivaciju.
- Izmenu.
- Uklanjanje usluge.
- Ponovno dodavanje.
- Direktno dodavanje.
- AI dodavanje.
- Dodavanje usluge nakon prijave na zadatak.
- Odraz izmene na matching i obaveštenja.

Ne kreirati paralelne sposobnosti ako ista usluga već postoji.

Ne aktivirati nepotvrđene sposobnosti.

Ne uklanjati nepovezane sposobnosti prilikom izmene jedne.

Svi legitimni načini dodavanja i izmene sposobnosti treba da koriste usaglašenu postojeću V2 poslovnu logiku.

46. Profil kroz aplikaciju

Usaglasiti prikaz istog korisnika kroz:

- Kartice kandidata.
- Prijave.
- Dogovore.
- Poruke.
- Javni profil.
- Ocene.
- Obaveštenja.
- Podešavanja.

Izmena jednog podatka treba da se smisleno odrazi u svim relevantnim tokovima.

Ne održavati paralelne verzije profila koje prikazuju različita imena, fotografije, biografije ili reputaciju zbog zastarelih izvora podataka.

---

XI. ZADACI I NJIHOV CELOKUPAN ŽIVOTNI CIKLUS

47. Jedinstveni identitet zadatka

Zadatak mora imati jedinstveni autoritativni identitet.

Promena cene, termina ili opisa ne treba da stvara novi zadatak osim kada postojeća poslovna pravila stvarno zahtevaju novi objekat.

Koristiti postojeći sistem revizija.

Ne stvarati duple zadatke zbog ponovljenog zahteva, loše mreže ili ponovnog učitavanja ekrana.

48. Kreiranje i objavljivanje

Proveriti:

- Nacrt.
- Pripremu.
- Pregled.
- Potvrdu.
- Publikacionu evaluaciju.
- Objavljivanje.
- Prikaz objavljenog zadatka.
- Dostupnost drugim korisnicima.
- Matching i obaveštenja.

Ne prikazivati zadatak kao uspešno objavljen ako stvarna serverska radnja nije završena.

Ali ne blokirati normalno objavljivanje nepotrebnim ponavljanjem već utvrđenih činjenica i klasifikacionih odluka.

Proveriti da publikaciona evaluacija ne predstavlja dodatni paralelni semantički klasifikator.

Sačuvati njene legitimne poslovne, zakonske i bezbednosne odgovornosti.

49. Izmene zadatka

Proveriti sve postojeće dozvoljene izmene:

- Naziv.
- Opis.
- Cena.
- Termin.
- Lokacija.
- Način realizacije.
- Broj izvršilaca.
- Fotografije.
- Potrebna sposobnost.

Razlikovati izmene pre prijava, nakon prijava, tokom izbora i nakon uspostavljanja Dogovora.

Ne dozvoliti da izmena zadatka neprimetno promeni već potvrđene uslove Dogovora.

Usaglasiti postojeće mehanizme obaveštavanja i potvrđivanja promena.

Ne praviti novi zadatak ili novu klasifikaciju kada postojeća poslovna revizija može ispravno sačuvati promenu.

50. Broj potrebnih ljudi

Broj potrebnih izvršilaca predstavlja poslovni podatak zadatka.

Proveriti povećanje i smanjenje broja potrebnih ljudi kroz postojeća dozvoljena stanja.

Usaglasiti:

- Broj potrebnih mesta.
- Broj prijavljenih.
- Broj izabranih.
- Broj potvrđenih.
- Broj slobodnih.
- Otkazivanje pojedinačnog angažovanja.
- Eventualno ponovno otvaranje slobodnog mesta.

Ne dozvoliti izbor više izvršilaca nego što stvarno postoji raspoloživih mesta.

Ne uvoditi nepotrebno složene mehanizme ako postojeća transakcija i jednostavna provera popunjenosti mogu pouzdano rešiti problem.

Vratiti i kvalifikovati ranije potvrđenu NOVO-02 stavku prikaza popunjenosti mesta.

Proveriti da isti podatak o popunjenosti ima isto poslovno značenje u detaljima zadatka, prijavama, izboru kandidata, Dogovorima i relevantnim listama.

---

XII. MAPA, PINOVI I LOKACIJA

51. Jedinstvena lokaciona logika

Pregledaj kompletan odnos između:

- Prirodnog korisničkog opisa lokacije.
- Geokodiranja.
- Izabrane lokacije.
- Pina na mapi.
- Strukturirane adrese.
- Potvrđene lokacije.
- Prikaza zadatka.
- Matching-a.
- Dogovora.

Ne dozvoliti da isti zadatak ima različite neusaglašene lokacije na različitim ekranima.

Mapa i tekstualni opis moraju koristiti odgovarajuće autoritativne podatke.

Posebno proveriti neusaglašene nazive mesta, istoimene lokacije, potvrđene koordinate i strukturirane adrese.

Gemini treba prirodno da razjasni stvarnu nejasnoću, ali ne da ponavlja pitanje o već potvrđenoj lokaciji.

52. Potvrđivanje pinova

Ako korisnik potvrdi tačku na mapi, sistem treba da sačuva potvrđenu lokaciju i prirodno nastavi tok.

Ne tražiti istu adresu ponovo bez stvarnog razloga.

Ne poništavati klasifikaciju samo zato što je potvrđen pin.

Proveriti ponovno otvaranje mape, pomeranje pina, promenu lokacije, povratak u razgovor, pregled i čuvanje.

Ne uvoditi nepotrebne nove kontrole koje međusobno osporavaju potvrđenu lokaciju.

53. Različiti lokacioni tokovi

Sačuvati postojeće tipove lokacije:

- STATIONARY.
- POINT_TO_POINT.
- MULTI_STOP.
- AREA_BASED.
- REMOTE.

Kod A–B zadatka moraju biti sačuvane obe stvarne tačke.

Kod više stanica treba očuvati odgovarajući redosled.

Kod REMOTE zadatka ne zahtevati adresu realizacije kod naručioca.

Ne mešati handoff sa fizičkim odlaskom izvršioca.

54. Privatnost lokacije

Pre uspostavljanja odgovarajućeg Dogovora prikazivati samo dozvoljenu približnu lokaciju.

Tačna adresa dostupna je samo ovlašćenim učesnicima potvrđenog ON_SITE Dogovora prema prethodno uspostavljenim pravilima.

REMOTE Dogovor ne otkriva adresu naručioca.

Kod mešovitih zadataka poštovati stvarno izabrani način rada.

Ne uklanjati ovu stvarnu zaštitu radi pojednostavljivanja.

55. Matching i mapa

Proveriti da isti autoritativni podaci o usluzi, načinu rada i lokaciji imaju usaglašeno značenje u:

- Listi zadataka.
- Mapi.
- „Za mene“ prikazu.
- Pretrazi.
- Obaveštenjima.
- Prijavama.
- Dogovorima.

Ne dozvoliti da isti zadatak bude odgovarajući u jednom prikazu, a neopravdano nedostupan u drugom zbog paralelnih pravila.

Razlikovati legitimne razlike između opšte pretrage i personalizovanih preporuka od stvarne neusaglašenosti matching logike.

---

XIII. PRIJAVE NA ZADATKE

56. Kompletan tok prijave

Proveriti:

- Otvaranje zadatka.
- Dostupnost prijave.
- Izbor načina rada.
- Podnošenje prijave.
- Prikaz prijave naručiocu.
- Prikaz sopstvene prijave izvršiocu.
- Izmenu.
- Povlačenje.
- Izbor kandidata.
- Istek ili zatvaranje prijave.

Sačuvati postojeću odluku da korisnik može ručno da se prijavi na zadatak i kada nema odgovarajuću uslugu na profilu.

Matching preporuka nije isto što i pravo na ručnu prijavu.

Ne koristiti katalog kao nepotrebnu zabranu ručne prijave kada je ona poslovno dozvoljena.

57. Dodavanje usluge nakon prijave

Nakon odgovarajuće prijave može se ponuditi „Dodaj u profil“.

To treba da koristi stvarni postojeći SERVICE ID zadatka ili odgovarajuću klasifikaciju potvrđene sposobnosti.

Ne kreirati duplikat usluge samo zato što je korisnik do nje došao drugim putem.

Ne aktivirati sposobnost bez njegove potvrde.

Ne vraćati zastarelu V1 putanju direktnog dodavanja sposobnosti ako je ostatak profila prešao na V2.

58. Način rada u prijavi

Za mešoviti zadatak mora biti jasno koji način rada kandidat nudi za taj konkretan angažman.

Izabrani način rada treba da se pouzdano prenese u Dogovor.

Ne menjati ga automatski zbog kasnije izmene kataloga ili profila.

59. Izbor kandidata

Proveriti da je izbor vezan za:

- Stvarnog kandidata.
- Stvarnu prijavu.
- Odgovarajuću verziju prijave.
- Izabrani način rada.
- Raspoloživo mesto.

Sprečiti dupli izbor, izbor nevažeće prijave i prekomerno popunjavanje.

Ako postojeća atomska transakcija rešava problem, nema potrebe graditi više dodatnih paralelnih zaštita.

Usaglasiti sve prikaze nakon izbora.

---

XIV. DOGOVORI

60. Dogovor kao jedinstveni poslovni objekat

Dogovor nastaje kroz postojeći potvrđeni poslovni tok između naručioca i izvršioca.

Dogovor nije samo drugi prikaz zadatka.

Sadrži relevantne dogovorene uslove, učesnike, način rada, termin i potrebne podatke.

Potrebno je očuvati vezu sa zadatkom i prijavom bez mešanja njihovih različitih poslovnih stanja.

Ne rekonstruisati već potvrđene uslove Dogovora iz naknadno izmenjenog zadatka ili radnog profila ako postojeći autoritativni Dogovor već sadrži potrebne podatke.

61. Kompletan životni ciklus

Pregledati sve stvarno postojeće faze Dogovora:

- Formiranje.
- Potvrdu.
- Aktivno stanje.
- Dogovorene izmene.
- Izvršenje.
- Završavanje.
- Otkazivanje.
- Sporazumno otkazivanje.
- Ostala postojeća dozvoljena završna stanja.
- Ocene.
- Arhivu.

Ne izmišljati nova stanja ako postojeća pokrivaju stvarnu poslovnu potrebu.

Usaglasiti SQL stanje, Edge, aplikaciju i sve prikaze.

Proveriti da različiti ekrani ne koriste različite neusaglašene interpretacije istog statusa.

62. Izmene Dogovora

Ako jedna strana predloži promenu dogovorenih uslova, primeniti postojeću logiku potvrde druge strane.

Razlikovati predloženu izmenu od potvrđene izmene.

Dok izmena nije prihvaćena, prethodno potvrđeni uslovi ostaju autoritativni prema postojećim pravilima.

Proveriti:

- Termin.
- Cenu.
- Lokaciju.
- Ostale dozvoljene uslove.
- Prihvatanje izmene.
- Odbijanje izmene.
- Povlačenje predloga.
- Istek predloga ako postoji.

Ne koristiti zaseban paralelni sistem za iste dogovorene činjenice.

63. Više izvršilaca

Ako jedan zadatak zahteva više ljudi, proveriti kako se postojeći Dogovori odnose prema svakom angažovanom izvršiocu.

Otkazivanje jednog angažovanja ne treba neopravdano da otkaže sve ostale Dogovore.

Izmena broja potrebnih ljudi ne treba da izbriše već potvrđene Dogovore.

Ako postojeća pravila dozvoljavaju ponovno otvaranje mesta, ono mora biti konzistentno sa stvarnim brojem potvrđenih izvršilaca.

Ne stvarati duple ili suprotstavljene mehanizme popunjenosti.

64. Otkazivanje

Proveriti svaki postojeći legitimni tok otkazivanja.

Razlikovati:

- Otkazivanje zadatka bez Dogovora.
- Povlačenje prijave.
- Otkazivanje izbora u dozvoljenom stanju.
- Otkazivanje pojedinačnog Dogovora.
- Otkazivanje zadatka sa postojećim Dogovorima.
- Otkazivanje od strane naručioca.
- Otkazivanje od strane izvršioca.
- Sporazumno otkazivanje.

Za svako stanje proveriti stvarne dozvoljene radnje.

Ne dozvoliti da postojeći Dogovor samo nestane iz sistema.

Ne uvoditi nove kazne ili pravne posledice koje vlasnik nije definisao.

Vratiti i kvalifikovati prikaz razloga otkazivanja prema NOVO-01.

Razlog otkazivanja treba da bude prikazan odgovarajućim ovlašćenim učesnicima prema postojećim poslovnim pravilima.

65. Sporazumno otkazivanje

Pregledati kompletan postojeći tok:

- Jedna strana predlaže sporazumno otkazivanje.
- Druga strana dobija odgovarajuću informaciju.
- Predlog može biti prihvaćen ili odbijen prema postojećim pravilima.
- Stvarni konačni status nastaje tek nakon potrebnih potvrda.
- Oba učesnika vide isto autoritativno stanje.

Razlikovati sporazumni predlog od jednostranog otkazivanja.

Ne prikazivati da je sporazum postignut ako odgovarajuća potvrda ne postoji.

Ne komplikovati sistem dodatnim stanjima koja ne predstavljaju stvarnu poslovnu razliku.

Proveriti obaveštenja, aktivne prikaze, eventualno ponovno otvaranje mesta, arhivu i prava pristupa nakon završetka sporazumnog otkazivanja.

66. Završavanje Dogovora

Proveriti stvarnu logiku završavanja posla i odgovarajućih potvrda.

Usaglasiti:

- Status zadatka.
- Status Dogovora.
- Aktivne poslovne obaveze.
- Prikaz na Početnoj.
- Prikaz u Dogovorima.
- Arhivu.
- Obaveštenja.
- Mogućnost ocenjivanja.

Ne ostavljati završene Dogovore u aktivnim listama zbog neusaglašenih izvora podataka.

---

XV. PORUKE, GRUPNI RAZGOVORI I MEDIJI

67. Poruke u poslovnom kontekstu

Proveriti:

- Kreiranje odgovarajućeg razgovora.
- Učesnike.
- Prava pristupa.
- Prikaz poruka.
- Slanje.
- Ponovljeno slanje nakon prekida mreže.
- Nepročitane poruke.
- Obaveštenja.
- Otvaranje iz Dogovora.
- Prikaz nakon promene stanja Dogovora.

Ne stvarati duple razgovore za isti poslovni kontekst bez potrebe.

Sačuvati privatnost učesnika.

68. Grupni razgovori

Proveriti stvarne članove grupe i odnos prema odgovarajućem zadatku ili Dogovoru.

Posebno proveriti:

- Dodavanje učesnika.
- Uklanjanje kada je poslovno predviđeno.
- Blokirane korisnike.
- Prava čitanja.
- Prava slanja.
- Promene broja izvršilaca.
- Otkazivanje pojedinačnog angažovanja.
- Završavanje zadatka.

Ne dozvoliti neovlašćeni pristup tuđem grupnom razgovoru.

Proveriti prethodno implementirane ispravke blokiranja članova, bez nepotrebnog ponavljanja već urađenog rada.

69. Fotografije i glasovne poruke

Sagledati postojeće implementacije, uključujući ranije otkrivene probleme sa upload-om glasovnih poruka i M4A parserom.

Proveriti stvarno stanje pre ponavljanja ispravki.

Kvalifikovati:

- Snimanje.
- Otkazivanje snimanja.
- Slanje.
- Upload.
- Prikaz.
- Reprodukciju.
- Prekid mreže.
- Ponovni pokušaj.
- Privatnost i prava pristupa.

Ne dodavati novi medijski sistem ako se postojeći može kvalitetno završiti.

Proveriti da li lokalni uspeh snimanja zaista dovodi do uspešnog serverskog prijema, čuvanja, prikaza i reprodukcije kod drugog ovlašćenog učesnika.

---

XVI. OBAVEŠTENJA, DISCOVERY I POČETNA

70. Jedan izvor poslovne istine

Početna, Zadaci, Dogovori, Poruke i obaveštenja treba da prikazuju konzistentno stanje istih poslovnih objekata.

Ne održavati više neusaglašenih proračuna istog statusa.

Proveriti da promene zadatka, prijave ili Dogovora pravilno osvežavaju relevantne ekrane.

71. „Za mene“ i relevantne prilike

Predlozi za izvršioca treba da se zasnivaju na potvrđenim sposobnostima, načinu rada i ostalim postojećim matching uslovima.

Korisnik bez potvrđenih sposobnosti ne dobija neopravdane personalizovane predloge.

Ručna prijava i opšte pretraživanje ostaju dostupni prema postojećim pravilima.

Ne mešati personalizovani matching sa opštom dostupnošću zadataka.

Proveriti da se isti princip koristi za preporuke u aplikaciji i odgovarajuća push obaveštenja.

72. Push i in-app obaveštenja

Proveriti:

- Novi odgovarajući zadatak.
- Nova prijava.
- Izbor kandidata.
- Potvrdu Dogovora.
- Predlog izmene.
- Prihvatanje ili odbijanje izmene.
- Otkazivanje.
- Sporazumno otkazivanje.
- Novu poruku.
- Završavanje posla.
- Ocenjivanje.

Ne slati isto obaveštenje više puta zbog više međuslojeva koji obrađuju isti poslovni događaj.

Sačuvati pouzdanu isporuku i postojeće korisničke preference.

Ne uklanjati potrebne outbox i retry mehanizme bez stvarne analize njihove uloge.

Pregledati prethodne probleme sa registracijom uređaja, push tokenima, isporukom i receipt rezultatima.

Razlikovati uspešno slanje zahteva push provajderu od stvarne potvrđene isporuke na uređaju.

73. Početna

Poštovati ranije potvrđenu strukturu:

- Objavi zadatak.
- Uskoči i zaradi.
- Prilike za Vas.
- Aktuelni dogovori.
- Vaši objavljeni zadaci.
- Vaše prijave.

Ne vraćati uklonjene prečice i nepotrebne blokove.

Proveriti pravilno osvežavanje svih prikaza nakon stvarnih poslovnih promena.

---

XVII. OCENE, PRIVATNOST I OSTALI POSLOVNI MEHANIZMI

74. Reputacija

Sačuvati jednu zajedničku reputaciju.

Proveriti postojeći princip slepog ocenjivanja do obe ocene ili definisanog roka.

Ne duplirati reputaciju po ulozi bez vlasničke odluke.

Usaglasiti javni profil, kartice kandidata i prikaze ocena.

75. Privatnost, blokiranje i prava korisnika

Proveriti postojeća pravila privatnosti, blokiranja i dostupnosti poslovnih podataka.

Posebno:

- Tačne lokacije.
- Lične podatke.
- Poruke.
- Fotografije.
- Glasovne poruke.
- Blokirane članove.
- Pristup tuđim poslovnim objektima.
- Odjavu.
- Brisanje lokalnih podataka naloga.
- Izvoz.
- Brisanje naloga.

Ovo su stvarne potrebne zaštite.

Ne uklanjati ih pod izgovorom rasterećenja semantičkih kontrola.

Proveriti prethodno uspostavljena retention pravila i stvarne mehanizme izvršavanja brisanja i izvoza.

Ne zadržavati nepotrebne privatne podatke u dijagnostici, logovima ili zajedničkom kešu.

76. Pravna i poslovna usaglašenost

Sačuvati prethodno potvrđene pravne i poslovne odluke.

Ne uvoditi nove ugovorne, finansijske, pravne ili poslovne obaveze bez vlasničkog odobrenja.

Ne menjati suštinu Dogovora, ulogu platforme i svojstvo pružaoca.

Sačuvati usaglašenost aplikacije sa postojećom pravnom dokumentacijom i ranije potvrđenim pravilima proizvoda.

---

XVIII. PRIRODNOST GEMINI RAZGOVORA

77. Server ne treba da vodi razgovor

Pregledati:

- "withUnresolvedSinglePassReply"
- "guardConversationTurn"
- "guardInterviewIntentOutput"
- "guardWorkerBiographyOutput"
- "guardWorkerAreaOutput"
- "workerProviderCapacityFailureMessage"
- "workerModeRejectedReply"

Utvrditi koje funkcije stvarno štite korisničke potvrde, a koje nepotrebno prepravljaju prirodni odgovor.

Ne popravljati problem samo novim tekstualnim šablonom.

Otkloniti stvarni uzrok neuspešnog izvršavanja.

Ako server mora da spreči lažnu tvrdnju da je radnja izvršena, to predstavlja opravdanu zaštitu.

Ako server samo prepravlja validan prirodni odgovor zato što se ne uklapa u istorijski tekstualni šablon, preispitati potrebu takvog mehanizma.

78. Tehnički problem nije korisnička nejasnoća

Ako je korisnik jasno rekao šta želi, ne tražiti da ponovi isti podatak zato što server nije prihvatio klasifikaciju.

Sačuvati validne činjenice.

Evidentirati stvarni razlog tehničkog neuspeha.

Omogućiti smislen i ograničen oporavak.

Ne uvoditi beskonačne retry petlje.

Ne prebacivati odgovornost za tehnički problem na korisnika.

Ako postojeća klasifikacija nije uspela zbog privremenog tehničkog problema, proveriti mogućnost ponovnog izvršavanja potrebne klasifikacije nad već validno utvrđenim činjenicama.

79. Predlog nije potvrda

Gemini može razumeti, predložiti, klasifikovati i pripremiti podatke.

Ne sme lažno tvrditi da je Save, Publish, Dogovor ili druga poslovna radnja izvršena.

Server ostaje autoritativni izvršilac.

Korisničke potvrde se zadržavaju kada predstavljaju stvarnu poslovnu saglasnost.

Ne zahtevati dodatnu saglasnost samo za internu klasifikacionu strukturu koja ne menja korisničke poslovne uslove.

---

XIX. PERFORMANSE I OPTIMIZACIJA

80. Kompletan kritični put

Izmeri:

- Claim.
- Čitanje konteksta.
- Katalog.
- Gemini keš.
- Pripremu prompta.
- Provider first text.
- Korisniku vidljiv prvi tekst.
- Parsiranje.
- Validaciju.
- Capture.
- SQL upis.
- Pregled.
- Save.
- Publish.
- Matching.
- Dispatch.
- Osvežavanje aplikacije.

Uklanjati dokazano nepotrebna čekanja i ponovljene proračune.

Ne pretpostavljati da je svaka kontrola veliki vremenski problem bez merenja.

Pouzdanost i izbegavanje dodatnih pokušaja takođe predstavljaju optimizaciju.

Posebno meriti stvarno korisničko iskustvo, a ne samo unutrašnji provider first text.

81. Worker kontekst

Prethodno je pronađeno da Worker handler nakon Claim poziva ponovo zasebno čita kontekst.

Proveri stvarnu SQL implementaciju i najnovije stanje.

Ako se isti kontekst već priprema, iskoristi postojeći autoritativni rezultat.

Ne dodavati novi RPC da bi se rešio problem previše RPC poziva.

Proveriti i odgovarajuće MENI TREBA putanje, zajedničke module i eventualna dodatna ponovljena čitanja.

82. Gemini kontekst

Prethodne probe ukazivale su na:

- V1 prompt približno 11.100 tokena.
- V2 prompt približno 41.000 tokena.
- Oko 38.900 keširanih tokena.

Utvrditi zašto je kontekst toliko porastao.

Racionalizovati predstavljanje stabla, ponavljanje identifikatora, instrukcija i poslovnih činjenica.

Gemini treba da ima dovoljno podataka za semantičku odluku.

Ne uskraćivati odgovarajuće grane samo radi smanjenja tokena.

Ne uvoditi dodatni klasifikacioni model.

Pregledati da li su prethodne instrukcije, primeri, istorijski mehanizmi i duplirane reprezentacije kataloga i dalje potrebni.

Ne smanjivati kontekst na način koji narušava razumevanje širokih i uskih sposobnosti, REUSE ili smisleno proširivanje.

83. Gemini keš

Prethodno je izmereno približno 0,9 sekundi dodatnog čekanja pri traženju keša nakon pokretanja nove Edge instance.

Proveriti da li je to već rešeno.

Ako nije, optimizovati postojeći mehanizam.

Ne stavljati individualne privatne podatke u zajednički keš.

Meriti performanse u istom evropskom regionu i na uporedivim scenarijima.

Proveriti da li nepotrebna globalna invalidacija kataloga proizvodi dodatne troškove, ponovne pripreme konteksta ili čekanja.

Ne uvoditi dodatni sistem keširanja bez stvarnog opravdanja.

84. Performanse aplikacije

Pregledati:

- Pokretanje aplikacije.
- Duplo učitavanje ekrana.
- Nepotrebne mrežne pozive.
- Ponovljene render cikluse.
- Navigaciju.
- Učitavanje listi.
- Mape.
- Fotografije.
- Poruke.
- Osvežavanje poslovnog stanja.
- Rad na slabijim uređajima.

Ne uvoditi nove kompleksne optimizacione sisteme bez stvarnog dokaza problema.

Posebno proveriti da li više klijentskih mehanizama nezavisno pokreće isti mrežni zahtev ili isto osvežavanje podataka.

---

XX. R46 BREND, EXPO I FINALNI APK

85. R46 uvodna animacija

Na stvarnom telefonu uočeno je ozbiljno seckanje uvodne animacije, iako je originalna animacija na sajtu fluidna.

Prethodnim pregledom pronađeni su potencijalni problemi sa JavaScript requestAnimationFrame ažuriranjem React stanja i dinamičkim SVG maskama po frejmu.

Proveriti stvarni uzrok.

Sačuvati originalni izgled, priču, logo, trajanje i fluidnost koliko je moguće.

Ne praviti proizvoljno novu animaciju ako postojeća kvalitetna može biti optimizovana.

Sačuvati bezbedno preskakanje animacije, deep link, obaveštenja, smanjeno kretanje i ostale postojeće ulazne tokove.

Ne proglasiti animaciju optimizovanom samo zato što se tehnički reprodukuje.

Kvalifikovati stvarnu fluidnost i ponašanje na uređajima.

86. Expo SDK 58

Prema poslednjem nezavisno proverenom commitu, prelazak na Expo SDK 58 implementiran je u izvornom kodu.

Proveriti najnovije stanje CI-ja, build-a i stvarne kvalifikacije.

Ne ponavljati migraciju ako je već izvršena.

Proveriti stvarne uređaje, native module, navigaciju, gestove, animacije, skladištenje, fotografije, mikrofon i ostale relevantne tokove.

Uskladiti preostale stare verzije i zavisnosti prema prethodno potvrđenim odlukama.

Ne menjati proizvoljno build konfiguraciju, potpise ili release identitet aplikacije.

87. Finalni APK i AAB

Krajnji cilj je integralni kvalifikovani APK, a zatim finalni AAB.

Ne praviti build koji se predstavlja kao finalni dok ključni poslovni tokovi nisu kvalifikovani.

Kasniju iOS kvalifikaciju izvršiti prema postojećem planu i stvarnim mogućnostima okruženja.

Ako je potreban međufazni DEV ili preview APK radi stvarnog testiranja, jasno ga razlikovati od finalnog release build-a.

Proveriti potrebne dozvole aplikacije, ponašanje pri odbijanju dozvole, prijavu, odjavu, lokalne podatke, povratak iz pozadine i pokretanje preko obaveštenja.

Ne proglašavati uređaj kvalifikovanim bez stvarnog izvršavanja odgovarajućih testova na uređaju.

---

XXI. PRIORITETNI TEHNIČKI PREGLED

88. Edge i zajednički moduli

Posebno pregledati:

- "backgroundTaxonomyArchitect.mjs"
- "singlePassTaxonomy.mjs"
- "catalogTreeV2.mjs"
- "classificationEngine.mjs"
- "completeFirstPlan.ts"
- "preparedAiInput.ts"
- "serviceExecutionInstruction.mjs"
- "conversationIntent.mjs"
- "workerServiceModeContext.mjs"
- "workerAreaAdmission.mjs"
- "workerAreaResolver.mjs"
- Gemini promptove i keš.
- "uskoci-ai-interview"
- "uskoci-worker-interview"
- Postojeće medijske, publikacione i push Edge funkcije.

Proveriti stvarne putanje i zavisnosti, jer su se pojedini nazivi i strukture mogli promeniti.

Ne ograničavati pregled samo na navedene fajlove ako njihov stvarni pozivni graf pokazuje druge relevantne module.

89. SQL funkcije

Posebno pregledati:

- "taxonomy_first_plan_complete_receipt_v1"
- "taxonomy_validate_capture_v2"
- "taxonomy_apply_reviewed_capture_v2"
- "taxonomy_commit_signed_capture_v2"
- "taxonomy_review_candidate_projection_v2"
- "taxonomy_need_classification_digest_v2"
- "taxonomy_lock_bound_catalog_v2"
- "taxonomy_review_scope_witness_v2"
- "taxonomy_service_path_witness_v2"
- "taxonomy_service_ancestors_v2"
- "taxonomy_scope_fit_v2"
- "taxonomy_need_scope_admitted_v2"
- "taxonomy_risk_triage_v1"
- "worker_ai_service_mode_context_v1"
- "worker_ai_patch"

Zatim pratiti stvarne zavisnosti kroz Prepare, Save, Publish, matching, dispatch, prijave, izbor kandidata, Dogovore, izmene, otkazivanja, ocene i obaveštenja.

Ne pretpostavljati da se problem završava u funkciji u kojoj je prvi put pronađen.

Proveriti stvarne potpise funkcija, overload varijante, grantove, vlasništvo, search path, aktivne pozive i postojeće migracije kada su relevantni.

Ne menjati pogrešnu verziju funkcije zato što ima isti ili sličan naziv.

---

XXII. PRECIZNA DIJAGNOSTIKA

90. Razlozi neuspeha

Generički kodovi "UNKNOWN", "PROVIDER_INVALID_DECISION" i "PAYLOAD_UNAVAILABLE" nisu dovoljni za preciznu forenziku.

Razlikovati:

- Nedostajući predlog.
- Neispravan format.
- Neuspešnu korelaciju.
- Nepostojeći ID.
- Neispravnu putanju.
- Neusaglašen način rada.
- Relevantnu promenu kataloga.
- Stvarni konflikt.
- SQL grešku.
- Gemini grešku.
- Mrežnu grešku.
- Stvarnu poslovnu ili bezbednosnu zabranu.

Koristiti postojeće dijagnostičke mehanizme.

Ne praviti nepotrebno složen novi monitoring sistem.

Ne evidentirati tajne i nepotrebne privatne podatke.

Dijagnostika treba da omogući utvrđivanje tačnog mesta i razloga odbijanja bez ponovnog nagađanja i nepotrebnog trošenja AI budžeta.

Kada je moguće, kroz postojeće bezbedne dijagnostičke podatke evidentirati relevantni tehnički tip odluke, razlog odbijanja i mesto neuspeha, bez nepotrebnog čuvanja celokupnih privatnih razgovora.

---

XXIII. INTEGRALNA KVALIFIKACIJA

91. Testovi klasifikacije

Obavezno dokazati:

- Različite zadatke povezane sa istim SERVICE ID-jem.
- Sinonime.
- Greške u kucanju.
- Postojeću opštu uslugu.
- Postojeću opravdanu specijalizaciju.
- Novu stvarno potrebnu uslugu.
- Novu podgrupu.
- Opravdanu višeslojnu putanju.
- Novu glavnu granu.
- REUSE novokreirane usluge drugim rečima.
- Odsustvo nepotrebnih mikrousluga.

Posebno dokazati da se objavljivanjem više različito formulisanih zadataka koji zahtevaju istu sposobnost ne povećava nepotrebno broj kataloških čvorova.

Kvalifikovati i slučaj u kojem se naziv konkretnog zadatka namerno razlikuje od kanonskog naziva odgovarajuće usluge.

92. Testovi načina rada i matching-a

Dokazati:

- Katalošku uslugu sa oba načina rada.
- Konkretan zadatak sa jednim načinom rada.
- Izvršioca sa samo ON_SITE ponudom.
- Izvršioca sa samo REMOTE ponudom.
- Izvršioca sa oba načina.
- Mešoviti zadatak.
- Širu potvrđenu sposobnost.
- Užu potvrđenu sposobnost.
- Budućeg potomka.
- Izričito izuzeće.
- Odsustvo pogrešnog matching-a.

Posebno dokazati da kataloška mogućnost koja nije korisnički potvrđena ne postaje automatski aktivna korisnička ponuda.

93. Testovi lokacije

Dokazati:

- Jednu tačku.
- A–B.
- Više stanica.
- Područje rada.
- REMOTE bez adrese realizacije kod naručioca.
- Potvrdu pina.
- Izmenu pina.
- Približnu lokaciju.
- Zaštitu tačne adrese.
- Pravilno otkrivanje ovlašćenim učesnicima ON_SITE Dogovora.

94. Testovi profila

Dokazati:

- Kreiranje radnog profila.
- Dodavanje sposobnosti.
- Izmenu.
- Uklanjanje.
- Više sposobnosti.
- Načine rada po usluzi.
- Područja.
- Svojstvo pružaoca.
- Biografiju.
- Javni profil.
- Dodavanje usluge nakon prijave.
- Ispravan matching nakon promene.

Posebno kvalifikovati profil sa više od 12 sposobnosti i delta izmene koje ne smeju obrisati nepovezane stavke.

95. Testovi zadataka i prijava

Dokazati:

- Kreiranje.
- Pregled.
- Objavljivanje.
- Izmenu.
- Prijavu.
- Ručnu prijavu bez profilne usluge.
- Povlačenje prijave.
- Izbor kandidata.
- Više izvršilaca.
- Promenu broja mesta.
- Sprečavanje prekomernog popunjavanja.
- Ispravne prikaze i obaveštenja.

96. Testovi Dogovora

Dokazati:

- Uspostavljanje.
- Potvrdu.
- Izabrani način rada.
- Pravilnu lokaciju.
- Izmenu uslova.
- Prihvatanje izmene.
- Odbijanje izmene.
- Otkazivanje.
- Razlog otkazivanja.
- Sporazumno otkazivanje.
- Otkazivanje jednog od više angažovanja.
- Završavanje.
- Ocene.
- Arhivu.

Ne zaustavljati kvalifikaciju na tome da pojedinačni RPC vraća uspešan odgovor.

Proveriti stvarne povezane podatke i prikaze.

97. Testovi paralelnog rada i oporavka

Dokazati:

- Ponovljeni zahtev.
- Prekid mreže.
- Ponovno otvaranje aplikacije.
- Istovremene prijave.
- Istovremeni izbor kandidata.
- Paralelno kreiranje usluga.
- Promenu nepovezane grane kataloga.
- Istovremenu izmenu poslovnog objekta.

Ne smeju nastajati dupli objekti, neusaglašeni statusi ili trajno zaglavljeni tokovi.

Ne dodavati nove mehanizme konkurentnosti ako postojeće atomske transakcije i ograničenja integriteta pouzdano pokrivaju stvarni problem.

98. Stvarni integralni poslovni scenario

Kvalifikovati povezan scenario:

Izvršilac prirodno opisuje šta može da radi.

Gemini ga povezuje sa odgovarajućim uslugama.

Profil se pregleda i potvrđuje.

Naručilac prirodno opisuje potreban zadatak.

Gemini ga povezuje sa postojećom ili opravdano novom uslugom.

Naručilac potvrđuje lokaciju, termin, cenu i broj ljudi.

Zadatak se objavljuje.

Matching pronalazi odgovarajućeg izvršioca.

Izvršilac dobija obaveštenje.

Izvršilac se prijavljuje.

Naručilac bira kandidata.

Formira se Dogovor.

Prikazuju se odgovarajuća lokacija i poslovni uslovi.

Učesnici mogu koristiti poruke.

Kvalifikuje se izmena Dogovora.

Zatim odgovarajući završetak ili otkazivanje prema postojećim pravilima.

Na kraju se proveravaju stvarni statusi, obaveštenja, arhiva i ocenjivanje.

Ne predstavljati sintetički Gemini JSON kao dokaz kompletnog živog poslovnog toka.

Izvršiti i povezane varijante scenarija za ON_SITE, REMOTE, mešoviti zadatak, više izvršilaca i legitimnu ručnu prijavu bez prethodno aktivirane usluge.

Ne predstavljati jedan uspešan scenario kao dokaz da su sve ostale varijante kvalifikovane.

---

XXIV. REDOSLED RADA

99. Prvi prioritet

Najpre utvrditi uzrok neuspešnog razgovora o ukrašavanju prozora.

Zatim rešiti semantički ugovor, nepotrebno tekstualno poklapanje, katalog načina rada, racionalnu dubinu i stvarno povezivanje zadataka i sposobnosti sa SERVICE identitetima.

Ako se istorijski uzrok ne može konačno utvrditi zbog nedostajućih podataka, jasno evidentirati ograničenje i nastaviti otklanjanje nezavisno dokazanih problema.

Ne dozvoliti da nedostajući istorijski payload zaustavi sve ostale legitimne razvojne radove.

100. Drugi prioritet

Usaglasiti oba AI razgovora, Edge, SQL, pregled, Save i Publish.

Ukloniti nepotrebne kontrole koje ih koče.

Dokazati stvarno kreiranje i ponovno korišćenje odgovarajućih usluga.

Posebno proveriti da li neka stara kontrola, nakon otklanjanja Edge prepreke, ponovo odbija istu validnu odluku u SQL ili naknadnom poslovnom sloju.

101. Treći prioritet

Usaglasiti dinamičko nasleđivanje, matching, buduće potomke i paralelni rast kataloga.

Ukloniti nepotrebno globalno zastarevanje.

Racionalizovati zavisnosti od istorijskih potvrda koje nisu potrebne za pouzdano korišćenje trenutno autoritativnih podataka.

102. Četvrti prioritet

Proći kroz sve poslovne tokove koji zavise od klasifikacije i korisničkih podataka:

- Radni profil.
- Zadaci.
- Lokacije.
- Mape.
- Pinovi.
- Prijave.
- Izbor izvršilaca.
- Broj mesta.
- Dogovori.
- Izmene.
- Otkazivanja.
- Sporazumna otkazivanja.
- Poruke.
- Obaveštenja.
- Završavanje.
- Ocene.

Ne posmatrati ih kao nezavisne aplikacije.

103. Peti prioritet

Rasterećenje servera, optimizacija Gemini konteksta i keša, čišćenje zastarelih funkcija, optimizacija aplikacije, R46 animacija, Expo SDK 58 i kompletna kvalifikacija.

Dubinsko čišćenje primenjivati i tokom prethodnih prioriteta kada je direktno povezano sa problemom koji se rešava.

Ne odlagati povlačenje dokazano nepotrebnog mehanizma samo zato što je zasebno navedena završna optimizaciona faza.

104. Kontinuirani razvoj

Kada završiš jednu celinu, nastavi sledeću prema postojećem planu.

Ne završavati rad posle prvog commita ili prvog prolaznog testa.

Ne pretvarati ovu komandu u novi beskonačni razvojni projekat.

Radi dubinski, temeljno, profesionalno, kontinuirano i u što većim smislenim celinama.

U svakom razvojnom krugu težiti konkretnom približavanju konačno kvalifikovanom proizvodu.

---

XXV. KONTROLA IMPLEMENTACIJE

105. GitHub kao izvor stvarnog stanja

Pre svake veće izmene proveri najnoviji GitHub checkpoint.

Pročitaj postojeće implementacije.

Proveri da li je problem već rešen u novijem kodu.

Razlikuj GitHub, DEV i stvarni APK.

Ne ponavljaj već izvedene ispravke.

Ne vraćaj zastarele mehanizme.

Raditi na postojećoj odobrenoj radnoj grani uz očuvanje legitimnih prethodnih promena.

Ne vršiti neodobreno spajanje u produkcionu granu, ne prepisivati Git istoriju i ne koristiti force-push kojim bi se izgubili tuđi ili prethodno potvrđeni radovi.

Commitovi treba da predstavljaju smislene, međusobno usaglašene i dokazive razvojne celine.

106. DEV i PROD

PROD ne menjati.

DEV koristiti kontrolisano.

Poštovati postojeće odobrenje o testnim poslovnim podacima.

Ne uklanjati potrebne konfiguracione, bezbednosne i referentne podatke.

Za SQL i Edge izmene proveriti preimage, zavisnosti, prava, regresije, rollback i stvarni readback.

Ne zaobilaziti autorizaciju.

Ne koristiti ili izlagati tajne na nebezbedan način.

Ne prelaziti odobreni AI budžet.

Kada se menja više međuzavisnih slojeva, uskladiti redosled primene tako da DEV ne ostane u stanju u kojem nova Edge funkcija očekuje nepostojeći SQL ugovor ili novi SQL ugovor odbija postojeću legitimnu Edge putanju.

Ne vršiti široke destruktivne zahvate nad podacima radi lakšeg prolaska testova.

107. Dokazi

Razlikovati:

- SOURCE_IMPLEMENTED.
- LOCAL_TESTED.
- CI_PASS.
- DEV_APPLIED.
- DEV_READBACK.
- LIVE_GEMINI_PASS.
- LIVE_BUSINESS_FLOW_PASS.
- DEVICE_PASS.

Ne predstavljati jedan nivo dokaza kao drugi.

Uspešan commit nije dokaz da je promena primenjena na DEV.

DEV readback nije dokaz da je stvarni poslovni scenario prošao.

Uspešan SQL test nije dokaz da Gemini pravilno koristi ugovor.

Uspešan Gemini razgovor nije dokaz da je kompletan poslovni tok kvalifikovan.

Uspešan build nije dokaz da aplikacija pouzdano radi na uređaju.

Ako odgovarajući nivo dokaza nije moguće izvršiti, jasno evidentirati razlog i stvarni dostignuti nivo.

108. Testovi moraju predstavljati odobreno ponašanje

Ako je stari test zahtevao nepotrebno tekstualno poklapanje, zamrznute potomke ili mešanje kataloških i korisničkih načina rada, uskladiti ga sa novom vlasničkom odlukom.

Ne brisati testove samo da bi implementacija prošla.

Zameniti zastarela očekivanja jasnim testovima stvarnog željenog ponašanja.

Sačuvati testove stvarne autorizacije, privatnosti, integriteta, poslovnih potvrda i sprečavanja stvarnih duplikata.

Ne koristiti prilagođavanje testova kao način prikrivanja regresije.

---

XXVI. OČUVANJE POSTOJEĆIH VLASNIČKIH ODLUKA

109. Ne vraćati uklonjene koncepte

Ne vraćati:

- HITNO/NEHITNO.
- Mogu odmah.
- Urgentne talase.
- Nedeljnu dostupnost.
- Inventar vozila i alata kao ranije odbačeni profilni mehanizam.
- Nepotrebne paralelne klasifikatore.
- V1 poslovne putanje koje su dokazano zamenjene.
- Druge prethodno uklonjene koncepte.

Sačuvati četiri glavna taba:

- Početna.
- Zadaci.
- Dogovori.
- Poruke.

Profil i podešavanja uskladiti sa prethodnim vlasničkim odlukama.

Sačuvati odluku o uklanjanju vibracija.

Sačuvati postojeći srpski jezik aplikacije, odgovarajuće oslovljavanje korisnika, potvrđeni identitet proizvoda, R46 brend i vlasničke odluke o vizuelnoj organizaciji.

110. Nastaviti sve postojeće WI stavke

Ova komanda ne zamenjuje centralni CODEX plan.

Dopunjuje ga preciznijim vlasničkim smernicama.

Obavezno nastaviti preostale WI stavke i ranije definisane radove.

Ne uvoditi nove poslovne funkcionalnosti bez potrebe.

Ne menjati suštinu proizvoda.

Kada postojeća WI stavka sadrži istorijski tehnički pristup koji je u suprotnosti sa novijom eksplicitnom vlasničkom odlukom, uskladiti pristup sa novijom odlukom, uz očuvanje stvarne poslovne namene WI stavke.

Ne smatrati WI stavku završenom samo zato što je zastareli tehnički mehanizam uklonjen, ako njena legitimna poslovna funkcionalnost i dalje nije završena.

---

XXVII. KONAČNI IZVRŠNI PRINCIP

111. Željeni finalni model

USKOČI treba da bude inteligentna mreža stvarnih ljudskih sposobnosti.

Korisnik prirodno kaže šta mu je potrebno ili šta može da radi.

Gemini razume suštinu i pronalazi odgovarajuću stvarnu uslugu.

Ako usluga postoji, koristi njen ID.

Ako stvarno ne postoji, Gemini predlaže najmanju potrebnu novu strukturu.

Stablo se ne razvija do nivoa svakog zadatka.

Zadaci i potvrđene sposobnosti izvršilaca povezuju se sa odgovarajućim SERVICE čvorovima kao zasebni poslovni objekti.

Gemini definiše realne moguće načine rada kataloške usluge.

Konkretan korisnik potvrđuje svoje stvarne načine rada.

Šire potvrđene sposobnosti obuhvataju odgovarajuće potomke.

Server tehnički prihvata validne odluke, čuva integritet i izvršava potvrđene radnje.

Matching koristi stvarne identitete, hijerarhiju i važeće poslovne podatke.

Profili, zadaci, mape, pinovi, prijave, izbor kandidata, Dogovori, izmene, otkazivanja, sporazumna otkazivanja, poruke, obaveštenja i ocene funkcionišu kao delovi jednog sistema.

Ne želim deset međusobno suprotstavljenih zaštitnih slojeva koji onemogućavaju jednostavan poslovni tok.

Ne želim ni sistem bez neophodne bezbednosti.

Želim minimalne smislene kontrole, jednostavan kod, jasne odgovornosti, stvarne dokaze, prirodnu AI inteligenciju i pouzdano izvršavanje.

Najpre mi konkretno objasni šta je izazvalo pronađene greške i koje postojeće kontrole i međuzavisnosti ih proizvode.

Jasno razdvoji:

- Šta je bilo ispravno.
- Šta nije bilo ispravno.
- Šta je stvarni uzrok.
- Šta je posledica.
- Šta predstavlja nepotrebnu kontrolu.
- Šta predstavlja zastareli mehanizam.
- Šta treba ukloniti.
- Šta treba ugasiti.
- Šta treba objediniti.
- Šta treba pojednostaviti.
- Šta treba zadržati.
- Šta treba usaglasiti kroz ostatak sistema.

Zatim nastavi stvarnu integralnu implementaciju, čišćenje, optimizaciju, usaglašavanje i kvalifikaciju.

Ne završavaj samo na objašnjenju.

Ne tražiti novo odobrenje za svaku pojedinačnu legitimnu tehničku ispravku koja je već obuhvaćena ovom komandom i postojećim vlasničkim odlukama.

Ne donositi nove poslovne, pravne, finansijske ili proizvodne odluke koje vlasnik nije odobrio.

Krajnji cilj je profesionalno završena USKOČI aplikacija spremna za finalnu kvalifikaciju, APK, AAB i kasnije iOS izdanje.

---

XXVIII. ZAVRŠNI KRITERIJUMI USPEHA I OBAVEZUJUĆI REŽIM IZVRŠAVANJA

112. Sistem posle rada mora biti jednostavniji

Nakon izvršenih razvojnih zahvata postojeći sistem treba da ima manje nepotrebnih međuzavisnosti, manje dupliranih kontrola, manje zastarelih izvršnih putanja i manje nepotrebnih poslovnih prepreka.

Ne želim da se nakon ovog razvojnog ciklusa ustanovi da je svaka prethodna greška rešena dodavanjem još jednog sloja koda, dok su svi prethodni nepotrebni slojevi ostali aktivni.

Novi kod je opravdan kada predstavlja stvarno potrebnu funkcionalnost ili jednostavniju zamenu za postojeću nepotrebnu složenost.

113. Ne vraćati uklonjene uzroke grešaka

Kroz sve naredne izmene proveravati da nova implementacija ne poziva prethodno povučene, odbačene ili zamenjene izvršne putanje.

Posebno proveravati prelaze između:

- Gemini razgovora i klasifikacije.
- Klasifikacije i Capture mehanizma.
- Capture i Save.
- Save i aktivacije sposobnosti.
- Save i Publish.
- Publish i matching-a.
- Matching-a i dispatch-a.
- Prijava i izbora kandidata.
- Izbora kandidata i Dogovora.
- Dogovora i poruka.
- Dogovora i otkazivanja.
- Završavanja i ocenjivanja.

Ne dozvoliti da jedna uspešna nova putanja ostavi drugu zastarelu putanju aktivnom za isti poslovni slučaj.

114. Dubina rada ima prednost nad brojem izolovanih popravki

Ne želim veliki broj površnih izmena koje pojedinačno izgledaju korisno, ali nisu međusobno usaglašene.

Želim dubinsko razumevanje kompletnog sistema, njegovih podataka, izvršnih tokova, poslovnih odnosa, korisničkih ekrana i posledica svake značajne izmene.

Kada se rešava problem, rešavati odgovarajuću logičku celinu do kraja u svim stvarno povezanim slojevima.

Ne širiti zahvat na nepovezane delove samo radi povećavanja broja izmenjenih fajlova.

115. Stvarno zatvaranje razvojnih celina

Razvojna celina može se smatrati završenom tek kada su, prema raspoloživim mogućnostima okruženja:

- Razumljeni stvarni problem i poslovni tok.
- Otklonjen stvarni uzrok.
- Usaglašene povezane funkcije i podaci.
- Uklonjeni dokazano nepotrebni mehanizmi.
- Očuvane legitimne funkcionalnosti.
- Očuvane neophodne zaštite.
- Izvršeni relevantni testovi.
- Evidentirani stvarni rezultati.
- Sačuvan legitimni GitHub checkpoint.
- Jasno razdvojeni završeni i još nekvalifikovani delovi.

Ako neka kvalifikacija nije moguća zbog tehničkog ograničenja okruženja, ne proglašavati je uspešnom.

Nastaviti druge nezavisne razvojne radove.

116. Konačna izvršna obaveza

Ovo je nalog za stvarni kontinuirani rad na postojećem USKOČI proizvodu.

Nastavi od najnovijeg legitimnog checkpointa.

Pročitaj postojeći centralni plan i stvarne implementacije.

Forenzički objasni konkretne pronađene greške.

Racionalizuj postojeću arhitekturu.

Ukloni nepotrebne prepreke.

Ugasi dokazano zastarele izvršne putanje.

Očisti mrtav kod i nepotrebne mehanizme.

Rastereti server, bazu, Gemini kontekst i aplikaciju.

Usaglasi sve poslovne tokove.

Završi preostale WI stavke.

Kvalifikuj stvarno ponašanje proizvoda.

Radi dubinski, precizno, pedantno, profesionalno, kontinuirano i u međusobno povezanim razvojnim celinama.

Ne pravi novi proizvod.

Ne pravi novu arhitekturu bez stvarne potrebe.

Ne pravi novi paralelni sistem.

Ne komplikuj postojeće rešenje.

Ne zaustavljaj se na površnim ispravkama.

Ne predstavljaj pretpostavke kao dokaze.

Ne proglašavaj nezavršen posao završenim.

Završi, očisti, racionalizuj, rastereti, optimizuj, usavrši i kvalifikuj postojeći USKOČI.

Krajnji cilj: jedna jednostavna, inteligentna, stabilna, profesionalna i međusobno potpuno usaglašena USKOČI aplikacija, spremna za stvarnu finalnu kvalifikaciju, APK, AAB i kasnije iOS izdanje.

Odmah započni izvršavanje.

---

## Dopuna 1 — nastavak posle kvalifikacije REUSE — 2026-12-09 10:25 UTC

Odlično. Nastavi odmah kompletnu ROOT MASTER komandu, bez zaustavljanja nakon uspešne kvalifikacije postojeće klasifikacije.

Sada je dokazano da REUSE funkcioniše sa stvarnim Geminijem i da različiti zadaci mogu biti povezani sa jednom postojećom sposobnošću bez nepotrebnog proširivanja stabla.

Nastavi sledeće povezane razvojne celine:

1. Kvalifikuj stvarno opravdano kreiranje nove usluge, nove podgrupe i nove grane, uključujući kataloške načine rada nezavisne od konkretnog korisničkog načina rada.
2. Kvalifikuj kompletan JA MOGU razgovor, više različitih sposobnosti, šire sposobnosti i delta izmene.
3. Sistemski ukloni nepotrebno ograničenje od 12 sposobnosti kroz sve SQL i Edge putanje.
4. Implementiraj dinamičko nasleđivanje postojećih i budućih potomaka potvrđene šire sposobnosti.
5. Racionalizuj matching i ukloni nepotrebne zavisnosti od istorijskih potvrda.
6. Nastavi dubinsko povlačenje zastarelih V1 funkcija, nepotrebnih Capture, Binding, post-save, Cron i drugih izvršnih mehanizama.
7. Istraži uzrok odgovora od 11–13 sekundi, racionalizuj Gemini kontekst, keš, RPC pozive i nepotrebna ponavljanja obrade.
8. Nastavi integralno završavanje i usaglašavanje profila, zadataka, mapa, pinova, prijava, izbora kandidata, broja ljudi, Dogovora, izmena, otkazivanja, sporazumnih otkazivanja, poruka, medija, obaveštenja i ocena.
9. Nastavi sve preostale WI stavke i kompletnu centralnu ROOT MASTER komandu, posebno poglavlje VI-A o dubinskom čišćenju, gašenju i rasterećivanju sistema.

Ne čekaj moje testiranje APK-a da bi nastavio nezavisne razvojne radove.

Radi u velikim, dubinskim, međusobno povezanim celinama. Uklanjaj uzroke složenosti, ne dodaj nove nepotrebne slojeve.

PROD ne menjati. Poštuj AI budžet. Ažuriraj postojeći centralni plan i nastavi do maksimalnog raspoloživog izvršnog kapaciteta.

---

## Dopuna 2 — nastavak kompletne ROOT MASTER komande — 2026-12-09 10:50 UTC

USKOČI — NASTAVAK KOMPLETNE ROOT MASTER KOMANDE

Nastavi stvarnu realizaciju kompletne postojeće ROOT MASTER komande od poslednjeg potvrđenog checkpointa, prema centralnom CODEX planu, svim WI stavkama, vlasničkim odlukama i dokazima dosadašnjeg rada.

Dosadašnji pravac rada je dobar. Nastavi još dublje, u većim, međusobno povezanim razvojnim celinama, sa ciljem stvarnog završavanja, čišćenja, racionalizacije, rasterećivanja i optimizacije kompletne aplikacije.

Nemoj završavati rad nakon pojedinačne ispravke, commita, uspešnog testa ili jedne završene funkcionalne celine.

1. Ograničenja radnog profila

Nastavi sistemsko uklanjanje neopravdanog ograničenja od 12 sposobnosti kroz sve povezane SQL funkcije, Edge, strukturirane AI izlaze, Capture, Review, Save, Binding, direktno dodavanje usluga, prijave i ostale povezane tokove.

Sagledaj ograničenja broja sposobnosti, broja kombinacija načina rada i veličine strukturiranih podataka kao jednu celinu.

Ne zameni samo broj 12 drugim proizvoljnim poslovnim ograničenjem. Zadrži opravdana tehnička ograničenja tamo gde su zaista potrebna, bez narušavanja normalnog korišćenja aplikacije.

2. Dubinska racionalizacija matching-a

Završi dinamičko nasleđivanje kroz sve povezane tokove.

Ukloni nepotrebno stvaranje zamrznutih spiskova potomaka, scopeWitness i druge zastarele mehanizme, nakon provere stvarnih zavisnosti.

Nezavisnim pregledom aktivnog DEV koda taxonomy_scope_fit_v2 potvrđeno je da matching i dalje povezuje veliki broj istorijskih Save, Review, Batch, Binding i drugih zapisa.

Sagledaj koji podaci predstavljaju trenutno autoritativno stanje potvrđene sposobnosti i koji istorijski mehanizmi više nisu potrebni za svako izvršavanje matching-a.

Ne treba svaki put dokazivati kompletnu istoriju nastanka već potvrđene sposobnosti.

Sačuvaj stvarno vlasništvo, aktivnost profila, izričite korisničke potvrde, načine rada, izuzetke, hijerarhiju, područje rada i druge stvarne poslovne uslove.

Usaglasi ponašanje kroz Zadaci, Za mene, Početnu, preporuke, push, prijave, direktno dodavanje sposobnosti i sve povezane procese.

3. Povlačenje zastarelih sistema

Nastavi kompletnu analizu pozivnog grafa i stvarno uklanjanje nepotrebnih V1 putanja, starih RPC funkcija, Capture i Binding mehanizama, neupotrebljenih tabela, konfiguracionih zastavica, pozadinskih radnika, Cron poslova, redova obrade i dupliranih izvršnih mehanizama.

Na DEV-u je i dalje aktivan uskoci-taxonomy-postsave-worker v23 i njegov Cron koji se izvršava svakog minuta.

Utvrdi šta nova V2 arhitektura stvarno više ne koristi i povuci zastarele mehanizme, a ne samo pristup starim javnim funkcijama.

Ne gasi potrebne funkcije bez provere svih zavisnosti. Ne pravi paralelne sisteme.

4. Stablo sposobnosti i kontinuitet klasifikacije

Pregledaj kompletno postojeće stablo, njegove nazive, dubinu, organizaciju, semantičke duplikate i odnose širih i užih sposobnosti.

Ne ograničavaj pregled samo na pronađene Krojačke usluge i Popravku odeće.

Racionalizuj stvarne duplikate uz očuvanje svih relevantnih referenci, postojećih zadataka, potvrđenih sposobnosti i poslovnih veza.

Gemini treba da vidi relevantnu prethodnu klasifikacionu odluku tokom istog razgovora.

Ne treba iznova da menja naziv, identitet ili putanju iste sposobnosti bez stvarne promene zahteva.

Primeni REUSE i delta logiku. Ne ponavljaj klasifikaciju bez potrebe.

Kvalifikuj stvarno opravdano stvaranje nove usluge, podgrupe i grane, sve do potvrde, upisa u katalog, povezivanja zadatka ili profila i stvarnog matching-a.

Stablo je mreža ljudskih sposobnosti, a ne spisak pojedinačnih zadataka.

5. Obavezna dopuna — prirodni AI razgovor, lokacije i LocationIQ

Tokom nezavisne provere stvarnog DEV razgovora pronađen je novi konkretan problem.

Conversation ID: 41ae1cb6-c8ce-41de-8092-aa5ac4761dcf.

09.12.2026, 11:26–11:27 po vremenu Srbije.

Korisnik dva puta jasno navodi Novi Sad, ulicu Lenke Dunđerski i broj 11.

Stvarni DEV logovi:

10:26:30 UTC:
NEED_AI_OUTPUT_GATE_FACT_SKIPPED need.task_geography
NEED_AI_GEOGRAPHY_SHAPE top=mode+workPoints mode=STATIONARY

10:27:13 UTC:
NEED_AI_OUTPUT_GATE_FACT_SKIPPED need.task_geography
NEED_AI_GEOGRAPHY_SHAPE top=mode+start mode=STATIONARY start=city+street

U aktivnom uskoci-ai-interview v248 pronađene su konkretne funkcije koje uzrokuju odbijanje:

- normalizeAiGeographyProposal odbija workPoints.
- normalizeLocationPoint odbija street, jer dozvoljava samo city, area i label.
- rejectedGeographyReply vraća fiksnu poruku „U kom gradu i delu grada je to? Na primer: Vračar, Beograd“.
- geographyRejected može odbaciti dodatne povezane činjenice.

U JA MOGU kodu pronađen je i workerAreaFailureReply.

Problem nastaje pre normalnog nastavka toka prema LocationIQ-u.

Pregledaj dubinski kompletan postojeći sistem prirodnog određivanja lokacija, Gemini instrukcije, strukturirane podatke, Edge validaciju, LocationIQ, mapu, pinove, geokodiranje, potvrde, SQL upis i sve dalje poslovne veze.

Korisnik može navesti grad, naselje, ulicu, broj, objekat, ustanovu, prodavnicu, tržni centar, park, trg, orijentir, približnu lokaciju, prostorni odnos, područje ili više tačaka.

Ne zahtevaj formalnu adresu kada postoji dovoljno prepoznatljiv orijentir.

Ako LocationIQ pronađe odgovarajuću lokaciju, koristi postojeći tok prikaza mape i potvrde pina.

Ako postoji više rezultata ili lokaciju nije moguće pouzdano pronaći, Gemini treba da dobije odgovarajući strukturirani rezultat i kroz prirodan razgovor postavi konkretno pitanje ili ponudi označavanje na mapi.

Gemini vodi razgovor. Server ne vodi razgovor umesto Geminija.

Server ne treba da generiše fiksna razgovorna pitanja, da ponavlja već odgovorena pitanja ili da tehničku grešku predstavlja kao korisničku nejasnoću.

Ovaj princip primeni globalno na MENI TREBA i JA MOGU, ne samo na lokacije.

Pregledaj sve mehanizme koji prepravljaju Gemini odgovore, uključujući termine, cene, biografiju, sposobnosti, klasifikaciju, područja rada, izmene i razjašnjenja.

Tehnička validacija, autorizacija, privatnost, stvarno stanje baze, potvrda korisnika i izvršavanje poslovnih operacija ostaju odgovornost servera.

Stvarne tehničke i bezbednosne sistemske poruke razlikovati od prirodnog AI razgovora.

Ne rešavaj problem dodavanjem još deset aliasa, izuzetaka, hardkodovanih poruka ili paralelnih sistema. Usaglasi kompletan postojeći ugovor između slojeva.

Sačuvaj postojeći LocationIQ sistem, potvrdu pina, privatnost, A–B, MULTI_STOP, AREA_BASED, REMOTE i kombinovane načine rada.

6. Performanse i optimizacija AI sistema

Nastavi dublje od samog utvrđivanja da se kašnjenje pojavljuje kod Gemini providera.

Sagledaj zašto Gemini dobija približno 40.000 tokena konteksta, šta je stvarno neophodno, šta se ponavlja i šta nepotrebno povećava obim obrade.

Pregledaj keširanje između Edge izolata, dvostruko učitavanje Worker konteksta, ponovljene klasifikacije, nepotrebna čitanja i upise, završni SQL upis i kompletan kritični put do prvog teksta.

Optimizuj bez gubitka prirodnosti, kvaliteta razumevanja, celovitosti stabla, korisničkog konteksta i stvarnih poslovnih pravila.

Meri pre i posle u uporedivim uslovima.

7. Integralno završavanje svih poslovnih tokova

Nastavi kompletan postojeći plan kroz MENI TREBA, JA MOGU, javni i radni profil, direktno dodavanje usluga, zadatke, izmene, mape, pinove, prijave, izbor kandidata, popunjenost mesta, broj ljudi, Dogovore, izmene Dogovora, prihvatanje, odbijanje, jednostrano i sporazumno otkazivanje, razloge otkazivanja, individualne i grupne poruke, glasovne poruke, fotografije, obaveštenja, push, ocene, privatnost i sve ostale postojeće funkcionalnosti.

Sagledavaj svaki tok od početka do kraja, kroz klijent, Edge, RPC, SQL, stvarno stanje podataka, povratni odgovor, prikaz ekrana i posledice po sve povezane funkcionalnosti.

Ne završavaj pojedinačne ekrane izolovano od sistema.

8. Način daljeg rada

Ova dopuna ne zamenjuje niti sužava kompletnu ROOT MASTER komandu. Sve prethodne smernice, planovi, WI stavke i vlasničke odluke ostaju na snazi.

Nastavi velikim, dubinskim, preciznim i profesionalnim razvojnim koracima.

Kada završiš jednu celinu, nastavi odmah sledeću. Ako naiđeš na problem, razumi uzrok, otkloni ga i nastavi.

Evidentiraj stvarno stanje u postojećem centralnom planu. Jasno razlikuj SOURCE, LOCAL_TESTED, CI_PASS, DEV_APPLIED, DEV_READBACK, LIVE_GEMINI_PASS, LIVE_BUSINESS_FLOW_PASS i DEVICE_PASS.

Ne pravi novi plan umesto izvršavanja postojećeg.

PROD ne menjati. Poštuj odobreni AI budžet.

Krajnji cilj ostaje potpuno završen, očišćen, racionalizovan, optimizovan, funkcionalno usaglašen i kvalifikovan USKOČI proizvod, spreman za finalni APK, AAB i kasniju iOS kvalifikaciju.

---

## Dopuna 3 — izvršna dopuna (kontinuitet, lokacije, WI-16/FA-072, praćenje) — 2026-12-09 11:19 UTC

USKOČI — IZVRŠNA DOPUNA ROOT MASTER KOMANDE ZA NASTAVAK INTEGRALNOG RAZVOJA

1. Nastavak rada i kontinuitet

Nastavi kompletnu postojeću ROOT MASTER komandu od poslednjeg stvarno potvrđenog checkpointa, uključujući commit 943a68e9, ispravku 51620791 i aktivnu DEV Edge funkciju v249.

Sve prethodne komande, centralni CODEX plan, WI stavke, vlasničke odluke i smernice ostaju na snazi.

Ova dopuna ne zamenjuje prethodnu komandu, ne sužava njen obim i ne predstavlja novi plan razvoja.

Nastavi prema postojećem redosledu realizacije, uz sledeća dodatna preciziranja.

2. Način rada — stvarna realizacija i velike povezane celine

Prioritet je stvarno kodiranje, čišćenje, racionalizacija, povezivanje, optimizacija i završavanje kompletne aplikacije.

Radi velike, dubinske, međusobno povezane razvojne zahvate, uz potpuno razumevanje svih delova sistema na koje izmene utiču.

Nemoj nepotrebno fragmentirati rad na veliki broj sitnih razvojnih krugova i završavati izvršavanje nakon pojedinačne ispravke.

Koristi postojeće testove, laboratorijsko okruženje, stvarne izvršne funkcije i DEV za ciljanu kvalifikaciju promena.

Testiranje treba da podržava razvoj, a ne da postane njegova dominantna aktivnost.

Ne razvijaj nepotrebne paralelne testne sisteme, prekomerne simulacije, dodatne slojeve dokazivanja ili dokumentaciju koja ne doprinosi stvarnoj funkcionalnosti proizvoda.

Gde je moguće, proveravaj stvarne funkcije, stvarne SQL tokove, postojeće RPC operacije, stvarne odgovore Geminija i međusobno povezane poslovne procese.

Zadrži opravdane regresione testove, naročito za stvarne greške, sigurnost, privatnost, integritet podataka i kritične poslovne tokove.

Ne odlaži sve provere do kraja razvoja, jer bi tada bilo teško izolovati uzroke eventualnih regresija. Proveravaj smislene završene celine, a zatim odmah nastavljaj dalje.

Nema potrebe da se pravi novi APK nakon svake serverske ili klijentske izmene. Objedini povezane stabilne izmene, a uređajsku i integralnu kvalifikaciju izvrši u odgovarajućim razvojnim fazama.

Ovo nije zahtev za žurbu niti smanjenje kvaliteta, već za maksimalno efikasan, kontinuiran i konkretan razvoj.

3. Ograničenja sposobnosti, matching i povlačenje zastarelih sistema

Nastavi prethodno definisanu realizaciju:

- Sistemsko uklanjanje neopravdanog ograničenja od 12 sposobnosti kroz sve povezane slojeve.
- Usaglašavanje broja usluga, kombinacija načina rada i tehničkih ograničenja veličine podataka.
- Završavanje dinamičkog nasleđivanja.
- Uklanjanje nepotrebnog zamrznutog spiska potomaka.
- Dubinska racionalizacija matching-a i nepotrebnih istorijskih provera.
- Povlačenje zastarelih V1 putanja, nepotrebnih Capture, Review, Binding i post-save mehanizama tamo gde više nemaju stvarnu funkciju.
- Analiza i uklanjanje nepotrebnih pozadinskih radnika, Cron poslova, RPC funkcija, zastarelih tabela, konfiguracionih zastavica i dupliranih izvršnih sistema.

Ne uklanjaj potrebnu poslovnu logiku, stvarnu autorizaciju, korisničke potvrde, privatnost ili integritet podataka.

Cilj je jedna čista, smislena, stabilna i racionalna arhitektura.

4. Potpuni kontinuitet konteksta oba AI razgovora

Gemini u svakom narednom potezu mora da dobija kompletno relevantno aktuelno strukturirano stanje konkretnog razgovora.

Ne samo tekstualnu istoriju razgovora, već i stvarne podatke koje je sistem do tada prihvatio i sačuvao.

To uključuje:

- Prikupljene i sačuvane činjenice.
- Prethodne validne klasifikacione odluke.
- Identitet postojeće usluge i relevantnu putanju kroz stablo.
- Predložene nove usluge, podgrupe i grane.
- Potvrđene i nepotvrđene podatke.
- Lokacije, rezultate geokodiranja i stanje pinova.
- Termine, cene, broj ljudi, načine rada i ostale činjenice zadatka.
- Sposobnosti, biografiju, područja rada i svojstvo pružaoca.
- Izmene, uklanjanja, izuzetke i ono što još nije razjašnjeno.

Koristi postojeće autoritativne izvore podataka.

Ne pravi novu paralelnu memoriju, dodatni sistem čuvanja istih činjenica niti novu nezavisnu arhitekturu razgovora.

Kontekst treba da bude kompletan u pogledu relevantnih činjenica, ali kompaktan, bez zastarelih vrednosti, nepotrebnog ponavljanja i dupliranja istorije.

Gemini treba da nastavlja razgovor na osnovu postojećeg stanja, a ne da iznova rekonstruiše prethodno donete odluke.

MENI TREBA i JA MOGU ostaju nezavisni razgovori, uz zajedničke principe razumevanja, klasifikacije i obrade podataka.

5. Stabilna klasifikacija i delta izmene

Otkloni menjanje naziva, identiteta i putanje iste sposobnosti iz poruke u poruku.

Nezavisnim pregledom aktivnog DEV koda pronađeno je da needClassificationReminder u singlePassTaxonomy.mjs traži od Geminija da zadrži isti ID ili predloženu putanju, ali mu kroz taj kontekst ne prosleđuje konkretnu prethodnu odluku.

Takođe, postojeći MENI TREBA kod omogućava ponovnu klasifikacionu obradu kada se promeni formulacija opisa ili Gemini ponovo vrati klasifikacionu odluku, čak i kada suština potrebne sposobnosti ostaje ista.

Sistemski usaglasi ove mehanizme.

Gemini mora poznavati prethodnu validnu odluku, uključujući identitet, naziv, putanju, načine rada i relevantan obim sposobnosti.

Promena cene, termina, lokacije, broja ljudi, količine ili stilskog oblikovanja opisa ne treba sama po sebi da pokreće novu klasifikaciju ako se potrebna sposobnost nije promenila.

Primeni REUSE i delta logiku.

Ako korisnik stvarno promeni vrstu ili relevantan obim posla, Gemini donosi odgovarajuću novu odluku.

Ne zamrzavati pogrešnu klasifikaciju. Omogućiti njenu opravdanu korekciju na osnovu novih relevantnih informacija.

Server ne treba da razvija sopstveni paralelni semantički klasifikator. Gemini razume značenje, a server čuva i tehnički validira strukturirano stanje.

6. Smisleno i racionalno stablo sposobnosti

Nastavi pregled kompletnog kataloga, a ne samo već pronađenog mogućeg duplikata Krojačke usluge i Popravka odeće.

Razlikuj stvarne semantičke duplikate od opravdanih širih i užih sposobnosti.

Ne spajaj usluge samo zbog sličnog naziva ako predstavljaju različite stvarne sposobnosti.

Pre spajanja ili racionalizacije proveri sve postojeće reference, zadatke, profile, potvrđene sposobnosti, načine rada i poslovne veze.

Gemini treba prvenstveno da koristi postojeću odgovarajuću sposobnost, a novu uslugu, podgrupu ili granu predlaže samo kada postojeća struktura zaista nije dovoljna.

Ne praviti posebnu uslugu za svaki pojedinačni zadatak.

Stablo treba da raste smisleno, prirodno i bez nepotrebnog grananja.

Kvalifikuj opravdano stvaranje nove usluge, podgrupe i nove grane kroz stvarni tok potvrde, upisa, povezivanja i kasnijeg matching-a.

7. Racionalizacija stvarnih AI instrukcija

Pregledaj kompletna uputstva koja obe Edge funkcije i svi zajednički moduli šalju Geminiju.

Sagledaj ih kao jednu povezanu celinu:

- Osnovne instrukcije.
- Zajednička pravila.
- Posebne smernice MENI TREBA i JA MOGU.
- Runtime kontekst.
- Strukturirane izlaze.
- Klasifikaciju.
- REUSE i delta izmene.
- Lokacione instrukcije.
- Pravila pripreme pregleda i korisničkih potvrda.

Ukloni kontradiktorne, zastarele, nepotrebno ponovljene i previše restriktivne instrukcije.

Nemoj samo dodavati nove smernice preko postojećih slojeva.

Uputstva treba da budu jasna, konkretna, kompaktna i međusobno usaglašena.

Gemini treba da razume korisnika i vodi prirodan razgovor, a ne da simulira formular.

8. Lokacioni sistem — nastavak nakon ispravke v249

Dosadašnja ispravka prihvatanja workPoints, ulica, brojeva, objekata i orijentira je dobar korak.

Ne ponavljaj već rešenu implementaciju, ali nastavi pregled kompletnog povezanog toka.

Posebno proveri da li se kod adrese Novi Sad, Lenke Dunđerski 11, kućni broj 11 zaista čuva u privatnoj preciznoj adresi.

Sprečavanje prikaza privatne adrese ne sme rezultirati gubitkom tačne adrese.

Razlikovati:

- Originalni korisnički opis mesta.
- Tekst za LocationIQ pretragu.
- Preciznu privatnu adresu.
- Stvarno potvrđene koordinate.
- Približnu javnu lokaciju.
- Javni naziv grada i naselja.

Svi ovi podaci treba da budu smisleno povezani, uz očuvanje postojećeg pravila privatnosti.

Ne zahtevati formalnu adresu kada korisnik navede dovoljno prepoznatljiv objekat, orijentir, ustanovu ili područje.

Ne izmišljati koordinate, naselja ili precizne adrese.

Gemini razume lokaciju. LocationIQ pronalazi stvarne lokacije. Korisnik potvrđuje tačku. Server čuva i izvršava.

9. Obavezno usaglašavanje svih lokacionih podataka nakon pomeranja pina — WI-16 / FA-072

Ovo je dodatno preciziranje vlasničkog zahteva.

Ako korisnik tokom razgovora navede Grbavicu u Novom Sadu, aplikacija otvori mapu na Grbavici, ali korisnik zatim pomeri pin na Novo naselje i potvrdi tu lokaciju, kompletan sistem mora prihvatiti novo stanje.

Ne sme ostati javno naselje Grbavica dok se potvrđeni pin i privatna adresa nalaze na Novom naselju.

Pregledaj postojeću implementaciju WI-16 i FA-072, uključujući ranije korekcije koje su već delimično rešavale ovaj problem.

Nakon pomeranja pina:

1. LocationIQ kroz postojeće povratno geokodiranje pronalazi adresu i pouzdano dostupne podatke o novoj lokaciji.
2. Stara privatna adresa i zastareli lokacioni podaci se odgovarajuće zamenjuju ili poništavaju.
3. Ažuriraju se stvarni grad, naselje, područje i relevantni lokacioni podaci na osnovu pouzdanih rezultata.
4. Gemini dobija novo stanje i razume da je korisnik promenio mesto.
5. Usklađuju se opis zadatka, pregled i javna kartica, ako sadrže prethodno mesto.
6. Sve povezane funkcionalnosti koriste novu potvrđenu lokaciju.
7. Privatnost precizne adrese ostaje očuvana.

Korisnik ne treba ponovo da opisuje lokaciju koju je već jasno označio na mapi, ako je sistem može pouzdano utvrditi.

Ako LocationIQ ne može pouzdano da utvrdi grad, naselje ili drugu relevantnu činjenicu, Gemini prirodno razjašnjava samo ono što stvarno nedostaje.

Ne izvoditi naselje proizvoljno iz ulice ili koordinata.

Ako pouzdano naselje nije dostupno, ne zadržavati staro naselje koje više ne odgovara potvrđenom pinu.

Razlikovati lokacione činjenice koje treba ažurirati od ostalih delova opisa zadatka, koje treba sačuvati.

Primeniti odgovarajući princip i na A–B, MULTI_STOP, AREA_BASED i kombinovane načine rada, uz nezavisnost pojedinačnih tačaka.

REMOTE ne sme zahtevati nepotrebnu fizičku adresu.

Ceo tok kvalifikovati kroz razgovor, mapu, promenu pina, potvrdu, pregled, objavu, javnu karticu, detalj zadatka, matching i kasnije otkrivanje precizne lokacije u odgovarajućem Dogovoru.

10. Gemini vodi prirodan razgovor — rezultati tehničkih operacija

Nastavi dublje od trenutnog uklanjanja pojedinačnih fiksnih poruka.

Gemini treba da dobija relevantne rezultate tehničke obrade koji su potrebni za smislen nastavak razgovora.

To uključuje rezultate geokodiranja, neuspešne pretrage, više pronađenih lokacija, odbijene strukturirane predloge, nekompletne podatke i stvarno stanje pripreme pregleda.

Posebno završi problem u JA MOGU koji si sada evidentirao:

- workerAreaFailureReply.
- Serverska zamena Gemini pitanja.
- Provera prisustva pojedinačnih ključnih reči.
- Regex klasifikacija korisničkog teksta.
- Gubitak područja rada kada tehnička obrada ne uspe.

Nemoj ukloniti postojeću proveru ako bi to dovelo do tihog gubitka podataka. Najpre usaglasi kompletan tok, zatim ukloni zastarele mehanizme.

Gemini treba da dobije rezultat obrade i na osnovu njega prirodno postavi pitanje ili predloži sledeću radnju.

Server ne treba da glumi sagovornika i formuliše fiksna poslovna pitanja umesto Geminija.

Opravdane sistemske poruke o stvarnim tehničkim greškama, sigurnosti, neuspešnim operacijama i stanju sistema ostaju moguće, ali se ne predstavljaju kao prirodna Gemini razjašnjenja.

Ne uvoditi dodatni AI poziv nakon svake poruke. Sagledaj postojeći tok i racionalno organizuj obradu tako da Gemini raspolaže relevantnim rezultatima, uz minimalno neophodne pozive i bez nepotrebne latencije.

11. Optimizacija kompletnog AI sistema

Nastavi analizu i optimizaciju konteksta od približno 40.000 tokena.

Sagledaj stvarni sadržaj tog konteksta, a ne samo njegovu ukupnu veličinu.

Pregledaj:

- Nepotrebno ponavljanje instrukcija.
- Zastarele informacije.
- Duplirano učitavanje podataka.
- Ponovljene klasifikacije.
- Nepotrebne SQL provere.
- Pripremu i ponovno korišćenje keša.
- Dvostruko učitavanje Worker konteksta.
- Kritični put do prvog odgovora.
- Završni SQL upis.
- Broj i obim neophodnih komunikacija između slojeva.

Čuvaj kompletno relevantno stanje razgovora i kvalitet razumevanja, ali ukloni nepotrebno opterećenje.

Ne tretiraj činjenicu da se čekanje pojavljuje kod Geminija kao dokaz da je kompletan sistem optimalan.

Meri stvarne rezultate pre i posle u uporedivim uslovima.

12. Nastavak integralnog završavanja proizvoda

Nakon i tokom realizacije navedenih celina nastavi kompletnu postojeću ROOT MASTER komandu kroz sve funkcionalnosti i povezane poslovne tokove.

Obuhvati MENI TREBA, JA MOGU, radni i javni profil, direktno dodavanje sposobnosti, zadatke, mape, pinove, prijave, izbor kandidata, broj potrebnih ljudi, popunjenost mesta, Dogovore, izmene, jednostrano i sporazumno otkazivanje, razloge otkazivanja, individualne i grupne poruke, glasovne poruke, fotografije, push, obaveštenja, ocene, privatnost, navigaciju, R46, Expo SDK 58 i ostale definisane funkcionalnosti.

Ne sagledavaj nijedan ekran ili funkciju izolovano od posledica po ostatak sistema.

Kada završiš jednu povezanu razvojnu celinu, odmah nastavi narednu prema postojećem planu.

Ako naiđeš na stvarni problem, razumi njegov uzrok, otkloni ga i nastavi rad.

Ne zaustavljaj realizaciju radi izrade novih planova, nepotrebnih izveštaja ili traženja potvrda za već donete vlasničke odluke.

Centralni plan ažuriraj smisleno i precizno, uz jasnu razliku između implementiranog, lokalno testiranog, CI potvrđenog, DEV primenjenog, stvarno funkcionalno kvalifikovanog i uređajski potvrđenog.

PROD ne menjati. Poštuj odobreni AI budžet.

Krajnji cilj ostaje kompletno završen, očišćen, racionalizovan, optimizovan i funkcionalno usaglašen USKOČI proizvod, kvalifikovan za finalni APK, AAB i kasniju iOS pripremu.

Nastavi stvarnu realizaciju u najvećem raspoloživom izvršnom kapacitetu, uz visok kvalitet, dubinsko razumevanje i kontinuitet razvoja.

13. Obavezno praćenje kompletne ROOT MASTER komande do konačnog završetka

Pri svakom nastavku rada ponovo učitaj i sagledaj kompletnu originalnu ROOT MASTER komandu, sve njene naknadne dopune, centralni CODEX_PLAN_RADA.md, WI planove, vlasničke odluke i evidenciju dosadašnje realizacije.

ROOT MASTER komanda predstavlja trajni izvršni nalog i osnovu celokupnog razvoja, a ne samo smernicu za trenutni razvojni krug.

U postojećoj centralnoj evidenciji održavaj precizno stanje realizacije svake njene tačke i podtačke:

- Potpuno završeno i kvalifikovano.
- Implementirano, ali nedovoljno kvalifikovano.
- Delimično realizovano.
- Trenutno u realizaciji.
- Nije započeto.
- Preostale konkretne aktivnosti i zavisnosti.

Ne smatraj tačku završenom samo zato što je izvršena jedna izmena koda ili prošao pojedinačni test.

Sagledavaj njenu kompletnu funkcionalnost kroz sve povezane slojeve aplikacije i poslovne tokove.

Nijedna prethodna obaveza ne sme biti zaboravljena, preskočena ili izgubljena usled novih razvojnih zahvata, promene checkpointa, nastavka rada u drugom razgovoru ili naknadnih dopuna komande.

Svaka nova dopuna predstavlja sastavni deo celokupnog izvršnog naloga, osim kada vlasnik izričito promeni prethodnu odluku.

Ne pravi nove paralelne planove i evidencije. Održavaj postojeći centralni plan kao jedinstveni izvor stvarnog stanja realizacije.

Evidenciju ažuriraj tokom smislenih završenih razvojnih celina, bez nepotrebnog administrativnog opterećenja i prekidanja kodiranja.

Kontinuirano upoređuj stvarno stanje izvornog koda, GitHub commitova, DEV baze, Edge funkcija i aplikacije sa kompletnim zahtevima ROOT MASTER komande.

Pre konačne kvalifikacije i pripreme finalnog APK i AAB izdanja izvrši završnu reviziju svih tačaka i podtačaka ROOT MASTER komande, svih dopuna, WI stavki i vlasničkih odluka.

Cilj nije završetak pojedinačnog razvojnog kruga, već potpuno završavanje celokupnog USKOČI proizvoda, bez zaboravljenih, privremeno odloženih ili nedovršenih funkcionalnosti.

## Dopuna 4 — nastavak kompletne ROOT MASTER komande — 2026-12-09 12:50 UTC

(Poruka je sadržala i pristupni token za Supabase; on namerno nije upisan ovde.)

USKOČI — NASTAVAK KOMPLETNE ROOT MASTER KOMANDE

Repozitorijum: uskocibusiness-boop/USKOCI-EAN

Radna grana: work/ai12-retired-profile-cleanup-20261207

Poslednji potvrđeni checkpoint: b218600bd5cef546ee5408d023f9dbc5455a2409

Pre početka rada učitaj i pročitaj U CELOSTI:

- docs/plan/ROOT_MASTER_KOMANDA.md
- docs/plan/CODEX_PLAN_RADA.md
- AGENTS.md
- CLAUDE.md
- Sve relevantne WI dokumente, vlasničke odluke i dokaze dosadašnje realizacije.

Kompletna ROOT MASTER komanda, uključujući sve njene dopune, predstavlja moj neposredni izvršni nalog za nastavak stvarnog razvoja aplikacije.

Utvrdi najnovije stvarno stanje izvornog koda, GitHuba, DEV baze i Edge funkcija. Sagledaj šta je završeno, šta je delimično realizovano i šta još preostaje od kompletnog naloga.

Nemoj ponavljati već završene analize i implementacije bez opravdanog razloga.

Nastavi neposredno od mesta na kojem je prethodna sesija završila, prema pripremljenom tehničkom projektu i evidentiranom redosledu rada.

Prioritet je stvarno kodiranje, dubinsko razumevanje sistema, uklanjanje nepotrebnih mehanizama, racionalizacija, povezivanje, optimizacija i završavanje kompletnih poslovnih tokova.

Radi velike, međusobno povezane, profesionalne razvojne celine. Koristi postojeće testove i ciljane provere stvarnih funkcija, bez nepotrebnog administrativnog opterećenja ili stvaranja paralelnih testnih sistema.

Kada završiš jednu celinu, odmah nastavi sledeću. Nemoj dobrovoljno završavati razvojni krug nakon pojedinačne ispravke, commita ili uspešnog testa.

Odobravam nastavak implementacije na navedenoj radnoj grani, GitHub commit/push i kontrolisanu primenu kvalifikovanih izmena na DEV projektu leqcwgzvjsxugfgzdmth, u skladu sa kompletnom ROOT MASTER komandom.

Poštuj postojeći odobreni AI budžet. PROD ne menjati.

Kontinuirano održavaj stanje realizacije svih ROOT MASTER tačaka i dopuna u postojećem centralnom CODEX planu, kako nijedna obaveza ne bi bila zaboravljena.

Sve buduće vlasničke dopune trajno evidentiraj na kraju ROOT_MASTER_KOMANDA.md, bez menjanja prethodnog teksta.

Krajnji cilj je potpuno završen, očišćen, racionalizovan, optimizovan, funkcionalno usaglašen i kvalifikovan USKOČI proizvod.

Ovo nije zahtev za novi plan ili izveštaj. Odmah nastavi stvarnu realizaciju kompletnog postojećeg naloga.

## Dopuna 5 — nastavak od checkpointa 9cf818bb — 2026-12-09 15:58 UTC

Nastavi integralnu realizaciju kompletne ROOT MASTER komande i svih dopuna od checkpointa 9cf818bb.

Ponovo sagledaj kompletan nalog i centralnu evidenciju, bez ponavljanja već završenog rada.

Nastavi dubinsko čišćenje, racionalizaciju, optimizaciju i stvarno kodiranje kroz velike povezane razvojne celine.

Posebno obrati pažnju na sledeće:

1. Gemini treba da dobije relevantne rezultate tehničkih operacija pre konačnog prirodnog razjašnjenja korisniku, a ne tek u narednoj korisničkoj poruci.

2. Pre uvođenja nove vrste poruke u bazu sagledaj postojeću arhitekturu i utvrdi da li je takva promena zaista neophodna. Ne uvodi nepotrebne nove mehanizme.

3. WI-16 mora funkcionisati i kada korisnik pomeri pin u završnom pregledu i odmah objavi zadatak, bez dodatne poruke Geminiju. Opis, javno mesto, kartica, adresa i potvrđeni pin moraju biti međusobno usaglašeni.

4. Nastavi racionalizaciju matching-a, istorijskih zavisnosti, preostalih V1 mehanizama i smislenog stabla sposobnosti.

5. Optimizuj kompletan AI kontekst, instrukcije, keširanje, pozive, ponovljenu obradu i ograničenje izlaza od 2048 tokena. Najpre utvrdi stvarnu potrebu i posledice po kvalitet, brzinu i budžet.

6. Nastavi integralno završavanje radnog profila, javnog profila, prijava, izbora i zamene kandidata, Dogovora, izmena, jednostranog i sporazumnog otkazivanja, poruka i svih ostalih poslovnih tokova.

Koristi postojeće testove i ciljane provere stvarnih funkcija. Prioritet je konkretna realizacija, a ne dodatno administriranje ili stvaranje nepotrebnih testnih mehanizama.

Sve otvorene LIVE i DEVICE provere zadrži u evidenciji do stvarne kvalifikacije.

Ovu dopunu sačuvaj u ROOT_MASTER_KOMANDA.md i nastavi kompletnu prethodnu komandu, bez preskakanja bilo koje otvorene obaveze.

PROD ne menjati. Nastavi stvarni razvoj.

## Dopuna 6 — integralno završavanje poslovnih tokova, od checkpointa 1ff23a0f — 2026-12-09 16:57 UTC

Nastavi kompletnu ROOT MASTER komandu i sve njene dopune od checkpointa 1ff23a0f.

Sada pređi na velike povezane razvojne celine integralnog završavanja poslovnih tokova, uz nastavak racionalizacije i čišćenja svih povezanih slojeva.

Sagledaj kompletan radni i javni profil, zadatke, prijave, prihvatanje i odbijanje kandidata, izbor i zamenu ljudi, popunjenost mesta, formiranje Dogovora, izmene Dogovora, jednostrano i sporazumno otkazivanje, individualne i grupne razgovore, fotografije, glasovne poruke, push obaveštenja i ocenjivanje.

Pregledaj stvarnu logiku ponašanja svih povezanih ekrana, Edge funkcija, RPC operacija, SQL funkcija i podataka.

Uklanjaj nepotrebne mehanizme, zastarele putanje, dupliranja i neopravdane prepreke. Ne uvodi paralelne sisteme ako postojeći mogu biti racionalizovani.

Ne zaboravi preostalu optimizaciju AI konteksta, instrukcija i performansi, racionalizaciju stabla sposobnosti, matching-a, V1 zavisnosti i sve otvorene tačke kompletne ROOT MASTER komande.

Kvalifikuj i paralelno izvršavanje izmenjenih kataloških operacija, kao i povezane mehanizme zatvaranja i brisanja naloga.

Prioritet je stvarno kodiranje, povezivanje, čišćenje i završavanje proizvoda kroz velike smislene razvojne celine, uz ciljane provere stvarnih funkcija.

Ne zaustavljaj se nakon pojedinačne ispravke. Kada završiš jednu celinu, nastavi sledeću prema kompletnom planu.

Održavaj centralnu evidenciju svih otvorenih obaveza. Ovu dopunu sačuvaj u ROOT_MASTER_KOMANDA.md.

PROD ne menjati. Poštuj odobreni AI budžet.

Nastavi stvarnu realizaciju.

## Dopuna 7 — WI-62 odobrenje, životni ciklus zadataka, kvalifikacija sistema — 2026-12-09 18:02 UTC

USKOČI — DOPUNA 7 ROOT MASTER KOMANDE

Integralni nastavak razvoja, vlasničko odobrenje za WI-62, završetak životnog ciklusa zadataka i kvalifikacija kompletnog sistema

Nastavi stvarnu realizaciju kompletnog postojećeg plana od poslednjeg potvrđenog checkpointa na radnoj grani i PR #70.

Ova dopuna ne zamenjuje ROOT_MASTER_KOMANDA.md, prethodne dopune, CODEX_PLAN_RADA.md, CLAUDE.md, WI planove niti prethodno potvrđene vlasničke odluke. Sve navedeno nastavlja da važi, osim odluka koje ovom dopunom izričito preciziram ili menjam.

Ovu dopunu sačuvaj u ROOT_MASTER_KOMANDA.md i usaglasi sa centralnom evidencijom rada.

1. Izričito vlasničko odobrenje za WI-62 i integralno čišćenje

Kao vlasnik aplikacije dajem ti posebno i izričito odobrenje za realizaciju WI-62 i uklanjanje svih dokazano zastarelih, neaktivnih, nepotrebnih, dupliranih i prevaziđenih tehničkih mehanizama.

Odobrenje obuhvata:

- Stare SQL funkcije i RPC interfejse.
- Zastarele V1 tabele, kolone i strukture.
- Nepotrebne trigere, Cron poslove i Edge funkcije.
- Zastarele validatore, omotače, adaptere i kompatibilne putanje.
- Nepotrebne istorijske dokaze i mehanizme koji više nemaju funkcionalnu svrhu.
- Duplirane načine čitanja, upisivanja i računanja istih podataka.
- Stari izvorni kod aplikacije i servera.
- Nepotrebne konfiguracije, pomoćne sisteme i zaostale testne mehanizme.

Pre uklanjanja utvrdi stvarne zavisnosti i smisao svakog mehanizma kroz aplikaciju, Edge, SQL, RLS, Auth, matching, korisničke podatke, brisanje naloga, izvoz podataka i ostale povezane tokove.

Ako je nešto i dalje potrebno samo zbog zastarelog mehanizma koji takođe treba ukloniti, sagledaj i racionalizuj celu povezanu celinu, umesto da beskonačno zadržavaš stare sisteme zbog njihovih međusobnih zavisnosti.

Ne održavaj paralelne sisteme samo zbog istorijskih verzija koje više nisu predviđene za korišćenje. Proveri stvarne zahteve kompatibilnosti i uskladi ih sa postojećim planom prelaska na finalnu verziju aplikacije.

Ne uklanjaj aktivnu poslovnu funkcionalnost, neophodnu bezbednost, integritet podataka, autorizaciju, privatnost, korisničke potvrde niti legitimne istorijske podatke.

Odobrenje važi za radni kod, razvojno okruženje i DEV bazu, uz proverene migracije, zavisnosti i mogućnost oporavka. Ne predstavlja odobrenje za proizvoljno brisanje korisničkih podataka ili izmene PROD okruženja.

Za pojedinačne dokazano bezbedne zahvate unutar ovog odobrenja nije potrebno ponovo tražiti moju saglasnost.

2. Konačno usaglašavanje termina realizacije i roka za prijave

Pregledaj kompletan postojeći sistem rokova, uključujući:

- MENI TREBA instrukcije i AI kontekst.
- Strukturisane činjenice zadatka.
- Završni pregled i objavljivanje.
- SQL polja i funkcije.
- Rok za prijave.
- Termin realizacije.
- Relativne i fleksibilne termine.
- Discovery, mapu, listu, matching i push.
- Prijave, izbor kandidata i Dogovore.
- Automatski istek i istoriju zadataka.

Poslovna odluka je da korisnik ne treba posebno da određuje rok za prijave.

Gemini prirodnim razgovorom utvrđuje kada korisniku treba realizacija zadatka, odnosno da li je termin fleksibilan ili po dogovoru.

Zaseban rok za prijave ne treba da predstavlja dodatnu korisničku obavezu, nezavisno pitanje niti paralelni poslovni mehanizam koji može biti u sukobu sa terminom realizacije.

Sagledaj da li postojeće polje roka za prijave treba potpuno ukloniti iz aktivnog sistema ili privremeno zadržati kao izvedenu tehničku vrednost zbog stvarnih zavisnosti. Krajnji cilj je jedan smislen vremenski sistem, bez dupliranih izvora istine.

Nemoj samo povećavati rokove ili skrivati postojeće polje na ekranu, a ostavljati staru konfliktnu logiku u bazi.

3. Zadatak sa konkretnim terminom koji je istekao

Ako je korisniku zadatak potreban određenog dana ili unutar određenog vremenskog perioda, po isteku relevantnog termina prestaje aktivna potraga za izvršiocima.

Primer: korisniku je zadatak potreban 15. januara. Kada taj relevantni termin prođe, zadatak više ne treba da bude ponuđen novim izvršiocima.

Tada:

- Zadatak se povlači sa javne mape i liste dostupnih zadataka.
- Prestaje matching i slanje novih obaveštenja izvršiocima.
- Ne mogu se podnositi nove prijave.
- Ne mogu se birati novi izvršioci iz prethodno podnetih prijava.
- Prijave koje nisu rezultirale Dogovorom prelaze u odgovarajuće završno stanje.
- Vlasnik zadržava pristup istoriji zadatka, prijavama, izabranim izvršiocima i prethodno nastalim Dogovorima.
- Vlasnik dobija smisleno obaveštenje o isteku i zatvaranju potrage.

Isticanje ne znači automatsko fizičko brisanje zadatka.

Uskladi postojeće statuse i politiku čuvanja podataka, bez nepotrebnog uvođenja novih statusa ako postojeći mogu pravilno izraziti stanje.

4. Fleksibilni zadaci i zadaci sa terminom po dogovoru

Zadatak koji nema konkretan krajnji termin ne sme automatski isteći samo zato što je prošao proizvoljno generisan datum ili stari rok za prijave.

Takav zadatak ostaje dostupan dok:

- Postoji stvarna potreba vlasnika.
- Ima slobodnih mesta.
- Vlasnik nije zatvorio potragu.
- Zadatak nije otkazan ili završen.

Ako postoji potreba za dugoročnim uklanjanjem neaktivnih fleksibilnih objava, sagledaj jednostavno pravilo povremene potvrde aktivnosti ili arhiviranja.

Nemoj samostalno uvoditi proizvoljan rok od 30 dana, godinu ili dve godine bez obrazloženja i vlasničke odluke.

5. Zadatak i pojedinačni Dogovori su nezavisne, povezane poslovne celine

Ovo pravilo mora biti dosledno sprovedeno kroz ceo sistem.

Primer:

Vlasnik objavi zadatak za pet ljudi i izabere dvojicu.

Tada:

- Originalni zadatak i dalje postoji u Mojim zadacima.
- Popunjenost iznosi 2/5.
- Tri mesta ostaju dostupna dok je potraga otvorena.
- Dva postojeća Dogovora imaju nezavisan životni ciklus.
- Vlasnik ima pristup prijavama, izboru, Dogovorima i odgovarajućim razgovorima.

Nastanak prvog Dogovora ne sme ukloniti originalni zadatak iz Mojih zadataka.

Završetak jednog Dogovora ne znači završetak celog zadatka.

Otkazivanje jednog Dogovora ne sme uticati na ostale Dogovore, osim pravilnog preračunavanja popunjenosti.

Ako jedan izvršilac otkaže, mesto se može ponovo otvoriti samo dok je potraga za tim zadatkom još dozvoljena.

Ako je termin istekao ili je vlasnik zatvorio potragu, otkazivanje ne sme automatski ponovo izbaciti zastareli zadatak na mapu.

Proveri sve kombinacije delimične i potpune popunjenosti, aktivnih, završenih i otkazanih Dogovora.

6. Istek zadatka ne menja postojeće Dogovore

Ako zadatak ima pet mesta, dva Dogovora i tri slobodna mesta, istek termina za aktivnu potragu zatvara samo preostalu potragu.

Postojeći Dogovori ostaju nepromenjeni.

Ne smeju se automatski menjati:

- Dogovoreni termini.
- Cene.
- Lokacije.
- Učesnici.
- Opisi dogovorenog posla.
- Prava i obaveze učesnika.

Izmena postojećeg Dogovora sprovodi se isključivo kroz postojeći mehanizam predloga izmene i potvrde druge strane.

7. Ne oživljavati istekli zadatak promenom roka

Nakon isteka zadatka ne želim komplikovan paralelni sistem produžavanja rokova, oživljavanja starih prijava i ponovnog otvaranja zadatka koji već ima istoriju Dogovora.

Ako vlasnik ponovo ima istu ili sličnu potrebu, može objaviti novi zadatak kroz postojeći MENI TREBA razgovor.

Novi zadatak ima svoje:

- Uslove.
- Termin.
- Broj potrebnih ljudi.
- Prijave.
- Matching.
- Izbor izvršilaca.
- Dogovore.

Prethodni zadatak i njegova istorija ostaju nepromenjeni.

Nemoj automatski kopirati ili oživljavati prethodne prijave i Dogovore.

Ne uvodi novu funkciju kopiranja ili ponovne objave ako za njom ne postoji stvarna potreba. Jednostavno objavljivanje novog zadatka je dovoljno.

Pregledaj i uskladi postojeći "rpc_reopen_remaining_search" i sve njegove pozivaoce sa ovom odlukom. Razlikuj istekli zadatak od još važećeg zadatka kod kojeg je vlasnik samo ručno zatvorio preostalu potragu. Ne ukidaj korisnu funkcionalnost drugog slučaja bez analize postojeće vlasničke odluke.

8. Prikaz razloga otkazivanja i popunjenosti

NOVO-01 i NOVO-02 nemoj smatrati završenim samo zato što SQL sadrži odgovarajuće podatke.

Razlog otkazivanja treba da bude jasno dostupan ovlašćenim učesnicima na odgovarajućem prikazu otkazanog Dogovora, a ne da korisnik mora da ga traži među starim porukama.

Iskoristi postojeći sačuvani razlog i kanonske podatke. Ne uvodi nepotrebnu novu tabelu ili paralelni sistem.

Poštuj postojeća pravila privatnosti i rokove čuvanja podataka.

Popunjenost mora imati jedno poslovno značenje i pouzdan izvor podataka kroz sve relevantne ekrane.

Proveri Početnu, Moje zadatke, detalj zadatka, Dogovore, prijave, mapu i istoriju. Uskladi tekst sa potvrđenim vlasničkim terminima i stvarnim značenjem statusa.

9. Nastavak kompletnih poslovnih tokova

Po završetku prethodnih povezanih celina odmah nastavi dalje prema ROOT MASTER komandi i postojećem planu.

Obuhvati:

- Prijave i povlačenje prijava.
- Ručnu prijavu bez prethodno definisane usluge.
- Izbor i zamenu izvršilaca.
- Više izvršilaca i popunjenost mesta.
- ON_SITE, REMOTE i kombinovane zadatke.
- Izmene i završetak Dogovora.
- Jednostrano i sporazumno otkazivanje.
- Pojedinačne i grupne razgovore.
- Slanje, prijem i reprodukciju glasovnih poruka.
- Slanje i prikaz fotografija.
- Push i interna obaveštenja.
- Ocene i zajedničku reputaciju.
- Blokiranje korisnika i privatnost.
- Pristup tačnoj lokaciji i njegovo opozivanje.
- Istoriju, izvoz i brisanje naloga.

Posebno proveri ponašanje kod prekida interneta, ponovljenih zahteva, istovremenih radnji dva korisnika, ponovnog ulaska u aplikaciju i zastarelih lokalnih podataka.

Nemoj za svaki pojedinačni slučaj praviti poseban sistem. Pronađi zajedničku poslovnu logiku i koristi postojeće kanonske mehanizme.

10. Docker i izolovano laboratorijsko okruženje

Koristi raspoloživo Docker/PostgreSQL/Supabase laboratorijsko okruženje, ako ga izvršno okruženje podržava.

Ako ne postoji, utvrdi možeš li ga uspostaviti. Ne predstavljaj PGlite ili simulirani mrežni sloj kao potpunu Supabase infrastrukturu.

Cilj je da se što vernije reprodukuje stvarna DEV struktura:

- Verzija PostgreSQL-a.
- Tabele, indeksi i ograničenja.
- SQL funkcije, RPC i triggeri.
- RLS i dozvole.
- Auth i korisničke uloge.
- Cron i relevantni radnici.
- Edge interfejsi i poslovni tokovi.

Koristi sintetičke podatke i testne identitete, bez kopiranja stvarnih privatnih korisničkih podataka.

Odobravam kreiranje namenskih sintetičkih QA korisnika i testnih poslovnih podataka u izolovanom laboratorijskom okruženju, a na DEV-u samo kroz postojeće odobrene testne mehanizme i bez uticaja na druge korisnike.

Nemoj dozvoliti da nedostatak fizičkog telefona zaustavi sve SQL i poslovne kvalifikacije koje se mogu izvršiti u laboratoriji.

11. Kvalifikacija skalabilnosti i opterećenja

Po stabilizaciji funkcionalnih tokova sprovedi ozbiljno, postepeno testiranje opterećenja u izolovanom okruženju.

Pripremi scenarije sa približno:

- 1.000 registrovanih korisnika.
- 5.000 registrovanih korisnika.
- 10.000 registrovanih korisnika.
- 20.000 registrovanih korisnika.
- 30.000 registrovanih korisnika.
- 50.000 registrovanih korisnika.

Broj registrovanih korisnika nije isto što i broj istovremeno aktivnih korisnika.

Za svaki relevantan obim pripremi realistične kombinacije aktivnih profila, usluga, zadataka, prijava, Dogovora, poruka i obaveštenja, a zatim postepeno povećavaj broj konkurentnih zahteva do granice raspoloživih resursa.

Posebno testiraj:

- Matching i širenje stabla sposobnosti.
- Pretragu mape i liste zadataka.
- Veći broj usluga po profilu.
- Istovremenu klasifikaciju i upis novih čvorova.
- Paralelno objavljivanje zadataka.
- Konkurentni izbor kandidata za poslednje slobodno mesto.
- Masovno slanje obaveštenja.
- Istovremene razgovore.
- Cron obradu i rast redova čekanja.
- Rast istorijskih podataka.
- Izvoz i brisanje naloga.

Meri p50, p95 i p99 vremena odziva, propusnost, greške, zaključavanja, deadlock, potrošnju CPU-a i memorije, opterećenje baze, indekse, planove izvršavanja i ponašanje redova čekanja.

Optimizuj stvarno dokazana uska grla.

Nemoj unapred uvoditi dodatne zaštitne slojeve, nove servise, komplikovane arhitekture ili ograničenja bez stvarnog razloga.

Ne šalji desetine hiljada stvarnih plaćenih Gemini, LocationIQ ili push zahteva. Spoljne servise simuliraj za masovno opterećenje, a njihovo stvarno ponašanje proveravaj odvojenim kontrolisanim testovima.

Rezultate lokalnog opterećenja ne predstavljaj kao dokaz kapaciteta budućeg PROD hostinga.

12. Završetak racionalizacije AI sistema

Nastavi prethodno otvorene obaveze za oba AI razgovora.

Sagledaj kompletan aktivni kontekst, prethodne potvrđene činjenice i klasifikacione odluke, katalog, nepotrebna ponavljanja, keširanje, dodatna SQL čitanja i završnu obradu.

Ne skraćuj katalog po svaku cenu, ako bi time Gemini izgubio razumevanje stabla ili počeo nepotrebno stvarati nove čvorove.

Međutim, činjenica da ranije skraćivanje kataloga nije dokazano ubrzalo Gemini nije razlog da se preskoči racionalizacija ostatka konteksta, broja poziva, keširanja i nepotrebne obrade.

Gemini treba da vodi prirodan razgovor, a server da sprovodi stvarne tehničke, poslovne i bezbednosne provere.

Ne smatraj ranije otvorene nedostatke potpuno rešenim samo zato što se retko pojavljuju.

Poštuj odobreni AI budžet.

13. Način rada i završna kvalifikacija

Radi kontinuirano, kroz velike, dubinske i međusobno povezane razvojne celine.

Ne završavaj rad dobrovoljno nakon jedne ispravke, jednog commita ili jednog uspešnog testa ako možeš nastaviti sa sledećom postojećom obavezom.

Razlikuj:

- Pregledano u izvornom kodu.
- Implementirano.
- Lokalno testirano.
- CI potvrđeno.
- Primenjeno na DEV.
- DEV readback potvrđen.
- Stvarno izvršen poslovni tok.
- Test opterećenja.
- Test sa pravim Geminijem.
- Provereno na fizičkom uređaju.

Uspešni automatizovani testovi ne znače automatski da je kompletan poslovni tok kvalifikovan.

Uskladi zastarele statuse u WI dokumentima sa centralnom evidencijom, bez stvaranja novih paralelnih planova.

Osiguraj da svi izvršeni zahvati budu ponovljivi pri budućem prelasku na PROD, kroz kanonski migracioni i deployment proces.

Nemoj samo evidentirati otvorene stavke ako postoje uslovi da ih stvarno rešiš.

Krajnji cilj ostaje kompletno sređena, očišćena, optimizovana, funkcionalno usaglašena i kvalifikovana aplikacija USKOČI, spremna za izgradnju finalnog APK/AAB paketa i naknadnu iOS kvalifikaciju.

PROD ne menjati.

Nastavi stvarnu realizaciju kompletnog plana.

## Dopuna 8 — kontinuirani integralni nastavak od checkpointa 531c19d6 — 2026-12-09 19:48 UTC

USKOČI — DOPUNA 8 ROOT MASTER KOMANDE

Kontinuirani integralni nastavak od checkpointa 531c19d6

Nastavi stvarnu realizaciju kompletne ROOT MASTER komande, svih prethodnih dopuna, centralnog CODEX plana, WI dokumenata i potvrđenih vlasničkih odluka.

Ovu dopunu trajno sačuvaj u ROOT_MASTER_KOMANDA.md. Ona ne zamenjuje niti poništava prethodne obaveze.

1. Izvrši već odobreno dubinsko čišćenje WI-62

Posebno vlasničko odobrenje već je dato u tački 1 Dopune 7.

Nema potrebe za ponovnim traženjem pojedinačne saglasnosti za dokazano bezbedno uklanjanje zastarelih mehanizama u odobrenom obimu.

Sada stvarno realizuj čišćenje kroz kompletan izvorni kod, Edge, SQL, RPC, tabele, kolone, trigere, Cron, konfiguracije, zastarele zastavice, V1 putanje, istorijske tehničke zavisnosti i duplirane mehanizme.

Posebno ukloni ostatke roka za prijave iz aktivnog sistema, uključujući:

- "response_deadline";
- zastarele SQL provere i parametre;
- AI činjenice i instrukcije;
- klijentske prikaze „Prijave do“;
- nepotrebne konfiguracione zastavice;
- povezane zastarele testove i izvršne putanje.

Legitimnu istoriju poslovnih podataka očuvaj prema postojećim pravilima čuvanja.

Nemoj samo skrivati ili deaktivirati stare mehanizme ako je njihovo potpuno uklanjanje bezbedno i opravdano.

Sagledaj međusobno povezane zastarele sisteme kao jednu celinu, a ne kao izolovane funkcije.

2. Integralno kvalifikuj novi vremenski sistem

Ne smatraj tačke 2–7 Dopune 7 potpuno zatvorenim dok ne proveriš sve povezane poslovne tokove i prikaze.

Posebno proveri konkretne datume, danas, sutra, vremenske intervale, početak bez obaveznog kraja, fleksibilne termine, vremenske zone i prelazak datuma.

Potvrdi da nakon isteka:

- zadatak nestaje sa javne mape, liste i preporuka;
- prestaju matching i slanje novih obaveštenja izvršiocima;
- nema novih prijava niti izbora starih kandidata;
- istorija prijava, izbora i Dogovora ostaje dostupna vlasniku;
- postojeći Dogovori nastavljaju nezavisno;
- otkazivanje pojedinačnog Dogovora ne oživljava istekli zadatak;
- vlasnik dobija odgovarajuće obaveštenje bez dupliranja.

Proveri da delimično popunjen zadatak ostaje pravilno prikazan u Mojim zadacima, nezavisno od njegovih pojedinačnih Dogovora.

Ne uvodi novi sistem ponovnog objavljivanja, produžavanja isteka ili kopiranja starih prijava.

3. Završi poslovne tokove kroz sve slojeve

Nastavi integralno usaglašavanje zadataka, prijava, izbora i zamene kandidata, broja potrebnih ljudi, popunjenosti, Dogovora, predloga izmena, prihvatanja, odbijanja, povlačenja, jednostranog i sporazumnog otkazivanja, završavanja i istorije.

Proveri svaki legitimni tok od korisničke radnje preko aplikacije, RPC-a i SQL-a do stvarnog rezultata kod svih relevantnih učesnika.

NOVO-01 realizuj tako da razlog otkazivanja bude vidljiv na odgovarajućem prikazu otkazanog Dogovora, a ne samo među porukama.

NOVO-02 kvalifikuj kroz sve povezane prikaze, koristeći jedno poslovno značenje popunjenosti.

Nastavi individualne i grupne razgovore, fotografije, glasovne poruke, push i interna obaveštenja, ocenjivanje, reputaciju, blokiranje, privatnost, izvoz i brisanje naloga.

Ne ponavljaj implementacije koje već funkcionišu. Pronađi stvarne nedostatke, ukloni njihove uzroke i usaglasi sve zavisne delove.

4. Završi oba AI razgovora i lokacioni sistem

Nastavi sve otvorene obaveze iz prethodnih dopuna.

Gemini treba da dobija kompletno relevantno trenutno stanje razgovora, potvrđene činjenice, prethodne klasifikacione odluke i rezultate tehničkih operacija.

U MENI TREBA razgovoru završi preostalu logiku prirodnog razjašnjavanja nakon neuspešne tehničke provere, bez nepotrebnih fiksnih serverskih pitanja.

Kvalifikuj razumevanje prirodnih opisa lokacije, uključujući ulice, kućne brojeve, naselja, poznate objekte, prodavnice, orijentire i prostorne odnose, na primer „kod Mekdonaldsa na Jugovićevu“.

Proveri postojeću LocationIQ integraciju, odabir i pomeranje pinova, povratno geokodiranje, potvrdu lokacije, pregled, objavljivanje, kartice, matching i prikaz u Dogovoru.

Posebno proveri A–B, više stanica, područje realizacije, udaljene i kombinovane zadatke.

Pri pomeranju pina ne sme ostati neusaglašena stara adresa, naselje, opis ili javna kartica.

Nastavi racionalizaciju klasifikacije, stabla sposobnosti, dinamičkog nasleđivanja, direktnog dodavanja usluga, radnog profila i matching-a.

5. Iskoristi postojeću Docker/PostgreSQL laboratoriju

Postojeća laboratorija iz prethodne integralne V2 kvalifikacije već je evidentirana u centralnom planu i repozitorijumu "scripts/lab/".

Nemoj ponovo graditi paralelno okruženje ako postojeće može biti obnovljeno i usklađeno sa najnovijom DEV šemom.

Koristi sintetičke QA korisnike i podatke za izvršavanje stvarnih poslovnih scenarija.

Nedostatak fizičkog telefona ili postojećih QA naloga ne predstavlja razlog za zaustavljanje svih kvalifikacija koje su moguće u izolovanoj laboratoriji.

Očuvaj razliku između stvarnog PostgreSQL/Supabase testa, simulacije spoljnih servisa i fizičke provere aplikacije.

6. Kvalifikuj skalabilnost i veliko opterećenje

Izvrši tačke 10 i 11 Dopune 7.

Postepeno kvalifikuj sistem sa 1.000, 5.000, 10.000, 20.000, 30.000 i 50.000 sintetičkih korisnika, uz realistične količine profila, sposobnosti, zadataka, prijava, Dogovora, poruka i obaveštenja.

Povećavaj konkurentne zahteve prema raspoloživim resursima.

Posebno sagledaj matching, pretragu, mape, indekse, SQL planove izvršavanja, paralelne upise, zaključavanja, Cron, redove čekanja, masovno slanje obaveštenja i rast istorijskih podataka.

Meri stvarna uska grla i otklanjaj njihove uzroke.

Nemoj koristiti masovne stvarne plaćene Gemini, LocationIQ ili push pozive za simulaciju opterećenja.

7. Optimizuj kompletan sistem

Nastavi optimizaciju oba AI razgovora, vremena do prvog teksta, konačnog odgovora, konteksta, keširanja, RPC poziva i završne SQL obrade.

Ne skraćuj kvalitetne AI instrukcije i katalog bez opravdanja, ali ukloni ponavljanja, kontradikcije, nepotrebna čitanja i dokazano suvišnu obradu.

Sagledaj i kompletnu brzinu aplikacije: pokretanje, navigaciju, učitavanje ekrana, kartice, fotografije, mape, poruke, osvežavanje podataka i ponašanje pri slaboj mreži.

8. Integralno završavanje UI i UX

Pregledaj sve ekrane aplikacije i njihova međusobna ponašanja.

Obuhvati Početnu, Zadatke, mapu, Dogovore, Poruke, javni i radni profil, AI razgovore, završne preglede, prijave, izbor kandidata, izmene, otkazivanja, istoriju, obaveštenja i podešavanja.

Usaglasi kartice, dugmad, statuse, nazive, boje, ikonice, tipografiju, prazna stanja, greške, animacije, učitavanje, povratak i osvežavanje nakon korisničke radnje.

Ne menjaj potvrđeni identitet proizvoda, strukturu navigacije i vlasničke odluke bez opravdanja.

Ne ograničavaj se na funkcionalnost servera. Cilj je kompletan profesionalan i upotrebljiv proizvod.

9. Način izvršavanja

Nastavi rad u velikim, dubinskim, povezanim razvojnim celinama.

Nemoj dobrovoljno završavati nakon jedne ispravke, jednog commita ili jedne uspešne regresije ako postoje uslovi za nastavak drugih obaveza.

Ažuriraj postojeću centralnu evidenciju i usaglasi zastarele statuse WI dokumenata. Ne stvaraj nove paralelne planove.

Razlikuj implementirano, lokalno testirano, CI potvrđeno, primenjeno na DEV, stvarno izvršen poslovni tok, opterećenje, stvarni AI i fizičku proveru uređaja.

Sve izmene pripremi tako da budu ponovljive kroz budući kanonski migracioni i deployment proces.

Nastavi na postojećoj radnoj grani i PR #70. Nemoj još spajati grane.

Poštuj postojeći AI budžet.

PROD ne menjati.

Krajnji cilj je potpuno završena, očišćena, racionalizovana, optimizovana, vizuelno usaglašena i kvalifikovana aplikacija USKOČI, spremna za finalni APK/AAB i naknadnu iOS kvalifikaciju.

Odmah nastavi stvarnu realizaciju kompletnog postojećeg naloga.

## Dopuna 9 — nezavisna kontrola, otklanjanje nedostataka i konačno usavršavanje, od checkpointa 62992f32 — 2026-12-10

USKOČI — DOPUNA 9 ROOT MASTER IZVRŠNE KOMANDE

Kontinuirani integralni nastavak razvoja, nezavisna kontrola dosadašnjeg rada, otklanjanje preostalih nedostataka i konačno usavršavanje proizvoda

1. Obavezno sagledavanje celokupnog postojećeg naloga

Ovo je moj neposredni izvršni nalog za nastavak stvarnog razvoja postojeće aplikacije USKOČI.

Ovu dopunu doslovno dodaj u postojeći dokument:

"docs/plan/ROOT_MASTER_KOMANDA.md"

kao Dopunu 9.

Nemoj njome zamenjivati osnovnu ROOT MASTER komandu, prethodnih osam dopuna, centralni plan, WI dokumentaciju ili prethodno potvrđene vlasničke odluke.

Ponovo pažljivo pročitaj i sagledaj:

- Kompletnu osnovnu ROOT MASTER komandu.
- Svih osam prethodnih dopuna.
- Ovu Dopunu 9.
- Kompletan centralni "docs/plan/CODEX_PLAN_RADA.md".
- Relevantne WI dokumente, dokaze implementacije, migracije, testove, prethodne nalaze i evidenciju otvorenih obaveza.
- Sve što si stvarno radio tokom prethodnog dana i noći.
- Sve započete, prekinute, delimično završene i potpuno završene razvojne celine.

Nemoj se osloniti samo na svoj poslednji izveštaj ili poslednjih nekoliko commitova.

Obnovi dubinsko razumevanje kompletnog sistema, njegovih poslovnih pravila, međusobnih zavisnosti, tokova podataka, životnih ciklusa, korisničkog ponašanja, arhitekture i konačnog cilja proizvoda.

Utvrdi šta je zaista završeno, šta je samo implementirano, šta je primenjeno na DEV, šta je stvarno testirano, šta je ostalo nedovršeno i šta treba dodatno usavršiti.

Nastavi od stvarnog najnovijeg checkpointa, a ne od pretpostavljenog stanja.

2. GitHub, poslednje stanje i kontinuitet izvršavanja

Repozitorijum:

"uskocibusiness-boop/USKOCI-EAN"

Radna grana:

"work/ai12-retired-profile-cleanup-20261207"

Postojeći PR:

"#70"

Poslednji nezavisno potvrđeni checkpoint:

"62992f3287d3d3d9b8a1207f8eb2671155b814a8"

Za njega je nezavisno potvrđen uspešan GitHub Actions workflow "AI-12 isolated candidate qualification".

Pregledaj i sve eventualne naknadne commitove.

Prethodno prijavljeni kompletan lokalni rezultat bio je 2765/2766. Nakon ispravke poslednjeg testa povezani skup je prošao 21/21, a CI je uspešan.

Izvrši ponovo kompletan odgovarajući skup testova kada je to tehnički moguće, kako bi postojala jasna konačna kvalifikacija celog aktuelnog stanja.

Ne menjaj test samo zato što ne prolazi. Razlikuj stvarnu promenu potvrđenog poslovnog pravila od prikrivanja regresije.

PR još ne spajati.

3. Moja odluka o Supabase tokenu i DEV tajnama

Postojeći Supabase token za sada ostaje nepromenjen.

Nastavi da ga koristiš kroz postojeće dozvoljeno i bezbedno okruženje. Nemoj ga samostalno rotirati, menjati, opozivati ili prikazivati njegovu vrednost.

Što se tiče osam prijavljenih nekorišćenih DEV tajni, uključujući OpenAI ključ, nemoj da ti ovo bude prepreka za nastavak razvoja.

Kada dođeš do odgovarajuće celine završnog infrastrukturnog čišćenja, ponovo proveri:

- Stvarno aktivne i deployovane Edge funkcije.
- Njihove zajedničke module i tranzitivne zavisnosti.
- GitHub Actions i druge automatizovane procese.
- Cron poslove.
- Deployment konfiguracije.
- Različite razvojne, testne i izvršne putanje.
- Postojeće rollback procedure.
- Eventualne dinamičke pristupe promenljivama okruženja.

Utvrdi tačno koje tajne zaista nemaju nijednog potrošača i predoči mi konačan nalaz.

Nemoj zaobilaziti zaštitu izvršnog okruženja niti samostalno brisati tajne za koje je potrebna moja posebna potvrda.

Njihovo brisanje i zamena tokena nisu sada uslov za nastavak ostalog rada.

4. Profesionalni način rada i korišćenje stručnih alata

Nastavi da radiš kao koordinisan profesionalni razvojni, arhitektonski, QA, bezbednosni i UX tim.

Sagledaj dostupne stručne alate, agente i skills koji mogu poboljšati kvalitet realizacije, naročito za:

- Expo i React Native.
- Expo Router, native navigaciju i upravljanje životnim ciklusom aplikacije.
- EAS build i deployment.
- Supabase i PostgreSQL optimizaciju.
- SQL planove izvršavanja, indekse, konkurentnost i transakcije.
- TypeScript, racionalizaciju i uklanjanje mrtvog koda.
- Code review i bezbednosne provere.
- UI/UX, frontend design, Impeccable i Figma, ukoliko su dostupni.
- Playwright, Maestro i automatizovano testiranje.
- Context7 i aktuelnu zvaničnu dokumentaciju.
- PostgreSQL laboratoriju, pgbench i relevantne alate za profilisanje.

Nemoj samo formalno navoditi alate. Koristi one koji stvarno doprinose konkretnom poslu.

Nemoj uvoditi nepotrebne biblioteke, paralelne sisteme, nove arhitekture ili redizajn samo zato što neki skill predlaže drugačiji pristup.

Ako utvrdiš opravdanost značajnije promene arhitekture, poslovnog ponašanja, vizuelnog identiteta ili velikog uklanjanja još aktivnih mehanizama, prethodno mi predoči konkretne dokaze, posledice i predlog.

Dok čekaš takvu odluku, nastavi sve ostale nezavisne i već odobrene razvojne celine.

5. Rezultati nezavisne kontrole drugog asistenta

Tokom tvog prethodnog rada izvršena je dodatna nezavisna kontrola stvarnog GitHub koda, aktivnih DEV SQL funkcija, konfiguracije, indeksa, postojećih poslovnih podataka i klasifikacionog sistema.

Ta kontrola je obavljana isključivo read-only na GitHubu i DEV-u, uz zasebne lokalne programske testove.

Nalazi u nastavku predstavljaju dodatne obaveze za proveru, razumevanje i usaglašavanje sa kompletnom ROOT komandom.

Nemoj ih nekritički prihvatiti kao dokazane kvarove.

Za svaki nalaz utvrdi:

- Da li je i dalje prisutan u aktuelnom stanju.
- Da li predstavlja stvarnu grešku, istorijski podatak, neaktivnu putanju, legitimno poslovno pravilo ili prostor za optimizaciju.
- Da li je u međuvremenu otklonjen.
- Koji je stvarni uzrok.
- Kako se odražava na sve povezane tokove.
- Koji je najmanji smisleni zahvat koji trajno rešava uzrok.

Nemoj praviti zasebnu zakrpu za svaki simptom ako svi potiču iz istog neusaglašenog mehanizma.

6. Klasifikaciono stablo i sistem sposobnosti

Nezavisna provera je potvrdila strukturnu ispravnost aktuelnog DEV stabla sa 384 aktivna čvora, bez nepovezanih čvorova i bez duplikata normalizovanih naziva pod istim roditeljem.

Dodatno su izvršene brojne lokalne generativne provere stvarnog V2 modula, uključujući REUSE, nasleđivanje i dinamičke potomke.

To nije dokaz da je semantičko stablo potpuno optimalno niti da svi stvarni Gemini razgovori rade ispravno.

Nastavi njegovo smisleno usavršavanje u skladu sa svim prethodnim odlukama.

Posebno proveri:

- Da li čvor predstavlja sposobnost koja ima stvarno višekratnu upotrebu.
- Da li je nepotrebno napravljena posebna grana za pojedinačan zadatak.
- Da li postoje različito nazvane usluge istog značenja.
- Da li Gemini koristi postojeći odgovarajući identitet umesto stvaranja duplikata.
- Da li pravilno razlikuje nadređenu sposobnost, poduslugu i nepovezanu sposobnost.
- Da li potvrđena šira sposobnost obuhvata i naknadno nastale odgovarajuće potomke.
- Da li se poštuju izričita isključenja i način rada.
- Da li se isti čvor koristi za ON_SITE i REMOTE kada je to ista sposobnost.
- Da li novi čvor nastaje kroz postojeći kanonski proces, uz ispravno Save, binding i readback ponašanje.
- Da li direktno dodavanje usluge, JA MOGU i MENI TREBA zaista koriste isto V2 stablo i istu semantiku.

Ne uvodi proizvoljne granice dubine stabla ili broja sposobnosti koje nisu opravdane stvarnim poslovnim ili tehničkim potrebama.

Nastavi uklanjanje istorijskih jezičkih klasifikatora, zastarelih paralelnih klasifikacija, dupliranih veto mehanizama i drugih prethodnih rešenja koja više nemaju smisla.

Gemini odlučuje o semantičkom značenju, a server kontroliše stvarni identitet, strukturu, vlasništvo, integritet, potvrdu i bezbednost podataka.

7. Oba Gemini razgovora — dubinsko usaglašavanje

U poslednjem razvojnom krugu uveden je dodatni Gemini odgovor nakon određenih serverskih odbijanja u MENI TREBA.

Nastavi od tog stanja, ali nemoj smatrati kompletan problem prirodnosti razgovora završenim.

Proveri kompletan tok oba razgovora:

MENI TREBA i JA MOGU.

Gemini mora razumeti razgovor, a ne samo poslednju poruku ili prazno polje koje trenutno treba popuniti.

Sagledaj šta mu se šalje u kontekstu:

- Potvrđene i nepotvrđene činjenice.
- Postojeći nacrt.
- Prethodne korisničke odluke.
- Prethodno odabrani stvarni identitet klasifikacije.
- Putanja klasifikacije.
- Način realizacije.
- Ranije potvrđena lokacija i pin.
- Predložene, prihvaćene i odbijene promene.
- Stvarni strukturisani rezultat serverske provere.
- Relevantne informacije koje još nedostaju.
- Rezultat geokodiranja kada je potreban.

Gemini treba da vodi prirodan, prijatan i razumljiv razgovor sa korisnikom, a ne hladan niz formularskih pitanja.

Treba da ume smisleno da pita za informacije koje su zaista potrebne za konkretan posao, uz razumevanje prirode posla.

Na primer, za muzičku uslugu može biti smisleno pitati za iskustvo ili konkretan instrument, ako je to relevantno. To ne znači uvođenje obavezne provere iskustva za sve usluge.

Nemoj praviti posebnu tvrdo kodiranu logiku za svaki primer.

Proveri i novi mehanizam dodatnog Gemini poziva:

- Kada se zaista aktivira.
- Da li je neophodan.
- Da li dobija ispravan strukturisani rezultat.
- Da li poštuje prethodno potvrđene činjenice.
- Da li korisniku nepotrebno ponavlja pitanja.
- Koliko dodatno povećava latenciju i potrošnju.
- Šta se događa ako drugi poziv ne uspe.
- Da li ostaci starog serverskog teksta ostaju samo opravdani tehnički fallback ili i dalje potiskuju prirodan razgovor.

Nemoj proglasiti mock test dokazom pravog Gemini ponašanja.

Kada dođe red na živu kvalifikaciju, napravi smislen, ograničen skup reprezentativnih razgovora, uz poštovanje raspoloživog AI budžeta.

8. Lokacije, geokodiranje i promena pina

Posebno nastavi prethodno definisani rad na lokacijama.

Gemini mora moći da razume:

- Grad, naselje, ulicu i broj.
- Naziv objekta.
- Lokaciju izraženu u odnosu na drugi objekat.
- Lokaciju opisanu u odnosu na poznato naselje.
- Rute od A do B.
- Više stanica.
- Područje realizacije zadatka.
- Fizički i udaljeni način realizacije.
- Kombinovane zadatke.

LocationIQ i postojeći geografski mehanizmi treba da daju strukturisane činjenice, a Gemini da ih smisleno koristi.

Kada korisnik pomeri pin, mora se usaglasiti kompletna relevantna lokacija, a ne samo koordinate.

Na primer, ako korisnik prvobitno kaže Grbavica, a pin pomeri na Novo naselje, ne smeju istovremeno ostati neusaglašena stara javna lokacija, privatna adresa, opis zadatka ili pregled.

Sačuvaj jasnu razliku između javne približne lokacije i privatne tačne lokacije.

Nemoj izmišljati adrese ili automatski potvrđivati nejasne rezultate.

Proveri sve povezane tokove: AI razgovor, lokacijski pregled, pin, potvrda, objavljivanje, mapa, kartica zadatka, prijava i Dogovor.

9. Jedinstveni matching i optimizacija REMOTE distribucije

Prethodni rad je doneo veoma značajno ubrzanje opšteg matchinga i ekrana „Za mene“.

Međutim, nezavisna read-only kontrola je utvrdila da aktivna funkcija:

"private.remote_wave_candidates_v1b"

i dalje prolazi kroz radne profile u grupama od 500 i pojedinačno izvršava provere podobnosti, bez novog klasifikacionog predfiltera.

Pregledaj ovaj nalaz i postojeće funkcije:

- "private.need_service_path_categories_v1"
- "private.candidate_profile_ids"
- "private.candidate_profile_ids_v1b"
- "private.remote_wave_candidates_v1b"
- "private.dispatch_cheap_candidate_admitted"
- "private.worker_need_match_v1"
- "private.worker_need_fit_v1"
- "private.taxonomy_scope_fit_v2"
- "public.rpc_discovery_v1"

Utvrdi kako postojeći klasifikacioni predfilter može smisleno da se koristi kroz sve relevantne putanje, bez stvaranja paralelnog matchera.

Već postoji indeks aktivnih potvrđenih sposobnosti prema kategoriji, načinu rada i korisniku.

Predfilter mora biti samo optimizacija.

Ne sme menjati konačnu semantiku matchinga, gubiti legitimne izvršioce ili uvoditi nova poslovna ograničenja.

Proveri jednakost rezultata pre i posle kroz:

- Direktne i nasleđene sposobnosti.
- Naknadno dodate potomke.
- Različite dubine stabla.
- Retke i masovne usluge.
- ON_SITE, REMOTE i kombinovane zadatke.
- Sačuvana područja rada.
- Vremenske konflikte.
- Blokiranje.
- Aktivne i neaktivne profile.
- Prethodne prijave.
- Prethodno poslate prilike.
- Izričita isključenja.
- Redosled i ravnopravnost primalaca.

Izmeri stvarne performanse na postojećoj izolovanoj laboratoriji.

Ne uvodi nove tabele ili indekse ako postojeći mogu kvalitetno rešiti problem.

10. Distribucija zadataka, talasi i obaveštenja

Nezavisna kontrola aktivne DEV konfiguracije utvrdila je:

- Režim ALL.
- Maksimalno 10.000 primalaca po verziji zadatka.
- Prvi REMOTE talas od 300 primalaca.
- Naredni REMOTE talasi od 1.000 primalaca.
- Razmak od 30 minuta.
- Prag od 500 aktivnih prijava uz dovoljnu pokrivenost mesta.
- Ograničenje broja obaveštenja po transakciji.
- Automatsku obradu svakog minuta.
- Ponavljanje neuspelih pronalazaka kandidata sa povećavanjem vremena čekanja do šest sati.

Ponovo sagledaj kompletan smisao ovog sistema.

Razdvoji:

1. Vidljivost zadatka na mapi i opštoj listi.
2. Personalizovanu vidljivost u „Za mene“.
3. Generisanje prilike.
4. Obaveštenje unutar aplikacije.
5. Push transport.
6. Stvarni prijem na fizičkom telefonu.

Nemoj ta tri osnovna korisnička načina pronalaženja zadatka nepotrebno vezivati jedan za drugi.

Ispitaj da li ima smisla da zadatak za jednog čoveka može generisati obaveštenja za 10.000 ljudi, dok se udaljeni zadatak sa malim brojem potrebnih mesta ne zaustavlja pre 500 aktivnih prijava.

Sagledaj mogućnost smislenijeg povezivanja obima distribucije sa brojem potrebnih mesta, stvarnim interesovanjem, pokrivenošću i potrebom naručioca.

Nemoj samostalno menjati postojeće brojeve talasa, poslovne plafone ili režim distribucije pre nego što mi predočiš obrazložen predlog.

Posebno proveri da li lokalni izvršioci kod kombinovanih zadataka nepotrebno čekaju REMOTE talase.

Proveri i raniju odluku da novi korisnici ne dobijaju automatski push za zadatke objavljene pre njihovog prvog aktiviranja radnog profila.

Sagledaj koliko je opravdano ponovno stavljanje do 200 zadataka u red pri promeni radnog profila.

Ispitaj mogućnost smanjivanja nepotrebnih praznih pokušaja distribucije bez gubitka legitimnih novih kandidata.

Pregledaj stari LADDER režim i sve njegove zavisnosti. Ako je dokazano prevaziđen, predoči mogućnost njegovog potpunog uklanjanja.

11. Geografski matching i stare geografske ograde

Nezavisna kontrola je utvrdila postojanje geografskog predfiltera od 300 km, dok pojedini stariji mehanizmi efektivnog radijusa podržavaju do 1.000 km.

Aktuelni model sačuvanih područja rada ima drugačiju strukturu.

Utvrdi da li ova razlika predstavlja stvarni problem ili samo ostatak istorijske kompatibilnosti.

Proveri da li legitimni izvršilac sa potvrđenim područjem rada može biti izostavljen zbog stare profilne tačke ili zastarelog radijusa.

Posebno proveri COUNTRY, REGION, CITY i RADIUS, kao i zadatke koji predstavljaju rute ili područja.

Nemoj dozvoliti da optimizacija geografske pretrage menja stvarna vlasnička pravila područja rada.

12. Ručna prijava i nezavisnost od automatskog matchinga

Nezavisnom kontrolom utvrđeno je da više funkcija za prijavljivanje i izbor i dalje zahteva najmanje jednu veštinu u radnom profilu.

Ponovo sagledaj kompletnu prethodno potvrđenu poslovnu odluku.

Ručna prijava mora ostati nezavisna od posedovanja odgovarajuće potvrđene usluge za konkretan zadatak.

Razlikuj potrebu za aktivnim i legitimnim radnim profilom od eventualnog nepotrebnog uslova da korisnik mora imati prethodno dodatu neku drugu sposobnost.

Proveri podnošenje, povlačenje, zastarelu prijavu, obnavljanje dozvoljene prijave, izbor kandidata i nastanak Dogovora.

Proveri „Dodaj u profil“ nakon prijave.

Nemoj automatski prenositi nacrte između AI razgovora, pokretati neželjene Gemini pozive ili automatski dodavati usluge bez potvrde korisnika.

Ako utvrdiš nedoumicu u vezi sa potpuno praznim radnim profilom, predoči mi tačan postojeći tok i posledice različitih rešenja pre promene poslovnog pravila.

13. Životni ciklus zadatka, istek, zatvaranje i ponovno otvaranje

Rok za prijave je uklonjen. Očuvaj tu odluku.

Kraj potrage određuje isključivo stvarno vremensko značenje zadatka.

Ne uvodi ga ponovo kroz drugi naziv ili skriveni alternativni mehanizam.

Potrebno je dodatno usaglasiti sve čitaoce i pisce.

Nezavisna kontrola je identifikovala mogućnost da opšta mapa ili lista kratkotrajno prikazuju zadatak čiji je termin istekao, dok automatski proces još nije promenio njegov status.

Pregledaj da li postojeće:

"private.need_search_time_admitted_v1"

pravilo treba doslednije koristiti kroz relevantne putanje.

Proveri:

- Opštu listu.
- Mapu.
- „Za mene“.
- Direktno otvaranje zadatka.
- Link iz obaveštenja.
- Prijavu.
- Izbor kandidata.
- Dispatch.
- Zatvaranje preostalih mesta.
- Ponovno otvaranje potrage.
- Otkazivanje Dogovora neposredno pre i posle isteka.

Fleksibilan zadatak bez krajnjeg termina ne ističe proizvoljno.

Postojeći Dogovori ostaju važeći kada potraga za preostalim izvršiocima istekne.

Ne obnavljaj automatski istekli zadatak.

Ponovno objavljivanje istog posla predstavlja novu objavu.

14. Više izvršilaca, Dogovori i otkazivanje

Sagledaj kompletan životni ciklus jednog zadatka sa jednim ili više izvršilaca.

Jedan zadatak nije pet različitih zadataka zato što je izabrano pet ljudi.

Svaki pojedinačni Dogovor predstavlja zasebnu saradnju unutar istog zadatka.

Proveri:

- Istovremeno pristizanje prijava.
- Izbor jednog ili više izvršilaca.
- Broj pokrivenih mesta.
- Prijavu osobe koja dolazi sa dodatnim ljudima.
- Odbijanje prekoračenja kapaciteta.
- Potpuno i delimično popunjavanje.
- Otkazivanje jednog od više Dogovora.
- Otkazivanje poslednjeg Dogovora.
- Otkazivanje nakon isteka termina.
- Otkazivanje nakon ručnog zatvaranja potrage.
- Završavanje preostalih saradnji.
- Sporazumni prekid.
- Odbijanje sporazumnog prekida.
- Oslobađanje kalendara.
- Pristup tačnoj adresi.
- Grupnu komunikaciju.
- Prikaz razloga i autora otkazivanja.
- Istoriju bez nepotrebnog dupliranja kartica.

Nezavisna kontrola je identifikovala dva granična slučaja koja treba reprodukovati:

Prvi: otkazivanje Dogovora nakon isteka termina, ali pre nego što automatski proces zatvori preostalu potragu.

Drugi: otkazivanje poslednjeg Dogovora kada je potraga već zatvorena, posebno kod fleksibilnog zadatka bez krajnjeg termina.

Utvrdi da li sistem u tim slučajevima ostavlja neusaglašeno stanje zadatka.

Nemoj automatski proglasiti otkazanu saradnju uspešno završenim poslom.

Koristi postojeći kanonski životni ciklus i jasno razlikuj završavanje, otkazivanje, istek i zatvaranje potrage.

15. Konkurentni izbor poslednjeg mesta

Potvrđujem vrednost dosadašnjeg laboratorijskog rezultata 10/10 za konkurentni izbor poslednjeg slobodnog mesta.

Nezavisnom kontrolom stvarne skripte:

"scripts/lab/scenarios/last_slot_race.sh"

utvrđeno je da je tokom scenarija privremeno isključen okidač automatske dodele tačne lokacije, zato što sintetički zadaci nemaju potrebne lokacijske podatke.

To nije razlog da se odbaci prethodni dokaz kontrole kapaciteta.

Međutim, proširi ga na kompletan poslovni scenario sa validnim fizičkim zadatkom i svim normalno aktivnim poslovnim okidačima.

Kvalifikuj odvojeno:

- ON_SITE.
- REMOTE.
- Kombinovani zadatak.
- Istovremeni izbor poslednjeg mesta.
- Istovremeni izbor i povlačenje prijave.
- Istovremeni izbor i zatvaranje potrage.
- Istovremeni izbor i istek termina.
- Ponovljen isti zahtev zbog mrežnog prekida.
- Konkurentne izmene i otkazivanja.

Proveri ne samo broj Dogovora, već i konkretne ishode oba zahteva, stanje prijava, broj mesta, pristup adresi, kalendar, notifikacije i sve povezane podatke.

16. Tačna lokacija potvrđenog Dogovora

Ovo je jedan od važnijih nalaza nezavisne kontrole.

U posmatranom DEV stanju postojala su tri aktivna fizička Dogovora bez privatnih lokacijskih podataka i bez evidentiranih dozvola za pristup tačnoj adresi.

Aktivni REMOTE Dogovor takođe nije imao dozvolu, što je očekivano.

Potrebno je utvrditi da li fizički Dogovori bez adrese predstavljaju samo istorijske testne podatke ili postoji stvarni problem u aktuelnom poslovnom toku.

Izvrši kompletnu kvalifikaciju od nastanka zadatka:

Gemini → lokacija → pin → potvrda → pregled → objava → prijava → izbor → Dogovor → pristup tačnoj lokaciji.

Pre potvrđenog fizičkog Dogovora ne sme se otkrivati tačna privatna adresa.

Kod potvrđenog ON_SITE Dogovora odgovarajući izvršilac mora dobiti pristup potrebnoj tačnoj lokaciji.

Kod REMOTE Dogovora ne sme dobiti privatnu adresu, čak ni ako zadatak ima fizičku alternativu.

Otkazivanje, blokiranje i druga stanja koja ukidaju dozvolu moraju se pravilno odraziti na pristup.

Ne popravljaj problem gašenjem sigurnosnih okidača.

17. Privatne i grupne poruke, fotografije i glas

Nezavisna kontrola je utvrdila da postoje privatne tekstualne poruke i grupni razgovor, ali da u posmatranim DEV podacima nije bilo nijedne uspešno poslate fotografije ili glasovne poruke unutar Dogovora.

Evidentirano je sedam neuspešnih i jedan otkazan pokušaj glasovnog uploada.

To zahteva konkretno ispitivanje, a ne samo potvrdu da postoje SQL funkcije i UI.

Proveri kompletan tok:

- Snimanje glasovne poruke.
- Zaustavljanje snimanja.
- Privremeno lokalno čuvanje.
- M4A/audio validaciju.
- Upload.
- Serversku obradu.
- Potvrdu slanja.
- Prikaz kod pošiljaoca.
- Prijem kod druge strane.
- Reprodukciju.
- Ponovni pokušaj nakon mrežnog prekida.
- Otkazivanje snimanja i uploada.
- Promenu ekrana.
- Odjavu.
- Promenu naloga.
- Uklanjanje nepotrebnih privremenih fajlova.

Za fotografije proveri izbor, kameru, obradu, kompresiju, upload, prikaz i kontrolu pristupa.

Posebno pregledaj prethodno zabeležene probleme sa M4A strukturama i proveri da li su i dalje prisutni.

Očuvaj jednu smislenu arhitekturu poruka.

Nemoj stvarati nezavisne razgovore za svaki tip sadržaja.

Proveri grupne razgovore, članstvo, vidljivost istorije, dolazak novog izvršioca, izlazak otkazanog izvršioca i blokiranje pojedinih učesnika.

Utvrdi da li je trenutna tekstualna grupna komunikacija kompletna u odnosu na ranije potvrđeni obim proizvoda i predoči eventualni nedostatak.

18. Blokiranje korisnika, privatnost i obaveštenja

Nezavisna kontrola je potvrdila postojanje zaštite pri opštoj pretrazi, pristupu privatnim podacima, pojedinim komunikacionim tokovima i otvaranju zadatka iz obaveštenja.

Međutim, blokiranje nije neposredno vidljivo u glavnom matcheru i pojedinim putanjama generisanja prilika.

Utvrdi da li postoji potpuna zaštita kroz ceo sistem ili se blokirani korisnik nepotrebno obrađuje, dobija priliku ili obaveštenje koje kasnije ne može otvoriti.

Proveri blokiranje pre i posle objave zadatka, pre i posle prijave, nakon nastanka Dogovora, u privatnom razgovoru, grupnom razgovoru, push redu i tokom slanja.

Proveri i ponovno odblokiranje.

Nemoj ponovo aktivirati stare privatne dozvole samo zbog odblokiranja.

Ispitaj da li se neposredno pre stvarnog push slanja proverava aktuelna dostupnost zadatka, njegova revizija, status, zatvorena potraga, istek, blokiranje i stvarna relevantnost primaoca.

Proveri da korisnik ne dobija obaveštenje za zadatak koji je već video, na koji se prijavio ili koji više nije dostupan.

Očuvaj prethodne odluke o korisničkim dozvolama, privatnosti i bezbednosti.

19. Završavanje Dogovora, ocene i javni profil

Nezavisna kontrola je potvrdila postojanje slepog ocenjivanja i roka od 336 sati od autoritativnog završetka Dogovora.

Očuvaj ovaj sistem.

Proveri kompletan tok završavanja, potvrde naručioca, automatskog završavanja kada je predviđeno, prijave problema, eventualnih otvorenih izmena i pripadajućih obaveštenja.

Proveri ocenjivanje sa jedne i obe strane, objavljivanje po isteku roka, zabranu duplog ocenjivanja, komentare i prikaz zajedničke reputacije.

Javni profil treba da prikazuje relevantan opis, ocenu, broj ocena, komentare i broj realizovanih poslova u skladu sa prethodnim odlukama.

Nemoj javno prikazivati kompletnu privatnu istoriju zadataka i Dogovora.

20. Laboratorija i nastavak testiranja pod velikim opterećenjem

Iskoristi postojeću PostgreSQL laboratoriju koju si već obnovio i kvalifikovao.

Nemoj praviti novu paralelnu laboratoriju bez potrebe.

Dosadašnji rezultati na 50.000 sintetičkih korisnika predstavljaju značajan napredak.

Nastavi sa realističnijim i raznovrsnijim scenarijima.

Posebno kvalifikuj:

- REMOTE distribuciju.
- Retke i masovne sposobnosti.
- Veliki broj izvršilaca u istom gradu.
- Veliki broj zadataka iste kategorije.
- Široke sposobnosti koje obuhvataju mnogo potomaka.
- Istovremene objave.
- Konkurentne prijave.
- Izbor kandidata.
- Grupne i privatne poruke.
- Obaveštenja.
- Rast istorijskih podataka.
- Zatvaranje i izvoz naloga.
- Redove čekanja.
- Cron.
- Zaključavanja i potencijalne deadlock situacije.

Nemoj zaključivati da sistem podržava 50.000 istovremenih korisnika samo zato što baza sadrži 50.000 sintetičkih naloga.

Razlikuj registrovane korisnike, aktivne izvršioce, istovremene korisnike, istovremene SQL zahteve i ukupan broj obrađenih zahteva u sekundi.

Meri p50, p95 i p99, CPU, RAM, disk, trajanje transakcija, greške, zaključavanja i rast redova.

Kada resursi dozvoljavaju, proširi testove na 100.000, 300.000 i više sintetičkih korisnika.

Nemoj koristiti stvarne korisničke podatke niti masovne plaćene pozive Gemini, LocationIQ ili push servisima.

21. Red čekanja i stvarno pražnjenje opterećenja

Prethodni laboratorijski rezultat navodi obradu 200 zadataka za 21,5 sekundi, 1.000 obaveštenja u jednoj transakciji i teorijsku procenu pražnjenja reda od 5.000 zadataka.

Nemoj teorijsku procenu predstavljati kao izvršen test.

Proveri stvarno ponašanje celog reda kroz više uzastopnih ciklusa.

Utvrdi:

- Koliko zadataka stvarno napreduje.
- Koliko čeka zbog transakcionog plafona.
- Koliko se vraća na ponovnu obradu.
- Koliko ostaje bez kandidata.
- Koliko obaveštenja nastaje.
- Da li se neki zadaci neopravdano dugo odlažu.
- Da li postoji ravnopravnost između zadataka.
- Da li red stabilno opada.
- Da li postoji gubitak, dupliranje ili nepotrebna obrada.

Proveri razliku između malog broja zadataka sa ogromnim brojem primalaca i velikog broja zadataka sa malim brojem primalaca.

Optimizuj samo dokazana uska grla, bez slabljenja ispravnosti poslovnog ponašanja.

22. Integralna racionalizacija i čišćenje

Nastavi prethodno započeto čišćenje aplikacije i baze, ali ne samo na nivou neiskorišćenih exporta i fajlova.

Sagledaj kompletne istorijske mehanizme i njihove međusobne zavisnosti.

Posebno ostatke:

- HITNO/NEHITNO.
- „Mogu odmah“.
- Stalne dostupnosti.
- Opreme i vozila.
- Stalnog kapaciteta tima.
- Starih načina klasifikacije.
- Starih AI činjenica.
- Starih urednika profila.
- Ranijih matching pravila.
- Zastarelih zastavica.
- Starih SQL funkcija i indeksa.
- Nepotrebnih kompatibilnih adaptera.
- Dupliranih provera.
- Nepotrebnih serverskih ograničenja.

Nemoj ponovo aktivirati ono što je prethodno namerno uklonjeno.

Nemoj uklanjati stvarne mehanizme privatnosti, integriteta, autorizacije, korisničke potvrde, transakcione ispravnosti i zaštite od konkurentnih upisa.

Za veće uklanjanje prethodno utvrdi stvarne potrošače, zavisnosti, posledice, mogućnost bezbednog rollbacka i uticaj na postojeću aplikaciju.

Proveri posebno 13 ranije evidentiranih nalaza statičke PL/pgSQL analize. Nemoj ih ignorisati samo zato što su postojali i pre poslednje izmene.

Stari kompatibilni null parametri i polja roka za prijave mogu se konačno ukloniti kada postojeći instalirani APK više ne zavisi od njih, u skladu sa pravilnim redosledom izdavanja.

23. UI/UX — kompletna aplikacija, a ne samo pojedinačni ekrani

Sagledaj konačan izgled i ponašanje cele USKOČI aplikacije.

Obuhvati:

- Uvodnu animaciju i pokretanje.
- Registraciju i prijavljivanje.
- Početnu.
- Zadatke.
- Mapu i listu.
- Filtere.
- Grupisanje pinova.
- MENI TREBA.
- JA MOGU.
- Radni i javni profil.
- Završne AI preglede.
- Objavu i izmenu zadatka.
- Prijave i izbor.
- Dogovore.
- Popunjenost.
- Izmene i otkazivanja.
- Poruke.
- Fotografije i glas.
- Ocene.
- Obaveštenja.
- Podešavanja.
- Dozvole uređaja.
- Odjavu i brisanje naloga.

Proveri međusobnu usaglašenost navigacije, kartica, boja, tipografije, ikonografije, animacija, statuse, prazna stanja, učitavanje, greške, povratak sa ekrana i osvežavanje nakon korisničke radnje.

Očuvaj potvrđeni USKOČI identitet, novi logotip, R46 animaciju, postojeću osnovnu navigaciju i srpski jezik sa oslovljavanjem korisnika na Vi.

Nemoj bez opravdanja praviti novu aplikaciju unutar postojeće aplikacije.

Za veće vizuelne i navigacione promene prvo mi predoči predlog.

24. Optimizacija ukupne brzine i potrošnje resursa

Ne ograničavaj optimizaciju samo na SQL.

Sagledaj kompletan lanac od korisničkog dodira do prikazanog rezultata.

Proveri nepotrebna ponovljena čitanja, duplo učitavanje ekrana, osvežavanje istih podataka, višestruke RPC pozive, renderovanje, memoriju, fotografije, mapu, poruke, keširanje i ponašanje pri slaboj mreži.

Kod AI razgovora meri vreme do prvog odgovora, ukupno vreme, pripremu konteksta, provider vreme, serversku obradu i upis.

Ne skraćuj smislen AI kontekst samo radi smanjenja broja tokena.

Uklanjaj ponavljanja i dokazano nepotrebne informacije, uz očuvanje kvaliteta razumevanja i prirodnosti razgovora.

Nemoj optimizovati naslepo.

25. DEV, PROD i buduća priprema izdanja

DEV projekat:

"leqcwgzvjsxugfgzdmth"

PROD projekat:

"fvyqqudqvizjrxaflhex"

PROD za sada ne menjati.

Nastavi prethodno odobreni kontrolisani razvojni i DEV kvalifikacioni postupak.

Ne koristi stvarne korisničke podatke za masovne testove.

Ne primenjuj nedokazane migracije.

Svaku relevantnu promenu uskladi kroz izvorni kod, migracije, testove, postojeće deployment procedure i stvarno deployovano stanje.

Ne pretpostavljaj da je nešto aktivno na DEV-u samo zato što je commitovano.

Ne pretpostavljaj da je mobilna promena dostupna u postojećem APK-u.

Kada se završe odgovarajuće razvojne celine, pripremi novi kvalifikacioni APK, a nakon integralnih provera finalni APK/AAB i pripremu iOS izdanja.

Zadrži prethodno potvrđene odluke o besplatnom prvom izdanju i funkcionalnom obimu proizvoda.

26. Evidencija, dokazi i stvarni status

Nastavi vođenje jednog centralnog plana:

"docs/plan/CODEX_PLAN_RADA.md"

Nemoj stvarati novi paralelni backlog.

Usaglasi postojeću WI dokumentaciju, prethodne dokaze i stvarno aktuelno stanje.

Jasno razlikuj:

- SOURCE.
- LOCAL_TESTED.
- CI_PASS.
- LAB_PASS.
- DEV_APPLIED.
- DEV_READBACK.
- LIVE_GEMINI_PASS.
- LIVE_BUSINESS_FLOW_PASS.
- DEVICE_PASS.

Za testove navodi šta je stvarno izvršeno, u kom okruženju, sa kojim podacima, pod kojim uslovima i sa kojim eventualnim ograničenjima.

Ako je poslovni okidač isključen u laboratorijskom testu, to mora biti jasno evidentirano.

Ako je korišćen mock, nemoj ga predstavljati kao stvarni spoljni servis.

Ako je rezultat teorijska procena, nemoj ga predstavljati kao merenje.

Ako je raniji nalaz otklonjen, poveži ga sa stvarnim dokazom, bez nepotrebnog ponovnog rada.

27. Neposredni nalog za nastavak

Nemoj se ograničiti samo na poslednji izveštaj, osam tajni, token, nekoliko nezavisnih nalaza ili pojedinačne funkcije navedene u ovoj dopuni.

Ova dopuna je dodatak kompletnom prethodnom nalogu.

Sagledaj sve prethodne vlasničke odluke, sve funkcionalne celine, sve WI obaveze, sve stvarno izvedene radove i njihove međusobne veze.

Utvrdi šta je ostalo i nastavi stvarnu realizaciju.

Radi u najvećim smislenim, dubinskim i međusobno povezanim razvojnim celinama koje raspoloživo okruženje omogućava.

Nemoj dobrovoljno završavati nakon jedne popravke, jednog testa, jednog commita ili jednog uspešnog CI rezultata ako postoje druge nezavisne obaveze koje možeš nastaviti.

Ako naiđeš na blokadu, utvrdi njen uzrok, reši je ako je to bezbedno i dozvoljeno, ili evidentiraj konkretno ograničenje i nastavi druge nezavisne poslove.

Nemoj me nepotrebno zaustavljati pitanjima na koja već postoji odgovor u ROOT komandi, dopunama, centralnom planu ili prethodnim vlasničkim odlukama.

Krajnji cilj nije povećavanje broja testova, commitova ili dokumenata.

Krajnji cilj je potpuno smislen, funkcionalan, prirodan, brz, racionalizovan, stabilan, bezbedan, vizuelno usaglašen i profesionalno završen USKOČI proizvod, spreman za stvarne korisnike.

Odmah nastavi izvršavanje kompletne ROOT MASTER komande sa svih devet dopuna.
