# AI-8 — kandidat korekcije redosleda validacije termina (06.12.2026)

Osnova: 194f6cc97805fcfcd9ab6a5b626f3825032ce216, potomak postojećeg draft PR #69. Claudeove AI-6/AI-7 probe i sirovi rezultati su očuvani. Kandidat se vodi na izdvojenoj grani `work/ai8-schedule-validation-20261206` zbog ograničenja izvršavanja kompletnog skupa testova. Nije spojen niti deployovan.

## Nalaz
- `guardTimestampProposals` (prethodne linije 254–260) poredi novi kraj sa starim početkom pre `settleSchedule`. Kada je REPLACE i stara granica je povučena, poređenje može lažno odbiti novi rok.
- `callGemini/parseOutput` (prethodna linija 1111) predaje `settleSchedule` originalne parsedTurn.proposals, iako je guard uklonio vremenske predloge. Kod iste vrste FLEXIBLE, REPLACE ponovo uvodi stari jednaki kind i može emitovati CLEAR_SCHEDULE_BOUNDS bez nove granice.
- Ovo je reprodukovano deterministički na lokalnim kopijama tačnih dveju funkcija (guardTimestampProposals 6687 UTF-16 znakova, FNV1a32 bc8a2e8f; settleSchedule 3910 znakova, 15ae7609). Pomoćni kalendarski ugovor calendarInstant prenet iz izvora; pomoćni validTimestamp/nextMonthDateEvidence/response deadline u izolovanom harnessu ograničeni su na testirane scenarije, ne predstavljaju punu simulaciju Edge-a. Nema stvarnog Gemini ili DB upisa.

## Lokalni rezultat
Postojeći kod: prethodni FLEXIBLE 10–12.12, REPLACE samo rok 8.12 -> CLARIFY, clear=true, samo FLEXIBLE u predlozima. Za stvarno obrnut par isti gubitak granica. Kandidat: 8/8 izdvojenih provera prolazi: raniji rok REPLACE, obrnut par, kontradiktorni KEEP, nezavisna cena, zadržan početak, potpuno povlačenje, stari kontekst bez AI-7 sposobnosti, pogrešan lokalni pomak.

## Izmena kandidata
1. Projekcija postojećeg settleSchedule pre provere konačnih vremenskih granica i oznake raspona. Ne vrši upis, ne menja originalne činjenice. Provera eksplicitno poslatog obrnutog para i pojedinačnih datuma ostaje.
2. Završni settleSchedule dobija samo predloge koji su preživeli guardove, pre deduplikacije jednakih vrednosti. Na odbijenom terminu ne sme ponovo da uvede odbačeni kind i izbriše poznate granice.
3. Dodat integracioni regresioni test kroz postojeći AST harness (ai-natural-dialogue). Nema novih regexa, korisničkih poruka, SQL migracija ili AI poziva.

## Granice dokaza / pre merge-a i deploy-a
- Pun npm test/tsc/deno check i novi integracioni regresioni test nisu izvršeni u ovom okruženju: git ls-remote ka GitHub-u ne radi zbog DNS, a nema checkout-a. Dokaz 8/8 odnosi se na izdvojene funkcije i kandidat njihovog redosleda, ne na celu Edge funkciju. Potreban pun skup provera i stvarni QA testovi pre merge/deploy-a.
- Posebno proveriti rano odbijanje nevalidne vrednosti u parseV2Output, relativne termine i usklađenost finalnog izračunavanja readiness sa stanjem nakon settleSchedule; nisu obuhvaćeni ovim kandidatom.
- DEV ostaje na v246/v189 iz 4e160424, već primenjena AI-7 migracija. PROD, DEV, postojeća radna grana i prethodni fajlovi nisu menjani ovim kandidatom.
- Dalje: završiti ciljanu reviziju klasifikacije, precizirati semantiku dana bez sata (stvarni a02 AI-6 je dobio FIXED_WINDOW ponoć–ponoć), ponoviti reprezentativne QA probe i proveriti Android. Ne dodavati zakrpe po pojedinačnoj rečenici.

## AI-8.1 — parser: odbijena granica nije povlačenje (06.12.2026)

- Izvor: `33f5a3bf4353aeb690c0cfcfd3973527c43b921d`; regresija: `24dbd84400ba024884916d57e4a5dabad570b1a8`.
- Uzrok potvrđen čitanjem izvora: parseV2Output može preskočiti schedule_kind/starts_at/ends_at zbog neispravnog JSON-a ili ugovora tipa, a zadržati REPLACE i ostale granice. Sledeći settleSchedule može protumačiti odbijeni podatak kao namerno povlačenje.
- Kandidat odbija celu povezanu izmenu termina pri parser grešci, zadržava prethodno stanje preko KEEP, neutrališe oznaku raspona, zadržava nezavisne validne činjenice, sprečava curenje odbijenog termina u novom naslovu/opisu, ne spušta REVIEW u CLARIFY. Namerno povlačenje bez nevalidnog predloga ostaje nepromenjeno. Nema novih regex-a, AI poziva ili SQL promena.
- Izolovana provera 10/10: izvršen tačan parser i ugovorne funkcije valueMatchesType/valueMatchesContract iz preimage i kandidata uz ručno uklonjene TS anotacije i ograničene pomoćne zavisnosti za ispitivane tipove. Sedam slučajeva odbijanja (nečitljiv JSON, broj, null, nepoznata vrsta, kombinacija validne i odbijene granice, REVIEW, KEEP sa nevalidnom granicom) zadržava nezavisni broj izvršilaca i ne predaje nijednu vremensku činjenicu; tri kontrolna slučaja (namerno povlačenje, validna zamena, običan KEEP) identična preimage-u. Ovo nije izvršavanje cele Edge funkcije niti stvarnog SQL upisa.
- Dodat trajni test koji koristi AST stvarnog parsera, guardConversationTurn, settleSchedule i needTurnPersistenceProposals; JS sintaksa fajla proverena. Integralni test, npm test, tsc i Deno check još nisu izvršeni (direktan checkout nije dostupan). Bez merge-a/deploy-a; DEV ostaje v246/v189 prema poslednjoj verifikaciji; PROD nije pristupan.
- Naredno: utvrditi jedinstveno konačno stanje za readiness i persistence, uključujući FIXED_WINDOW bez početka, REPLACE iste vrste i relativne datume, rane return grane i klasifikaciju. Ne proglasiti AI-8 zatvorenim dok ne prođu integralne provere.

### Pristup za nastavak rada
GitHub konektor: profil Uskoci business (uskocibusiness-boop). Supabase konektor: profil Ooooo, samo DEV projekt leqcwgzvjsxugfgzdmth. Oba proverena čitanjem; alternativni lični GitHub nalog vraća 403, alternativni Supabase profil nema dozvolu. Direktni checkout u ovom okruženju je odvojeno mrežno ograničenje. Bez tajnih podataka u dokumentaciji.

## AI-8.2 — konačni delta i spremnost nacrta (06.12.2026)

- Izvor: `27b6070351e2ea875aacf3459d82424b8402e879`, dopuna za cenu `d922abb4e21729526f7386a54e42ea99b0771d28`, regresije `6668b322662c0dba9cafbc77d74f639e779f7ce1`.
- Nalaz: normalni guard je gradio Map starih činjenica + novih predloga pre settleSchedule; nije simulirao CLEAR_SCHEDULE_BOUNDS. Isti princip važi za INVALIDATE_PRICE (SQL superseduje sva tri polja cene). Zato je, na primer, prethodni početak mogao učiniti FIXED_WINDOW spremnim i sprečiti korekciju roka u FLEXIBLE, iako se početak kasnije povlači.
- U normalnom toku settleAdmittedSchedule deduplikuje primljene činjenice, koristi postojeći settleSchedule sa svim prihvaćenim činjenicama za očuvanje jednakih vrednosti i vraća konačni delta pre readiness; validacija timestamp-a i fleksibilnog raspona koriste istu projekciju. effectiveNeedFacts prikazuje efekte oba postojeća writer action-a. Normalni tok ne izvršava settle drugi put nakon readiness; rani return i dalje obrađuje isključivo svoje preživele predloge. Ako FLEXIBLE_RANGE odbija vrstu, ne može sačuvati parcijalnu granicu koja je validirana samo uz predviđeno brisanje prethodnih granica.
- Isključuje se stepChecked kada naknadna geografijska zaštita, uklanjanje privatnog sadržaja ili realignment adrese promeni predloge. stepChecked još nije dokaz potvrđene klasifikacije niti stvarno kreiranog pregleda; to je naredna zasebna revizija.
- Izolovano izvršenje 9/9: stvarne funkcije settleSchedule, settleAdmittedSchedule, effectiveNeedFacts i needTurnPersistenceProposals iz kandidata uz ručno uklonjene TS anotacije i ograničene zavisnosti; relativni termini nisu obuhvaćeni ovim harnessom. Upoređena projekcija sa simulacijom dva postojeća SQL action-a, proveren izostanak ponovnog settlement-a i nepromenjen prethodni snapshot. Scenariji: novi rok, namerno povlačenje, isti kind KEEP, novi kraj uz KEEP, očuvanje ponovljenog početka, invalidacija cene, oba action-a, stari kontekst, REVIEW bez clear. Nema stvarnog SQL upisa.
- Dodata dva trajna regresiona testa za readiness/rok i oba writer action-a; AST harness dopunjen za nove funkcije. Prethodni test WEEK_FLEXIBLE sada očekuje FLEXIBLE sa stvarnim granicama već unutar guard toka (isto kanonsko stanje kao raniji završni settle). JS sintaksa prolazi; pun harness i ostali testovi, tsc i Deno check nisu izvršeni. GitHub direktan checkout ponovo testiran: DNS ne može da razreši github.com u ovom okruženju.
- Ograničenje: nije dokazana ukupna jednakost stanja klijenta, SQL review-a i klasifikacije. Još treba analizirati nepotpun fiksni termin, relativni termin sa eksplicitnom granicom izvan prozora, sve rane povratke, podrazumevane podatke i stvarnu prethodnu klasifikaciju. Nema deploy-a ili merge-a; PROD netaknut.
