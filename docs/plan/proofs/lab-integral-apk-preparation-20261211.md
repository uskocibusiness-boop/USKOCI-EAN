# Integralni LAB APK — priprema i granice kvalifikacije, 11.12.2026.

Ovaj zapis prati postojeći workflow i centralni plan. **Novi build nije pokrenut ovim zahvatom.** Istorijski uspešan run [48856025071](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/48856025071) ostaje dokaz checkpointa `8b2884e0cd769a31073c93bdf824ad044bdb2b4d`, bez prenošenja njegove kvalifikacije na noviji izvor.

## Izvršena priprema

`.github/workflows/uskoci-qa-apk.yml` i `scripts/android-test-candidate.cjs` sada zajedno prihvataju novu radnu granu `work/lab-integral-resume-20261211` za `lab-phone-preview`. Automatski build zahteva ceo, tačan commit message:

```text
Build reviewed integral LAB phone-preview 20261211
```

Stari LAB branch i njegov istorijski marker ostaju podržani. Novi marker na staroj grani, stari marker na novoj grani, običan checkpoint, neodobren ref, dodatni red poruke i drugi target nisu dozvoljeni u selektoru. Selektor proverava marker case-sensitive i posle uslova workflow-a. Ručni `workflow_dispatch` za navedeni LAB ref/target ostaje postojeći alternativni put.

**Marker se koristi tek posle root kvalifikacije objedinjenog izvora.** Workflow zadržava `paths-ignore: ['docs/**', '**/*.md']`: marker na praznom ili isključivo dokumentacionom commitu nije pouzdan način pokretanja. Završni pregledani commit koji pokreće build treba da sadrži pripremljenu workflow/izvornu izmenu. SHA ugrađen u APK, naziv, source archive, test artifact i build receipt ostaju puni `GITHUB_SHA` tog commita.

Obični LAB push sada pripada odvojenoj concurrency grupi po SHA i ne može zameniti čekajući odobreni APK. Odobreni LAB build ne otkazuje se narednim push-em. Ovo rešava konkretan rizik čuvanja razvojnih checkpointova tokom dužeg Gradle build-a. GitHub dokumentuje da isti concurrency group podrazumevano zamenjuje prethodni pending run i da `cancel-in-progress` određuje prekid aktivnog run-a: [zvanična dokumentacija](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency).

`scripts/build-contract.cjs` sprečava uključivanje `EXPO_PUBLIC_GROUP_MEDIA=1` kroz udaljene EAS/CI/OTA varijable dok odgovarajuća Edge/Storage i R10 kvalifikacija nije završena. U postojećim preview i LAB profilima flag nije uključen. Uklanjanje ove privremene zabrane zahteva konkretan usaglašen dokaz; samo SQL implementacija ili lokalni test nisu takav dokaz.

## Native i Auth usaglašavanje

| Oblast | Neposredno provereno | Granica |
| --- | --- | --- |
| LAB identitet | `rs.uskoci.preview`, `https://fvyqqudqvizjrxaflhex.supabase.co`, runtime `uskoci-v2-lab-r1`, channel `lab-preview` | Produkcioni target ostaje zatvoren postojećim guard-om. |
| Izvor u APK-u | OTA `enabled=false`, `checkAutomatically=NEVER`, `useEmbeddedUpdate=true`; workflow proverava izvorni commit i ugrađeni bundle | Novi APK tek treba stvarno izgraditi i preuzeti. |
| Potpis | Očuvan template-debug SHA256 `fac61745dc0903786fb9ede62a962b399f7348f0bb6f899b8332667591033b9c` | Instalacija `-r` tek nakon podudaranja sertifikata već instaliranog preview-a; ne brisati aplikaciju ili podatke. Ovo nije EAS/Play potpis. |
| Google povratak | `scheme=uskociapp`; redirect `uskociapp://auth?oauth=google`; LAB provider callback `https://fvyqqudqvizjrxaflhex.supabase.co/auth/v1/callback` | Stvarni Google provider ostaje zavisan od konfiguracije iz postojećeg config-blockers dokaza. |
| PKCE native zavisnost | Manifest, root lock, tačna lock verzija i instalirani `expo-crypto` saglasni: `~58.0.9` / `58.0.9`; isti Expo bundled zahtev. Android implementacija koristi `SecureRandom`, SHA256 i Base64 bez prelamanja. | Crypto paket je nov prema izvornom `8b2884e0` APK-u; potreban je novi binary. Lokalni mock/harness nije dokaz native izvršavanja. |
| Browser/Router | `expo-web-browser=58.1.0`, `expo-linking=58.0.17`, `expo-router=58.0.35`; sve manifest/lock/instalacija/Expo verzije saglasne. Installed Android browser koristi URL event; Router poštuje `null` warm rezultat bez promene rute. | Stvarni Android event redosled, background/foreground i Chrome return moraju proći na uređaju. |
| Dozvole | Očuvani foreground location, camera/photo i audio plugin; background location/service/record/playback isključeni; `SYSTEM_ALERT_WINDOW` blokiran | Novi merged manifest i stvarne dozvole se potvrđuju pri build-u i na uređaju. Nije uvedena dodatna dozvola. |
| Postojeći SDK advisory | Package/lock/installed React Native ostaju `0.88.1`, isti kao prethodni izgrađeni checkpoint; Expo `58.1.2` bundled tabela navodi `0.88.2` | Odstupanje evidentirano; bez nasumičnog dependency upgrade-a. Ponoviti native build provere na novom checkpointu. |

Nije uvedena druga Auth arhitektura. Novi `scripts/google-auth-route-mounted.test.cjs` spaja stvarni `AuthScreen`, command/focus ownership, `+native-intent` i postojeći `createGoogleSignIn` na inertnim browser/transport/UI granicama:

- Google akcija prikazuje postojeći pravni preview i zahteva 18+ izjavu pre browser-a.
- Warm callback ne menja rutu ni inkarnaciju forme; identitet se proverava, serverska admission potvrda dobija, pa tek onda postojeći session owner usvaja sesiju.
- Cold callback bez sačuvanog PKCE pokušaja otvara čistu login formu. Ne pokušava da pretvori kod u email potvrdu ili da sam usvoji nalog.
- Unmount pre povratka gasi vlasništvo pokušaja i sprečava exchange/admission/main adoption.

To su lokalni izvršni testovi, bez Google prijave, plaćenog provider zahteva, fizičkog telefona ili pravog OAuth koda.

## Lokalna provera i konkretan put preuzimanja

Pre globalne regresije završeni su: build/production guard testovi **29/29 PASS**, mounted Google route testovi **3/3 PASS**, structural workflow guard **PASS**, Python Gradle/bootstrap workflow testovi **14/14 PASS**. Jedina globalna regresija završila je sa **3292/3295 PASS, 3 FAIL**, exit 1, bez cancelled/skipped/todo; sačuvani su ceo izlaz i pre/post hash-evi u `docs/plan/proofs/integral-regression-20261211.{tap,json}` (kopija originala na traženoj scratch putanji). Dva procesno prekinuta WI-12/WI-21 fixture-a nisu zatvarala PGlite baze; njihovo zatvaranje bez izmene SQL-a/assertion-a ciljano prolazi **14/14**, dokaz `integral-regression-fixture-recovery-20261211.{tap,json}`. Treći Worker territory fixture nije ubrizgavao novu CITY zavisnost; zasebna ispravka bez izmene produkcionog bio pravila prolazi povezani skup **27/27**. Globalni reporter nije zabeležio signal dva procesna prekida i uzrok se ne proglašava dokazanom OS/OOM dijagnozom. Tokom globalnog testa izmenjen je 31 M02/final-runtime/closure izvor, naveden u JSON-u. Ciljani oporavak ne zamenjuje globalni FAIL niti kvalifikuje kasniji commit; finalni CI mora proći na tačnom objedinjenom SHA.

Read-only GitHub konektor proveren je na stvarnom prethodnom run-u:

| Operacija | Rezultat |
| --- | --- |
| Čitanje workflow-a | Workflow ID `405865666`, active, putanja `.github/workflows/uskoci-qa-apk.yml`. [Workflow stranica](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/workflows/uskoci-qa-apk.yml). |
| Pokretanje | Dostupni alati ne izlažu `workflow_dispatch`; generički GitHub fetch je read-only. Rerun alati nisu upotrebljeni i nisu zamena za novi kvalifikovani SHA. |
| Praćenje novog commita | `fetch_commit_workflow_runs` sa eksplicitnim `event=push`, zatim run/jobs/status za tačan SHA. |
| Artifact inventory | `fetch_workflow_run_artifacts` vraća ID, naziv, rok, veličinu, digest i izvorni run. |
| Stvarno preuzimanje | `download_workflow_artifact` uspešno je preuzeo mali prethodni checks ZIP, artifact `16562740505`, `uskoci-prior-checks-48856025071.zip`. Signed URL nije sačuvan u repozitorijumu. |
| Prethodni APK artifact | `16562951321`, `uskoci-lab-phone-preview-apk-485`, ZIP `73,988,520` bajtova, tada neistekao. Ovo je arhiva; nije veličina sadržanog APK-a `109,968,862`. |

Za novi uspešan run preuzeti njegov novi APK artifact i checks/source dokaze, uporediti GitHub ZIP digest, bezbedno raspakovati, zatim proveriti unutrašnji `build-receipt.json`, `native-receipt.json`, `SHA256SUMS.txt`, puni source SHA, naziv APK-a, package/backend/runtime/OTA, sertifikat i sve check summaries. Sam status `success` ili postojanje arhive nije fizička niti produkciona kvalifikacija.

Pre izdavanja ostaju odvojene stvarne granice: izvršena objedinjenost LAB SQL/Edge, uključivanje grupnih medija tek uz R10, serverski provider kredencijali, native/device testovi Samsung S23 i HONOR, stvarni Gemini/email/push/OAuth tokovi, zaseban čist produkcioni projekat i odobreni Play signing/AAB. Ovaj zahvat ne podrazumeva njihove rezultate.
