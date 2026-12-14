# USKOČI — praktična LAB provera na S23 i HONOR

**APK661 je stvarno izgrađen, proveren i isporučen 14.12.2026. Fizičko izvršavanje: `NOT_RUN`.** Build `49370189787` SUCCESS iz izvora `6eef8b58e300bccce768dce2004e7d0f199eee3e`; izvršni mobilni kod jednak je `bab26d652105ad5404dee85d316eb4702a8acd41`. [Isporuka i granice dokaza](apk-run-49370189787/delivery-proof.json) odvojene su od telefonskog PASS-a. Kasniji potvrđeni-pin server patch9b13eee ne zahteva novi APK.

## Pre početka

Agent je dostavio provereni APK `USKOCI-LAB-661-6eef8b5.apk` i popunio podatke ispod. Vlasnik koristi aplikaciju; SQL, terminal, servisni readback i potvrdu potrošnje obavlja agent.

| Podatak za APK koji se testira | Potvrđeni rezultat |
| --- | --- |
| Preuzimanje / build run / tačan commit | APK `USKOCI-LAB-661-6eef8b5.apk` stvarno dostavljen; [build49370189787](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49370189787) SUCCESS; `6eef8b58e300bccce768dce2004e7d0f199eee3e` |
| Veličina / SHA-256 / verzija |75.289.610B; `8116fad2f650a34037fc9fabe60b601fa65653a9b723266929b9053bb2b65bc3`;1.0.0/code36;ARM64;min24/target36/compile37 |
| Paket / sertifikat potpisa | `rs.uskoci.preview`; Expo template Android debug; SHA256 `fac61745dc0903786fb9ede62a962b399f7348f0bb6f899b8332667591033b9c` |
| Stvarni backend | LAB `fvyqqudqvizjrxaflhex`, potvrđen i u ugrađenoj konfiguraciji; runtime `uskoci-v2-lab-r1` |
| OTA / grupni mediji / push konfiguracija | OTA off; ugrađeni bundle; groupMedia=true; Firebase preview konfigurisan. Stvarna push isporuka NOT_RUN. |
| Raniji APK za upgrade: commit / paket / potpis | Samo isti paket/sertifikat i dozvoljena verzija. Bez potvrde potpisa ranije instalacije upgrade ostaje uslovan; ne deinstalirati niti brisati podatke radi zaobilaženja Android greške. |
| S23 / HONOR: Android i verzija sistemskog interfejsa | Upisati iz „O telefonu“, bez IMEI ili serijskog broja |

**Uloge:** A na S23 objavljuje zadatak; B na HONOR-u pruža uslugu. Oba koriste odobrene testne emaile sa dostupnim sandučetom. Treći testni nalog **C** potreban je samo za drugog izvršioca; koristi HONOR posle B-ove odjave. Ne treba treći telefon. Lozinke i kodovi se ne šalju u razgovoru.

**T1:** jedan stvarni zadatak „LAB PROBA — pomoć pri nošenju kutija“, za dve osobe, sa jasnom cenom/osnovicom, budućim terminom i odobrenom testnom lokacijom. B/C treba da imaju odgovarajuću V2 uslugu i područje; svako se prijavljuje za **jednu osobu**, da ostanu dva odvojena mesta za probu izbora. Koristiti bezazlene fotografije i tekst, bez privatnih podataka drugih ljudi.

**Gemini — zajednički plafon 5 USD:** svi raniji i telefonski LAB pozivi, oba razgovora i svi nalozi dele isto odobrenje. [Vremenski označena aktuelna evidencija](../../../../scripts/lab/gemini-live-20261214/ledger-current-20261214.json) razlikuje stvarno obračunatu potrošnju, najveće izlaganje otvorenih rezervacija i ostatak. Drugi razvojni tok je aktivan, zato agent proverava svež ostatak neposredno pre AI sesije. Nema dopune, resetovanja ili novog limita po uređaju. Na grešku konfiguracije/limita prekinuti AI pokušaje. Ovo su serverski podaci, ne nezavisni Google račun ili dokaz cache-storage troška.

Raniji `AI_PROVIDER_NOT_CONFIGURED` i nulta potrošnja iz `ledger-final.json` pripadaju ranijoj probi; nisu dokaz sadašnje blokade konfiguracije. Noviji pozivi i zasebno evidentirani kanonski pin završeci ne predstavljaju kompletnu kvalifikaciju semantike oba razgovora ili telefonskog toka. **AI koraci ostaju USLOVNI** dok agent ne potvrdi raspoloživ budžet i spremnost odgovarajućih servisa za tu probu; glas/fotografije imaju dodatne servisne preduslove. Za nezavisne tokove agent proverava postojeće legitimne LAB zadatke/profile; bez potrebnih stvarnih podataka korak ostaje BLOKIRAN. Ključ pripada bezbednoj serverskoj konfiguraciji.

**Google je USLOVAN:** [Auth readback od 14.12.2026. u 16:11 UTC](lab-configuration-readback-20261214.json) beleži isključen provider; agent proverava sadašnje stanje. Konfiguracija emaila, geografije, govora ili push-a sama ne predstavlja uspešnu funkcionalnu probu.

## Beleženje

Posle svake sesije upišite **PASS / FAIL / BLOKIRANO / DELIMIČNO**, uređaj, nalog, vreme po Beogradu i kratko opažanje. Za problem dovoljan je screenshot ili kratak snimak: radnja, stvarni ishod, očekivanje. Ne snimati lozinke/kodove.

AI snimak treba da obuhvati slanje, prvi vidljivi odziv interfejsa, prvu stvarnu reč i kraj odgovora. Agent povezuje zapis sa brojem poziva, tokenima i troškom; indikator učitavanja nije prva reč. Precizna memorija/FPS traže instrumentisanu proveru, a vlasnik beleži zastoj, zagrevanje ili gašenje aplikacije.

## 1. Instalacija i identitet

**A/S23 i B/HONOR — NOT_RUN.**

1. Na telefonu bez tog paketa izvršite čistu instalaciju. Proverite pokretanje, uvod i dostupnu prijavu/registraciju. Četiri glavna taba i lične kontrole proveravaju se posle prijave.
2. Drugi telefon sa starijim preview izdanjem nadogradite kada agent potvrdi kompatibilan paket/potpis i da nova verzija nije niža od instalirane. Proverite sačuvanu sesiju i sadržaj. Ako Android odbije potpis ili verziju, prijavite blokadu; ne deinstalirati postojeći preview niti brisati podatke. Ako oba uređaja već imaju preview, čista proba ostaje NOT_RUN do čistog odobrenog uređaja/testnog profila. Ponovna instalacija istog APK-a nije upgrade dokaz.
3. Registrujte A/B, prihvatite prikazane uslove i potvrdite email stvarnim linkom. Proverite povratak iz emaila, prijavu i odjavu. Posle prijave proverite četiri taba — Početna, Zadaci, Dogovori, Poruke — zatim zvonce, zupčanik i avatar. Meni avatara zatvorite dodirom izvan njega i Android Back dugmetom. Ako email ne stigne, najviše jednom upotrebite ponuđeno ponovno slanje, zabeležite vreme i predajte prepreku agentu.
4. Za B resetujte lozinku preko pristiglog linka i proverite novu prijavu. Uklonite aplikaciju iz nedavnih aplikacija, otvorite je i proverite odgovarajuću sesiju.
5. Ako je Google podešen, proverite izbor testnog identiteta i povratak u USKOČI. Već povezan nalog mora zadržati svoje podatke; otkazivanje Google prozora vraća upotrebljivu prijavu. Nedostajuća konfiguracija se beleži kao BLOKIRANO, uz nastavak email putem.

## 2. MENI TREBA → pin → objava

**A/S23 — NOT_RUN, AI uslovan.**

1. Kroz **Objavi zadatak** opišite T1, dve osobe i jasnu osnovicu cene. Jednom ispravite jednu činjenicu; ostale nezavisne činjenice treba da ostanu. Ne prihvatajte izmišljenu adresu ili završetak termina.
2. Probajte kratku glasovnu dopunu. Ako se traži mikrofon, prvo odbijte dozvolu: nacrt mora ostati. Zatim je omogućite ponuđenim sistemskim putem i proverite transkripciju pre slanja. Priložite jednu testnu fotografiju ako ovaj tok to nudi.
3. Izaberite grad/mesto i potvrdite pin. Dodatni obavezni izbor kvarta se ne očekuje. Vratite se u razgovor i proverite potvrđenu lokaciju, cenu i broj ljudi. Pri prekidu odgovora upotrebite postojeći retry jednom, bez pravljenja novog nacrta radi skrivanja greške.
4. U pregledu proverite sve činjenice, objavite jednom i sačekajte stvarnu potvrdu. Proverite T1 u **Moji zadaci** i posle ponovnog otvaranja; ne sme nastati duplikat.
5. Samo uz preostali zajednički budžet proverite jedan zaseban REMOTE nacrt, bez izmišljene adrese/pina. Ne mora da se objavljuje. Agent bira ovaj dodatni scenario jednom.

## 3. JA MOGU → relevantan zadatak → mapa

**B/HONOR; po potrebi C — NOT_RUN, AI i push uslovni.**

1. Kroz **Uskoči i zaradi** opišite odgovarajuću uslugu. Proverite V2 uslugu, način rada, radno područje, pravno svojstvo i jednu zajedničku biografiju. Potvrdite tačne podatke i stvarni radni profil kroz avatar. Nepoznato pravno svojstvo ne sme samo aktivirati uslugu.
2. Otvorite **Zadaci / Za mene** i pronađite T1 kada stvarno odgovara profilu. Proverite pretragu, istoriju, brisanje upita i filter sa nula rezultata: ispravan izbor može da se primeni i ponovo izmeni.
3. Pomerite mapu, otvorite/zatvorite pin i klaster ako postoje stvarni podaci. Promenite **Na lokaciji / Na daljinu**, uključite oba i vratite izbor. Poslednji uključeni opseg ostaje uključen. Zabeležite treperenje, zamrzavanje ili rezultat prethodnog filtera.
4. B uključuje obaveštenja. A-ova naredna odobrena radnja koja stvara obaveštenje za B proverava stvarnu isporuku i pravo odredište nakon dodira. Ako je T1 već objavljen, ne očekivati retroaktivni push niti ga ponovo objavljivati: naredni Dogovor/poruka služi za probu. Token ili „spremno“ u podešavanjima nije potvrda isporuke.

## 4. Prijava → osveženi kandidati bez push-a → dva izvršioca

**A/S23; B pa C/HONOR — NOT_RUN.**

1. **A isključuje obaveštenja u aplikaciji i Android dozvolu**, otvara kandidate za T1 i ostaje na ekranu, bez ručnog osvežavanja ili odlaska/povratka.
2. B šalje stvarnu prijavu sa odgovarajućom cenom i opcionom porukom. Otvaranje/zatvaranje opcionog dela mora sačuvati tekst; proverite tastaturu i **Moje prijave**. Nova prijava treba sama da se pojavi kod A, nezavisno od push-a. Ako je nema tokom 30 sekundi, sačuvajte zapis pre osvežavanja; ovo je prag za beleženje problema, ne obećani SLA.
3. A bira B jednom. Obe strane proveravaju stvarni Dogovor, prihvaćenu cenu/osnovicu i jedno popunjeno mesto. Javni zadatak pre izbora ne sme otkriti preciznu privatnu lokaciju; kasniji pristup sledi potvrđeni poslovni odnos.
4. B se odjavi, C se prijavi na HONOR i podnese drugu prijavu. C ne sme videti B-ove privatne podatke. A bira C dok postoji drugo mesto. Proverite 1/2 → 2/2 i zasebne saradnje. Kod neizvesnog odgovora prvo obnovite stanje, bez ponavljanja izbora naslepo.
5. Vratite B. Proverite **Moj raspored**: nedelju/izabrani dan, Mesec/Dan, strelice i Danas. U filterima Dogovora promenite ulogu/period, zatvorite bez primene, pa ponovo otvorite i primenite. Nacrt nije odmah aktivan filter.

## 5. Razgovori, stvarna kamera i glas

**A/B — NOT_RUN; oba uređaja proveriti odvojeno.**

1. Razmenite privatne i grupne poruke. Otvorena istorija druge strane treba da se osveži. Više priloga i tastatura ne smeju prekriti unos niti potisnuti celu istoriju.
2. Na oba uređaja fotografišite bezazlen predmet, pošaljite i otvorite sliku na drugom. Ako se traži dozvola, prvo je odbijte, proverite očuvan nacrt, zatim omogućite i ponovite. Proverite i postojeću fotografiju kroz sistemski birač; odsustvo posebnog zahteva za dozvolu kod birača nije samo po sebi kvar.
3. Na oba uređaja snimite, pošaljite i na drugom reprodukujte kratku glasovnu poruku. Proverite prekid/otkazivanje probnog snimka i oporavak nakon odbijene dozvole za mikrofon. Sintetički audio fajl ne pokriva ovu proveru.
4. Jednom prekinite mrežu pri slanju. Neuspešno/neizvesno stanje mora biti jasno; ponuđeni retry po povratku veze ne sme duplirati poruku. Back treba prvo da zatvori otvorenu fotografiju/panel.

## 6. Push, povratak, promena naloga i stabilnost

**A/B, dok su Dogovori aktivni — NOT_RUN.**

1. Uključite A-ova obaveštenja. Dok je A u pozadini, B šalje kontrolisanu poruku; dodir obaveštenja otvara pravi razgovor. Jednim novim događajem proverite otvaranje kada je aplikacija uklonjena iz nedavnih aplikacija. Ne koristiti „Prinudno zaustavi“ kao običan cold start. Proverite i HONOR kao primaoca. Zaključani ekran ne treba da otkrije privatnu adresu ili tekst poruke.
2. Opozovite obaveštenja na jednom telefonu i napravite novi događaj sa drugog. Telefon treba da poštuje opoziv, a otvoreni poslovni ekran da dobije stvarno stanje. Agent proverava registraciju/receipts, vlasnik isporuku/navigaciju.
3. Probajte offline/povratak veze na listi, mapi i razgovoru. Proverite jasno zastarelo stanje i retry. Ostavite nacrt u pozadini pa se vratite: tekst, izbor i potvrđena lokacija treba da ostanu.
4. Tokom učitavanja pokušajte odjavu B i prijavu C. Ako aplikacija opravdano sačeka komandu, poštujte taj tok. Kasni odgovor, stari push ili Back ne smeju otkriti B-ov privatni sadržaj u C sesiji; zajednički ovlašćeni grupni sadržaj nije tuđ privatni razgovor. Vratite B za nastavak.
5. Na oba telefona probajte uvećan font, tastaturu, skrolovanje, safe area, status bar, donju navigaciju i rotaciju gde je podržana. Tokom normalnog korišćenja otvorite nekoliko pinova, fotografija i razgovora; zabeležite zastoj, zagrevanje ili gašenje. Precizna memorija/FPS ostaju uslovna instrumentisana provera; Fold/tablet i iOS nisu obuhvaćeni.

## 7. Završetak, otkazivanje, ocena i reputacija

**A/B, zatim C/HONOR — NOT_RUN.**

1. Dok je A otvorio Dogovor, B označi završetak kada je ta radnja dostupna. A proverava automatsko osvežavanje, prihvaćene činjenice i potvrđuje postojećom radnjom. Proverite status nakon ponovnog otvaranja. A i B daju ocene kada je dozvoljeno; proverite javni profil, broj ocena i reputaciju nakon autoritativne objave ocena. Jedna sačuvana slepa ocena ne treba odmah da otkrije drugoj strani ocenu ili komentar: važi postojeći uslov obostranog ocenjivanja ili isteka roka od 14 dana od završetka saradnje.
2. Sa C sprovedite odobreni tok otkazivanja/sporazumnog prekida druge saradnje. Druga strana čita posledice i odgovara gde je potrebno. Otvoreni ekran mora ukloniti zastarele radnje; završena saradnja sa B ostaje tačna.
3. Pregledajte važeće uslove. **Predlaganje izmene ostaje iza postojeće kapije `PROPOSALS_OPEN`.** Ako je zatvorena, proverava se odsustvo te akcije i rad otkazivanja; to nije izvršen predlog izmene. Ne aktivirati povučeni tok radi testa.
4. Proverite Prethodne saradnje, završene/otkazane i istorijski period. Ako postoje stvarni istovremeni termini, raspored ih prikazuje čitljivo u odvojenim redovima. Bez takvih podataka telefonsko preklapanje ostaje NOT_RUN.

## 8. Blokiranje, podrška, izvoz i zatvaranje naloga

**C, nakon ostalih potrebnih provera — NOT_RUN.**

1. Proverite prijavljivanje sadržaja, blokiranje, listu blokiranih i deblokiranje. Poruka podršci sme ići samo u prethodno potvrđen odobren testni tok sa oznakom LAB PROBA; agent proverava primaoca pre slanja.
2. Zupčanik → **Privatnost i bezbednost**: pročitajte pravne informacije i otvorite **Izvoz podataka**. Zatražite kopiju, sačekajte spremno stanje, preuzmite i otvorite je na telefonu. Proverite C-ov identitet. Ako je opoziv ponuđen, opozovite i proverite odbijen kasniji pristup sa sačuvanog linka; ne deliti link drugim ljudima.
3. Posle izvoza i završetka potrebnih saradnji pokrenite zatvaranje/brisanje samo testnog C naloga, pročitajte posledice i potvrdite jednom. Pratite postojeći ciklus bez servisnog ubrzavanja. Čekanje ili izgubljen odgovor nisu dokaz brisanja.
4. Nakon potvrđenog završetka proverite odbijenu novu prijavu C i pristup starom privatnom ekranu. A/B proveravaju svoj legitimni sadržaj. Agent zasebno potvrđuje CLOSED, sesije, Storage i ugovorenu redakciju/zadržavanje; odsustvo slike na telefonu nije dokaz fizičkog brisanja svih podataka.

## Evidencija i pokrivenost 28 oblasti iz master naloga §13.2

| Sesija | Oblasti | Rezultat / uređaj / nalog / vreme / dokaz |
| --- | --- | --- |
| 1 — instalacija/identitet | 1–4: instalacija, registracija/email, Google, reset/sesija; dodatno upgrade | NOT_RUN |
| 2 — zadatak | 5–7: tekst/glas, formiranje/pin, pregled/objava | NOT_RUN; AI uslovan |
| 3 — profil/pronalaženje | 8–12: JA MOGU, V2/geografija, relevantnost, push, pretraga/filteri/mapa | NOT_RUN; AI/push uslovni |
| 4 — prijave/Dogovori | 13–16: prijava, kandidati bez push-a, jedan/više izvršilaca, Dogovor | NOT_RUN |
| 5 — mediji | 18–20: privatne/grupne poruke, fotografija, snimanje/slanje/reprodukcija | NOT_RUN |
| 6 — povratak/stabilnost | 11–12, 27–28: warm/cold push, mapa, offline/povratak/nalog, stabilnost/performanse/memorija | NOT_RUN |
| 7 — životni ciklus | 17, 21–23: otkazivanje/izmene po kapiji, završetak, ocena, javni profil | NOT_RUN |
| 8 — privatnost | 24–26: blokiranje/privatnost, izvoz, brisanje testnog naloga | NOT_RUN |

Konačan uređajski rezultat upisuje se posle izvršavanja. S23/HONOR, clean/upgrade, tekst/glas/fotografija i push uključen/isključen ostaju odvojeno evidentirani. Ova lista ne predstavlja store ili iOS kvalifikaciju, niti odobrenje za javnu objavu.
