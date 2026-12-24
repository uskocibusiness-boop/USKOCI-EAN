# Izvoz, privatnost i zatvaranje naloga

Iz ekrana **Privatnost i bezbednost** korisnik može da pregleda svoje saglasnosti i listu blokiranih, otvori privatni zahtev podršci, sačuva kopiju podataka ili zatraži zatvaranje naloga. Za ograničene i uklonjene profile ostaje mogućnost deblokade, bez prikaza imena.

Nalog sa profilom u stanju `ACTIVE` ili `SUSPENDED` može da koristi izvoz i zahtev za brisanje i kada čeka potvrdu novih uslova. Dok je potvrđen samo identitet u Auth-u i još nema profila, `private.require_rights` ne odobrava te radnje. Za Srbiju ekran „Završite podešavanje“ tada prikazuje javnu adresu za zahteve za kopiju i brisanje. Veza otvara aplikaciju za e-poštu bez podataka iz naloga. Adresa se može kopirati i kada klijent za e-poštu nedostaje. Ručni zahtev zahteva obradu i proveru identiteta. Slanje i završetak obrade ne potvrđuje sam prikaz ove veze.

## Kopija podataka

`account.export` prima isključivo `{"confirm":true}` i vraća `{id}`. Aplikacija prvo traži izbor privatne fascikle. Server pravi dosledan presek za prijavljenog korisnika i sesiju. Ista sesija može imati samo jedan važeći presek. Presek prestaje da važi kada istekne prvobitni pristupni token ili sesija, a najkasnije [168 sati od stvaranja](../supabase/migrations/20261221131230_export_deadline.sql). Osvežavanje sesije ne produžava važenje kopije. Potvrda ranijeg zahteva ne daje pristup drugoj sesiji.

`account.page` traži taj `id` i opcioni celobrojni `cursor`. Rezultat je `{rows:[{kind,data}],next}` sa najviše 50 redova. Kada je `next` jednak `null`, datoteka je potpuna. Adresa e-pošte, saglasnosti, radni profil, lokacije, razgovori, pitanja, angažovanja, beleške i predmeti podrške izvoze se po unapred navedenim poljima u `private.own_records`. Kod zajedničkog dogovora ulaze ugovoreni podaci i sopstvene izjave. Tuđe poruke, lokacije, privatne beleške, identitet operatera, tokene, interne provere i binarnu sadržinu priloga server izostavlja. U datoteci su metapodaci priloga. U nacrtu `mediaIds` čuva redosled sopstvenih fotografija, a `publicMediaIds` označava izbor za objavu. Završena poruka pri sastavljanju zadatka ima sopstvene `chatMediaIds`. Ove veze ne uključuju tuđe slike, sadržaj fajlova ni privremene adrese za preuzimanje. Posebni zahtevi se podnose u `/podrska?topic=PRIVACY`.

Klijent zapisuje stranice redom u UTF-8 JSON, bez keširanja stranica u aplikaciji. Pri napuštanju ekrana, promeni naloga, odjavi ili prekidu pokušava da ukloni nepotpunu datoteku. Ako sistem uskrati tu dozvolu dok je ekran aktivan, prikazuje njeno ime. Posle prekida mreže korisnik može ponovo izabrati fasciklu i sačuvati još važeći presek iste sesije. Upis počinje od prve stranice u novoj datoteci. Završena kopija ostaje u fascikli koju je korisnik izabrao.

## Zatvaranje

- Korisnik potvrđuje posledice i unosi adresu naloga. Aplikacija je poredi lokalno. Taj unos služi proveri izbora naloga. Server identitet proverava pomoću žive sesije. RPC za obe osetljive radnje dobija ovlašćenje baš proverene sesije.
- `account.close` takođe prima samo `{"confirm":true}`. Bilo koji dogovor van stanja `DONE` ili `CANCELLED` u bilo kojoj ulozi vraća `ACTIVE_AGREEMENTS`. Istovremeni izbor izvršioca proverava oba učesnika pod zaključavanjem.
- Uspeh vraća `{id,status:"CLOSING"}`. Ponovna potvrda vraća isti zahtev. Ako se odgovor izgubi, aplikacija proverava `account.self` pre nego što omogući dalji postupak. Pri potvrđenom zahtevu pokreće odjavu svih uređaja tog naloga. Neuspeh odjave ne vraća poslovna prava.
- Odmah se uklanjaju ime, avatar, radni profil, nacrti, podešavanja, lični raspored, tok obaveštenja i pristup izvozu. Aktivni oglasi se zatvaraju, prijave u toku povlače ili ističu, a sadržaj korisnika prestaje da se prikazuje. Stare sesije mogu da pročitaju status preko `account.self` i ponove potvrdu zahteva. Poslovne operacije su zatvorene.
- Ostaju tehnički identitet učesnika, evidencija prihvaćenih verzija uslova, ugovoreni iznosi, događaji i trag odluka. Drugi učesnik zadržava svoj sadržaj i činjenice o svom dogovoru. To su pseudonimizovani zapisi. Za javno izdanje vlasnik mora da utvrdi svrhu, rokove, ovlašćenja, postupanje sa rezervnim kopijama i put za zahtev van aplikacije.

## Otvoreni predmeti i održavanje

[Servisni adapter za čišćenje](cleanup.md) obrađuje rezervisane priloge i potvrđene naloge iz privatnog reda održavanja.

Predmeti `RECEIVED`, `IN_REVIEW`, `WAITING` i `APPEAL` štite samo relevantan sadržaj. Uvid u zadržani prilog dobija dodeljeni operater sa važećim pravima, evidentiranim pregledom tekuće verzije i bez sukoba interesa. Za završeni dogovor koji je imao prigovor nastaje `private.dispute_holds`. Ovlašćena osoba po stvarnoj odluci upisuje `released_at` i `release_reference` na tačnom paru `closure_id`, `agreement_id`. Referenca vodi do odobrene odluke. Mobilni korisnik i automatski posao nemaju pravo da donesu tu odluku. Nema automatski pretpostavljenog roka.

1. `private.account_housekeeping(50)` uklanja istekle preseke, ponavlja čišćenje nakon rešavanja predmeta i vraća samo brojeve `exportsRemoved`, `checked`, `completed`.
2. Povučeni prilozi prolaze kroz postojeći red za brisanje iz privatnog skladišta. Pet minuta je tehnička zaštita za prekinuti prenos. Potvrda traži isti ključ, odgovarajuću rezervaciju i fizičko odsustvo objekta.
3. `private.account_auth_work(10)` zaključava do deset dospelih redova. Servis iz `auth_work` dobija rezervaciju za svaki nalog. Neposredno pre svakog poziva Auth Admin proverava je kroz `auth_ready`, koji jednom dopušta obradu posle nove provere `private.account_auth_ready`. [Postupak i razmaci između pokušaja](cleanup.md). Svi prilozi moraju biti očišćeni, bez preostalih objekata u vlasništvu korisnika ili na poznatim putanjama. Otvoreni predmeti i dogovori sprečavaju predaju. Prava na pomoćne SQL funkcije ostaju u privatnoj šemi.
4. Nakon uspeha ili prekida veze sledeći prolaz proverava fizičko odsustvo Auth identiteta i svih sesija. Tek tada upisuje `REMOVED`. Aplikacija nikada ne menja upravljane tabele Auth ili Storage SQL komandama.

## Lokalna provera

Migracija `20261220083819_account_rights.sql` ide posle rasporeda. Iz korena čistog proizvoda, sa podignutim lokalnim servisima i primenjenim migracijama, pokrenite sledeće komande.

```powershell
python -B -X utf8 scripts/local/contracts.py
node --test "tests/account/*.test.mts"
node --test tests/client/account-rights.test.mts
```

`31_rights.sql` i `32_closure.sql` rade unutar odvojenih transakcija sa `ROLLBACK`. Koriste isključivo sintetičke naloge. Obuhvataju podmetanje identiteta, promenu sesije, granice stranica, tuđe tekstove i lokacije, blokadu, aktivan dogovor, otvoreni predmet, pravo operatera, čišćenje i zakašnjeli objekat u skladištu. Simulacija rezultata Auth Admin poziva koristi samo privremeni identitet unutar testa.
