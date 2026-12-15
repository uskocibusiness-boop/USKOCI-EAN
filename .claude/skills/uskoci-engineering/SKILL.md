---
name: uskoci-engineering
description: Use at the start of any USKOČI engineering task (code, SQL, Edge, AI, UI, cleanup, review) to pick the right sources, rules and helper skills. Short router to the project's own docs and skills; it does not replace them.
---

# USKOČI inženjerski ulaz

Izvor istine su vlasničke odluke: `docs/plan/ROOT_MASTER_KOMANDA.md` (važeći operativni deo), `AGENTS.md`, `CLAUDE.md` i stanje u `docs/plan/CODEX_PLAN_RADA.md` (jedini plan). Ovaj skill samo kaže gde šta piše. Čitaj samo deo koji zadatak traži.

## Proizvod u pet rečenica
- Mreža ljudi za svakodnevne poslove: MENI TREBA (objava zadatka) i JA MOGU (radni profil). Primarne akcije: „Objavi zadatak“ i „Uskoči i zaradi“; tabovi Početna, Zadaci, Dogovori, Poruke; Vi/Vam/Vas.
- Gemini vodi razgovor i predlaže; server čuva istinu, vlasništvo, privatnost, novac, revizije i idempotentnost. Objava i Save su izričite korisničke radnje. Jedan poziv Geminija po običnoj poruci.
- Jedno V2 stablo usluga, REUSE pre novog čvora; naziv zadatka nije naziv usluge; šira potvrđena usluga obuhvata potomke. Nema V3.
- Raspodela: svi relevantni radnici odmah, bez talasa, plafona i rangiranja; ZA MENE prikazuje i starije otvorene zadatke; nema retroaktivnog push-a. Ručna prijava ne traži uslugu u profilu.
- Zadatak se ne menja posle prve prijave; Dogovor po izvršiocu ima svoj životni ciklus; javna lokacija je približna (do 200 m), tačna samo za ON_SITE Dogovor; prvo izdanje je besplatno, bez naplate.

## Gde je šta
| Oblast | Skill ili fajl |
| --- | --- |
| AI razgovori, Gemini, budžet | `uskoci-ai`, `gemini-api-dev`; kod `supabase/functions/uskoci-ai-interview`, `uskoci-worker-interview`, `_shared/` |
| Baza, RLS, SQL paketi, migracije | `uskoci-baza`, `supabase`, `supabase-postgres-best-practices`; `supabase/migrations`, `scripts/sql` |
| Ekrani, tekst, dizajn | `uskoci-dizajn`, `expo-design-system`, `expo-native-ui`, `expo-animation`; tokeni `src/theme/colorTokens.ts`, `src/ui/system/tokens.ts` |
| Navigacija i rute | `expo-router`; `src/app/` |
| Performanse, mapa, liste | `react-native-best-practices`, `vercel-react-native-skills`; mapa `src/ui/v2/DiscoveryMap.tsx`, `src/ui/v2/discovery/` |
| Podaci u aplikaciji | `expo-data-fetching`; servisi `src/data/` |
| Build, APK/AAB, Play | `eas-app-stores`, `expo-dev-client`; `eas.json`, `scripts/build-contract.cjs` |
| Greške i dokaz pre „gotovo“ | `systematic-debugging`, `verification-before-completion`, `uskoci-provera` |
| Čišćenje | `prune-dead-code`, `prune-dependencies`, `prune-tests`, `clarify-code`, plugin `code-simplifier`; alati `node scripts/audit-static.cjs [knip|jscpd|madge]` |

## Okruženja
LAB, DEV i PROD uloge piše samo u najnovijem pasusu `AGENTS.md`/`CLAUDE.md`; pre svake serverske radnje proveri ga i tačan ID projekta. PROD se ne dira bez posebnog naloga. Tajne se nikad ne upisuju u repozitorijum.

## Pravila čišćenja
- Nalaz alata (Knip, Madge, graf SQL poziva) je kandidat, ne dokaz. Pre brisanja dokaži da nema direktnog, dinamičkog, serverskog (Edge, Cron, okidač, RLS) ni spoljnog korisnika.
- Ne uklanjaj autorizaciju, RLS, vlasništvo, privatnost, transakcije, idempotentnost ni proveru verzije uslova.
- Ne čuvaj stari i novi put istovremeno bez stvarne potrebe; ukloni stari zajedno sa svim pozivaocima i testovima koji traže samo njega.
- Spoljni skill je pomoć: ako predlaže nove slojeve, Gemini pozive, veb arhitekturu ili mnogo paralelnih agenata, ne primenjuj to.

## Završetak celine
`npx tsc --noEmit`, `node ./scripts/lint-ci.cjs`, `npm test`, kratak upis u `CODEX_PLAN_RADA.md`, commit i push na dogovorenu granu. Ne pravi nove arhive dokaza u radnoj grani.
