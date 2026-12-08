# Stvarne AI probe (O-32) — scenariji i sirovi rezultati

- `s_*_ai6.json`, `s_*_ai7.json`: scenariji (poruke korisnika po razgovoru).
- `ai6_*.jsonl`, `ai7_*.jsonl`: sirovi rezultati, jedna poruka po redu (odgovor, stanje nacrta posle poruke).

Ponovno pokretanje (samo DEV `leqcwgzvjsxugfgzdmth`, plaćeni Gemini u okviru odobrenog O-32 budžeta):

    QA_KEY=<DEV publishable key> QA_EMAIL=<QA nalog> QA_PASSWORD=<lozinka> \
      node scripts/qa/ai_behaviour_probe.mjs NEED docs/plan/proofs/r45b-work-items/ai-probes/s_need_ai7.json /tmp/out.jsonl

WORKER probe: isto, prvi argument `WORKER`, scenario `s_worker_ai7.json`, a za nalog radnički QA nalog. Pristupni podaci se nikada
ne čuvaju u repozitorijumu; drži ih vlasnik. Potrošnja: `select reserved_microusd from private.ai_test_budget_v5` pre i posle.

## 08.12.2026 — DEV v247/v190 (tačno 9fb1adad), probe c02/c04/c05/a01/d02

- `s_need_ai8_dev247.json`, `s_worker_ai8_dev190.json` su izdvojeni scenariji iz AI-7 skupa; `ai8_*_dev247/190.jsonl` sirovi rezultati sa `ttftMs` (prvi vidljivi tekst) i `ms` (ukupno do terminalnog odgovora).
- 15/15 poruka SUCCEEDED. Potrošnja 0,143 USD (rezervisano 82.982.494 → 83.125.639 µUSD od 100.000.000).
- TTFT 3,5–7,2 s, ukupno 4,8–11,5 s; jedan JA MOGU turn 19,4 s (d02/4).
- Ispravno: c04 (fiksni termin → po dogovoru), c05 (povlačenje roka, pa promena cene bez gubitka), a01/3 (pita ujutru ili uveče za „sutra do 8“).
- Nedostaci: c02/1 na „sutra do 8“ server postavlja šablon „Do kada Vam je ovo potrebno? Možete reći jedan datum ili period…“ (`uskoci-ai-interview/index.ts`, grana delimičnog termina) umesto pitanja o satu; a01/4 strimovan prirodan odgovor zamenjen netačnim „Vrstu posla još proveravamo“, iako DEV ima tri `RESOLVED` hinta za taj razgovor (kandidat: exact-label reuse na nepromenjenom unosu, `index.ts` ~2318); d02 pitanje o svojstvu pružaoca u svakom turnu, „samo Surčin“ nije potvrđeno, a „Surčin i Zemun“ prikazano kao „područje Beograda“.
