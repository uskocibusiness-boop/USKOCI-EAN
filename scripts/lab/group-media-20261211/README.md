# MB07 / O27 — grupne fotografije i glas

Projekat je izolovani LAB `fvyqqudqvizjrxaflhex`. Izvor nastavlja `0838907d6481eaa84b2d37cdc908dfe4194d2531` i oporavljene nekomitovane izmene prethodnog razgovora. DEV ostaje samo za čitanje.

## Izvršni ugovor

Fotografija i glas koriste postojeće grupne poruke, sekvencu, prava `group_message_visibility_v5` konkretne poruke i WI-38 invalidation. Jedan korisnik sa više mesta ne formira grupu; 1→2→1→0 stvarnih članova zadržava postojeće granice. Bivši član čita samo svoje ranije dodeljene poruke; novi član dobija istoriju samo kroz važeći O28 admission.

`private.group_media_uploads_v5` sadrži obe vrste priloga. Upload prvo dobija SQL admission, zatim obradu fotografije ili proveru AAC-LC/M4A, nepromenljivu Storage putanju, proveru bajtova i autoritativni READY. Grupna poruka i vezivanje priloga upisuju se atomski. Klijentski dnevnik čuva samo identitete pokušaja, ne fotografiju, audio ili tekst razgovora. Neizvestan ishod čita isti ključ; drugi key nije automatski pokušaj iste poruke.

DISPATCH admission traje najviše 60 sekundi (Edge budžet je 50). Storage INSERT zaključava isti upload red i odbija isteklu dozvolu. Posle isteka, READ sme proglasiti REJECTED samo kada u zasebnom čitanju posle zaključavanja ne postoji konkretan Storage objekat. Već postojeći objekat zahteva pozitivnu proveru hash-a kroz Edge. Ovo rešava trajno zaglavljen DISPATCHING bez pretpostavke da mrežni prekid znači rollback. Zatvaranje naloga blokira aktivnu dozvolu; istekla dozvola ne dozvoljava zakašneli upis.

PROCESSING admission takođe ističe posle 60 sekundi. READ, CLAIM i CANCEL tada vraćaju trajni FAILED red; zakašnjeli STAGE vraća isti terminalni receipt bez Storage putanje. Zaključavanje reda sprečava da zakasnela obrada naknadno dobije putanju i oslobađa mesto za novi pokušaj.

Storage namespace je privatan; client rolama zabranjen direktan pristup. Svako binarno čitanje potvrđuje isti nalog/sesiju, konkretan asset i message ID pre i posle Storage čekanja. Izabrani dokaz podrške ima zasebno case ovlašćenje. Export ima `ownGroupMedia`, a erasure uklanja vezu iz poruke pre upload reda i fizički Storage pre metadata brisanja. Postojeće R10 kapije ostaju aktivne; ovaj paket ne pravi privacy certifikat niti aktivira pravnu politiku.

## Reprodukcija i primena

1. `python scripts/lab/group-media-20261211/build.py` generiše tačne fajlove iz `core.sql`, `guards.sql`, snimljenih funkcija i postojećeg writer kandidata.
2. `preflight.sql`: provera projekta, praznog i nevezanog LAB-a, 15 postojećih definicija/ACL-a, odsustva ranijeg delimičnog paketa.
3. `native-replay-probe.sql`: forward → stvarni empty-data rollback → jednakost početnih funkcija → forward replay → sintetički korisnici/sesije, stvarni trigger-i/role, membership, fotografija+glas, replay/konflikt, kasni član, otkazivanje i privatnost → spoljašnji ROLLBACK.
4. Tek posle uspešne native probe `forward.sql` trajno instalira paket; `readback.sql` proverava 24 konkretna function-body hash-a, privatne ACL/RLS i stvarne R10 digest-e.
5. `rollback.sql` je samo za prazan paket. Odbija povrat ako postoje prilozi, Storage objekti ili poruke sa prilogom; nakon upotrebe ide data-preserving forward popravka.

Edge `uskoci-media` mora biti postavljen sa `_shared/groupMediaTransport.mjs` i ostalim importima. `EXPO_PUBLIC_GROUP_MEDIA=1` se uključuje samo u usaglašenom build-u nakon LAB/Edge prenosa i konkretne R10 kvalifikacije, nikada kao zamena za nju.

## Izvršene lokalne provere

`local-tests.tap` beleži 19/19 testova nakon popravki: stvarne PGlite funkcije, regprocedure identiteti i activation headcount fixture (5), transport (6), controller (8). Povezani postojeći group/media/photo/binary testovi: 134/134 PASS; postojeći voice lifecycle/recovery i četiri arhivirana M4A fixture-a: 64/64 PASS uključujući tadašnjih 6 group controller testova. Posle dodatne Android metadata popravke `voice-tests.tap` beleži 30/30 prolaza parsera i stvarnog Edge handlera sa lokalnim Auth/RPC/Storage seam-ovima. TypeScript i ciljani lint prolaze bez grešaka i upozorenja. Ovo nisu hosted SQL, JWT, Storage-byte ili phone dokazi; native izvršavanje se beleži zasebno u `native-execution.json` ako ga root zaista izvrši.

12.12.2026: dopunska PROCESSING proba prošla je na potvrđenom LAB projektu `fvyqqudqvizjrxaflhex` unutar jednog `BEGIN`/`ROLLBACK`. Privremeno zamenjeni upload RPC imao je `prosrc` MD5 `a6f9d59888bc29c7bee7543b16268227`; kompletan native behavioral fixture proverio je oba tipa priloga i zakašnjeli STAGE posle isteka. Posle ROLLBACK-a instalirani MD5 ostao je `498782a64a82e1d7e1db28a289a7c342`, a broj Auth korisnika, Storage objekata, upload redova i grupnih poruka ostao je nula. Nije bilo trajne instalacije, stvarnog binarnog prenosa niti device kvalifikacije.

12.12.2026: za već instalirani LAB cohort dodat je zaseban, jednokratni `processing-lease-forward.sql`, nastao iz istog `core.sql` kroz postojeći `build.py`. Pinned preimage `processing-lease-preimage.json` čuva tačno trenutno RPC telo, vlasnika i ACL. Forward menja samo upload RPC; ostale 23 group-media funkcije proverava prema postojećem manifestu. `processing-lease-rollback.sql` vraća tačno prethodno telo samo kada nema group-media redova ili objekata; nije plan za odbacivanje stvarnih priloga. `processing-lease-native-probe.sql` je stvarno izvršen nad LAB-om: forward → rollback → forward replay → group-media i final-runtime readback → sintetički foto/glas fixture → završni ROLLBACK. Sve provere su prošle. Naknadni read-only LAB upit potvrdio je nepromenjeni stari MD5, nula testnih redova i iste R10 digest-e. Tačan dokaz i hash izvršenog SQL-a su u `processing-lease-native-execution.json`. Trajna primena ostaje zasebna odluka root koordinatora; DEV nije menjan.

12.12.2026: root je posle ponovnog identiteta projekta i praznog-data preflight-a trajno primenio isti `processing-lease-forward.sql` na LAB kao migraciju `group_media_processing_lease_20261212`. Postflight `processing-lease-readback.sql` potvrdio je novi upload RPC MD5 `a6f9d59888bc29c7bee7543b16268227`, vlasnika/ACL, ostale pinovane funkcije i digest-e zabeležene u `processing-lease-native-execution.json`. R10 binding-i su i dalje `null`; zato grupni media build prekidač ostaje OFF do pune privatnosne/HTTP/telefonske kvalifikacije. DEV nije menjan.

## Granica poznatog privatnog audio problema

Read-only agregat DEV-a 11.12.2026: sedam FAILED i jedan CANCELLED pokušaj; svih osam `failure_reason` je NULL; poslednji neuspeh 06.12.2026. Među dostupnim fajlovima nema neuspelog S23/HONOR snimka. Bez tog snimka nije dokazan uzrok svih istorijskih neuspeha.

Dokazana je posebna, konkretna nekompatibilnost: [AOSP MPEG4Writer](https://android.googlesource.com/platform/frameworks/av/+/master/media/libstagefright/MPEG4Writer.cpp) zapisuje `com.android.version` kroz `moov/meta`, `hdlr(mdta)`, `keys` i numeričke `ilst` stavke. Parser sa osnovnog commita odbija taj `meta` pre provere audio podataka. Novi parser prima isključivo ograničenu strukturu tog metadata kontejnera, uz iste mono AAC-LC, trajanje, veličinu, uzorke, lokalne reference i granice broja box-ova. Ne dodaje metadata track ni mogućnost spoljašnjeg izvora.

`voice-compatibility.json` sadrži stvarni pre/posle rezultat, hash-eve, provereni AOSP blob i granice dokaza. Peti M4A fixture se reprodukuje skriptom `scripts/fixtures/voice-m4a/android-mdta-fixture.cjs`: metadata struktura dodata je postojećem arhiviranom audio ulazu bez promene ijednog AAC bajta ili offseta. To je sintetički container dokaz, ne snimak telefona. Stvarni Edge handler lokalno prolazi upload, hash Storage readback, READY i dvostruko autorizovano čitanje tog fajla. Negativne probe obuhvataju pogrešan handler/namespace, broj i indekse ključeva, duplikate, strukturu, nepodržan tip, locale, nevažeći UTF-8, prevelike vrednosti i truncation.

Ostale popravke pokrivaju prekid tokom finalizacije grupnog snimka, ponovno bezbedno oslobađanje native audio vlasništva, background/focus povlačenje i brisanje preuzetih audio bajtova posle privremenog upisa. S23→HONOR i HONOR→S23 ostaju fizička kvalifikacija.
