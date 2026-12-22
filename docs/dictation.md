# Diktiranje u razgovoru

U razgovoru za zadatak i radni profil osoba može da kuca ili govori. [Mikrofon](../src/dictation/index.tsx) vraća tekst i odluku o slanju. [Ekran razgovora](../src/interview/chat.tsx) koristi isti postupak slanja kao za kucanu poruku. Diktiranje ne objavljuje zadatak, ne aktivira profil i ne šalje glasovnu poruku drugom korisniku.

## Kako se koristi

1. Kada je polje prazno, na telefonu je dostupan mikrofon. Za mrežni prepis aplikacija pre prve upotrebe objašnjava [obradu glasa](../src/privacy/ai.tsx) preko Google Gemini. Ako pomoćnik još nije odobren, objašnjena su oba izbora. Izbor važi za taj nalog na tom uređaju. Može se povući u odeljku „Privatnost i bezbednost“. Isključivanje pomoćnika ukida i [izbor za diktiranje](../src/privacy/ai-state.ts).
2. Prihvatanje objašnjenja samo po sebi ne uključuje mikrofon. Osoba ponovo dodirne dugme i odvojeno daje sistemsku dozvolu za mikrofon ako je potrebna. Odbijanje sprečava snimanje.
3. [Kratak dodir](../src/dictation/gesture.ts) započinje slušanje, sledeći ga završava za slanje. Pri držanju od bar 400 ms puštanje nakon početka snimanja označava slanje. Puštanje dok još traje zahtev za dozvolu ili pokretanje mikrofona otkazuje taj dugi pritisak.
4. „Izmenite tekst“ ostavlja prepis za uređivanje. Uz čitač ekrana završetak snimanja takođe vodi na uređivanje. Prevlačenje nagore ili otkazivanje zaustavlja dalji prenos bez slanja poruke. Već preneti deo zvuka ne može se povući.
5. Za slanje je potreban konačan prepis važeće sesije posle izričite radnje. Istek vremena ili prekid ne šalje poruku. Upotrebljiv delimičan tekst može se ponuditi za uređivanje dok je ista sesija aktivna. Promena naloga, jezika ili razgovora poništava tekući unos. Aplikacija ne ponavlja diktat automatski.

## Mrežni prepis na Androidu i iOS-u

[Klijent](../src/dictation/network.ts) za `staging`, `play` i `appstore` koristi jednu WSS vezu po diktatu na istom Supabase projektu, na putanji `/functions/v1/dictation`. Identitet se proverava preko prijavljene sesije. Parametri autorizacije, novi ID pokušaja i jezik su u zaglavljima. U adresi nema parametara. Ovaj tok ne zavisi od instaliranog sistema za prepoznavanje govora i ne šalje zaseban snimak preko POST-a.

- [Snimanje](../src/dictation/capture.ts) počinje pre završetka povezivanja. [Obrada zvuka](../src/dictation/pcm.ts) koristi stvarnu frekvenciju i broj kanala uređaja. Izlaz je jednokanalni PCM16, 16.000 Hz, najmanje značajan bajt prvi, obično 3.200 bajtova na 100 ms.
- [Klijent prenosa](../src/dictation/live.ts) drži početne pakete samo u memoriji, najviše 15 sekundi zvuka. Tek po događaju `ready` kreće binarni prenos. Događaj `preview` zamenjuje ceo dotadašnji prepis. Po završetku poslednjeg paketa klijent šalje `release`. Pre završetka može poslati `cancel`. Posle otkazivanja klijent odbacuje zakašnjele rezultate.
- [Edge funkcija](../supabase/functions/dictation/index.ts) proverava sesiju i rezerviše obradu pre povezivanja sa Gemini Live. [Veza sa dobavljačem](../supabase/functions/dictation/live.ts) prenosi zvuk, jezik i podešavanja za prepis. Za srpski model dobija izabrane nazive zanimanja i mesta. Tišina i šum pretvarača sami ne prikazuju tekst. Prva privremena procena čeka sledeću izmenu ili potvrđen prepis. Iz ove funkcije ne šalju se istorija razgovora, fotografije, nalog ili položaj. Govor može sadržati ono što je osoba sama izgovorila.
- Diktat traje do 120 sekundi. Edge čeka do 10 sekundi na početak i do 10 sekundi na završetak, a klijent za svaki od ta dva koraka dopušta do 15 sekundi. Posle `release` Edge proverava završetak i važeću sesiju, pa vraća `final` do 4.000 znakova. Dostignut vremenski maksimum vodi na uređivanje, bez automatskog slanja.
- Oba srpska pisma koriste `sr-RS`. Za izbor latinice [prikaz](../src/dictation/script.ts) preslovljava samostalne srpske ćiriličke reči u novom privremenom i konačnom prepisu. Ručno kucani tekst se ne menja.
- Klijent i Edge ne prave audio-datoteku ni Storage objekat za diktat. Podaci o pokušaju i potrošnji odvojeni su od teksta. Tek kada osoba pošalje poruku, prepis ulazi u [privatni razgovor](./interview.md). Privremeni audio-podaci čiste se po obradi i prekidu. Ovo opisuje putanju u aplikaciji i na njenom serveru. Uslovi obrade dobavljača proveravaju se odvojeno.

## Podešavanje i rezervacija

Mrežni prepis zahteva udaljeni Supabase projekat, uključenu zastavicu `USKOCI_DICTATION_AI`, serverski ključ i [dozvolu u bazi](../supabase/migrations/20261221144720_model_reservations.sql). Za Live važe `private.model_limits.enabled`, `live_dictation`, model `gemini-3.5-transcribe-live` i dovoljna granica po pozivu. Edge rezerviše 4.096 + 32 × 120 = 7.936 tokena. Ako su podešeni dnevni limiti, i oni moraju dozvoliti rezervaciju. Isti identifikator ne može još jednom rezervisati obradu. Potvrđena potrošnja ažurira obračun, a nepoznat ishod zadržava rezervaciju. Rezervacija nije iznos računa dobavljača.

### Lokalna razvojna verzija

Samo `local` koristi [prepoznavanje na uređaju](../src/dictation/session.ts), bez odlaska na mrežni prepis. [Android](../modules/uskoci-dictation/android/src/main/java/expo/modules/uskocidictation/DictationModule.kt) od verzije 12 proverava lokalnu podršku. Od verzije 13 pokušava da utvrdi i instalirane jezike. Na [iOS-u](../modules/uskoci-dictation/ios/UskociDictationModule.swift) potrebna je lokalna podrška za traženi jezik i region, kao i dozvole za prepoznavanje govora i mikrofon. Posle sistemskog dijaloga aplikacija [čeka aktivni ekran](../src/dictation/foreground.ts). Ovaj tok ograničava snimanje na 30 sekundi. Ako prepoznavanje nije dostupno, ostaje kucanje. Aplikacija ne aktivira mikrofon tastature.

### Kompatibilnost sa ranijim klijentima

[Stariji protokol](../supabase/functions/dictation/handler.ts) ostaje dostupan preko POST-a. Prazno JSON telo proverava dostupnost bez zvuka i bez rezervacije. Za pojedinačno potvrđeni snimak prima se `application/octet-stream` uz zaglavlja `x-dictation-request`, `x-dictation-hz` i `x-dictation-language`. Potreban je podržan model `USKOCI_DICTATION_MODEL` usklađen sa konfiguracijom baze. Ovaj način koristi do 30 sekundi zvuka i rezervaciju do 3.008 tokena. Novi mrežni klijent ne prelazi na taj protokol kada Live nije dostupan.

## Provere

[Lokalni testovi](../tests/dictation) koriste sintetički zvuk, simulirane veze i odgovore. Proveravaju pritisak i otpuštanje, odustajanje pri povezivanju, uskraćenu dozvolu, ograničenje trajanja, prepis, prekid i promenu sesije. [SQL provera 23](../tests/database/23_dictation.sql) pokriva prethodni protokol, a [84](../tests/database/84_model_reservations.sql) i Live. Na fizičkom telefonu zasebno proveriti sistemski dijalog, prvo snimanje, kratki i dugi pritisak, spor početak mreže, prihvatanje poziva, povratak u aplikaciju i povlačenje dozvole. Lokalne provere ne mere kvalitet prepisa stvarnog glasa, latenciju dobavljača ili ponašanje mikrofona na konkretnom telefonu.
