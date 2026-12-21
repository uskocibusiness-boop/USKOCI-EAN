# Uslovi i privatnost u srpskom izdanju

Polazni izvor su dokumenti sa sajta. Iz istih odeljaka, pasusa i redova tabela nastaju prikazi u prozoru, na zasebnoj stranici i u aplikaciji. U aplikaciji ostaju samo Uslovi korišćenja i Politika privatnosti. Oba se čitaju i pre prijave i iz podešavanja. Prijava ne zavisi od otvaranja spoljnog sajta.

## Odvajanje od važećih izdanja

Za Srbiju u stanju `TRIAL` sa obe oznake `trial.1` funkcija `uskoci_preview_pair(language)` vraća dva teksta istog izdanja iz reda `gateway.trial_documents`. Jezici su `sr-Latn` i `en`. Prikaz zavisi od jezika interfejsa. Dodatni prevod se učitava samo u celini sa odgovarajućom oznakom izdanja. Dozvoljeni su javni kontakti iz dokumenta. Ne unositi podatke probnih naloga, interne beleške, potpise ili tajne. Sadržaj je dostupan i neprijavljenim posetiocima probnog servera.

Za odobreno izdanje važi odvojeni [postupak](../../docs/legal.md). Probni odgovor nema otiske važećih izdanja i ne učestvuje u dokazima prihvatanja. Zatvaranje tržišta ili prelazak na LIVE uklanja probni odgovor. Otvoreni ekran može kratko zadržati ranije preuzet tekst. Stvarno odobrenje, kopija za trajno čuvanje i rokovi obaveštavanja rešavaju se zasebno.

## Kompatibilnost sa ranijim izdanjem

Za instalirane starije klijente `uskoci_trial_documents()` zadržava ranijih sedam tekstova na srpskom i prikazuje znak @ kao ` [at] `. Dodatnih pet stranica ostaje na sajtu. Novi klijent ih ne preuzima. `renderTrialSite` služi za proveru ranijeg formata iz tabele.

Jedan privatni izvor sadrži sledeća polja.

| Polje | Vrednost ili namena |
|---|---|
| `preview`, `language`, `market` | `true`, `sr-Latn`, `RS` |
| `edition` | `rs-proba.` i jedna do pet brojčanih grupa razdvojenih tačkama |
| `notice` | Kratko probno obaveštenje do 640 znakova, u jednom redu. Počinje tekstom „NACRT ZA PROBU · “ |
| `terms`, `privacy` | Uslovi korišćenja i pravila privatnosti |
| `ai`, `ranking` | Pomoćnik i dozvole, prikaz zadataka i prijava |
| `deletion`, `support`, `site` | Brisanje naloga, podrška i privatnost sajta |

Svaki od sedam tekstova ima najviše 100.000 znakova. Prvi pasus je „NACRT ZA PROBU · “ praćeno oznakom izdanja, drugi je kratak naslov, zatim slede sadržaj i numerisani međunaslovi. Pasusi se razdvajaju sa dva LF znaka. Uskladiti unos pre generisanja, bez HTML-a, kontakata i skrivenih kontrolnih znakova. Članovi `preview` i `language` u odgovoru dodaju se na serveru. Čuvati sve ostale vrednosti neizmenjene.

`renderTrialSite(input)` u [render.mjs](render.mjs) vraća mape imena datoteka i HTML sadržaja za lokalnu proveru. Koristi isti parser kao aplikacija. Za fizički prikaz dodati samo lokalne resurse sa pravom korišćenja na putanjama `assets/pravni.css`, `assets/full.webp` i `brand/USKOCI_favicon_64.png`. U paketu nema aktivne adrese za kontakt, obrade obrazaca ili spoljne skripte. Izolovani pregled ne uključuje [portal za zahteve](../rights/README.md).

## Provera

Iz korena projekta pokrenuti `node --test tests/account/document-preview.test.mts tests/portal/legal.test.mts` i `npm run typecheck`. SQL provere 59 i 75 koriste lokalnu probnu transakciju u [lokalnom okruženju](../../docs/local.md). Proveriti tekst u registraciji pre prijave i u oba prikaza podešavanja, prelome naslova i uvećani font. Prazan ili oštećen paket daje poruku o nedostupnosti. Ne računati lokalnu probnu potvrdu kao saglasnost za javno izdanje.
