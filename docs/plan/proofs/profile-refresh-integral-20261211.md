# Profili: osvežavanje, oporavak i granice posete — 11.12.2026

## Izvršeni obim

Završen je klijentski nastavak postojećeg account-integral ugovora za sopstveni profil, javni profil otvoren sa njega, broj završenih Dogovora i reputaciju. Nije primenjivan novi SQL, menjana zajednička arhitektura čitanja, dodavan javni podatak ili pravljen novi master plan. Izvorni fajlovi i testovi imaju SHA256 pinove u `profile-refresh-integral-20261211.json`; tamo je zabeležen i tadašnji HEAD radne grane. Konačan objedinjeni commit vodi centralni plan.

| Problem / ponašanje | Izvršeno rešenje | Dokaz |
| --- | --- | --- |
| Eksplicitni retry je mogao da ukloni već učitan profil, a neuspešno tiho osvežavanje nije nudilo vidljiv oporavak. | Postojeći `useFocusedResource` pozivaoci uključuju retained refresh i coalescing. Identitet, capability, broj i reputacija prikazuju odvojene greške/oporavak uz poslednji uspešan odgovor. Zajednički hook/model nisu menjani. | Mounted testovi stvarnog route-a, hook-a i modela. |
| Uspešno odsustvo opcionog REQUESTER/WORKER profila bilo je isto `null` kao nepročitan resource. | Lokalan snapshot omotač čuva potvrđeno odsustvo; worker fallback ostaje vidljiv, a retry ponavlja baš neuspeli requester read. | Poseban fallback/refresh test. |
| Javni profil je pri ponovnom čitanju gubio sadržaj; prvi prikaz nije pratio sadržaj profila. | Prvi prikaz koristi portrait/figure/bio skeleton bez izmišljenih brojeva. Ponovno čitanje iste projekcije u istoj poseti zadržava podatke i nudi retry. Uspešno potvrđeno odsustvo uklanja stari prikaz. | Test route-a i test stvarne `PublicProfileSheet` prezentacije. |
| Zakasneli ili duplirani read ne sme vraćati zatvoren profil ili podatke u novu posetu. | Jedan aktivan read, `AbortSignal`, generacija i postojeća account/focus granica. Close, blur, promena naloga i background povlače sheet; foreground ga ne otvara automatski. | Same-frame double press, close/abort/late response, account epoch i background/foreground testovi. |
| Broj Dogovora i reputacija ne smeju postati lažna nula ili označiti jedno drugo kao sveže. | Očuvan autoritativni account-wide count bez dodatnog sabiranja worker statistike. Reputacija i count zadržavaju nezavisno stanje i retry. Navigacija i retry su odvojene dodirne mete bez ugnježdenih Press kontrola. | Postojeći WI-55 PGlite SQL fixture + mounted summary; novi figure/navigation/independent retry testovi. |

## Provera

`profile-refresh-integral-20261211.tap`: **18/18 PASS**, 0 fail/skip/cancel. Novi `scripts/profile-refresh-integral.test.cjs` ima osam mounted testova; još deset postojećih testova proverava javnu privatnost, count SQL forward/rollback/ACL, account/visit granice i čuvanje nesnimljenog imena pri ulasku u fotografiju.

```sh
node --test --test-reporter=tap \
  scripts/profile-refresh-integral.test.cjs \
  scripts/wi55-account-completed-count.test.cjs \
  scripts/wi55-public-profile.test.cjs \
  scripts/wi55-public-profile-no-city.test.cjs \
  scripts/profile-opportunity-public-sheets.test.cjs \
  scripts/profile-unsaved-name-photo-entry-mounted.test.cjs
./node_modules/.bin/tsc --noEmit --pretty false
node scripts/lint-ci.cjs 'src/app/(app)/profil.tsx' \
  src/ui/profile/ProfileHubPresentation.tsx src/ui/profile/ProfileFigures.tsx \
  src/ui/profile/ProfileWorkSummary.tsx src/ui/profile/ProfileStats.tsx \
  src/ui/reviews/AccountReputation.tsx src/ui/system/PublicProfileSheet.tsx
```

TypeScript je završen sa exit 0. Ciljani lint ima 0 grešaka i jedno postojeće upozorenje za uslovni `require()` komentara u `PublicProfileSheet`; taj raniji uslovni import nije menjan. `git diff --check` za obim prolazi. Novi test automatski ulazi u postojeći `scripts/*.test.cjs` runner. Prva tri nova behavior testa prethodno su pala na starom kodu; taj ograničeni red dokaz sačuvan je zasebno u `profile-refresh-integral-red-20261211.tap`.

## WI i postojeći LAB dokaz

U postojećim WI-52 i WI-71 prošireni su kriterijumi koji su ranije bili svedeni na copy test, „nema koda” i vlasnički GO. Sada razlikuju stvarna stanja ekrana, ceo poslovni tok, izvor/lokalno/LAB/artefakt/telefon/Store i zadržavaju preostale obaveze otvorenim. WI-55 i WI-62 odvajaju stvarno primenjeni account-integral paket od preostalih v1/v2/legacy i fizičkih provera.

Raniji `scripts/lab/account-integral-20261211/native-execution.json` ostaje autoritet izvršenog SQL paketa; klijentski nastavak ga ne izvršava ponovo i ne pripisuje mu novu udaljenu proveru. Requester editor koristi postojeći `public.rpc_get_requester_profile_for_edit()` i tačan writer `public.rpc_save_requester_profile(text,jsonb,uuid)`; potpis sa drugim argumentom `text` nije isti ugovor. Ovaj nalaz je prenet koordinacionom agentu, bez menjanja authority/guard funkcija.

## Granice dokaza

Mounted testovi koriste stvarni React/TypeScript kod sa inertnim native hostovima; to nije Android screenshot, piksel test, fizička instalacija ili provera TalkBack-a. Novi APK, isti artefakt na Samsung S23/HONOR, font/keyboard/back vizuelna kvalifikacija, stvarne provider/push provere, kompletna v1/v2 konsolidacija i ostali ekrani WI-52 ostaju u postojećem centralnom planu. Nije proglašena gotova aplikacija ili završetak celog WI-55/62/71.
