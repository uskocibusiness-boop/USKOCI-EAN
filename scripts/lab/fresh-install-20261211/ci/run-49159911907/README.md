# Originalni native CI dokaz — run 49159911907

Ovaj direktorijum čuva postojeći GitHub Actions rezultat za izvor
`c8e85d42f4def03667911eb7592825275b86f94b`. Prilikom arhiviranja nije pokrenuta
nova kvalifikacija, izvršen SQL niti promenjeno hosted okruženje.

## Poreklo i integritet

- [GitHub Actions izvršavanje](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49159911907):
  `completed/success`, pokušaj 1, grana `work/retention-native-20261213`.
- Job `151226140928`, `fresh-docker`: `success`.
- Originalni artifact `16695407020`, veličina **995152 bajta**.
- Originalni ZIP SHA-256:
  `aa0049cc8692b7eda573903a0603ce83f91e97022483eb3f6334b6212fb5a483`.
- Svih **32 člana ZIP-a** u `proofs/` jednaki su originalnim bajtovima.
  Provereni su CRC, putanje članova i odsustvo simboličkih veza.
- Svih **45 pinovanih izvornih fajlova paketa** i **31 jedinstveni izvorni
  fajl HTTP/Auth kvalifikacije** odgovaraju bajtovima iz tačnog Git commita.
  Provera koristi `git show <sourceSha>:<path>`, bez normalizovanja novih redova.

`workflow-run.json`, `workflow-jobs.json` i `workflow-artifacts.json` čuvaju
originalni sadržaj odgovarajućih GitHub API odgovora u JSON obliku.
`job-151226140928.log` čuva preuzeti dekodirani log tog job-a. Manifest zasebno
beleži njihove hash vrednosti; ti fajlovi nisu članovi originalnog ZIP-a.

## Šta postojeći rezultat potvrđuje

Glavni status je `ISOLATED_NEED_RETENTION_CANDIDATE_SQL_HTTP_AUTH_PASS`, u
obimu `ISOLATED_NATIVE_REHEARSAL`. Izolovani PostgreSQL 17.12 i stvarni lokalni
Auth/Storage izvršili su instalaciju osnove sa 773 funkcije, zatim SQL006/WI70
korak do 771 funkcije i kanonski retention korak do **797 funkcija i 170
aplikacionih relacija**.

Retention dokaz sadrži forward, ručni rollback, tačan povratak kroz savepoint
i završni replay. Proverena je potpuna očekivana metadata slika u svakoj fazi,
uključujući fizički raspored kolona pri savepoint restauraciji. Promena OID-a
novog rowtype-a pri ponovnom kreiranju ograničena je na dva imenovana argumenta
funkcija. `EXACT_TWO_SIGNATURE_ROWTYPE_OID_REPLAY_INPUTS_PASS` čuva njihove
originalne i završne vrednosti, kao i poređenje normalizovanih ulaza.

Postojeći dokaz beleži deset SQL poslovnih provera, 47 koraka HTTP životnog
ciklusa i 12 koraka email/Auth toka. Ove brojke označavaju zapise u dokazu;
pojedini završni zapisi nose `OBSERVED` ili `LOCAL_APPLICATION_SOURCE_RESTORED`.
Zajednički kvalifikacioni status potvrđuje prolaz odgovarajućeg toka.
Obuhvaćeni su stvarni task Storage tok, kontrolisani retry dok objekat još
postoji, multipart izvoz, zatvaranje naloga, email potvrda, promena naloga i
oporavak lozinke.

Posle HTTP i Auth fixture-a vraćen je originalni programski izvor i
`retentionAiSourceReady=false`. Tri završna native digesta ostaju jednaka
post-commit readback-u. Sintetičke lokalne politike ostaju vezane do uništenja
izolovanog stack-a, pa je `bindingsUnbound=false` u ta dva readback-a očekivano
i eksplicitno označeno kao `ORIGINAL_SOURCE_RESTORED_RETAINED_SYNTHETIC_POLICY_LOCAL_ONLY`.
Završni Auth dokaz beleži nula aktivnih korisnika, sesija i Storage objekata,
uz sedam očekivano zadržanih pseudonimnih subjekata. `cleanup.json` potvrđuje
`OWN_ISOLATED_STACK_DESTROYED`.

## Granice dokaza

Generisani `isolated-candidate-application.sql` sa 797 funkcija ima SHA-256
`45e5835c5224242799b825c53fa4fff701a805a97e411cbd91a4b15da6d8a718`.
Sačuvan je kao izvor za rekonstrukciju kandidata. Ovaj run nije zasebna
instalacija tog konsolidovanog SQL fajla od prazne baze: izvršeni put je
773 osnova → SQL006/WI70 → retention. Zato njegovi generacioni manifesti
ispravno ostaju `GENERATED_NOT_EXECUTED` odnosno
`SOURCE_GENERATED_RUNTIME_UNVERIFIED`.

Nije izvršena nova provera dve paralelne MVCC sesije; polje `twoSessionMvcc`
upućuje na prethodno kvalifikovanu osnovu. Nema hosted primene, LAB snapshot
promene, pravne potvrde, trajnog uključivanja R10 readiness-a, Google/OAuth
ili drugih spoljašnjih provider poziva, fizičkog telefona niti javnog PROD
odobrenja. Uspešan lokalni Storage API scenario nije potvrda fizičkog
provider cleanup-a u neizvesnoj DELETE/ACK grani. Tu granicu ne menja
arhiviranje uspešnog originalnog CI rezultata.

`secret-pattern-scan.json` beleži pregled dekodiranih dokaza i metapodataka
prema navedenim obrascima: nema nalaza. To je ograničena kontrola poznatih
oblika tajni, a ne opšta bezbednosna potvrda. Originalni bajtovi nisu menjani.

`archive-manifest.json` sadrži pojedinačne veličine i SHA-256 vrednosti,
proverene izvorne pinove, izvršene provere integriteta i granice ove arhive.
