# Uklanjanje povučenih priloga i naloga

`supabase/functions/maintenance/cleanup.ts` je modul privatnog posla. Tajmer proverava pravo poziva i izvršava početni SQL prolaz pre `cleanup`. Modul nema ulaznu HTTP rutu. Aktivacija dolazi iz serverskog podešavanja. Čak i sa ispravnim ovlašćenjem korisnik ne bira putanje, naloge, odredište ili redosled.

### Poziv posle postojećeg SQL prolaza

Pri redovnom održavanju u bazi, [jednokratni poziv](alerts.md#jednokratni-poziv-iz-baze) za `maintenance` može se zasebno uključiti sa `USKOCI_MAINTENANCE_ENABLED=true`, `USKOCI_MAINTENANCE_SIGNALS=true` i `USKOCI_CLEANUP_ENABLED=true`. Potrebna je potvrđena odluka za uklanjanje već povučenih medija i naloga koji su ispunili uslove za brisanje. Proverite dospele zapise pre uključivanja. Postojeći SQL prolaz najpre primenjuje rokove i šalje poziv samo ako postoji posao. U tom režimu funkcija obavlja spoljni deo bez ponovnog pozivanja `tick`. Dve putanje za održavanje i obaveštenja imaju nezavisne rezervacije. Kvar jedne ne zaustavlja drugu.

Za upravljanje tom putanjom samo kroz bazu potreban je izričit izbor `activation='cleanup'` u uključenom privatnom redu za `maintenance`. Nijedan red nije uključen instalacijom. Ovaj izbor važi samo kada u okruženju nema nijedne od tri postavke iznad ni `USKOCI_MAINTENANCE_JOB_TOKEN`. Direktni pozivi ostaju isključeni. Za upravljanje kroz okruženje ostavite kolonu `activation` praznu (SQL `NULL`). Isključivanje reda zaustavlja prijem novih poslova. Započeti posao može da se završi.

Prilikom zatišja baza proverava najviše 256 zapisa po prolazu u potrazi za zakašnjelim prenosom posle brisanja. Kada takav prilog postoji, sledeći pokušaj proverava istu stranu dok uobičajena rezervacija ne preuzme posao.

## Ugovor

- Obavezni parametri su `enabled`, `base`, `service` i `network`. Samo `enabled === true` dopušta obradu. Na serveru se koriste `SUPABASE_URL` bez završne kose crte, servisno ovlašćenje iz serverovog okruženja i `fetch`. Dozvoljeni su standardni HTTPS domen projekta i adrese lokalnog prolaza navedene u modulu. Preusmeravanja se odbijaju.
- `signal` prekida posao iz roditeljskog poziva. `budgetMs` smanjuje gornju granicu od 15 sekundi. Jedan zahtev ima najviše tri sekunde. Skladište ima najviše 40% ukupnog vremena. Poslednjih 15% ostaje za proveru u bazi. Najviše dva para za Auth obrađuju se istovremeno. Spor zahtev ne dobija ceo preostali budžet.
- Rezultat sadrži samo brojeve `mediaClaimed`, `mediaPurged`, `authCandidates`, `authDeleted`, `authSkipped`, `completed` i `errors`. Prva četiri prate preuzimanje i odgovore servisa. Izostanak ovlašćenja za pojedinačan nalog vodi u `authSkipped`. Samo završni SQL prolaz odlučuje o `completed`. On može završiti i raniji zahtev posle prekida veze. Ove brojeve ne treba sabirati u broj uklonjenih naloga.
- Greška jedne grupe ostavlja prostor za drugu grupu. Odgovori sa ličnim sadržajem, rezervacije, identifikatori i tajne ostaju van izveštaja. U slučaju greške proverite zbirne brojeve i sledeći rezultat tajmera.

## Redosled zahteva

1. `uskoci_media_service` sa akcijom `claim` preuzima do 20 rezervacija u obliku `{path,token}`. Prihvatljive su samo jedinstvene putanje koje je izdala baza za JPEG i M4A. Poziv Storage API-ja `DELETE /storage/v1/object/uskoci-media` dobija isključivo te putanje. Posle uspešnog odgovora `purged` prosleđuje iste parove pod `batch`. SQL potvrđuje samo redove za koje rezervacija još važi i objekat fizički ne postoji. Nepotvrđeni red ostaje za sledeću rezervaciju. SQL ponovo otkriva zakašnjele prenose.
2. `uskoci_maintenance` sa akcijom `auth_work` daje do deset jedinstvenih parova `{userId,requestId}`. `requestId` je ovde jednokratna rezervacija od 30 sekundi. Broj zahteva koji se vidi u aplikaciji ne može da je zameni. Drugi prolaz preskače zauzete redove. Ako se talas prekine, ponovna obrada istog naloga dolazi na red posle jednog, dva, četiri, osam i najviše 16 minuta. Neposredno pre brisanja akcija `auth_ready` ponovo proverava stanje naloga i troši rezervaciju. Samo JSON vrednost `true` dopušta poziv Admin servisa. Ostali oblici odgovora sprečavaju poziv. O uslovima predaje odlučuje [SQL za zatvaranje naloga](privacy.md).
3. Ovlašćeni Auth Admin API dobija samo potvrđeni identifikator u `DELETE /auth/v1/admin/users/{userId}` i `should_soft_delete=false`. Odgovor koji se izgubi ne pokreće još jedno brisanje u istom prolazu. Akcija `housekeeping` potom proverava odsustvo korisnika i sesija, objekte, prigovore i ostale uslove. Ako se taj korak prekine, proveru ponavlja sledeći redovni prolaz.

RPC pozivi za ovu obradu pripadaju samo servisnoj ulozi. Posao za [push obaveštenja](alerts.md) ima poseban prekidač i zasebne potvrde. Uklanjanje medija ili naloga nikada ne poziva Expo.

## Provera bez pristupa servisima

```powershell
node --test tests/maintenance/cleanup.test.mts
```

Svi HTTP odgovori u proveri su lokalni dvojnici. Obuhvaćeni su zamenjen ili ponovljen identitet, neispravna putanja, prekid po isteku vremena, povučeno odobrenje, delimična potvrda skladišta, izgubljen odgovor Auth servisa i nastavak obrade drugog para. Provera ne izvršava brisanje na živom servisu.
