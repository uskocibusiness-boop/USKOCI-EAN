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
