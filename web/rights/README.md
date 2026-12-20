# Prava korisnika van aplikacije

Ovaj direktorijum je priprema za zaseban web ulaz u postojeći sistem podrške i gašenja naloga. Nema javne adrese, uključene isporuke ili odobrenih pravnih izdanja. Lokalni testovi koriste testni domen, lične podatke generisane isključivo u testu i izdvojeni Mailpit.

## Putanje

| Putanja na odobrenom istom domenu | Namena |
|---|---|
| `/prava/` | Izbor zahteva i jezika |
| `/prava/brisanje` | Direktan ulaz za brisanje sa jasnim posledicama, proverom e-pošte i drugom potvrdom |
| `/prava/privatnost` | Pristup podacima, ispravka, ograničenje ili uklanjanje konkretnih podataka |
| `/prava/prigovor` | Prijava ili prigovor u oblasti bezbednosti i sadržaja |
| `/prava/podrska` | Pitanja o usluzi, dogovorima, tehnici, bezbednosti ili privatnosti |
| `/prava/predmeti` | Sopstveni zahtevi, odgovori, dopune i žalbe na donete odluke |

Korisnik koji nema pristup nalogu može da se obrati preko odobrenog javnog kontakta vidljivog i bez JavaScript-a. To zahteva obučeno osoblje i poseban postupak provere identiteta za zahteve koji utiču na nalog. Posetilac bez naloga ne može automatski da promeni ili preuzme tuđe podatke. Prijava sadržaja dopušta opis i upućivanje na sporni sadržaj. Web forma ne dodeljuje lažni identifikator sadržaja, ne nameće ograničenja i ne donosi odluke o moderaciji.

## Tok

1. Kratak pregled privatnosti i veza do teksta u odgovarajućem jeziku moraju biti dostupni pre slanja. Verzija napomene ponovo se proverava pri zahtevu za kod.
2. Handler kontaktira samo unapred izabrani Supabase Auth. Upit za jednokratni kod ima `create_user:false`. Kada nalog ne postoji, poruka nije mogla biti isporučena ili je slanje ograničeno, klijentu se vraća isti odgovor. Postoji minimalno trajanje odgovora, ali mreža može imati različito kašnjenje. Provera koristi tip `email`. [Supabase, prijava e-poštom](https://supabase.com/docs/guides/auth/auth-email-passwordless) · [Supabase, provera koda](https://supabase.com/docs/reference/javascript/auth-verifyotp)
3. Migracija `20261220100137_rights_portal.sql` dodaje `uskoci_rights(op,body,request_id)`. Jednokratni kod daje Supabase sesiju. Server ponovo proverava vlasnika, potvrđenu nepromenjenu adresu, trajanje sesije i podatak o stvarnoj OTP prijavi u `auth.mfa_amr_claims`. Provera i sesija moraju biti novije od 10 minuta. Pri izmeni Auth verzije ponoviti ugovorne i stvarne probe.
4. Web klijent čuva kratkotrajni pristupni token samo u memoriji stranice i ne dobija token za obnovu. Pri izlasku pokušava opoziv te sesije putem `logout?scope=local`. Na drugim uređajima nema odjave zbog napuštanja stranice. Prekid mreže može sprečiti opoziv. Supabase pristupni token je obična korisnička sesija i do isteka može omogućiti i druge radnje samog korisnika. Zato portal zahteva kontrolisano poreklo bez drugih skripti, analitike, dodataka i tuđeg service worker-a. Nikada ne beležiti autorizaciona zaglavlja, sadržaj polja, kodove ili tela odgovora u alatima za nadzor.
5. Provere `status`, `inbox` i `read` rade samo nad trenutnim vlasnikom. `create`, `reply` i `appeal` pišu u postojeće predmete uz redovne granice i provere redosleda. Istovetne potvrde ne upisuju se ponovo. Pri ponovljenom otvaranju istog predmeta u roku od 10 minuta portal vraća postojeći broj. Nema pristupa prilozima, identitetu operatera, internim beleškama ili tuđim predmetima. Odluke ostaju u [ovlašćenom toku podrške](../../docs/support.md).
6. Izbor gašenja zahteva ponovno upisivanje potvrđene adrese u pregledaču i izričitu potvrdu posledica. Server proverava vlasnika prema sesiji. Operacija `close` poziva postojeći `account.close`. Aktivni dogovor i dalje sprečava zatvaranje. Posle izostanka odgovora pregledava se status, bez automatskog ponavljanja prijema. Status `CLOSING` potvrđuje prijem zahteva. Fizičko uklanjanje ide kroz [odvojeno održavanje](../../docs/cleanup.md).

## Priprema bez objave

Pokrenuti iz korena projekta i navesti nov direktorijum van stabla izvora. Postojeći direktorijumi se ne prepisuju.

```powershell
python -B -X utf8 web/rights/bundle.py "$env:TEMP\uskoci-portal-proba"
```

Rezultat sadrži samo `worker.mjs` i šest statičkih datoteka u `public/prava`. Samo kopiranje na statički sajt ne pokreće provere identiteta. Za eventualni odobreni Cloudflare Worker predvideti izdvojenu rutu `/prava/*` na istom odobrenom domenu. Handler mora biti ispred statičkih datoteka za sve ove putanje. Povezati `ASSETS` sa `public`, isključiti automatsko preusmeravanje `page.html`, izbeći keširanje zahteva i pratiti postojeće ponašanje ostatka sajta. [Cloudflare, vezivanje statičkih resursa](https://developers.cloudflare.com/workers/static-assets/binding/) · [Obrada HTML putanja](https://developers.cloudflare.com/workers/static-assets/routing/advanced/html-handling/)

Potrebna je odvojena, potvrđena konfiguracija izvan repozitorijuma.

| Polje | Vrednost i provere |
|---|---|
| `PORTAL_ORIGIN` | Puno HTTPS poreklo bez putanje ili završne kose crte. Samo test prihvata 127.0.0.1 na HTTP-u |
| `SUPABASE_ORIGIN` | Potvrđeni HTTPS projekat pod supabase.co. U testu samo http://127.0.0.1:57521 |
| `PUBLISHABLE_KEY` | Objavljivi ključ ciljnog projekta. Administrativni ključevi su nedozvoljeni |
| `CONTACT` | Provereni javni sandučić koji ljudi prate, uz rezervni kontakt u pravnim dokumentima |
| `NOTICES` | JSON objekat po jeziku, za svaki odobreni jezik tekst `summary`, verzija `version` i putanja `path` do odgovarajuće javne politike pod `/legal/`. Ako se obaveštenja razlikuju po zemlji, pre otvaranja više zemalja obezbediti odobren zajednički tekst za sam portal, sa vezama do dodataka |
| `AUTH_LIMIT`, `CODE_LIMIT` | Posebne veze na provereno ograničenje zahteva. Kao početni tehnički predlog do 10 pokušaja u minutu za proveru i do 1 koda po adresi u minutu. Uključiti ograničenja i u Auth. Cloudflare vezivanje važi lokalno po čvorištu i ne daje strogu globalnu kvotu. [Cloudflare, granice primene](https://developers.cloudflare.com/workers/runtime-apis/bindings/rate-limit/) |
| `MODE` | `local` je rezervisan za lokalni automatizovani test. `reviewed` zahteva zasebnu odluku o objavi, korisničku i pravnu proveru. Sama oznaka nije odobrenje |

Razmotriti zasebnu izolaciju od ostatka sajta, pravila čuvanja evidencije, autorizaciju operatera i postupak kada je i pristup e-pošti izgubljen. Pre stavljanja URL-a u Google Play otvoriti ga bez prijavljenog naloga na mobilnom i desktop uređaju i proveriti vidljivost uputstava, rokova čuvanja i alternativnog kontakta, pravila ograničenja zahteva i stvarno izvršavanje naknadnog brisanja. Ništa iz ovog paketa ne uključuje distribuciju.

## Testovi

```powershell
node --test tests/portal/protocol.test.mts
python -B -X utf8 scripts/local/contracts.py
python -B -X utf8 tests/portal/local.py
```

Prva provera koristi dvojnike bez mreže. Druge dve zahtevaju [izolovano lokalno okruženje](../../docs/local.md) i primenjenu migraciju. SQL ugovori 48 i 49 se vraćaju kroz rollback. Za browser test potrebni su Node 24, Python Playwright i njegov Chromium već instalirani. Ostaviti lokalni režim probe RS, Mailpit, OTP šablon, neaktivnu spoljnu isporuku i praznu operatersku temu PRIVACY. Test drži lokalno zaključavanje dok traje provera, podiže privremeni HTTP ulaz na nasumičnom loopback portu i otvara dva jednokratna identiteta. Ne pokretati drugi zajednički posao održavanja istovremeno. Na kraju proverava i uklanja samo sopstvene sintetičke naloge i njihove poruke.
