# USKOČI — interna matrica čuvanja i brisanja, 29.11.2026.
Radna specifikacija, ne aktivna politika. Ne objavljivati na sajtu. Vlasnik prihvatio predložene rokove kao osnovu uz proveru i zakonske izuzetke. Precizna mapiranja i neodobreni dodatni rokovi nisu odobrenje za DELETE.
## 15 stvarnih aktivnih obaveznih klasa DEV
| Kod iz private.retention_data_classes | Odobrena osnova / nedostajući detalj | Svrha i okidač |
|---|---|---|
| ACCOUNT_IDENTITY | do brisanja naloga | identitet, Auth i app_accounts; zatvaranje, opoziv pristupa, izuzeci samo nužni |
| PROFILE_DATA | do brisanja naloga | profil, sposobnosti i preference; proveriti stare availability tabele |
| AI_VOLATILE | 30 dana za napuštene razgovore/nacrte | od napuštanja/neaktivnosti; aktivni razgovor i povezani potvrđeni podaci nisu isto; proveriti vezu |
| NEED_PUBLIC | 30 dana za istekle zadatke bez Dogovora | od konačnog isteka/zatvaranja, ugovoreni relevantni minimum po AGREEMENT_CORE |
| NEED_SENSITIVE | precizna lokacija dok je potrebna | odmah ukinuti nepotreban pristup, brisanje nakon svrhe; utvrditi konkretan tehnički okidač i rok, obuhvat A/B |
| RESPONSES_SELECTION | 30 dana neuspešne prijave | od konačne odluke/povlačenja bez Dogovora; prihvaćeni minimum po AGREEMENT_CORE |
| PRESELECTION_QA | 30 dana bez realizacije | od zatvaranja; prihvaćeni relevantni uslovi u Dogovoru |
| AGREEMENT_CORE | 3 godine | od konačnog završetka/otkazivanja, ograničeno čuvanje dokaza; izuzetak stvarni zahtev/propis |
| AGREEMENT_MESSAGES | 1 godina | od završetka; poruke i dogovoreni mediji, tuđa prava, legal hold |
| AGREEMENT_REVIEWS | nedostaje precizan rok | opis klase kaže da se slobodan komentar briše po zatvaranju autora; reputaciona projekcija do naloga i proverena nepoveziva anonimizacija; predlog za pregled, ne aktivirati bez odluke |
| MEDIA_OBJECTS | profil do zatvaranja, nedovršeni upload 24h, dogovorni mediji 1 godina | klasifikovati bucket/objekat i referencu; ne brisati deljene objekte; potvrditi stanje svih bucket-a |
| AUDIT_SECURITY_LOGS | tehnički 30 dana; sigurnosni 90 dana | razlikovati svrhu i izvor; ne čuvati ceo payload kao bezbednosni zapis; prijave/pravni dokaz izdvojeni |
| LEGAL_CONSENT | 3 godine od zatvaranja naloga (predlog prihvaćen kao osnova) | dokaz verzije i radnje, ne ceo profil; pravni dokument bez PII može imati drugu politiku |
| COMMAND_LEDGERS | rok nije precizno definisan | idempotency i retry, payload može imati PII; predlog 30 dana za završene komande tek posle provere retry horizonta i zavisnosti; pravno relevantni minimum u odgovarajućoj klasi |
| NOTIFICATION_DELIVERY | token do isteka/opoziva/brisanja | delivery/attempt/dispatch posebno: predlog 30 dana za završene tehničke zapise uz proveru duplikata; sigurnosni 90 dana samo ako nužno; preference do zatvaranja |
## Dodatni skupovi mimo 15-klasne matrice
Rešene prijave i prigovori 3 godine od zatvaranja; izvoz 7 dana od izrade; nedovršeni upload 24h; tačna lokacija dok je nužna. Pronaći sve odgovarajuće tabele, Storage objekte, kopije u snapshot/ledger/AI/backup, email korespondenciju i podobrađivače. Rok za backup i dokaz incidenta nije potvrđen. Ne primeniti 30 dana na aktivan Dogovor. Evidentirati stvarno mapiranje svake relacije; katalog closure i katalog retention nisu ista stvar.
## Izuzeci i izvršenje
Legal hold je konkretan, nužan, pristup ograničen, sa osnovom, datumom, periodičnim pregledom i brisanjem nakon prestanka; ne generičko neograničeno čuvanje. Tri godine nisu univerzalni rok zastarelosti. Razdvojiti redovno čišćenje i brisanje na zahtev. Izuzetak mora opisati neophodnu kategoriju/podatke, ne ceo nalog. Reputacija se anonimizuje samo ako nema razumne mogućnosti ponovne identifikacije. Uskladiti ugovorne evidencije i zakonska prava drugih lica. Backup restore ne sme ponovo aktivirati obrisan nalog.
## Koraci
1. Inventar stvarnih relacija, kolona, triggera, RLS, objekata i izvršnih binding-a; proveriti digest drift i testove. Ne ažurirati hash samo da se gate otvori.
2. Dokumentovati svrhu, pravni osnov, trigger, retention period, exception rule i test za svaku klasu, dodatne skupove i copy. Rešiti neodređene rokove i potvrditi legal review.
3. Pripremiti versioned policy bez aktivacije; dry-run samo kandidati/agregati, bez PII i mutacije. Test boundary, hold, active agreements, shared media, crash retry, concurrency, export TTL i istek JWT/signed link.
4. Uskladiti closure/export kataloške veze i processor map; objaviti nepromenljive legal verzije tek po svim proverama. Zatim aktivirati samo proverene radnike, sa alarmom i auditom; postepeni batch, pauza, rollback politike (ne obećavati vraćanje stvarno obrisanih podataka). Ne brisati stvarne DEV/PROD podatke tokom pripreme.
