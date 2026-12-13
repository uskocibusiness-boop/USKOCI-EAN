# Neaktivna arhiva R53 activation dopune posle gubitka diska

Ovo je oporavak rada koji nije bio push-ovan nakon checkpoint-a `ec5aaee3854382a286c3d605f8c2e31e7597070a`. Stari izvršni disk postao je nedostupan; prvobitno čitanje vratilo je 502, a kasniji novi proces nije našao stari repo. Koordinator je potom ponovo klonirao aktuelni repo.

**Ova arhiva nije aktivna implementacija, novi runtime dokaz ili nalog za izvršavanje SQL-a.** Aktivne putanje nisu menjane. Nisu napravljeni Git tree/commit/ref, nije rađen push i nije kontaktirana ili menjana hosted baza tokom ovog oporavka. Novi HEAD `c8e85d42f4def03667911eb7592825275b86f94b` i njegovi postojeći `need-retention` / `terminal-retention-integral` vlasnici imaju prednost nad istorijskim imenima/redosledom u obnovljenim dokumentima.

## Šta je sačuvano

Pod `recovered-files/` očuvana je prvobitna putanjska struktura šest izvora:

- Postojeći retention kandidat sa svih 15 R53-povezanih pravila i tehničkih opisa.
- Njegov read-only coverage SQL.
- Dopuna postojećeg final-runtime README-a.
- Activation README, generator `build.py` i uska provera `verify.cjs`.

Obnovljeni su iz tačne GitHub baze i vidljivih prethodnih edit poziva, ne iz rezimea. Svaki je dodat kao GitHub blob, zatim povučen nazad i upoređen po SHA-256. Blobovi sami nisu promena grane. GitHub path/blob mapu sadrži `recovery-manifest.json`.

## Minimalni 15-class seed jeste byte-identičan

Generator ima zaseban AST prefiks koji četiri reference SQL fajla proizvodi samo iz potvrđenih 15 klasa i njihovih opisa. `recover-reference-only.py` izvršava samo taj lokalni prefiks, bez punog izgubljenog capture-a i bez DB veze.

Dobijeni forward i rollback **tačno odgovaraju SHA-256 vrednostima zabeleženim pre gubitka diska**:

| Datoteka | SHA-256 |
| --- | --- |
| `reference-forward.sql` | `b8e65cc02c9b36d1b8cd4a9e48f0f81a30868706673e38a0a3476dd0f9cdd704` |
| `reference-rollback.sql` | `c698b6655b0ebf5fae8a8eac9e107b98524a805dcb288afc8a9136f93af4f3f1` |

Ovaj istorijski kandidat popunjava samo postojeći `private.retention_data_classes`, bez nove trajne tabele, funkcije, retention politike, processor mape ili source binding-a. Sadrži `CREATE TEMP TABLE` za preimage, pa nije čist DML za kanal `execute_sql`; ova istorijska kopija se ne menja i ne izvršava. Koordinator je zatražio mali zasebno pregledani naslednik sa lokalnim DO promenljivama i bez stvaranja/brisanja objekata. Kandidat upoređuje 15 klasa sa oba kataloga, traži tačan LAB/PG17/ACL/RLS i zatvorene policy/source veze, odbija drugačiji inventar i čuva replay vremenske oznake. Nema promene ili vraćanja novijih O10 vlasnika.

To je minimalan izdvojen kandidat koji se može pregledati za aktuelni c8 kohort. Pre eventualnog preuzimanja u aktivni owner treba proveriti stvarno sadašnje stanje i sačuvati novi preflight. Byte-identitet izvora nije dokaz da je DML primenjen ili da novi runtime zadovoljava stare uslove.

## Dokazi koji nisu potpuno oporavljeni

Puni izvorni `read-only-20261213.json` nije dostupan: istorijski tool izlaz sadržao je skraćen deo 76-dataset capture-a. Zbog toga nisu izmišljeni originalni kompletni manifest, export preview, lokalni proof i hosted readback wrapper sa nepoznatim bajtovima/vremenom.

`historical-evidence-excerpts.json` čuva konkretne vidljive prethodne rezultate, uključujući poslednji preflight u 20:17:50 UTC, 12 prolaznih strukturnih readiness uslova uz false source seal, preview hash i stvarni stdout osam lokalnih provera. Dokument je izričito označen kao **istorijski izvod**, a ne izgubljeni originalni proof fajl ili nova kvalifikacija.

Obnovljeni generator/test zavise od tih izgubljenih potpunih ulaza; njihova nedostupnost nije zaobiđena. Novi capture, kada bude potreban, mora imati stvarno novo vreme, nove hash-ove i novu kvalifikaciju prema aktuelnim vlasnicima. Ne prepisivati ga kao stari dokaz.

## Lokalna reprodukcija oporavka

```sh
python docs/plan/proofs/offline-recovery-20261213/r53-activation/recover-reference-only.py
```

To ponovo proverava dva originalna SHA-256 i piše samo arhivske SQL izvore/proof. Ne izvršava ih. U ovoj fazi proverena je sintaksa obnovljenog generatora/testa, ali PGlite/native/Auth/Storage testovi nisu ponovljeni posle gubitka diska.
