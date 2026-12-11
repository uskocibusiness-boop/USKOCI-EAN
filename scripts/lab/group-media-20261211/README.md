# MB07 / O27 — grupne fotografije i glasovne poruke

Ovaj paket nastavlja postojeći grupni razgovor. Fotografija ili glasovni snimak postaje jedna poruka u istom grupnom sekvenceru, sa istim istorijskim pravima čitanja, vidljivošću pojedinačnih poruka i postojećim signalima za osvežavanje. Privatni razgovor Dogovora zadržava svoje postojeće vlasnike i protokole.

## Izvršni status i granice dokaza

- Cilj je isključivo LAB `fvyqqudqvizjrxaflhex`. DEV `leqcwgzvjsxugfgzdmth` ostaje read-only.
- `forward.sql`, `rollback.sql`, `readback.sql` i `native-rollback-probe.sql` nastaju offline komandom `python3 scripts/lab/group-media-20261211/build.py`.
- Većina preimage-a je svež, read-only LAB snimak koji je dostavio root; nalazi se u `live-preimage.json`.
- `inbox-preimage.json` je za sada izdvojen iz tačnog checkpoint SQL izvora `8b2884e`, uz očuvane CRLF bajtove tela. Oznaka porekla izričito traži svežu LAB potvrdu pre primene. Native preflight odbija nepodudaranje definicije, vlasnika ili ACL-a.
- Ovaj direktorijum **sam po sebi nije potvrda da je paket primenjen na LAB-u**, da je izvršen njegov native probe ili da je završen stvarni prenos binarnih fajlova. Root upisuje rezultat stvarnog izvršenja zasebno.
- Klijent izlaže komande samo u buildu sa `EXPO_PUBLIC_GROUP_MEDIA=1`. Flag se uključuje tek nakon uparene SQL/Edge primene i odgovarajuće kvalifikacije. Isključen flag ne učitava native recorder/player/picker.

## Celovit funkcionalni tok

| Površina | Ponašanje |
|---|---|
| Fotografija | Postojeći native picker, sanitizacija na Edge-u, JPEG bez izvornih metapodataka, do 1600 px i 5 MiB posle obrade. Ulaz je najviše 10 MiB. Jedna fotografija po poruci. |
| Glas | Postojeći native recorder, AAC/M4A provera, najviše 4 MiB i 5 minuta; isti audio arbitar i playback engine. Držanje/puštanje šalje, screen reader i izbor preslušavanja traže eksplicitno slanje. Dosegnuti maksimum trajanja zahteva pregled. |
| Trajni oporavak | Pre prvog prenosa čuva se samo identitet account/group/request/kind. Nema fotografije, audio sadržaja ili teksta poruke u journalu. Nepotvrđena poruka ponavlja isti identitet. Tekstualni nacrt ostaje samostalan. |
| Nepoznat Storage ishod | Jedan nepromenljiv POST. Pozitivan readback istog path/hash/size/MIME potvrđuje STORED. Izostanak odgovora nije dokaz neuspeha. SQL `EXPIRE` može posle roka potvrditi odsustvo uz isti ledger lock koji koristi prvi Storage INSERT. |
| Otkaz prenosa | CANCEL za novi ključ pravi tombstone pre zakasnelog CLAIM-a. CANCEL koji dobije ledger lock pre prvog INSERT-a trajno odbija taj INSERT. `CANCELLING` ostaje vidljiv i u journalu dok se postojeći objekt ne proveri ili SQL ne potvrdi bezbedan negativni ishod. |
| Poruke inbox | Postojeći `rpc_list_my_conversations_v1` prepoznaje PHOTO/VOICE iz tačno vezanog READY asset-a. Isti DTO i postojeći prikaz daju „Fotografija” ili „Glasovna poruka”; privatna projekcija ostaje ista. |
| Grupa | Jedan Worker sa više pokrivenih mesta ne otvara grupu. Dva različita izabrana naloga je otvaraju. Jedan preostali član može da nastavi; sa nula aktivnih članova i Naručilac dobija read-only. |
| Istorija | O28 daje raniju dozvoljenu istoriju pri prvom prijemu naloga. Izostavljen grant zbog blokiranja ne dopunjava se naknadno. O29 čuva završene članove do konačnog kraja grupe. Bivši član ne dobija nove poruke. |
| Privatni binarni sadržaj | Samo service RPC posle žive sesije i tačnog group/message/asset granta. Posle Storage await-a autorizacija se ponavlja. Direktni client pristup grupnim namespace-ovima u oba privatna bucket-a je zabranjen. |

`group_media_uploads_v5` je jedini novi ledger za oba tipa priloga. Unos je ograničen po nalogu, uključujući novi cancel-before-claim tombstone; otkaz već postojećeg pokušaja ostaje dozvoljen. Najviše šest nerešenih priloga pripada jednom grupnom toku. Pri zatvaranju ili promeni naloga native snimanje i playback se povlače, dok se nerešen trajni identitet ne briše zbog obične navigacije.

## Privatnost, izvoz i podrška

Nova tabela pripada postojećoj `MEDIA_OBJECTS` klasi i postojećoj inventuri redakcije. Izvoz dodaje samo metadata sopstvenih grupnih priloga; ne isporučuje sirove bajtove, Storage putanju ili internu SHA kolonu. Grupna poruka gubi vezu ka prilogu u postojećoj redakciji poruke.

Nerešen stvarni dispatch blokira zatvaranje. Oporavljen negativni ishod ima konačan SETTLED/REJECTED zapis; ne oživljava se istim ključem. Za normalno brisanje Storage objekta postojeći closure izvršilac mora imati stvaran EXECUTING plan, tačnu DISPATCHED STORAGE_DELETE akciju i važeće tekuće vezivanje. Izabrani Support ili drugi zaštićeni dokaz ostaje zaštićen.

Support preuzima **tačno izabrani GROUP_MESSAGE**. Njegov snapshot sadrži ograničenu PHOTO/VOICE metadata i hash dokaza. Media reference pripada konkretnom slučaju i njegovoj verziji. Pristup slučaju ne daje pristup ostatku grupe. Voice dokaz koristi isti provereni binarni endpoint i audio vlasnika; autor/operator se ponovo proverava posle čitanja bajtova.

Paket ne stvara privacy/retention/export odluke, seal ili sertifikat. Root mora spojiti `privacy-source-signatures.json` sa ostalim paketima u postojeće source/program digest vlasnike. Postojeći `group_member_v5`, `group_can_send_v5`, reader/receipt/writer i inbox zavisnosti takođe treba obuhvatiti završnom proverom izvornog grafa. Promenjeni katalog, schema i source prirodno zahtevaju novu kvalifikaciju postojećih vezivanja.

## Native rehearsal i rollback

Native proba koristi stvarne PostgreSQL role, `auth.sessions`, constraint-e, trigger-e i postojeće javne RPC-ove. Sintetički Auth fixture ima eksplicitni boolean `adult_self_attested_v1:true`. Proba obuhvata:

1. Stvarni prijem različitih Worker naloga i ciklus 1→2→3→2→1→0, PHOTO/VOICE sekvence, replay i odbijanje promene već prihvaćene komande.
2. Istorijski i strani član, pogrešnu sesiju, readonly nakon poslednjeg izlaska i vlasnički izvoz.
3. Dispatch pre roka, istek bez objekta, kasni INSERT, CANCEL bez objekta i postojeći metadata objekt koji sam ne dokazuje READY/REJECTED. Vreme se pomera samo na sintetičkom ledger redu.
4. Stvarni CREATE/REPLY Support tok: izabrana fotografija, odbijeni neizabrani voice i strani autor slučaja, zatim voice odobren tek posle eksplicitnog dodavanja dokaza. Proverava se i zaštita izabranog dokaza od redakcije.
5. `ROLLBACK TO SAVEPOINT` uklanja sve fixtures. Zatim se izvršava **stvarni sadržaj rollback.sql**, proveravaju originalne definicije/ACL i sva četiri početna schema/source/erasure/export digest-a, pa se isti forward ponavlja sa postflight proverom. Spoljašnji `ROLLBACK` ostavlja LAB neizmenjenim.

Ovo je SQL i metadata dokaz. Storage fixtures su samo DB metadata; proba ne potvrđuje stvarnu binarnu obradu, JWT/HTTP Edge tok, rad na telefonu ili korisnički legalni izvoz/brisanje.

Samostalni rollback odbija sve prihvaćene ili nerešene grupne medije i pripada samo praznoj primeni ovog paketa. Pre njegove upotrebe posle rootovog zajedničkog digest spajanja mora se uskladiti i taj spoljašnji digest paket. Za postojeće korisničke priloge potreban je očuvavajući forward repair.

## Lokalna kvalifikacija

`local-tests.tap` beleži **184/184 PASS**, bez fail/skip/todo: postojeći group i private voice tokovi, novi SQL/Edge/controller/mounted testovi, privatni photo cache, binarni rokovi, postojeći admission i Support/inbox lifecycle. `sql-final-tests.tap` ponavlja **6/6** SQL testova posle poslednje dopune constraint-a. `handler-final-tests.tap` beleži **24/24**, uključujući dva dodatna testa stvarnog `uskoci-media/index.ts` handlera za grupni PHOTO i arhivski AAC/M4A: stvarna sanitizacija/parser, tačan Auth/session/RPC prenos, jedan POST, hash/size/MIME readback i dva autorizaciona čitanja. `controller-final-tests.tap` beleži **13/13**, uključujući dodatni mounted dokaz da prekid audio fokusa čuva snimak za eksplicitni pregled i ne šalje ga sam. Ukupno je provereno **187 različitih testova**; ponovljeni podskupovi ne sabiraju se kao novi testovi. `typecheck.log` i `lint.log` beleže zasebne provere bez TypeScript ili ESLint grešaka.

Native result, svež inbox preimage, stvarni Edge deploy/readback, upareni flag-on APK, pravi PHOTO/M4A prenos na dva fizička naloga/uređaja i završni privacy režim ostaju zasebni dokazi. Samsung/HONOR M4A problem se ne proglašava rešenim iz parser/mocked-native testova.
