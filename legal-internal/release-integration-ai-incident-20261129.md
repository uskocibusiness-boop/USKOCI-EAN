# Release integration / DEV AI incident — 2026-11-29

## Completed
- Integrated exact heads of PR #63 (9d19be842274fc1c6a4ce8baa84d3448dc0752b6) and #64 (693d367e98528b4eb9a40a36b374a2fd0cc267eb) in merge commit f40b0cb4bbe909eef960e328a186080c96120fe6, with both parents preserved.
- Integration branch work/uskoci-release-integration-20261129; draft PR #65. No changes to base branch, original PR heads or production.
- Both source PRs had disjoint changed paths; compare returned 41 files, 19 commits, zero behind base a19bd4c92f7f99be6c09c5929b4ff224265c50f9.
- DEV incident: R06_INPUT_BUDGET_NOT_ADMITTED, rpc_ai_prepare_input_service HTTP 500, provider_dispatched=false. Both reserve and dispatch check ai_test_accounts_v5. Internal budget was not exhausted.
- Temporary DEV recovery applied: insert missing admission rows for existing confirmed, nonanonymous, nondeleted, nonbanned app accounts that are not closure-restricted. Preserve retired admissions, never update them. Shared account advisory lock and ON CONFLICT DO NOTHING.
- Four rows inserted. Readback: 14 eligible actively admitted, 5 eligible by Auth criteria but explicitly retired (not reactivated), zero eligible without an admission row. All observed failed turns in the incident belong to one account, now admitted.
- Global budget unchanged: ceiling 100000000 and reserved 73536456 microusd. No provider call initiated, no reset of reservations or old turns. No production spend limit change.

## Not yet done
- Real phone retry of both AI flows after restoration; no claim of end-to-end success yet. Failed requests must be retried as new operations, not replayed with old request identifiers.
- Permanent removal of manual admission dependency for future signups: review reserve AND dispatch and speech path together. Preserve explicit revocations, Auth verified/banned/deleted/anonymous checks, closure locks, service-only grants, idempotency, global cap, settlement, and per-account abuse limits. Distinguish user blocks from account suspension. Existing test accounting is not a final production budget.
- No DDL or migration applied. Do not duplicate the data operation as a production migration. Record any subsequent changes and tests in this branch.
- CI, physical device Auth confirmation, SES production access, legal/privacy readiness and APK remain open. Supabase CLI unavailable in this runtime. Public changelog lookup failed. Do not claim that tests ran.
