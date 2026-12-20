# Lokalni Supabase za USKOČI

Za razvoj koristimo Docker Desktop sa Linux kontejnerima, PowerShell 7, Python 3.11 ili noviji, Node 24 od verzije 24.14 i Supabase CLI 3.7.0. Sve komande se pokreću iz korena izvornog koda. Lokalna baza ima svoju istoriju migracija i čuva se i posle zaustavljanja. Operacije ne zahtevaju prijavljivanje na udaljeni projekat.

## Prva instalacija

Pokrenite Docker Desktop i proverite da radi kontekst `desktop-linux`. Za stanje napravite zasebno mesto izvan repozitorijuma. Postupak koristi Windows prava pristupa i očekuje lokalnu putanju na disku.

```powershell
$base = Join-Path $env:LOCALAPPDATA 'Uskoci'
$env:USKOCI_LOCAL_HOME = Join-Path $base 'server-novi'
$tools = Join-Path $base 'alati'
$env:USKOCI_SUPABASE_CLI = Join-Path $tools 'node_modules\.bin\supabase.cmd'
npm install --prefix $tools --no-audit --no-fund --no-save supabase@3.7.0
npm ci
python -B -X utf8 scripts/local/stack.py up
```

U svakoj novoj sesiji zadržite iste vrednosti obe promenljive. Navedene putanje su i podrazumevane za čist klon. Ako pored izvora već postoji aktivna razvojna instanca iz početne pripreme, njeno stanje se prepoznaje u `../studio/privremeno/server-novi`, a CLI u `../studio/privremeno/alati`. Izričite promenljive imaju prednost. Moguće je zadati apsolutnu putanju do već instaliranog `supabase.exe` iste verzije.

Pre pokretanja klijenta postavite `$env:USKOCI_LOCAL_CLIENT = Join-Path $env:USKOCI_LOCAL_HOME 'client.json'`. Posle potpunog zaustavljanja i ponovnog pokretanja servera ponovo učitajte konfiguraciju u razvojnom klijentu. CLI može obnoviti klijentske vrednosti. Mailpit je privremen i sadržaj probnog sandučeta ne preživljava potpuno gašenje. Baza i objekti skladišta ostaju u svojim volumenima.

Prvi poziv preuzima slike po potrebi. Privatna kopija konfiguracije dobija posebno generisan ES256 ključ. Lokalni Mailpit prihvata poštu unutar izolovane mreže. Komanda `up` ne učitava migracije proizvoda ili početne redove. Izvorno stablo ne dobija ključeve, fajlove okruženja ili vezu sa udaljenom bazom.

## Svakodnevni rad

| Komanda posle `python -B -X utf8` | Namena |
|---|---|
| `scripts/local/stack.py status` | Provera vlasništva nad servisima, unutrašnje mreže, Windows portova, Auth-a, REST-a, Storage-a i pošte |
| `scripts/local/migrate.py` | Prikaz postojećih i narednih verzija bez primene |
| `scripts/local/migrate.py --apply` | Primena sledećih SQL fajlova po redosledu iz `supabase/migrations` |
| `scripts/local/migrate.py --apply --through 20261220091500` | Primena do izabrane verzije uključujući tu verziju, bez vraćanja već primenjenih izmena |
| `scripts/local/contracts.py` | Provera kompletnog lokalnog niza SQL ugovora uz poništavanje probnih transakcija |
| `scripts/local/stack.py sync` | Preuzimanje izvora iz `supabase/functions` i ažuriranje lokalnog Edge okruženja |
| `scripts/local/stack.py test` | Integraciona proba sa nasumičnom adresom na domenu `uskoci.test`, sopstvenim malim fajlom i Realtime porukom |
| `scripts/local/stack.py down` | Zaustavljanje samo ovog projekta uz zadržavanje Docker volumena baze i datoteka |
| `scripts/local/stack.py up` | Pokretanje iz zadržanog stanja ili provera postojeće instance |

Jedna operacija u istom direktorijumu traje do završetka provere. Ako druga komanda prijavi zauzeće, sačekajte da se tekuća završi. Pre promene `supabase/config.toml` ili šablona pošte proverite da nema rada u toku. Promene konfiguracije učitavaju se pri sledećem `down` i `up`. Za promene funkcija koristite `sync`.

Skripta za migracije pravi privremeni, nepovezani radni direktorijum, proverava spisak verzija i poziva lokalni `supabase migration up`. Očekuje jedinstveni vremenski prefiks sa 14 cifara i naziv iza donje crte. Posle izvršenja čita `supabase_migrations.schema_migrations` i čuva SHA-256 primenjenih datoteka u privatnom stanju. Ako sledeći fajl padne, raniji mogu već biti potvrđeni. Proverite plan, popravite samo još neprimenjeni fajl ili dodajte narednu migraciju. Ne prepisujte istoriju i ne brišite kontrolne zbirove. Promena primenjenog SQL-a, ranije ubačena verzija ili nepoznata istorija zaustavljaju postupak.

## Povezivanje

| Adresa na računaru | Funkcija |
|---|---|
| `http://127.0.0.1:57521` | Jedinstveni API za zvanični Supabase klijent |
| `127.0.0.1:57522` | Lokalni PostgreSQL za migracije |
| `http://127.0.0.1:57524` | Mailpit za privatne probne poruke |

Samo ova tri porta prosleđuju se preko HAProxy na lokalnu adresu. Supabase servisi su na zasebnoj Docker mreži sa `--internal`. Aplikaciji je potreban jedino port API-ja. Za svako odobreno probno Android okruženje upotrebite `adb -s <serijski-broj> reverse tcp:57521 tcp:57521`. Po završetku uklonite samo to pravilo sa `adb -s <serijski-broj> reverse --remove tcp:57521`.

Lokalni klijent koristi polja `url` i `publishableKey` iz privatnog `client.json`. Za kompatibilnost je dostupno i polje `anonKey`. Ne učitavajte u aplikaciju administrativne vrednosti, sadržaj `run.json` ili ključ za potpisivanje. Nemojte slati lokalnu poštu, snimke ekrana sa kodovima ili izlaz naredbe `supabase status` u dnevnik ili repozitorijum.

Pošta koristi iste [šablone](mail.md) kao i priprema za udaljeni servis. Posle izmene izvora u `scripts/mail/templates.ts` dovršite započete potvrde. Pokrenite redom `stack.py down`, `stack.py up` i `stack.py test`. Proba proverava temu, jezik, logotip i kod iz stvarno primljenog HTML-a, promenu jezika pri oporavku i bezbednosne poruke pri promeni lozinke. PDF, snimak ekrana ili ručno popunjen primer sami po sebi nisu dokaz isporuke.

Potvrda adrese iz Mailpita otvara dugme iz poruke na telefonu koji je započeo registraciju. Klijent prihvata samo povratni kod za PKCE na `uskoci-integral://auth`. Proba na računaru prati lokalni link, proverava razmenu koda za sesiju i odbijanje iste potvrde drugi put. Kao alternativu na drugom uređaju klijent posle `auth.signUp` za šestocifreni kod poziva `auth.verifyOtp({ email, token, type: 'signup' })`. Posle `auth.resetPasswordForEmail` koristi `type: 'recovery'` i tek zatim `auth.updateUser({ password })`. Kod važi deset minuta, lozinka ima najmanje deset znakova. U sesiji otvorenoj lozinkom za njenu izmenu obavezna je i postojeća vrednost kroz `auth.updateUser({ current_password, password })`. [Supabase prijava lozinkom](https://supabase.com/docs/guides/auth/passwords). Šema za lokalni povratak je `uskoci-integral`. Lokalna prepiska ne proverava isporuku na javni mejl servis.

Funkciju za razgovor poziva prijavljena osoba preko `POST /functions/v1/interview`. U konfiguraciji je uključena provera tokena. I anonimni ključ može proći proveru na mrežnom ulazu, pa funkcija mora zasebno proveriti korisnika i pravo na podatke. Novi naziv funkcije zahteva novu registraciju u Edge runtime-u. Skripta proverava da identitet kontejnera baze ostane isti. Docker mreža ne dozvoljava izlaz do udaljenih modela ili preuzimanje zavisnosti u hodu. Koristite lokalne module i zasebno proverite spoljne integracije kada postoje odgovarajuće ovlašćenje i budžet.

Privremena proba kreira i uklanja samo svoje objekte. Prekinuta proba može ostaviti probne zapise. Pregledajte ih odvojeno bez brisanja drugih korisnika, poruka ili datoteka. Za čuvanje stanja sačuvajte i privatni direktorijum i odgovarajuće Docker volumene. Zadržani volumeni ne zamenjuju rezervnu kopiju.
