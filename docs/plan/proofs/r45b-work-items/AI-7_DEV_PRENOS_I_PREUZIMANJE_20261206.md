# AI-7 — DEV prenos i tačka preuzimanja rada (06.12.2026)

## Autoritativni izvor
- PR #69, radna grana `claude/r45b-location-flow-20261204`.
- Deployovan izvor: `4e16042475fc592d51d42019e43ef4973dbbc816`. Prethodni `47bc9c60706e018275e9d1b23377bf5df01cc77c` je neposredni predak (ahead 1, behind 0); šest fajlova izmenjeno, nema brisanja fajlova. Prethodni rad je ostao u istoriji grane.
- Glavni plan: `docs/plan/CODEX_PLAN_RADA.md`. Izveštaj prethodnog izvršioca: `AI-7_STANJE_TERMIN_NASTAVAK_20261206.md` u istom direktorijumu.
- Pre preuzimanja PR je otvoren, draft, 121 commit, 622 promenjena fajla u odnosu na bazu PR-a. Nije izvršen merge.

## DEV — nezavisno potvrđeno
Projekat `leqcwgzvjsxugfgzdmth`, 06.12.2026. Edge prenosi (UTC):

| Funkcija | Pre | Posle | ACTIVE | verify_jwt | Vreme |
|---|---:|---:|---|---|---|
| uskoci-ai-interview | 245 | 246 | da | false | 18:30:36.849Z |
| uskoci-worker-interview | 188 | 189 | da | false | 18:30:40.532Z |

- Paketi: 31 i 29 fajlova; sve poslate datoteke proverene po Git blob SHA-1 iz tačnog izvora. Nakon deploya 30/30 i 29/29 vraćenih fajlova identično. `src/contracts/serviceHandoff.ts` je poslat, ali ga Supabase ne vraća u pakovanom NEED izvoru (ranije poznata type-only zavisnost).
- Bundle SHA-256 NEED: `d87517a94b06669ea4a2d0a8afc0b951dda99df9acf18f8cb223c385368b61aa`.
- Bundle SHA-256 WORKER: `aa57bf6456ea86c21420e6dc6002445c72cd1ae1d5bc318f59dd62a9638ca5a6`.
- Ostalih 14 Edge funkcija: iste verzije, ukupno 16.
- Migracija `20261206180414 ai7_turn_state_20261206` je već primenjena; nezavisno potvrđeno u ledgeru. Nije ponovljena.
- `private.ai_need_turn_context`: prosrc MD5 `a8c4928c3d93cf5e5af728c29cfeedca`, EXECUTE samo postgres (interno).
- `public.rpc_claim_worker_ai_turn_service`: prosrc MD5 `a67f32714af116470424dedb4323999f`, EXECUTE postgres/service_role.
- `public.rpc_ai_apply_interview_turn_v2_service`: functiondef MD5 `6bea67dfbec75f96a5d3997b94b7855c`, EXECUTE postgres/service_role.
- anon/authenticated nemaju EXECUTE ni na jednoj od tri funkcije. SECURITY DEFINER ostao true.
- Bez izmena SQL-a, secrets, poslovnih podataka ili PROD-a u ovom prenosu.

## Razdvajanje dokaza
- Lokalni test 2440/2440, tsc i deno check: izveštaj prethodnog izvršioca, ne novo izvršavanje ChatGPT-a. Za tačan deploy commit nije pronađen pull_request workflow run.
- 25 stvarnih Gemini poruka i 70 lokacijskih konteksta: prethodni izvršilac, na v245/v188, ne v246/v189. Potrošnja za O-32 prema izveštaju oko 1,68 USD; nova potrošnja ovim prenosom 0.
- Funkcionalno ponašanje v246/v189 još nije potvrđeno stvarnim pozivima. Novi APK i uređaji nisu provereni. Nije GO za release.

## Naredni rad (bez ponavljanja postojećeg)
1. Ponoviti ciljane scenarije c02, c04, c05, a01, d02 na v246/v189, uz QA autentifikaciju i postojeći budžet; uporediti kanonske činjenice, odgovor i spremnost. Bez nagađanja sata, nepotrebnog pitanja o početku, ponovnog klasifikovanja nepromenjenog posla ili ponavljanja svojstva posle druge izmene.
2. Ako se problemi ponove, analizirati uzrok; ne dodavati pravila za svaku rečenicu. Prvo proveriti redosled guardConversationTurn / guardTimestampProposals / settleSchedule: kandidatsko konačno stanje posle KEEP/REPLACE mora biti predmet validacije, uz očuvanje nepovučene granice i odbijanje nevalidnog predloga. Proveriti klasifikaciju prema stvarno potvrđenoj prethodnoj odluci, a ne samo nepromenjenom fingerprintu ili stepChecked. Proveriti tvrdnje o mapi/pregledu nezavisno od reči u odgovoru. Ovo su kandidati za ciljanu reviziju, ne dokazane nove regresije v246/v189.
3. Očuvati sigurnost, autoritet servera, korisničku saglasnost, privatnost, katalog, matching, atomarni upis i postojeći jedan poziv po poruci. Ne uklanjati regex ili kompatibilnost naslepo; razlikovati jezičku heuristiku od strukturne validacije i stvarno korišćenih starih klijenata. Bez novog SQL paketa ako nije potreban.
4. Pre daljih većih izmena pročitati glavni plan i njegove novije dopune. Završiti reprezentativnu proveru AI, zatim novi DEV APK, S23/HONOR: mapa iz samog grada, pojedinačni pinovi, potvrda tačaka, automatski pregled, unos posle BLOCK-a, nevidljiva poruka, glas/foto/push i ostale prioritetne funkcionalnosti prema planu. Ne proglašavati završetak na osnovu unit testova.
5. Rollback SQL/Edge po dokumentovanom redosledu; ne vraćati Edge na verziju nekompatibilnu sa sadašnjim placeState kontekstom. PROD ne pristupati.

Ovaj zapis je nezavisni dokaz prenosa i dopuna glavnog plana; ne zamenjuje prethodne dokaze niti vlasničke odluke.
