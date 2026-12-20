# Srpski dokumenti za izolovanu probu

U aplikaciji se uslovi i politika otvaraju iz registracije, podešavanja privatnosti i prikaza „O aplikaciji“. U srpskoj probi dugme „Prikažite još“ otvara pristup dodatnim dokumentima. Tekst je običan UTF-8, učitan sa servera. Primerak za pregled na sajtu generiše se iz istog unosa.

## Odvajanje od važećih izdanja

Migracija `20261220112334_trial_documents.sql` ostavlja praznu tabelu. Vlasnik izolovanog okruženja kontroliše jedan probni red u `gateway.trial_documents`. Pristup pre prijave i posle prijave ide kroz `uskoci_trial_documents()` samo za `RS`, stanje `TRIAL` i obe verzije `trial.1`. Učitavanje teksta samo po sebi ne menja dostupnost tržišta. Probni podaci su čitljivi svakom posetiocu tog probnog servera. Izostaviti lična imena operatera, adrese, e-poštu, telefone, interne komentare, potpise i stvarne korisničke zapise.

Za odobreno izdanje važi odvojeni [postupak](../../docs/legal.md). Probni odgovor nema otiske važećih izdanja i ne učestvuje u dokazima prihvatanja. Zatvaranje tržišta ili prelazak na LIVE uklanja probni odgovor. Otvoreni ekran može kratko zadržati ranije preuzet tekst. Stvarno odobrenje, kopija za trajno čuvanje i rokovi obaveštavanja rešavaju se zasebno.

## Ulaz za pregled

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

Iz korena projekta pokrenuti `node --test tests/account/document-preview.test.mts tests/portal/legal.test.mts` i `npm run typecheck`. SQL ugovor 59 koristi lokalnu probnu transakciju u [lokalnom okruženju](../../docs/local.md). Proveriti tekst u registraciji pre prijave i u oba prikaza podešavanja, prelome naslova i uvećani font. Prazan ili oštećen paket daje poruku o nedostupnosti. Ne računati lokalnu probnu potvrdu kao saglasnost za javno izdanje.
