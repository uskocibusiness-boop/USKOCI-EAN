# Stvarne AI probe (O-32) — scenariji i sirovi rezultati

- `s_*_ai6.json`, `s_*_ai7.json`: scenariji (poruke korisnika po razgovoru).
- `ai6_*.jsonl`, `ai7_*.jsonl`: sirovi rezultati, jedna poruka po redu (odgovor, stanje nacrta posle poruke).

Ponovno pokretanje (samo DEV `leqcwgzvjsxugfgzdmth`, plaćeni Gemini u okviru odobrenog O-32 budžeta):

    QA_KEY=<DEV publishable key> QA_EMAIL=<QA nalog> QA_PASSWORD=<lozinka> \
      node scripts/qa/ai_behaviour_probe.mjs NEED docs/plan/proofs/r45b-work-items/ai-probes/s_need_ai7.json /tmp/out.jsonl

WORKER probe: isto, prvi argument `WORKER`, scenario `s_worker_ai7.json`, a za nalog radnički QA nalog. Pristupni podaci se nikada
ne čuvaju u repozitorijumu; drži ih vlasnik. Potrošnja: `select reserved_microusd from private.ai_test_budget_v5` pre i posle.
