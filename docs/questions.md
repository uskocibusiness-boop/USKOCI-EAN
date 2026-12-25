# Javna pitanja uz zadatak

Zainteresovana osoba može postaviti pitanje uz vidljiv otvoren zadatak. Autor zadatka može odgovoriti jednom. Tekst je vidljiv osobama koje mogu da vide zadatak i imaju pristup prema aktuelnim pravilima i blokadama. Do 500 znakova za pitanje i 1.000 za odgovor. Za pitanja važe razmak od 60 sekundi i klizna 24 sata sa najviše deset pitanja po nalogu i tri za isti zadatak. Ista normalizovana poruka istog autora za iste uslove ne može se ponoviti ni na drugom pismu.

```ts
// POST /functions/v1/questions
const question = { requestId, taskId, version: task.version, text: 'Ima li lifta?' }
const reply = { requestId: newId, taskId, version: task.version, questionId, text: 'Da, lift radi.' }
// Odgovor servera u oba slučaja je { id: questionId }.

const page = task.questions ?? await read('questions.list', { taskId })
const next = page.length === 25 ? await read('questions.list', { taskId, before: page.at(-1).at }) : []
```

Čitanje vraća do 25 stavki od najnovije. Za sledeću stranicu prosledite originalni `at` poslednje stavke kada je prethodna stranica puna. Sačuvajte punu preciznost vremena. Svaka stavka sadrži `id, taskId, author, text, at, answer, answeredAt, canAnswer, mine`. `mine` se odnosi na autora pitanja. Pravi autor i dozvole dolaze iz proverene sesije.

Na [detaljima zadatka](../src/questions/index.tsx) najpre se vide do tri pitanja iz `tasks.get`. I prazan niz je potpun odgovor. Komanda „Prikažite još“ otkriva narednih pet. Tek pri prelasku sa 23 na 28 stavki poziva se `questions.list` sa vremenom 25. pitanja. Starije verzije servera koje izostave niz koriste tu operaciju i za prvu stranicu. Po uspešnoj objavi obnavlja se detalj konkretnog zadatka. Pri odgovoru na starije pitanje osvežavaju se i otvorene dodatne stranice.

Pri otvaranju iz obaveštenja za pitanje ili odgovor proverava se nov prikaz zadatka. Ako trenutno objavljeno pitanje nije među prvih 25, `questions.list` sa `{ taskId, questionId }` vraća najviše jedan vidljiv red. Prikazuje se samo kad se oba identifikatora poklapaju. Uklonjeno pitanje više nije dostupno. Uobičajeno listanje ostaje po vremenu, bez ponavljanja istog pitanja.

Odgovor se prikazuje ispod odgovarajućeg pitanja, uz autora i vreme. Zastavica uz pitanje i ona uz odgovor vode do odvojenih prijava podršci. Autor ne može da prijavi sopstveni tekst.

[Unos](../src/questions/editor.tsx) proverava dužinu i očigledno neprimeren sadržaj pre slanja. Pri prekidu veze čuva se samo pokušaj slanja u privremenoj memoriji sesije. Ponovljeni zahtev koristi isti tekst, verziju i identifikator. Za ranije prihvaćen upis dobija se prethodna potvrda. Ako zahtev nije stigao, ponovni pokušaj može objaviti tekst samo pod prvobitnim uslovima. Posle odjave, uklanjanja iz privremene memorije ili ponovnog pokretanja aplikacije proveriti spisak pre novog unosa. [Testovi unosa](../tests/questions/public-ui.test.mts) proveravaju i da privatna polja posla ne ulaze u zahtev.

## Zaštite

[Edge](../supabase/functions/questions/index.ts) obavlja [proveru javnog sadržaja](moderation.md) pre objave. Odgovor „Da“ se procenjuje zajedno sa pitanjem. Promena cene, osnove obračuna, broja ljudi, termina, mesta ili obima zahteva usklađivanje sa objavljenim uslovima. [Baza](../supabase/migrations/20261220073715_task_questions.sql) ponovo proverava sesiju, pravo pristupa, vidljivost, stanje i verziju posla, sadržaj i učestalost. Upis, potvrda zahteva i obaveštenje pripadaju jednoj transakciji. Delimičan izbor izvršilaca ostavlja pitanja dostupnim ako uslovi ostanu isti. Poziv za odgovor uvek zahteva aktuelnu verziju.

Blokiranje ili moderatorsko skrivanje uklanja pitanje sa odgovorom iz vidljivog spiska. Prijava sa `questionId` se odnosi na autora pitanja, a sa `answerId` na autora odgovora. Za prijavu odgovora takođe koristite ID pitanja. Izdvaja se samo prijavljena poruka.

| Ishod | Postupak u aplikaciji |
| --- | --- |
| `QUESTION_PENDING`, prekid mreže | Sačuvati tekst i ponoviti proveru sa istim telom i `requestId`. Provera ne šalje novi poziv modelu. Posle 90 sekundi nezavršen pokušaj se smatra nepotvrđenim. |
| `PUBLIC_*` | Prikazati prevedeni razlog. Zadržati tekst za ispravku. Ispravka je novi zahtev. |
| `DUPLICATE_QUESTION`, `TOO_FAST` | Prikazati postojeće pitanje ili sačekati dozvoljeno vreme. |
| `STALE`, `UNAVAILABLE` | Ponovo pročitati zadatak i pitanja. Ne slati stari odgovor na promenjene uslove. |
| `REQUEST_REUSED` | Isti identifikator je već vezan za drugi sadržaj. Proveriti prethodni ishod. |

U lokalnom okruženju nema plaćenih poziva. Za opcioni model potrebni su odgovarajuće udaljeno okruženje, `USKOCI_QUESTIONS_AI=enabled`, `USKOCI_QUESTIONS_MODEL`, serverski ključ i odobrenje istog modela u `private.model_limits`. Budžet se deli sa intervjuima i [diktiranjem](dictation.md). [TS provere](../tests/questions/) pokrivaju i nedostupnost dobavljača, a [SQL provere](../tests/database/22_questions.sql) pokrivaju prava, obnovu prihvaćenog zahteva, skrivene stavke, pragove i paginaciju. U izolovanoj bazi osam istovremenih pokušaja sa istog naloga na dva zadatka dalo je jedno pitanje i jedno obaveštenje.
