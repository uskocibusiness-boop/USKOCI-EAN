# Diktiranje u razgovoru

[Dugme](../src/dictation/index.tsx) se koristi u oba intervjua. `onText(text)` vraća prepoznate reči u polje za unos. Korisnik ih pregleda, ispravi i tek zatim posebno šalje. Funkcija nema putanju do objave zadatka, aktivacije profila ili slanja glasovne poruke drugoj osobi.

## Na telefonu

Na Androidu 12 i novijem [lokalni modul](../modules/uskoci-dictation/android/src/main/java/expo/modules/uskocidictation/DictationModule.kt) proverava da li postoji sistemsko prepoznavanje na uređaju. Otvara samo servis za rad na uređaju. Samo podešavanje prednosti za rad bez mreže pojedine implementacije mogu zanemariti. [Android SpeechRecognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer), [RecognizerIntent](https://developer.android.com/reference/android/speech/RecognizerIntent)

Na Androidu 13 i novijem aplikacija proverava instalirane jezike bez preuzimanja dodatnih paketa. Na verzijama 12 i 12L nedostupnost jezika može postati poznata tek pri pokretanju. Podrška zavisi od uređaja i instaliranih jezika. [Android RecognitionSupport](https://developer.android.com/reference/android/speech/RecognitionSupport)

Kada nedostaju modul, podrška ili jezik, lokalna verzija nudi uputstvo za unos tastaturom. Ako tastatura ima sopstveni mikrofon, način obrade određuju tastatura i njena podešavanja. USKOČI ga ne pokreće automatski. Odbijena dozvola, prekid govora, napuštanje razgovora ili odjava ne šalju zvuk dalje.

## Opcioni mrežni prepis

Mrežni prepis je podrazumevano isključen. Lokalna aplikacija ne proverava dostupnost mrežnog prepisa. Isključen [Edge servis](../supabase/functions/dictation/index.ts) odgovara na proveru dostupnosti bez poziva dobavljaču. Za aktivaciju su potrebni udaljeno Supabase okruženje, `USKOCI_DICTATION_AI=enabled`, `USKOCI_DICTATION_MODEL`, serverski ključ i isti omogućeni model sa podrškom za zvuk u `private.model_limits`. Pre aktivacije proveriti važeće uslove dobavljača, obaveštenje o privatnosti, prenos podataka i stvarnu cenu.

Ako jezik nije dostupan na uređaju, udaljena verzija može ponuditi poseban izbor snimanja. Zvuk se snima do 30 sekundi kao 16-bitni jednokanalni PCM u memoriji. Za slanje Google Gemini servisu potrebna je zasebna potvrda. Lokalna datoteka i Storage objekat se ne prave. [Expo AudioStream](https://docs.expo.dev/versions/latest/sdk/audio/#useaudiostreamoptions)

1. Provera dostupnosti šalje `POST /functions/v1/dictation` sa kratkim JSON telom i dobija `{available: boolean}`. Nema rezervacije.
2. Tek posle potvrde šalje se `application/octet-stream` sa zaglavljima `x-dictation-request` za novi UUID, `x-dictation-hz` za frekvenciju uzorkovanja i `x-dictation-language` za jezik. Dozvoljeno je 8.000, 16.000, 22.050, 44.100 ili 48.000 Hz. Edge proverava ulaz, sam pravi WAV zaglavlje i šalje samo zvuk i kratko uputstvo za prepis. Rezultat je `{text: string}`.
3. [Baza](../supabase/migrations/20261220074611_dictation.sql) pre slanja proverava sesiju i rezerviše iz istog dnevnog ograničenja kao kod intervjua i pitanja. Zaokružuje trajanje naviše do sledeće cele sekunde. Proračun koristi 32 tokena za sekundu zvuka i dodatnu procenu od 2.048 tokena za uputstvo, ograničeni odgovor i ostali trošak. Najduži unos rezerviše 3.008 tokena. Ovo je procena za ograničenje potrošnje. Konačan račun zavisi od modela i tarifa dobavljača. [Google Gemini Audio](https://aistudio.google.com/docs/audio)
4. Čuvaju se samo identifikatori pokušaja i naloga, vremena i podaci o potrošnji. Nepoznat ishod zadržava rezervaciju. Isti zahtev ne može ponovo pokrenuti obračun. Nema automatskog ponavljanja ni naknadnog preuzimanja teksta iz baze. Posle greške kucani tekst ostaje korisniku. Privremeni baferi aplikacije brišu se nakon završetka ili odustajanja. Politika obrade dobavljača se proverava odvojeno.

[Provere](../tests/dictation/) koriste sintetički zvuk i simulirane odgovore. [SQL ugovor](../tests/database/23_dictation.sql) se izvršava u izolovanoj transakciji. Provereni su prekid, odjava, kasni odgovor, nedostupan jezik, višestruki dodir, neispravni podaci, zabrana duplih poziva, ograničenje trajanja i zajednički budžet. Android debug paket se izgradio sa modulom. Kvalitet stvarnog govora po uređaju i jeziku i prepis preko živog dobavljača nisu izmereni.
