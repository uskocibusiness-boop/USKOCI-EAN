# WI-23 — nastavak u radnom profilu iz potvrđene prijave

Datum: 13.12.2026. Polazni checkpoint: `23e9628ca8c73d41f9f428bc92e5d3226bcfa2e6`.

## Potvrđen kvar

`ApplicationReceiptServiceOffer` otvara postojeći `ApplicationServiceOffer` sa `receiptOnly=true` posle svežeg uspešnog prijavnog receipt-a. Pasivno serversko čitanje može vratiti poznatu promenu zadatka/profila ili sačuvani ishod `CHANGED`. Komponenta tada već izračunava `profileHelp`, ali je stari uslov skrivanja vraćao `null` pre prikaza postojećeg dugmeta `Otvorite radni profil`. Korisnik je zato gubio dozvoljen put nastavka i objašnjenje, iako je prijava uspešna.

## Izmena

U `src/ui/workerProfile/ApplicationServiceOffer.tsx` poznat `profileHelp` ishod izuzima se iz skrivanja pasivne ponude. Naslov jasno upućuje na nastavak u radnom profilu. Zadržano je skrivanje kada odgovarajuća ponuda ili razlog nastavka ne postoji, kao i eksplicitno odbijanje i već postojeća usluga. Nema novog pripremanja, Save-a, prijave, automatskog AI slanja ili aktiviranja profila.

Postojeća prijavna ruta vodi preko guarded `openProfile` callback-a na `/profil/razgovor`. SQL019 ACTIVE granica, svi SQL/Edge ugovori i build gate ostali su neizmenjeni.

## Izvršeni dokaz

Postojeća `scripts/ux-application-service-focus.test.cjs` proširena je za tri mounted scenarija:

- Poznati `TASK_CHANGED`, `DRAFT_CHANGED` i `WORKER_PROFILE_RESTRICTED` ishodi ostavljaju objašnjenje i profilnu akciju, bez direktnog dodatka ili razgovornog nacrta.
- `CHANGED` sačuvani ishod prikazuje trenutni profil bez lažne potvrde dodavanja.
- Stvarni `applicationServiceAccountCurrent` proverava strani nalog i A→B→A reviziju pre remount-a; ključ roditelja penzioniše stari prikaz, a dismissal penzioniše zadržani callback. Sveža vlasnička akcija ostaje dostupna.

Ista tri nova scenarija nad izvornom komponentom iz navedenog checkpoint-a: **0 PASS / 3 FAIL**, exit 1. Reprodukcija koristi read-only Node preloader `wi23-source-from-checkpoint.cjs`; ne menja radno stablo. Izlaz: `wi23-old-source-reproduction.tap`.

Novi izvor, povezani focus/WI23/AI-handoff paket: **50 PASS / 0 FAIL**, exit 0. Izlaz: `wi23-fixed-connected.tap`.

`npm run lint:ci -- src/ui/workerProfile/ApplicationServiceOffer.tsx`: exit 0. `git diff --check`: PASS.

Ovo je SOURCE + LOCAL mounted dokaz; native prikaz, autorizovani LAB prijavni tok i fizički telefon nisu izvršeni. Servisni read/save odgovori u mounted probi su kontrolisani, dok React komponenta, ključ prikaza, focus/presentation ograde i imenovana provera sesije potiču iz stvarnog izvora.

## Pročitani ugovor i preostala granica

Semantički pročitani dodeljeni redovi 2101–3900 centralnog plana obuhvataju R01–R12 jezgro i početne C pakete. Najnoviji vrh i ROOT imaju prvenstvo: povučeni BG/post-save, dispatch talasi/capovi, stara dostupnost/HITNO i istorijska DEV mutaciona uputstva ne vraćaju se.

R07/F13/WI23 zahtev za opcioni dodatak ostaje odvojen od uspeha prijave. Ručna prijava bez odgovarajuće usluge već ima SQL019 podršku za ACTIVE profil; proširenje na DRAFT/nedostajući profil nije deo ove izmene. Susedni klijentski pregled sačuvanih usluga i execution-mode reader-a nije proizveo dodatni potvrđeni kvar. Nema novog uslovnog audita ili izmena poslovnih granica.
