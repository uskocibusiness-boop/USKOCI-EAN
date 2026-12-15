# AGENTS.md — USKOČI

**Aktuelni nalog 14.12.2026:** važi dopuna na vrhu `docs/plan/ROOT_MASTER_KOMANDA.md`; V17 mobilni HTML je sada dostavljen i sačuvan u `docs/references/USKOCI_PREMIUM_V17_20261214.html`. Ne čekati novi vizuelni paket. Nastaviti integralnu implementaciju potvrđenih revizorskih nalaza i svih38 WI na `work/codex-integral-resume-20261212`, uz postojeće komponente, stvarne serverske ugovore i proverljive LAB/Git checkpointove. HTML ne potvrđuje upise ni poslovno stanje. DEV ostaje read-only, nema neodobrenog plaćenog AI ili javnog izdanja.

**Dopuna 12.12.2026:** važi najnoviji izvršni pasus u `docs/plan/ROOT_MASTER_KOMANDA.md`: proizvod i povezani izvršni tokovi imaju prednost nad ponavljanjem potvrđene testne infrastrukture; racionalizuj i razdvoji nezavisne provere bez slabljenja stvarne bezbednosti i konkurentnosti. Kvalifikovan rad prenesi na LAB sa reproducibilnim izvorom i readback-om; DEV je read-only. Završni APK dolazi iz novog čistog klona konačnog GitHub checkpointa, a ne iz nasleđenih lokalnih artefakata.

**Aktuelni nastavak 12.12.2026:** vlasnik je naložio preuzimanje najnovijeg legitimnog izvora sa `work/lab-integral-resume-20261211`, čiji je provereni HEAD `f6a4c08201a3932bad661e1ce9030966906b1da1`, i integralni nastavak razvoja. Codex radi u zasebnom worktree-u na `work/codex-integral-resume-20261212`; prethodne grane i checkpointi ostaju sačuvani. Kontrolisani LAB `fvyqqudqvizjrxaflhex` je odobreno izvršno okruženje, DEV `leqcwgzvjsxugfgzdmth` je strogo read-only, budući javni PROD je zaseban projekat. Vlasnik sada traži redovne bezbedne lokalne i udaljene checkpointove i stvarnu kvalifikaciju; istorijska zabrana svakog push-a iz 10.12. ne važi za ovaj nastavak. Ne raditi force push, merge, javnu objavu, neodobrene plaćene pozive ili destruktivne DEV operacije. Svaku LAB izmenu povezati sa reproduktivnim Git izvorom i readback-om. Ostatak ovog fajla čuva istorijske odluke samo tamo gde nisu zamenjene ovim i najnovijim vlasničkim nalogom.

**Nastavak primopredaje 11.12.2026:** merodavan ulaz je vlasnikov `00_MASTER_IZVRSNA_KOMANDA.md` uz primopredajni commit `8ed09960973fa4c51c02c1de19278c13a38cc241`. Rad se nastavlja na novoj grani `work/lab-runtime-apk-20261211`; sačuvana grana `work/codex-integral-lab-handoff-20261211` ostaje neizmenjena. Vlasnik je posle pauze ponovo tražio funkcionalan LAB sa porukama/push-om i Android APK, uz pojašnjenje da su svi sadašnji korisnici i zadaci njegovi testni podaci. Dopušteni su kvalifikovani LAB SQL/Edge prenos i odgovarajući novi GitHub checkpoint/build, uz stvarni preflight, rollback i readback. Stari lokalni direktorijum/grana i zabrana svakog push-a ispod nisu aktuelni izvršni cilj. DEV ostaje isključivo read-only. Ovo ne odobrava neograničenu potrošnju modela, novi plaćeni resurs, izmišljene privacy potvrde ili javno izdanje bez završenog konkretnog release postupka.

**Najnovija vlasnička odluka 11.12.2026:** projekat `fvyqqudqvizjrxaflhex` više nije budući PROD; odobren je isključivo kao USKOČI LAB. Pravi budući PROD biće nov projekat. LAB je dozvoljen za kontrolisano čišćenje, SQL izvršavanje i sintetičku kvalifikaciju nakon provere tačnog ID-a, strukturne kopije i izolacije spoljnog slanja. DEV `leqcwgzvjsxugfgzdmth` je strogo read-only. Ne menjati sačuvani GitHub checkpoint, ne raditi merge i ne pokretati neodobrene plaćene pozive. Ranije rečenice „PROD ne diraj“ u ovom fajlu odnose se na prethodni status istog projekta i zamenjene su ovom odlukom.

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

**Najnoviji lokalni nalog vlasnika od 10.12.2026.** Razvoj se vodi u sveže, potpuno kloniranom direktorijumu `USKOCI-CODEX-CLEAN-20261210`, na jednoj lokalnoj grani `work/codex-integral-cleanup-20261210`, formiranoj od najnovijeg legitimnog stanja prethodne grane `work/ai12-retired-profile-cleanup-20261207`. Prethodna grana i PR #70 ostaju istorijski checkpoint. Lokalni commitovi čuvaju napredak; **nema GitHub push-a tokom generalnog lokalnog čišćenja**, ni zbog kraja sesije. Prvi push dolazi tek posle završetka međusobno usaglašenog lokalnog koda, završnog pregleda i integralne lokalne kvalifikacije. Posle prenosa proveri udaljeni SHA i Git tree; PR ne spajati bez posebnog naloga. Ova odluka nadjačava starija uputstva o radu na prethodnoj grani i periodičnim pushovima.

**DEV podaci su testni (dodatno pojašnjenje vlasnika 10.12).** Aplikacija još nema stvarne korisnike. Ne zadržavaj trajne kompatibilne putanje, stare čvorove ili identitete samo radi postojećih DEV poslovnih zapisa. Pripremi jedan proverljiv konačni paket za njihovo usaglašavanje, uklanjanje ili ponovno formiranje uz očuvanje konfiguracije, migracione istorije i bezbednosti. Sada ne izvršavaj reset DEV-a, brisanje naloga ili drugu destruktivnu DEV radnju; PROD ne diraj.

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

Posle povezane celine sažeto navedi: šta je popravljeno, promenjene fajlove, lokalni commit ako je izveden, proveru i šta ostaje otvoreno. Push navedi samo nakon konačnog prenosa prema najnovijem lokalnom nalogu. DEV readback je obavezan kada je odobreni deploy stvarno izveden; source-only izmena ne sme biti predstavljena kao DEV rezultat. U postojeći plan dodaj samo potreban checkpoint. Nastavi sledeći odobren posao umesto ponavljanja istorije. Vlasniku objašnjavaj jednostavno na srpskom.
