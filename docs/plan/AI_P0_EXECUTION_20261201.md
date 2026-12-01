# AI P0 — execution checkpoint, 2026-12-01

Supplement to CODEX_PLAN_RADA.md, not a replacement. Preserve the original master plan and six AI stages; AI performance comes first, followed by client/Expo, business flows, legal/security, qualification, and production AAB.

Principle: Gemini understands; server validates, remembers and executes; app displays quickly. One normal inference per user message; no extra inference for classification, unchanged facts or handoff. No publication/activation without explicit confirmation.

## Source work completed on integration branch
- 8d9d989: Optional explicit Gemini cache lookup/create now has a 1,000 ms deadline and inline fallback; failed list does not authorize create; unsuccessful lookup has 60-second isolate-local cooldown per exact cache identity. Late response cannot trigger subsequent creation after timeout. Count-only AI_CONTEXT_CACHE_MS telemetry. The cap/cooldown are initial engineering settings, not production performance evidence. Inline fallback may cost more uncached tokens; measure cache hit rate and billing before rollout.
- cecc0a1: Regression cases added to existing gemini-context-cache suite.
- 93fb993: Separate raw first assistant text from first stream delivery.
- 089a9cf and 558fb84: NEED and WORKER use request-entry timestamp consistently; record first actual SSE text_delta enqueued, not a synthetic typing event. Existing AI_FIRST_TEXT_MS for NEED has a different baseline now; do not combine old and new NEED data blindly. Server enqueue is not client render.
- d5b4b88: Diagnostic regression cases added.

Validation: 17 isolated assertions using actual cache module with fixture transport, clock/runtime adapters; simulated stalled provider returned in 1001 ms; separate timing fixture passed. Readback verified all six updated source/test files. Full Node/Deno/React/SQL CI and actual DEV/device measurements not run here; PR-triggered run lookup returned no runs for d5b4b88. No live Gemini calls, Supabase deployment/write, production activation, APK or AAB. Do not claim actual latency gain.

## Next execution gates
1. Qualify the current integration head through existing CI, not weaker thresholds. Compare deployed DEV functions and source, confirm feature flags and prepared-input compatibility.
2. Measure entry, auth/claim/context, cache, prepare/dispatch, provider first text, stream delivery, first client render, final commit. Count inference separately from cache API operations. Record cold/warm distributions and input/output/cached tokens without private data.
3. Complete catalog version/content invalidation across isolates, including display/alias changes, cold start and concurrent refresh. Existing RAM cache lasts one hour and is not proof of global invalidation. Preserve complete hierarchy and authoritative publication checks; no stale category writes. Pre-warm only with explicit cost and lifecycle controls.
4. Reduce stable instructions and dynamic context; send only needed updates while preserving ownership, confirmed facts, natural language corrections, REUSE, ON_SITE/REMOTE/both and private/business per-service declarations. No keyword-based imitation of Gemini or invented values.
5. Measure streaming gate and client rendering; preserve actual safety/privacy, signed review and idempotency. Avoid duplicate renders or calls. Real life Serbian Latin/Cyrillic and voice/text scenarios, prices, location, schedules, revisions and handoffs.
6. DEV/device qualification, then remaining master packages; no final release claim before all gates. Proposed target first visible real text median 1–2 seconds, one inference for normal text turns; targets must be validated, not assumed.

Master plan file exists and is updated, but connector did not return its full content (over 7,300 lines); this supplementary checkpoint avoids overwriting it.
