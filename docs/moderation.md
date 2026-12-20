# Provera javnog teksta

[Zajednički modul](../supabase/functions/_shared/moderation/index.ts) proverava pitanje, odgovor, komentar uz ocenu, javni opis zadatka i biografiju. Ne upisuje podatke. Samo `ALLOW` uz razlog `OK` može nastaviti ka objavi. `BLOCK` traži uklanjanje spornog sadržaja. `REVIEW` ostavlja tekst neobjavljenim do razjašnjenja. Sam rezultat provere ne otvara slučaj podršci.

| Funkcija | Namena |
| --- | --- |
| `checkPublicText(text)` | Lokalna provera kontakta, linka, precizne adrese, ulaska u objekat, ličnih podataka, pretnje, uvrede, opasnog ili regulisanog posla. |
| `scrubPublicText(text)` | Uklanja osetljive delove iz pomoćnog prikaza ili ograničenog konteksta. Original se zasebno proverava. |
| `moderatePublic(input, transport?)` | Dodaje vrstu sadržaja, jezik, tržište i valutu. Odgovor se poredi sa prethodnim pitanjem i stvarnim uslovima. |
| `private.public_text_reason(value,kind)` | SQL provera neposredno pre upisa. Vraća `NULL` ili razlog za zaustavljanje. `private.assert_public` koristi isti razlog u grešci `PUBLIC_*`. |

Za poruku korisniku postoji `reasonText(language, reason)` u [prevodima](../supabase/functions/_shared/moderation/messages.ts). Dostupni su srpski na oba pisma, bosanski, hrvatski, slovenački, makedonski, albanski i engleski. Intervju na posebnom mestu prima privatnu lokaciju. Javna polja se i dalje proveravaju nezavisno.

## Odgovornost servera

Model nije potreban za nedvosmislen dozvoljen ili zabranjen sadržaj. Nejasnu izjavu može proveriti najviše jednom ako domaćin izričito ponudi transport i rezervacija uspe. U proveru odgovora ulaze javno pitanje, tekst odgovora, skraćeni provereni delovi javnog opisa, iznos, osnovica, termin, trajanje, broj ljudi i način rada. Tačke, pristupne napomene, nalozi i fotografije nisu deo zahteva. Za ostale provere šalju se samo jezik, vrsta i sam proveravani tekst.

Neispravan odgovor modela, izostanak završetka generisanja i nedostupna usluga ne mogu potvrditi objavu. Lokalna zabrana ostaje na snazi. Ako nema pouzdanog obračuna tokena posle slanja, rezervacija ostaje zauzeta. Poruke o grešci ne prepisuju odgovor dobavljača.

Pravila mogu grešiti kod dvosmislenih rečenica, prikrivenih kontakata ili novih lokalnih izraza. Osoba zadržava unos za ispravku i može prijaviti objavljeni sadržaj. [Provere zajedničkog modula](../tests/moderation/) koriste sintetički tekst i simulirani odgovor, uključujući svih 323 početna naziva i njihove dodatne nazive. [Pravila za javna pitanja](questions.md) dodatno štite uslove konkretnog zadatka.
