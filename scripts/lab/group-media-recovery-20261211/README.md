# MB07/O27 — nastavak oporavka grupnih priloga

Ovo je ograničen delta paket nad već primenjenim grupnim medijima iz nastavka `e3869b9f961d75e595752f3ce98c42f6d06c3d54`. Istorijski `scripts/lab/group-media-20261211` ostaje tačan primenjeni artefakt. Raniji lokalni kandidat sa grane `3b8aeb4` nije ponovo primenjen preko tog stanja.

Cilj je LAB `fvyqqudqvizjrxaflhex`. DEV `leqcwgzvjsxugfgzdmth` nije izvršno okruženje ovog paketa. Preimage-i su sveža LAB očitavanja iz 11. decembra 2026. u 22:08–22:20 UTC: pet rutina i potpuni metadata opis tabele grupnih upisa. Paket ne pristupa mreži pri generisanju.

## Povezane promene

Četiri postojeće funkcije dobijaju novu definiciju: dokument upisa, servisni upload RPC, Storage guard i inbox RPC. Postojeći `rpc_send_group_media_message_v5` dobija precizan ACL bez `service_role` EXECUTE; slanje ostaje pravo autentikovanog učesnika. Tabela dobija dve dodatne CHECK ograde, a postojeći partial index obuhvata otkazane pokušaje čiji prenos još traje. Nema nove tabele, novog RPC potpisa niti promene naziva postojeće kolone `dispatch_deadline`.

### Otkazivanje i neizvestan prvi upis

Postojeći rok od **60 sekundi** ostaje. SQL i dalje može pri READ/CANCEL/CLAIM zaključiti da je istekao pokušaj bez objekta konačno odbijen. Nova operacija EXPIRE proširuje isti bezbedni završetak na otkazani pokušaj pre isteka roka, kada objekat stvarno ne postoji.

Storage prvi INSERT, CANCEL i EXPIRE koriste isti zaključani ledger red. Storage dodatno zahteva STAGED stanje, pa otkazivanje koje je prvo steklo zaključavanje odbija svaki kasniji prvi upis. Očuvan je prethodni redosled zaključavanja: closure shared lock, zatim ledger row lock. Očuvana je zabrana prvog upisa za nalog koji se zatvara.

Ako je INSERT već završen, metapodaci objekta sprečavaju negativni završetak. READY zahteva pozitivan Edge readback odgovarajućih bajtova. Metadata postojanje samo po sebi ne dokazuje ispravan sadržaj; greška GET poziva sama po sebi ne dokazuje odsustvo.

| Serversko stanje | Klijentski ishod |
|---|---|
| CANCELLED + DISPATCHING | CANCELLING; identitet ostaje u dnevniku i server LIST rezultatu |
| Otkazan pokušaj, objekat odsutan pod istim lock-om | SETTLED/REJECTED, konačni CANCELLED |
| Istekao pokušaj, objekat odsutan pod istim lock-om | SETTLED/REJECTED, konačni FAILED |
| Objekat postoji, bajtovi još nisu potvrđeni | Pokušaj ostaje nerešen; nema automatskog READY ili REJECTED |
| Pozitivan bytes readback posle otkazivanja | Prenos se razrešava, stanje ostaje CANCELLED |

Cancel-before-claim tombstone ostaje potreban za prekid trke sa zakašnjelim CLAIM-om. Novi takav red koristi isti postojeći budžet po nalogu i vrsti medija: PHOTO 12/min i 120/dan, VOICE 6/min i 60/dan. Otkazivanje već postojećeg pokušaja ostaje moguće kada je budžet potrošen. FAILED se ne pretvara u CANCELLED i konačan parser razlog ostaje dosledan.

### Inbox, mikrofon i privatni sadržaj

Inbox prikazuje stvarni PHOTO/VOICE tip grupne poruke iz tačno vezanog READY asset-a. Glas nema izmišljeni tekstualni preview. Postojeća članstva, istorijske grant dozvole, strani korisnici, redosled stranica i privatni Dogovori ostaju u istim vlasničkim funkcijama.

Klijentski merge zadržava oba nezavisno razvijena skupa zaštita:

- Capture token ostaje živ kroz odloženi `recorder.stop()` i čitanje lokalnog fajla. Otkazivanje ili novi audio vlasnik povlače prethodni snimak pre upisa/slanja.
- Neuspešan native teardown zadržava audio isključivanje do uspešnog ponavljanja.
- AUDIO_FOCUS prekid čuva upotrebljiv snimak za izričit pregled. Ako fokus nestane dok je `stop()` već u toku, isti snimak se takođe prebacuje u pregled.
- Petominutna granica završava snimanje uz pregled; ne šalje automatski.
- AppState background povlači native vlasnike; foreground otvara novi, trenutno ovlašćen scope. Promena naloga ili grupe skriva prethodni sadržaj pre završetka efekata.
- Eksplicitan izbor lokalne fotografije može završiti povratkom iz Android camera/gallery Activity-ja. Jedan ograničen ticket ostaje vezan za isti nalog, account revision, posetu Dogovoru i grupu dok roditelj ponovo učitava kontekst. Bajtovi se predaju tek novom aktivnom, učitanom i ovlašćenom foreground vlasniku. Promena naloga, posete ili fokusa odbacuje izbor i nulira pripremljene bajtove. Fotografija ostaje na pregledu pre izričitog slanja.
- Binarni odgovor za reprodukciju briše se iz memorije kada zastari i posle upisa privremenog fajla.
- CANCELLING ostaje u trajnom dnevniku do konačne serverske potvrde. Ponavljanje koristi isti identitet, bez novog Storage POST-a.

Očuvani su remote Support završna provera sesije, selektivni dokazi, strogi HTTP loopback izuzetak za lokalnu kvalifikaciju, privatni voice tok i `EXPO_PUBLIC_GROUP_MEDIA` build ograda.

## Očuvani kasniji closure/export vlasnici

Paket ne vraća ceo raniji `derived.sql`. Već primenjeni final-runtime/lifecycle vlasnici ostaju na mestu: inventarisanje grupnih putanja pri početku i nastavku zatvaranja, zadržavanje izabranih dokaza, ponovno planiranje oslobođenih objekata i redosled Storage/relacione/Auth obrade.

Očuvana je postojeća deadline-aware closure odluka. Istekao prvi upis više ne može naknadno nastati zbog Storage fence-a; zatvaranje nastavlja svoj stvarni Storage/absence tok. Bezuslovni blocker za svaki istorijski DISPATCHING red ponovo bi mogao trajno zaustaviti nalog. Ovaj paket ga ne uvodi.

`closure_source_digest_v5`, `closure_erasure_program_digest_v5` i legal/export/erasure binding nisu menjani. Root mora uključiti novi inbox owner u konačnu proveru grafa privatnosti. Spisak pogođenih potpisa je u `privacy-source-signatures.json`.

## Izvršenje i reverzibilnost

`build.py` reprodukuje `definitions.sql`, `schema-delta.sql`, forward, rollback, native probe i readback iz sačuvanih preimage-a. Tačni SQL hash-evi su u manifestu. Forward je ograničen na označeni prazan, nevezan LAB bez aktivnog export/closure posla.

SQL zadržava originalne CRLF znakove unutar pojedinih preuzetih funkcijskih tela. Paket-lokalni Git atributi čuvaju te bajtove i njihove MD5 pinove. Pri slanju kroz konektor čitati `read_bytes().decode('utf-8')`, bez univerzalne normalizacije novih redova.

Preflight i postflight proveravaju celokupnu kanonsku definiciju svake pogođene rutine, vlasnika i ACL. Proveravaju se i sve kolone, njihove NOT NULL oznake i default izrazi, postojeći constraint-i i definicije svih pet indeksa. Dva nova CHECK-a i novi predikat postojećeg indeksa imaju očekivani tačan postimage. PostgreSQL 18 zasebno navodi NOT NULL i u `pg_constraint`; taj dupli prikaz se izuzima jer se svaki NOT NULL već zasebno proverava kroz `pg_attribute.attnotnull`.

Rollback zahteva isti prazan LAB i tačan postimage. Vraća svih pet originalnih definicija/ACL-a, uklanja samo dva dodata CHECK-a i vraća originalni indeks. Ne briše prihvaćene priloge i nije putanja za rollback baze koja već sadrži korisničke upise.

`native-rollback-probe.sql` obuhvata ceo delta forward, stvarne PostgreSQL role, Auth session i poslovne fixture redove, pa:

1. Testira stvarno formiranje grupe prema različitim nalozima, istorijske grant dozvole, slanje PHOTO/VOICE, inbox, replay, povlačenje članova do nule i odbijanje stranog naloga/sesije.
2. Pod stvarnim `service_role` testira EXPIRE pre i posle roka, CANCELLING/LIST, odsutan objekat, kasni INSERT, metadata bez bytes dokaza, negativni SETTLE, rate budget i očuvanje konačnog FAILED stanja.
3. Proverava vlasničku export projekciju i redaction granice bez aktiviranja politike ili fabrikovanja binding-a.
4. Pod `authenticated` kreira stvaran Support slučaj i dopunjuje ga kroz postojeći RPC; samo tačno izabrani prilog postaje dostupan tom slučaju.
5. Uklanja fixture preko savepoint-a, izvršava **ceo rollback**, proverava izvorne definicije/ACL/schema i sva četiri originalna digest-a.
6. Ponavlja isti forward i postflight, pa završava spoljnim ROLLBACK-om.

Connection fixture koristi `units = covered_slots`, kao stvarni postojeći connection activation guard. Sintetički JWT claim GUC i stvarni SQL/Auth session redovi nisu dokaz potpisanog korisničkog JWT-a ili Auth HTTP protokola. Storage fixture su metadata redovi, bez izmišljene tvrdnje o prenosu bajtova.

## Provere i granice dokaza

Objedinjeni lokalni skup posle merge-a i ispravke picker Activity povratka: **219/219 PASS**, bez preskakanja, TODO ili neuspelih slučajeva. Puni TypeScript i ESLint nad pogođenim klijentom završili su sa exit 0. `local-tests.tap`, `typecheck.log`, `lint.log` i `picker-lint.log` čuvaju rezultate.

Tri dodatna montirana scenarija obuhvataju povratak fotografije dok je grupni kontekst privremeno prazan, čekanje nove foreground autorizacije, odbijanje rezultata posle promene naloga ili Dogovora i zabranu započinjanja native poziva kroz zakašnjeli callback već povučenog vlasnika. Dupla aktivacija iz istog rendera otvara samo jedan picker. Nezavisni agent je ponovo pročitao ispravke i izvršio svih devet montiranih scenarija sa rezultatom 9/9 PASS. Native picker I/O je kontrolisan seam u testu; stvarni prelaz Android Activity-ja i dalje zahteva fizički uređaj.

Skup pokriva oba skupa media regresija, stvarni Edge handler sa kontrolisanim I/O seam-ovima, snimanje i prikaz kroz montirane komponente, privatni voice tok, closure Storage driver, lokalni HTTP driver i M4A parser. Ti testovi ne predstavljaju izvršen stvarni Storage/Auth HTTP ciklus ili fizički Android snimak.

Native rezultat, trajnu LAB primenu, Edge readback i Git checkpoint upisuje root nakon njihovog stvarnog izvršenja. Prethodnih 187 lokalnih testova nalazi se odvojeno u `previous-local-evidence`; ne sabiraju se sa ovim skupom i ne predstavljaju već primenjeni delta paket.

Clean-install izvor na continuation checkpointu prethodi ovom delta paketu. Posle primene root mora ažurirati reproduktivni izvor i ponoviti clean-install/update kvalifikaciju. Ovaj paket sam ne proglašava taj snapshot aktuelnim, R10 završenim, APK kvalifikovanim ili Samsung/HONOR uređajski test izvršenim.
