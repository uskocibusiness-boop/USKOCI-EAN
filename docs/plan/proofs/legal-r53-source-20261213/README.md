# Oporavljeni originalni R53 izvor — 13.12.2026.

**Originalni vlasnički R53 ZIP sada je dostupan i sačuvan bez promene bajtova.**
Četiri srpska pravna HTML dokumenta iz arhive tačno odgovaraju svim osam
sačuvanih javnih odgovora od 11.12.2026. kada se uklone samo precizno utvrđene
Cloudflare transformacije. Nedostatak originalnih R53 bajtova više nije
otvorena obaveza. Ovo je dokaz porekla i sadržaja, bez objavljivanja sajta,
SQL promene ili aktivacije pravnih/runtime kapija.

## Original, obuhvat i reprodukcija

| Stavka | Utvrđeni podatak |
|---|---|
| Vlasnički prilog | `USKOCI_R53_CLOUDFLARE_PRODUKCIJA.zip` |
| Veličina ZIP-a | 2.784.010 bajtova |
| SHA256 celog ZIP-a | `e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c` |
| Sadržaj | 56 fajlova, 3.157.922 raspakovana bajta |
| Vrsta | Statički javni sajt za Cloudflare; kanonski domen `https://uskoci.rs/` |
| Pravna verzija | Vidljiva oznaka 1.0; primena Uslova vezana za početak javnog pružanja usluge aplikacijom |
| Izvor ranijeg HTTPS dokaza | `../legal-publication-20261211/` i njegov `repeat-read/` |

Arhiva sadrži početnu stranicu, 404, osam pratećih pravnih/pomoćnih stranica
na srpskom i engleskom, zajednički CSS/JS, ilustracije i javnu hosting
konfiguraciju. Nema ROOT komande, mobilnog izvornog koda, SQL migracija,
AGENTS/CLAUDE fajlova ili razvojne primopredaje. Stranice navode da je
aplikacija u pripremi; Google Play i App Store oznake nisu dokaz dostupnog
APK-a ili objavljenog proizvoda.

`manifest.json` sadrži putanju, dužinu i SHA256 svih 56 originalnih fajlova.
`source-recovery.json` sadrži pojedinačne rezultate poređenja, tačne hash-eve
originala i ranijih HTTP odgovora. Provera koristi Python standardnu
biblioteku i postojeći istorijski decoder iz
`../legal-publication-20261211/analyze-publication.py`:

```sh
python docs/plan/proofs/legal-r53-source-20261213/verify_source.py
```

Za namernu regeneraciju samo ovog izveštaja dodaje se `--write-report`.
Izvršena provera daje
`ORIGINAL_R53_RECOVERED_EIGHT_SAVED_CAPTURES_EXACTLY_RECONCILED`,
`archiveFiles=56`, `exactCaptureMatches=8`, `inlineLegalBodyMatches=16`.
Nije potreban pristup mreži, Supabase-u ili Cloudflare-u.

Verifier prvo proverava ceo ZIP, bezbedne i jedinstvene putanje i sve
manifest hash-eve. Za četiri pravna dokumenta zatim poredi **cele HTML
bajtove**, uključujući markup i whitespace. Dozvoljene su samo ove već
zabeležene promene hostinga:

- Povratno dekodiranje tačnih Cloudflare email anchor/span elemenata i
  `mailto` atributa, uz očuvanje originalnog HTML escaping-a.
- Uklanjanje jednog tačnog `email-decode.min.js` elementa.
- Uklanjanje opcionog, tačno poznatog 367-bajtnog Cloudflare analytics
  fragmenta sa završnim novim redom, prisutnog samo u prvom snimku.

Nijedan drugi script, tekst ili razmak se opšte ne normalizuje. Negativna
kontrola dodaje neočekivan HTML komentar i potvrđuje da se razlika ne
prikriva. Dodatno je proverena jednakost dekodiranog glavnog teksta i
prisustvo svih 16 punih ugrađenih sr/en pravnih tela iz `assets/site.js` u
odgovarajućim samostalnim stranicama. Poslednja provera ne tvrdi da su
omotač dijaloga i cela samostalna HTML stranica isti fajl.

## Kanonski pravni sadržaj i kontinuitet odluka

Ovo su hash-evi **sirovih ZIP članova**, ne hash-evi normalizovanih HTTP
odgovora i ne hash-evi starijih `docs/legal/` kopija:

| ZIP putanja | Bajtovi | Kanonski SHA256 |
|---|---:|---|
| `legal/uslovi-koriscenja.html` | 25.856 | `5df6cec657af16c806356807e74a82e8822d8829c06d9b4040068b08c0a2eb3a` |
| `legal/politika-privatnosti.html` | 24.975 | `05cd9cd445a44815a9bf0c806e43250d07c393cd9aa6a18d3e6c256b3d044715` |
| `legal/brisanje-naloga.html` | 11.954 | `ceecd1282136af098891765b5bcb32182dc979c8caad0cb1407dcd4dae99cafe` |
| `legal/podrska.html` | 13.402 | `2f49537fa3c5d12ccf950e2809de121c486e0f53cd6b9286fcf74366a00ba850` |

Lanac dokaza ima tri različita, očuvana koraka:

1. O-10 već potvrđuje glavne rokove, a kasniji zapis O-09 od 05.12.2026.
   beleži vlasnikovu potvrdu da je pravnik odobrio četiri tadašnja
   `docs/legal/` dokumenta na `c87365a31`. Njihovi ranije zapisani hash-evi
   ostaju sačuvani u `legal-approval-continuity.json`. Novembarske oznake
   nacrta ne poništavaju decembarsku odluku.
2. Ranije pronađeni sažeci razgovora od 07.12.2026. beleže R52/R53,
   izveštaj o ispravci četiri linka i vlasnikovo prihvatanje funkcionalnog
   sajta („Sad radi“, „skroz OK“). To je sažeti dokaz ranijeg razgovora;
   sada se ne predstavlja kao novopronađen potpun transkript niti nova
   pravnička potvrda svakog R53 bajta.
3. Sadašnji vlasnički prilog je originalni imenovani R53 artefakt.
   Tačan hash i poređenje celih HTML fajlova povezuju taj artefakt sa
   prethodno sačuvanom javnom verzijom. Time je zatvoren nedostajući
   izvorni deo već zabeleženog vlasničkog kontinuiteta.

R53 dokumenti jesu noviji i drugačiji od četiri istorijska `docs/legal/`
fajla. Ne prepisujemo njihov stari hash novim i ne tvrdimo da je vlasnik
05.12. odobrio bajtove koji tada nisu bili u tim fajlovima. Ranije
odobrenje, kasnije prihvatanje sajta i sada oporavljeni izvor ostaju
jasno povezani. **Ne traži se ponovno odobrenje istih tekstova ili već
prihvaćenih rokova.** Ovaj korak ne izmišlja kalendarski `effective_at`,
profesionalno pravno mišljenje, aktivnu polisu ili dokaz njenog izvršenja.

Ažuriran je samo odgovarajući kontinuitet u
`scripts/lab/final-runtime-20261211/legal-approval-continuity.json`.
Njegov stari `ownerPublicationContinuityRecovered20261213` sažetak ostaje
istorijski označen, a novi `canonicalSourceRecovery20261213` ga nadređuje
u pogledu dostupnosti originalnih bajtova. Stariji `final-runtime`
manifest već je pre ove dopune opisivao raniju kraću verziju continuity
fajla; ne regeneriše se istorijski native izvršni dokaz radi novog
dokumentarnog nalaza.

## Veza sa sadašnjim izvršnim ugovorom

Pregledan je konsolidovani `scripts/lab/fresh-install-20261211/source/`
`current-application.sql`, SHA256
`8c5acba8a49b482f8c40f9a9b1528e2870ff3bc914392a659d5442027f0ce2f2`,
uz legal/export/processor klijente i aktuelne WI-70 dokaze. Ovo je
pregled tog izvora, ne novo očitavanje živog LAB-a.

| Izvršni deo | Stvarna veza i preostali posao |
|---|---|
| `rpc_get_legal_bundle` i `rpc_accept_reviewed_legal_bundle` | Zahtevaju aktivni TERMS/PRIVACY par, stvarne datume i tačne hash-eve pregledanog sadržaja; prihvatanje je serverski ledger sa zaštitom revizije i ponavljanja. Oporavljeni raw R53 hash-evi sada mogu ući u konkretan pripremljen publication paket. Sam README ili javni HTTPS 200 ne aktiviraju taj par. |
| `private.data_export_policy_binding` | Vezan je za aktivni Privacy dokument, potpun trenutni dataset katalog, `OWN_ACCOUNT_V5_20` projekciju i eksplicitne INCLUDE/EXCLUDE definicije. Artefakt i snapshot imaju najviše sedam dana, grant najviše 900 sekundi. Aktuelni katalog se ne sme zameniti starim fiksnim brojem dataset-a. Kvalifikovani multipart WI-70 paket čuva ovu policy vezu. |
| `private.retention_execution_binding` | U pregledanom izvoru prihvata samo `P3_AI_ABANDONED_UNBOUND_V1` za `AI_ABANDONED_UNBOUND` / `AI_VOLATILE`. `rpc_get_retention_execution_status` sve druge aktivne klase izričito prikazuje kao nepodržane. Popunjeni metadata svih klasa ne bi dokazali izvršenje svih rokova. |
| `rpc_publish_retention_policy` | Publikacija zahteva verziju, referencu odobrenja, datum i pokrivenost obaveznih klasa, ali vraća `executionAdmitted=false`. Ne unositi izmišljenu pravničku potvrdu radi prolaza kroz polje `counsel_reference`. Postojeći O-09/O-10 dokaz treba navesti istinito, sa tačnim opsegom. |
| `rpc_publish_processor_map` | Zahteva stvarni inventar aktivnih provajdera i konkretne ugovorne podatke. Nazivi provajdera u HTML-u sami ne potvrđuju pravni entitet, region, DPA ili aktivaciju. Čak i objavljena mapa vraća `runtimeProviderGateAdmitted=false`. |
| `private.closure_erasure_binding_v5` | `OWNER_AF_D22_EVENT_ERASURE_V1` je odvojeno tehničko izvršenje naloga za brisanje, sa `legalPolicyAttested=false`. Nastavak njegove kvalifikacije ne mora čekati novo vlasničko odobrenje već prihvaćenog R53 teksta. Izvorni/schema/erasure pečati ostaju vezani za konkretni kvalifikovani SQL. |

### Retention mapiranje iz R53, bez izmišljanja novih rokova

Tabela povezuje postojeće klase sa odeljkom 6 R53 Politike. Ona je mapa
za implementaciju, a ne izvršna polisa ili tvrdnja da executor već postoji.
Novembarska matrica ostaje istorijski dokument; kasnije odluke iz
centralnog plana određuju prihvaćeni obuhvat.

| Postojeća klasa / obuhvat | R53 pravilo i granica implementacije |
|---|---|
| `ACCOUNT_IDENTITY` | Nalog traje do zatvaranja; zatim stvarno brisanje ili usko ograničen opravdan izuzetak. Pseudonimni tehnički subjekt nije sam po sebi anonimni podatak. |
| `PROFILE_DATA` | Aktivni profil traje do zatvaranja ili valjane izmene; istorijska prihvaćena izjava uz Dogovor pripada dokaznom snapshot-u, ne trajno aktivnom profilu. |
| `AI_VOLATILE` | Nedovršeni razgovori i nacrti: 30 dana od zaključenja/utvrđene neaktivnosti prema vrsti. Ne brisati jedinu potvrđenu činjenicu ili aktivan razgovor samo zbog starosti pojedinačne poruke. |
| `NEED_PUBLIC` | Istekli zadatak bez Dogovora: 30 dana od stvarnog konačnog završetka, uz odgovarajući dokaz o odsustvu Dogovora. |
| `NEED_SENSITIVE` | Precizna lokacija samo dok je potrebna za saradnju ili poseban opravdan dokaz. Zadatku isključivo pripadajuće kopije bez Dogovora ulaze u odobreni task retention obuhvat; ne uvodi se jedan univerzalni dodatni lokacijski rok. |
| `RESPONSES_SELECTION` | Neuspešne prijave: 30 dana od relevantnog konačnog događaja; prihvaćeni uslovi sa Dogovorom čuvaju se u njegovom ograničenom dokaznom skupu. |
| `PRESELECTION_QA` | Pitanja bez realizacije: 30 dana od odgovarajućeg konačnog događaja; ugovoreni uslovi i prava drugih učesnika se ne brišu širokim kaskadnim nalogom. |
| `AGREEMENT_CORE` | Osnovni podaci o završenom Dogovoru: tri godine od završetka. Izvršni terminalni događaji i izuzeci moraju biti precizno mapirani, bez zamene vremena završetka vremenom kreiranja. |
| `AGREEMENT_MESSAGES` | Poruke, fotografije i glas Dogovora: jedna godina od završetka; grupni/deljeni objekat zahteva proveru svih još važećih referenci i zaštita. |
| `AGREEMENT_REVIEWS` | Ocene, komentari i zajednički podaci dok postoji opravdana reputaciona/zajednička svrha; procena pri zatvaranju. R53 ne uvodi izmišljeni fiksni broj dana za sve ocene. |
| `MEDIA_OBJECTS` | Nedovršen upload do 24 časa; profilni i ugovorni mediji slede svoju svrhu/rok. Potrebno je i stvarno fizičko Storage brisanje, sa očuvanjem dozvoljenih tuđih referenci. |
| `AUDIT_SECURITY_LOGS` | Tehnički logovi 30 dana, sigurnosni 90. Obični support traje koliko je potrebno; dokazni rešeni predmeti do tri godine uz proveru neophodnosti; zakonska evidencija reklamacija najmanje dve godine kada je za konkretan slučaj primenljiva. Te podvrste ne mogu sve dobiti jedan isti rok. |
| `LEGAL_CONSENT` | Dokaz prihvatanja verzije tri godine od zatvaranja naloga, uz uske pravne izuzetke. |
| `COMMAND_LEDGERS` | Zadatku isključivo pripadajuće komande/kopije sprovode već odobreni task obuhvat; zasebni retry, export, support i ugovorni podaci prate svoju stvarnu svrhu. Ne izvoditi univerzalni rok za sve journal-e iz same nazivne klase. |
| `NOTIFICATION_DELIVERY` | Push identifikatori do opoziva, isteka ili prestanka potrebe. Task-exclusive delivery/dispatch istorija prati odobreni task obuhvat; deljene worker činjenice i podaci drugih zadataka ostaju sačuvani. |
| Export artefakt i snapshot | Pripremljene kopije najviše sedam dana; dostavni grant može biti kraći. ACK, retry i multipart putanje ne produžavaju odobreni rok. |
| Backup i legal hold | R53 zahteva ograničene opravdane izuzetke, zaštitu od ponovnog vraćanja obrisanih podataka i kontrolisan backup ciklus; ne daje broj dana koji se može izmisliti kao stvarno backup podešavanje. |

**Najkraći naredni tehnički korak:** u postojeći pravni publication paket
uneti ove kanonske R53 hash-eve i očuvani O-09/O-10/R53 kontinuitet, bez
automatskog `is_active`/`effective_at` upisa. Uporedo implementirati već
odobreni 30-dnevni executor za terminalan zadatak bez Dogovora, kroz
kompoziciju **SQL006 → kvalifikovani WI70/771 → retention**, sa stvarnim
serverskim terminalnim trenutkom, FK redosledom, hold-om i deljenim
referencama. Novi executor mora sačuvati sve novije export/closure
inventare. To je konkretan nedovršen kod, a ne razlog za novo odobrenje
istog perioda.

Pre javne produkcione aktivacije odvojeno se povezuju konkretni provider/DPA/region/
transfer podaci i stvarno backup podešavanje za izabrano okruženje, ako
nisu već dostupni u postojećoj konfiguraciji. Kalendarski početak javne
usluge sledi završnu vlasničku odluku o javnom lansiranju; ne postavlja se
na današnji datum zato što je ZIP danas pročitan. Original R53, ponovno
odobrenje četiri roka i izmišljeno novo pravno mišljenje nisu nedostajući
spoljašnji podaci za nastavak tehničkog razvoja.

**Izvršna dopuna 13.12:** konkretan nastavak je
`scripts/lab/legal-r53-20261213/`. Već odobren funkcionalan izolovani LAB
ima zaseban stvarni publication događaj u postojećem legal API-ju, sa
oznakom `1.0-R53-LAB` i timestamp-om same transakcije. Taj događaj ne
proglašava javni početak usluge i ne čeka budući PROD datum. Izvorni dokaz
u ovom folderu sam ne izvršava aktivaciju; pripremljeni guarded paket,
rollback i readback čuvaju tu granicu i sve R10 source/policy provere.

## Proizvodne i vizuelne reference; utvrđena odstupanja

Sajt potvrđuje belu/ivory osnovu, forest/narandžasti identitet, maskotu,
ravne funkcionalne ikonice, slogan i profesionalno Vi/Vam/Vas obraćanje.
Njegovi marketing dijalozi nisu implementacija mobilnih ekrana. Nije
zamena za najavljeni konačni vlasnički paket aplikacionog UX-a.

Tekstovi čuvaju jedan nalog i zajedničku reputaciju, 18+, besplatno prvo
izdanje, direktan dogovor/plaćanje između korisnika, potvrdu AI predloga,
približnu javnu lokaciju i kontrolisanu tačnu adresu za ON_SITE, REMOTE bez
izmišljene adrese, svojstvo pružaoca po usluzi bez podrazumevanog PRIVATE,
manualnu prijavu bez automatskog dodavanja usluge i blokiranje koje ne
otkazuje automatski već nastao Dogovor. Auth help stranica eksplicitno
nije handler za verifikaciju ili reset naloga.

Dva konkretna nalaza ne menjaju sačuvani original:

- Engleski `legal/uslovi-koriscenja.en.html`, odeljak 9, sadrži pogrešnu
  frazu `an record of the agreed termsed as completed`; ista fraza je u
  ugrađenom engleskom telu `assets/site.js`. To je stvarna jezička greška
  izvora, ne nova poslovna odluka niti dokaz regresije mobilne aplikacije.
- R53 izvor navodi odsustvo analitike posetilaca i sam ne sadrži analytics
  beacon. Prvi sačuvani Cloudflare HTTP odgovor ga je ipak sadržao, a
  ponovljeni nije. Potrebno je potvrditi stvarno hosting podešavanje pre
  konačne web kvalifikacije. Ovaj nalaz ne tvrdi da je beacon prisutan
  sada, niti da je bio deo vlasničkog ZIP-a.

Pročitani su svi tekstovi 18 HTML fajlova, CSS, JS, `_headers`, robots i
sitemap, uključujući ponovljene legal sadržaje proverene gornjim
postupkom. Binarne slike su popisane i hash proverene; nema tvrdnje o
vizuelnom renderovanju ili fizičkom telefonu. U okviru timskog čitanja
pročitani su i AGENTS/CLAUDE, ROOT redovi 4301–6361 i relevantna pravna
istorija centralnog plana. Kasnije odluke (uključujući povlačenje limita
12 usluga i ravnopravnu distribuciju svim relevantnima) imaju prednost
nad starijim istorijskim pasusima.
