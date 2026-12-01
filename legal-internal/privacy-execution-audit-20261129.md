# DEV privacy execution audit — 29.11.2026

Read-only evidence, not legal approval or activation. Project leqcwgzvjsxugfgzdmth.

## Live recheck 29.11.2026 18:04 UTC — supersedes the personal-period gap below

The prior 73-dataset inventory and personal-period absence below are historical findings, **not current DEV state**. Read-only queries on the same project returned 81 datasets. `ownAgreementPersonalPeriods` was already in `private.data_export_dataset_catalog()` and `private.data_export_snapshot()`; `private.agreement_personal_periods` was in the `PROFILE_DATA` closure catalog and redaction relations, with account-only scope. The redaction patch returned DELETE for the target account and NULL for a different account. A `closure_agreement_personal_period_write` trigger called `private.closure_guard_owned_write`, and both CLEAR and GET RPCs called `private.closure_assert_open`. The eight hashes and 73→74 rewrite proposed in the short-lived local SQL candidate matched **0/8** live functions and were withdrawn without DEV execution. The 391-entry ledger and missing checked-in coverage were a snapshot before the integration branch's `20261129141158_agreement_personal_period_privacy_coverage.sql`; they no longer describe current source or DEV. This recheck proved definitions and synthetic patch outputs, **not** a complete two-account closure/export execution or readiness of policy bindings.

## Integration readback 29.11.2026 — supersedes the 391-entry snapshot

Read-only DEV SQL returned **404** migrations, latest version `20261129160424`, and **81** export datasets. The integration branch includes all 13 newer migration files, including personal-period coverage, and its manifest has **264** entries. Source records projection `OWN_ACCOUNT_V5_18`; live projection version, closure rule count and privacy readiness have not been re-executed in this merge check. Do not infer activated retention/legal policies or end-to-end account erasure from migration presence.

## Verified findings
- Zero active legal documents, active retention policy sets/rules and active processor map sets.
- retention_ai_source_ready, retention_execution_binding, closure_binding_v5, closure_erasure_binding_v5, data_export_policy_binding all not ready.
- 15 required retention classes; 127 closure relation entries, zero missing relations. Existence does not establish coverage.
- Expected retained/erasure source digest: 0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb. Current: 75ba8d13cc37b2224901a8be5a08cd68cd4af19fabb7a4709ed4c87497f3e34f.
- The AI conversations and messages column lists match the pinned function; direct AI trigger signatures also match the listed bodies/events. The complete closure digest differs, independently blocking the AI readiness check. Do not infer all other predicates passed.
- 1 BLOCKED closure request; do not resume it until reviewed.
- Retention execution adapter supports AI_ABANDONED_UNBOUND only, with strict abandonment/no references/sidecar conditions; cannot cover all 15 classes by publishing rules alone.
- Export binding requires exact catalog with 73 dataset decisions, matching projection hash, active privacy version and rules covering all 15 classes. Snapshot review JSON is deliberately not executable. Proposed artifact and snapshot TTL 7d, signed URL <=900s; verify actual delivery implementation.
## Concrete coverage regression
Migration 20261125231234_agreement_personal_periods.sql adds private.agreement_personal_periods (agreement_id, account_id, starts_at, ends_at, updated_at). DEV has 1 row. Not in closure dataset catalog; no direct mention in redaction relation list or export snapshot. Has FK agreement_id ON DELETE CASCADE, but no FK to app_accounts, no custom triggers. Closure can preserve agreement core and retained subject: cascade alone is not sufficient proof of subject erasure. Review account-scoped deletion, export and closure concurrency; do not delete another participant's personal period. Evaluate including this in existing calendar projection vs new dataset key; update export cardinality/contract if needed. Test read/write denial after closure starts, retained agreement, active/closed agreements, simultaneous two participants, retry, export owner scope, legal hold only if justified, restore. No mutation applied.
## Other source drift candidates
Migration 20261128183009_r09_withdrawn_final.sql replaces private.push_suppression(public.notification_deliveries), which is explicitly included in closure_source_digest_v5. Review change with latest migration inventory and prior admitted source; do not claim this is the only cause. New personal periods and all later schema/function modifications must be reviewed, including semantic sidecars, before repinning.
## Status UI
Existing app_profiles.account_type has INDIVIDUAL/TEAM/COMPANY enum and defaults INDIVIDUAL; 28 DEV profiles currently INDIVIDUAL. This is not a legally meaningful private/trader declaration and must not be silently treated as such. Design a distinct, explicit versioned declaration with UNKNOWN for unconfirmed profiles, snapshot per binding event, business details access rules, privacy/export/closure coverage.
## Next implementation order
1. Reconcile the already present live personal-period coverage with canonical migration source, then run a two-account closure/export execution test; audit new schema and function changes against admitted inventory. Do not apply the withdrawn duplicate candidate.
2. Reconcile catalog/pinned functions after review, then test fail-closed and valid paths on synthetic accounts. Do not simply replace hashes or remove predicates.
3. Resolve undecided retention durations and map approved rules to actual execution adapters; start dry-run. Ordinary retention != account erasure. No broad DELETE.
4. Review exact export fields, nested JSON, third-party rights and media bytes; document exclusions individually; implement and test delivery cleanup. Review actual privacy documents and processors before publishing bindings.
5. Implement status and legal acceptance UI/backend with the new data also covered by rights flows. No production activation until end-to-end and legal review complete.
## Reproducible checks
privacy-preflight-readonly.sql and privacy-personal-period-coverage-readonly.sql executed successfully against DEV. These are diagnostic SELECTs, not automated release tests. No change to DEV, PROD or base branch.
