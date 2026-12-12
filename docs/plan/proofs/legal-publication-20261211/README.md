# Javna pravna dokumenta — provera sadržaja 11.12.2026.

Sva četiri javna HTTPS dokumenta vraćaju **200**, prikazuju **Verziju 1.0**,
imaju `robots=index,follow` i nemaju vidljivu oznaku nacrta. To ispravlja raniji
zaključak da se objava nije mogla proveriti. Javna objava i spremnost verzija za
prihvatanje u aplikaciji ostaju zasebne činjenice.

Prvi sačuvani odgovori i njihovi SHA256 su u `readback.json`; ponovljeni odgovori
su u `repeat-read/readback.json`. Oba kompleta čuvaju stvarno primljene bajtove.
Nijedan sajt, pravna SQL verzija, procesorska mapa ili retenciona polisa nije
izmenjena ovom proverom.

## Zašto se HTTP hash menja

`python docs/plan/proofs/legal-publication-20261211/analyze-publication.py`
ponovljivo poredi isključivo sačuvane odgovore. `stability-readback.json` beleži
rezultat za svaki dokument. U sva četiri slučaja svi ostali bajtovi su identični
nakon sledeće dve, usko određene transformacije:

1. Cloudflare menja XOR ključ u `data-cfemail` i u fragmentu
   `/cdn-cgi/l/email-protection#...`. Dekodirani javni kontakti i mailto upit
   ostaju isti. Prvi hex bajt je ključ, ostali bajtovi se XOR-uju njime i čitaju
   kao UTF-8. Stvarni skript sa ovog sajta sačuvan je kao
   `cloudflare-email-decode.min.js`, sa URL-om i hash-em u
   `cloudflare-decoder-readback.json`. To odgovara javno dokumentovanoj
   [Cloudflare transformaciji](https://developers.cloudflare.com/waf/tools/scrape-shield/email-address-obfuscation/).
2. Prvi odgovor sadrži jedan tačno određen Cloudflare analytics `<script>` sa
   završnim novim redom, ukupno **367 bajtova**; drugi ga nema. Analyzer uklanja
   samo taj tačan fragment. Ne uklanja druge skripte, proizvoljne ID-jeve,
   sadržaj, razmake ili stilove. Razlog različitog isporučivanja analytics
   skripta nije utvrđen.

Poređenje samo email transformacije zato nije dovoljno za identičan hash celog
HTML-a. `*-decoded-main.txt` dodatno čuvaju jednak tekst glavnog sadržaja sa
stvarnim javnim kontaktima. Stabilnost je dokazana između ovih odgovora; ona
ne pretpostavlja da se stranice ubuduće neće menjati.

**Komparativni normalizovani hash nije pravni source hash.** Ne sme se automatski
upisati kao `private.legal_document_versions.content_sha256`. Za identitet
odobrenog dokumenta treba vezati stvarni kanonski izvorni artefakt i njegovu
verziju; promenljivi Cloudflare odgovor sam po sebi nije taj artefakt.

## Kontinuitet vlasničkih odluka

Postojeća odluka vlasnika O-09/O-10 i dopuna centralnog plana od 05.12.2026.
ostaju sačuvane. Sva četiri `docs/legal/*.html` fajla i dalje imaju prethodno
evidentirane hash-eve odobrenog izvora `c87365a31`. Međutim, javni dokumenti su
sadržinski noviji od tih fajlova; `text-comparison.json` i sačuvani `*-text.diff`
to dokazuju za sva četiri dokumenta.

To nije dokaz da novija javna verzija nije odobrena. Nedostaje tačno povezivanje
novijeg kanonskog artefakta sa njegovim postojećim odobrenjem. Raniji novembarski
karantin i oznake nacrta ne poništavaju kasniju vlasničku odluku. Novi podaci su
zabeleženi u `scripts/lab/final-runtime-20261211/legal-approval-continuity.json`,
bez brisanja stare odluke i bez sintetisanja nove saglasnosti.

Objavljeni Uslovi vezuju primenu za početak javnog pružanja usluge kroz
aplikaciju. U ova četiri teksta nije identifikovan kalendarski datum stupanja
na snagu. Javni tekstovi zasebno opisuju stanje pre javnog lansiranja.

## Poređenje sa sadašnjim izvršnim ugovorom

Poređenje se odnosi na snimljeni LAB izvor u
`scripts/lab/fresh-install-20261211/source/current-application.sql`, njegov
`reviewed-source.json`, izvršne dokaze navedenih paketa i klijentski izvor na
checkpointu `e3869b9f961d75e595752f3ce98c42f6d06c3d54`. Iz opisa funkcije na
sajtu ne izvodi se zaključak da je ona već aktivirana ili fizički proverena.

| Oblast | Objavljeni sadržaj i stvarna tehnička granica | Izvor izvršnog dokaza |
|---|---|---|
| Relevantnost i distribucija | Uslovi opisuju potvrđenu uslugu, način/područje rada, sposobnosti, termin i bezbednosne uslove. Privatno/poslovno svojstvo nije kriterijum preporuke; prvo izdanje nema plaćeno rangiranje. CITY/M01 je primenjen. SQL-M02 sa publikacionim trenutkom i ravnopravnom distribucijom je odvojen rad u toku; prisustvo pravnog teksta ne kvalifikuje njegov izvršni tok. | `scripts/lab/matching-integral-20261211/`; `scripts/lab/distribution-integral-20261211/README.md`; `private.worker_need_fit_v1` u aktuelnom capture-u. |
| Svojstvo pružaoca | Uslovi sada jasno opisuju izjavu za svaku uslugu, UNKNOWN bez podrazumevanog PRIVATE, izjavu u prijavi, vidljivost naručiocu i očuvan raniji snapshot. Aktuelni SQL koristi kategorijski `provider_service_capacity_snapshot_v1`, a klijent prosleđuje potvrđenu reviziju. To je sadržinski novije od starog HTML-a. | `public.rpc_get_application_provider_capacity_v1`, `private.provider_service_capacity_snapshot_v1`; `src/data/applicationComposerDraftMemory.ts`, `src/data/applicationSelectionClientService.ts`, `src/data/candidateClientService.ts`. |
| Grupne i privatne fotografije/glas | Politika opisuje poruke, fotografije, glas i konkretno članstvo u grupi. Novi SQL/Edge/client ugovor vezuje čitanje za stvarnu poruku i dozvolu člana. Grupni klijentski UI i dalje zahteva eksplicitni `EXPO_PUBLIC_GROUP_MEDIA`; bounded native dokaz nije fizička reprodukcija zvuka ili stvarna Storage HTTP kvalifikacija. | `scripts/lab/group-media-20261211/`; `src/ui/groups/GroupMediaUI.tsx`; `scripts/lab/final-runtime-20261211/lifecycle/native-execution.json`; `lifecycle/LOCAL_HTTP.md`. |
| AI i geografija | Objavljeni tekst razlikuje izričito traženu AI analizu od samog dodavanja fotografije i zahteva korisničku potvrdu predloga. Precizna privatna lokacija pripada autorizovanom Dogovoru; REMOTE je odvojen. Aktuelni izvor čuva potvrđeni pin i relevantne privatne projekcije. Stvarna Gemini/LocationIQ isporuka zavisi od odobrene spoljašnje konfiguracije. | `supabase/functions/_shared/confirmedPinEvent.ts`, `src/data/productionLocationResolver.ts`; `docs/plan/proofs/lab-runtime-config-blockers-20261211.md`. |
| Auth i punoletstvo | Stranice navode 18+ i opcione spoljne prijave kada su dostupne. Server ima ugovor punoletstva; obična registracija i Google tok imaju iste pravne gates. Izolovani Mailpit/GoTrue driver proverava stvarne postojeće klijentske tokove zasebno; njegov pripremljeni izvor nije dokaz da su javni SMTP ili Google konfiguracija kvalifikovani. | `scripts/lab/auth-integral-20261211/`; `src/data/googleAuthClientService.ts`; `lifecycle/local-http-auth.cjs`; `lifecycle/LOCAL_HTTP.md`. |
| Retencija | Četiri glavna ranije odobrena roka ostaju 30 dana / 3 godine / 1 godina / 7 dana. Novija politika detaljnije razdvaja tehničke i bezbednosne logove, podršku, nedovršene upload-e, pravne potvrde i izuzetke. Izvršni retencioni adapter je trenutno `P3_AI_ABANDONED_UNBOUND_V1`; taj adapter i jedan kvalifikovani razred ne dokazuju sprovedene rokove svih ostalih klasa. Stvarna aktivna polisa/readiness pečat ovim proverama nisu uspostavljeni. | `private.retention_execution_binding`, `private.execute_retention_job`; `scripts/lab/final-runtime-20261211/lifecycle/retention-probe.sql` i `native-execution.json`; javna Politika, odeljak 6. |
| Izvoz i zatvaranje | Javni tekst razlikuje podnet zahtev od dovršenog brisanja, deljene poslovne podatke i uske dokumentovane izuzetke; tehnički zastoj nije sam po sebi pravni osnov trajnog čuvanja. Instalirani closure paket dodaje grupne objekte i scope-hold, a overflow izvoza ima autoritativan ishod. Stvarni Auth/Storage HTTP lanac je zaseban izolovani CI dokaz; nije zamenjen SQL brisanjem managed Storage redova. | `scripts/lab/export-outcome-20261211/native-execution.json`; `scripts/lab/final-runtime-20261211/lifecycle/native-execution.json`; `lifecycle/local-http-media.cjs`. |
| Obrađivači i spoljne usluge | Sajt opisuje Supabase, Gemini, prijavne provajdere, LocationIQ, Expo/FCM/APNs, Cloudflare i poštanske servise. To je opis objavljene namere/obrade; nije readback stvarne serverske konfiguracije ili objavljene mape obrađivača u SQL-u. Njihove regione, DPA, rokove i dostupnost treba povezati sa konkretnom konfiguracijom, bez kopiranja tajni u aplikaciju. | `public.rpc_get_processor_map_status`; `src/data/processorMapClientService.ts`; postojeći runtime-config-blockers dokaz. |
| Besplatno prvo izdanje | Objavljeni Uslovi zadržavaju besplatno otvaranje naloga, objavljivanje, prijavu i Dogovor bez provizije platforme. Ova provera ne uvodi naplatu ili novu funkciju. | Javni Uslovi, odeljak 6; postojeći `REQUESTER_SELECTION_V1` sistemski reference seed. |

Ovo je poređenje objavljenog sadržaja sa poznatim tehničkim ugovorom. Nije
ponovna opšta pravna revizija, potvrda svih navedenih eksternih usluga ili dokaz
konačnog puštanja proizvoda.

## Ispravka korisničke poruke

Postojeći kod `LEGAL_DOCUMENTS_NOT_PUBLISHED` ostaje neizmenjen, kao i SQL
readiness, revizioni/hash uslovi, registracioni uslovi i ledger prihvatanja.
Tri postojeća korisnička prikaza sada objašnjavaju da prihvatanje trenutno nije
dostupno, umesto da tvrde da javni dokumenti nisu objavljeni:
`src/ui/auth/authCopy.ts`, `src/data/legalClientService.ts` i
`src/ui/legal/LegalDocuments.tsx`. Relevantni postojeći Auth/legal testovi su
prošli **21/21**, sačuvani u `legal-copy-tests.tap`; nisu dodavani testovi koji
samo ponavljaju novu rečenicu.
