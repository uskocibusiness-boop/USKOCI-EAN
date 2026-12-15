# AGENTS.md — USKOČI

**Važeće stanje rada (vlasnik, 16.12.2026; zamenjuje sve ranije datirane pasuse o granama, push-u i okruženjima):**
- Radna grana je `work/codex-integral-resume-20261212`. U jednom trenutku na njoj radi samo jedan agent (Claude ili Codex); drugi preuzima tek posle push-a i upisa u `docs/plan/CODEX_PLAN_RADA.md`. Bez force push-a i bez spajanja u druge grane bez vlasnikove reči.
- Push na radnu granu je dozvoljen posle svake proverene celine (`npx tsc --noEmit`, `node ./scripts/lint-ci.cjs`, `npm test`).
- LAB `fvyqqudqvizjrxaflhex` je jedino okruženje za serverske izmene (SQL, Edge, Cron), uz proveru tačnog ID-a, preflight, rollback i proveru posle primene. To nije budući PROD.
- DEV `leqcwgzvjsxugfgzdmth` je samo za čitanje (SELECT). Svi postojeći nalozi i zapisi na DEV-u i LAB-u su vlasnikovi testni podaci; ne održavati kompatibilnost radi njihovih zastarelih identiteta.
- Budući PROD je nov, zaseban projekat; ne pravi se i ne menja bez posebnog vlasničkog naloga. Nema javnog izdanja ni neodobrenih plaćenih poziva.
- Svaka serverska izmena ima izvor u repozitorijumu. Nove arhive dokaza (CI kopije, SQL snimci) ne ulaze u radnu granu.

Operativna pravila za postojeći proizvod `uskocibusiness-boop/USKOCI-EAN`. Ovo nije novi izvršni plan ili UX master.

## 1. Svrha i autoritet

Dovršavaj postojeći USKOČI kroz velike povezane izvršne celine, sa stvarnim integralnim kodiranjem, čišćenjem i kvalifikacijom. Čuvaj korisnikov rad, podatke i važeće poslovne funkcije, ne nepotrebne stare implementacije. Jedini važeći vlasnički nalog je operativni deo `docs/plan/ROOT_MASTER_KOMANDA.md` od 10.12.2026; istorijski dodatak služi sledljivosti. Najnovija odluka vlasnika ima prednost.

- Poslednja izričita odluka vlasnika određuje šta proizvod treba da radi i kako treba da izgleda.
- GitHub, lokalne izmene i aktivni DEV opisuju različita stanja. Nijedno nije automatski ispravnije: utvrdi poreklo i efekat razlike. Testovi i ugovori dokazuju samo svoj obim; postojeći kvar nije proizvodno pravilo.
- `docs/plan/CODEX_PLAN_RADA.md` je jedini tehnički izvršni plan i evidencija dokaza. Ne pravi paralelni master ili opšti backlog.
- Povučeni `docs/product/USKOCI_PRODUCT_UX_MASTER.md` ne čitaj, ne rekonstruši, ne citiraj i ne vraćaj iz istorije, drugih grana ili lokalnih kopija. Istorijske reference ga ne vraćaju u upotrebu.
- Opšte veštine za dizajn, Expo ili bazu su pomoć za implementaciju. Ne mogu promeniti odluke vlasnika niti same odobriti nove biblioteke, arhitekturu ili deploy.

**Skillovi i alati (15.12.2026):** jedna kopija skillova je u `.agents/skills/` (Codex), a `.claude/skills/` sadrži iste preko veza (Claude Code); izvori, commit-i i licence su u `.agents/skills/SOURCES.md`. Ulaz je skill `uskoci-engineering`. Statička provera: `node scripts/audit-static.cjs [knip|jscpd|madge]`; nalaz je kandidat, ne dokaz za brisanje.

## 2. Početak i nastavak rada

Potvrdi repozitorijum, stvarnu radnu granu, HEAD, nekomitovane izmene i noviji remote rad. Sačuvaj tuđe promene; bez hard reset-a i force push-a.

**Ulaz za Codex i svakog narednog agenta:** na početku rada pročitaj važeći operativni deo `docs/plan/ROOT_MASTER_KOMANDA.md`, odeljak „AKTUELNI IZVRŠNI PRESEK“ na početku `docs/plan/CODEX_PLAN_RADA.md` i `CLAUDE.md` radi postojećih projektnih pravila. Pri prvom preuzimanju pročitaj i doslovni istorijski ROOT sa svim dopunama, kompletan centralni plan i relevantne WI/AI/R06/R10 ugovore; razlikuj istoriju od trenutno važećeg naloga. Zatim odmah izvršavaj povezane zahvate kroz stvarni kod, bez novog plana i čekanja dodatne komande za već odobreni rad. U narednim sesijama čitaj aktuelni presek i relevantne izmenjene ugovore i dokaze; ne ponavljaj već završenu analizu kada se ulazi nisu promenili. `AGENTS.md` je zajednički ulaz; nije potreban poseban CODEX.md niti drugi tehnički plan.

Aktuelni SHA, CI run, broj migracija i Edge verzije pripadaju datiranom checkpointu, ne trajnim pravilima ovog fajla. Ako su relevantni ulazi isti, koristi prethodni dokaz za isti obim umesto ponavljanja provere. Razlikuj istorijski nalaz od sadašnjeg kvara. U početnom statusu navedi šta je dostupno: lokalni kod, GitHub, DEV, Auth i Android.

## 3. Proizvodne odluke koje treba sačuvati

- Procenjuj postojeću Početnu i njene karusele prema korisničkoj svrsi i poslednjoj odluci vlasnika od 10.11.2026. Dobre funkcije sačuvaj; jasno pokvareno ili zbunjujuće iskustvo popravi u odobrenom obimu. Veće promene rasporeda ili navigacije pripremi kao pregledan pre/posle predlog, bez samovoljnog redizajna.
- Četiri taba su Početna, Zadaci, Dogovori i Poruke. Profil se otvara preko avatara.
- Primarne akcije su tačno „Objavi zadatak“ i „Uskoči i zaradi“. Jedini zvanični slogan je „USKOČI — Vaš partner za svaki zadatak.“ Ne menjaj ove formulacije u druge gramatičke oblike i ne vraćaj istorijske slogane. U ostalom razgovoru i podršci zadrži Vi/Vam/Vas.
- Jedan nalog ima jednu zajedničku reputaciju. Predlog AI-ja nije potvrđena objava ili aktivacija.
- Sačuvaj cenu, valutu, jedinicu obračuna i satnicu po osobi. Ne pretvaraj jednu vrstu cene u drugu bez korisničke potvrde.
- Pre Dogovora javna lokacija je približna; precizna lokacija dostupna je samo učesnicima kada je dozvoljeno. REMOTE ne zahteva izmišljenu adresu; prevoz A→B čuva obe tačke.
- Prvo izdanje je za Srbiju i besplatno korisnicima, bez monetizacije platforme. Tehnička provera nije pravno odobrenje.

## 4. Obim odobrenja i samostalnost

Važi odobrenje koje je vlasnik već dao za konkretan posao; ne traži ga ponovo za istu radnju. Tehničke ispravke koje ostvaruju odobreno ponašanje, bez nove proizvodne odluke, izvršavaj samostalno.

Aktuelni nalog od 10.11.2026. odobrava manje popravke jasno lošeg UX-a, modernizaciju postojećih tokova i usklađivanje teksta sa potvrđenim identitetom. Takve zahvate izvršavaj samostalno. Veću promenu navigacije ili identiteta koja nije odobrena pripremi kao konkretan pre/posle predlog. Ne vraćaj stare ideje samo zato što su bile dokumentovane; ne ruši potvrđene funkcionalnosti.

Produkcija, objavljivanje u prodavnicama, plaćeni pozivi, promene budžeta, tajni i rizične migracije traže odgovarajuće konkretno odobrenje. Instalacija skilla ne predstavlja takvo odobrenje.

## 5. Način implementacije

Uzmi povezanu funkcionalnu celinu iz aktuelnog plana. Prati ceo izvršni tok, otkloni stvarne uzroke, trajno povuci neopravdane stare mehanizme i sve njihove pozivaoce, usaglasi sve slojeve, pa kvalifikuj objedinjeni rezultat. Ne pravi nove preventivne poslovne ili semantičke kontrole bez dokazane potrebe i izričitog vlasničkog odobrenja. Ne zadržavaj stari i novi izvršni put bez konkretne legitimne potrebe za prelaznom kompatibilnošću. Ako je jedna oblast blokirana pristupom ili infrastrukturom, nastavi nezavisan odobren posao.

- Koristi postojeće komponente, tokene, servise i ugovore. Refaktoriši kada postoji konkretan kvar, dupliranje ili izmereno usko grlo; veličina fajla sama nije razlog.
- AI treba da koristi poznate činjenice, prihvati korisnikovu ispravku i postavi jedno stvarno potrebno pitanje kada podatak nedostaje. Nerazumljiv unos treba razjasniti. Korisnik ne administrira stablo usluga niti bira tehničke identifikatore.
- Korisnik ne potvrđuje tehničku kategoriju ili svaki čvor stabla. AI predlaže semantičko povezivanje, a server ga automatski validira i sprovodi prema ugovoru, bez zahteva da korisnik pogodi kanonski naziv. Stvarno nejasan smisao zahteva pitanje; konačna objava ili aktivacija zahteva korisničku potvrdu.
- Sam sadržaj V2 kataloga je predmet integralnog čišćenja. Pregledaj sve aktivne čvorove i njihove odnose; objedini samo stvarne semantičke duplikate, ukloni neopravdanu fragmentaciju konkretnih zadataka i predmeta, očuvaj legitimne specijalizacije i reference. Šira potvrđena sposobnost obuhvata odgovarajuće sadašnje i buduće potomke, a uža se ne proširuje na sestrinske sposobnosti. V2 ostaje jedno stablo; ne uvodi V3 niti drugi matching. Početne i konačne brojke i uticaj na reference evidentiraj u jedinom centralnom planu, uz stvarni dokaz.
- Čuvaj vlasništvo, korisničku potvrdu, reviziju, idempotentnost i autorizaciju. Grešku ne rešavaj uklanjanjem te zaštite.
- Čuvaj unos pri grešci i prekidu mreže. Neposredan prikaz poruke nije potvrda serverskog upisa; potvrdi upis autoritativnim odgovorom ili readback-om prema ugovoru.
- Za pogođeni ekran proveri sadržaj, učitavanje, prazan rezultat, grešku, tastaturu i povratak kada su relevantni. Tekst treba da bude kratak, profesionalan i dosledan Vi/Vam/Vas.
- Pomoćne agente koristi za nezavisne zadatke kada ubrzavaju posao. Dodeli jasne granice fajlova; izbegni istovremeno uređivanje istog koda.

## 6. Provera i prenos

Tokom povezanog kodiranja izvrši kratku ciljanu proveru kada zaista pomaže ispravnosti ili nastavku rada, ne rutinski posle svake sitne izmene. Za zaokruženu celinu proveri kompletne promenjene tokove i odgovarajuće tipove, SQL, poslovne i bezbednosne ugovore. Puni propisani CI pokreći na milestone-u i pre odgovarajuće promocije; ne posle svake male izmene.

Koristi stvarne komande iz aktuelnog `package.json`, workflow-a i operativnog paketa. Ne prilagođavaj test da prihvati kvar i ne uklanjaj neophodne negativne provere integriteta i bezbednosti. Test koji zahteva izričito povučenu ili nepotrebnu logiku ukloni ili usaglasi sa poslednjim vlasničkim ugovorom. Ne označavaj nepokrenut test kao uspešan.

DEV prenosi samo kroz odgovarajući provereni paket sa preflight-om, kompatibilnošću, rollback-om i postflight-om, u okviru odobrenog obima. Sirov kandidat nije deploy paket. Razliku source/DEV označi kao P0 samo kada ugrožava bezbednost, podatke ili ispravnost poslovnog toka; obično još nepreneto odobreno source unapređenje nije samo po sebi kritičan kvar. Ne slabi R01/R10 proveru da bi rezultat bio zelen; razlikuj relevantnu blokadu promocije od nezavisnog source rada.

## 7. Dokazi i izveštaj

Razdvoji SOURCE, lokalni test, CI, DEV, Android i produkcionu spremnost. Navedi konkretan dokaz i njegov obim. Bez pristupa uređaju ili DEV-u ne tvrdi da je provera tamo izvršena. Plaćene modele pozivaj samo unutar izričito odobrenog obima i gornje granice troška, uz zaštitu od dupliranja; važeće odobrenje ne traži ponovo. Ne zaobilazi budžetsku kontrolu, ne povećavaj limit i ne resetuj rezervacije radi oslobađanja limita. Redovni obračun i usaglašavanje stvarnog ishoda kroz predviđeni proverljivi mehanizam ostaju dozvoljeni; odobrena popravka tog koda nije dozvola za proizvoljno prepisivanje evidencije.

Posle povezane celine sažeto navedi: šta je popravljeno, promenjene fajlove, commit i push ako su izvedeni, proveru i šta ostaje otvoreno. DEV readback je obavezan kada je odobreni deploy stvarno izveden; source-only izmena ne sme biti predstavljena kao DEV rezultat. U postojeći plan dodaj samo potreban checkpoint. Nastavi sledeći odobren posao umesto ponavljanja istorije. Vlasniku objašnjavaj jednostavno na srpskom.
