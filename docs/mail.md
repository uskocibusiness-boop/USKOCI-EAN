# Kodovi i obaveštenja o nalogu

[Šabloni](../scripts/mail/templates.ts) sadrže prevode za srpsku latinicu i ćirilicu, bosanski, hrvatski, slovenački, makedonski, albanski i engleski. Pri prijavi novog naloga aplikacija beleži izabrani jezik u Auth metapodatke. Posle promene jezika u profilu usklađuje samo to polje. Ako mreža privremeno nije dostupna, neusaglašena vrednost se proverava pri povratku veze ili aktiviranju aplikacije. Izbor teksta ne daje nikakva prava. Podrazumevani tekst je na srpskoj latinici.

Poruka za registraciju ima jedno dugme. Supabase kao odredište upisuje `{{ .ConfirmationURL }}`. Ako je poruka otvorena na drugom uređaju, šestocifreni kod se može upisati u aplikaciju pre otvaranja veze. Dovoljna je jedna potvrda u roku od deset minuta. Nakon potvrde na drugom uređaju korisnik može da se prijavi lozinkom. Obaveštenja o promeni lozinke i adrese nemaju kod. Šablon ne ispisuje ime ili adresu primaoca. Slika je ista za sve, bez identifikatora i merenja otvaranja. Klijent pošte može direktno preuzeti zajednički logotip sa uskoci.rs. Tekst, naziv i radnja čitljivi su i kad je slika blokirana. Sam prikaz može da proizvede i tekstualnu verziju. Supabase Auth dobija predmet i HTML. Stvarni MIME delovi zavise od servisa.

## Povratak u aplikaciju

Pri registraciji aplikacija čuva ime, adresu i podatke o izboru uslova u zaštićenom skladištu na uređaju. Za nastavak registracije prihvata ih do 24 sata od prvog zahteva. Posle prijave proveravaju se isti nalog, način prijave, jezik i aktuelni dokumenti. Ponovno slanje koda ne produžava taj rok. Ako korisnik zatraži novu poruku bez važećeg izbora uslova, za nastavak u narednih deset minuta dovoljni su adresa, vreme i oznaka potvrde. To omogućava nastavak kada se aplikacija ugasi dok je korisnik u pošti. Aplikacija tada traži potvrdu punoletstva i prihvatanje uslova. Istekle podatke uklanja pri čitanju.

Šestocifreni kod iz pošte i jednokratni kod u povratnoj vezi imaju različite uloge. Aplikacija koristi [PKCE](https://supabase.com/docs/guides/auth/sessions/pkce-flow) na uređaju koji je pokrenuo zahtev. Kod iz veze razmenjuje tek nakon provere da nema aktivne prijave. Adresa povratka se dodaje u [dozvoljene adrese odgovarajućeg Auth projekta](https://supabase.com/docs/guides/auth/redirect-urls) bez parametara.

| Cilj izgradnje | Povratak u instaliranu aplikaciju |
| --- | --- |
| `local` | `uskoci-integral://auth` |
| `staging` | `uskoci-staging://auth` |
| `play` i `appstore` | `uskociapp://auth` |

## Google i Apple

[Klijent](../src/auth/provider-login.ts) koristi sistemski pregledač. Prema [uputstvu za Google prijavu](https://supabase.com/docs/guides/auth/social-login/auth-google), u Google Auth Platform proveriti veb klijenta i tačan HTTPS povratak koji prikazuje Supabase za izabrani projekat, obično `https://<project-ref>.supabase.co/auth/v1/callback`. Proveriti i publiku, testne naloge i adresu podrške. Server čuva tajnu. Firebase konfiguracija za obaveštenja ima drugu namenu.

Uključiti `USKOCI_GOOGLE_SIGNIN=1` odnosno `USKOCI_APPLE_SIGNIN=1` pri izgradnji tek kada su podešeni pružalac i oba povratka. Bez zastavice odgovarajuće dugme je skriveno u paketima za prodavnice. Na uređaju proveriti odustajanje, povratak preko pregledača, ponovno otvaranje posle prekida, prelazak na e-poštu, postojeći nalog i prvi dolazak bez profila. Povratne adrese sa kodom i tokene ne beležiti u dnevnik.

Za [Apple OAuth](https://supabase.com/docs/guides/auth/social-login/auth-apple) proveriti Services ID i obnavljanje tajne najkasnije na šest meseci. Pre uključivanja proveriti i [opoziv Apple tokena pri brisanju](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion). Pre slanja iOS izdanja sa društvenom prijavom proveriti da li je dostupna ravnopravna alternativa prema [pravilu 4.8](https://developer.apple.com/app-store/review/guidelines/#login-services).

## Provera na računaru

```powershell
node --test tests/mail/*.test.mts
node --test tests/account/confirmation.test.mts tests/account/pending-signup.test.mts tests/client/mail-return.test.mts
python -B -X utf8 scripts/local/stack.py test
```

[Lokalna instalacija](local.md) generiše sve [Go šablone za Auth](https://supabase.com/docs/guides/local-development/customizing-email-templates) na računaru. Test proverava prijavu na engleskom, izmenu jezika, oporavak na ćirilici, oba obaveštenja o promeni lozinke i odbijanje pogrešne lozinke. Koristi zatvoreno sanduče. Neposredno pre provere nove verzije šablona restartujte lokalnu instancu kako je opisano u uputstvu.

## Priprema izdvojenog servera

1. Proverite vlasnika ciljnog projekta i sačuvajte prethodnu konfiguraciju bez otkrivanja tajni. Proverite [Amazon SES u odabranom regionu](https://docs.aws.amazon.com/ses/latest/dg/send-email-smtp.html), odobrenog pošiljaoca na uskoci.rs, stanje verifikacije domena, DKIM, kvote i obradu grešaka. [Ograničenja probnog SES okruženja](https://docs.aws.amazon.com/ses/latest/dg/request-production-access.html) važe po regionu.
2. U [Supabase Auth SMTP](https://supabase.com/docs/guides/auth/auth-smtp) podesite potvrđenu adresu, naziv USKOČI, odgovarajući SES SMTP domen, šifrovani transport na portu 587 ili 465 i namensko SMTP ovlašćenje. Isključite dodatni send-email hook. Zadržite obaveznu potvrdu registracije, kod od šest cifara, trajanje 600 sekundi, obostranu potvrdu promene adrese i proveru tekuće lozinke. Uskladite [ograničenja slanja](https://supabase.com/docs/guides/auth/rate-limits) sa opterećenjem i budžetom. Lokalne probne limite zadržite na računaru.
3. Za [promenu predmeta i sadržaja](https://supabase.com/docs/guides/auth/auth-email-templates) koristite zasebnu ovlašćenu sesiju. Unesite `USKOCI_API_URL` iz odobrenog cilja i `SUPABASE_ACCESS_TOKEN` iz upravljača tajni u okruženje procesa. Ne unosite tajnu preko argumenta komandne linije. Ne koristite klijentski ključ ili servisno ovlašćenje baze za Management API.
4. Pokrenite `node scripts/mail/hosted.mts --check`. Prazna lista `issues` znači da su prepoznata očekivana javna podešavanja slanja. `templates` sadrži samo nazive polja koja treba uskladiti. Kod izlaza 1 označava razlike, 2 neuspelu proveru. Na potvrđenom cilju `node scripts/mail/hosted.mts --apply <oznaka-projekta>` upisuje samo 8 predmeta, 8 sadržaja i dva prekidača bezbednosnih obaveštenja, i ponovo čita stanje. Zastanite pri neslaganju adrese projekta ili preduslova. Nakon nejasnog ishoda prvo ponovite čitanje. Za povratak primenite samo sačuvane vrednosti tih istih polja.
5. Na odobrenom testnom nalogu otvorite stvarnu poruku na telefonu. Proverite predmet, čitljivost, rok, jednokratnost, potvrdu mejla, oporavak i promenu lozinke. Uporedite zaglavlja SPF, DKIM i DMARC, vreme prijema, opciju bez učitavanja slike i isporuku preko više provajdera. Za izveštaj čuvajte samo zbirne ishode bez adrese, koda, neobrađenih zaglavlja i sadržaja sandučeta. Posle provere uklonite operativne tajne iz sesije.
