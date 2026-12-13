# Kontinuitet posle zamene radnog okruženja — 13.12.2026.

Tokom čekanja obaveznog Supabase migration dijaloga izgubljeno je prethodno izvršno okruženje. Novi exec-server je najpre vraćao 502, zatim je radio sa praznim novim diskom; originalni radni direktorijum nije vraćen. Rad je nastavljen novim klonom proverene GitHub grane sa checkpointa `c8e85d42f4def03667911eb7592825275b86f94b`.

Taj checkpoint već čuva naše `8eaeea274` i `ec5aaee3` rezultate kao deo istorije i usaglašava ih sa kanonskim `need-retention-20261213` izvršiocem. Stari paralelni `task-retention` nije ponovo uveden. Novi materijal ovde je **neaktivni istorijski oporavak**, namenjen sledljivosti nalaza, ne instaliranju ili novoj kvalifikaciji.

- `superseded-o10-native-recovery.json`: pun sadržaj devet oporavljenih source/test/doc/log fajlova nekadašnjeg 776 kvalifikatora; sačuvani JSON odgovara Git blobu `4a7b220c2fbd99775c6dd6153602d0022ba45e75` i SHA-256 `48450d1e2061747293bb4508bad4e2c16db78920f62ee1541401729d7492ea27`. Poreklo je tačan raniji patch nad Git osnovom, ne čitanje izgubljenog diska. Ta ispravka više nije potrebna kanonskom kvalifikatoru.
- `task-media-history-recovery-20261213.zip`: osam istorijskih fajlova i manifest, svi pod neaktivnim prefiksom; SHA-256 `b5cd0213e8a037a87f4e52617e3ea42e892d93842665e2126c3543d0e958818b`. Njegov zaseban manifest navodi nepotpun oporavak i fajlove koji nisu byte-verno dostupni. Ne koristiti ga kao izvršni paket niti vraćati export-worker owner.
- `r53-activation/`: oporavljivi izvori i potpuna evidencija granica pravne/tehničke pripreme. Stari reference-forward sa privremenom tabelom ostaje istorijski izvor; novi čisti DML naslednik pripada postojećem `final-runtime/activation` paketu i pregledan je zasebno.

Posle povratka okruženja nisu ponavljani puni CI ili stari završeni zahvati. Originalni uspešni c8 native artifact i završni APK artifact preuzeti su ponovo iz GitHub Actions i provereni. Stvarna R53 LAB objava potvrđena je novim read-only upitom; SQL006/integral migracija tada nije bila primenjena. Novi provereni readback i konačan status primene pripadaju centralnom planu i odvojenim hosted dokazima, ne ovom istorijskom oporavku.
