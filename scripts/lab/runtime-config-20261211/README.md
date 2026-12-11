# LAB runtime reference configuration, 11 December 2026

This package transfers the existing reviewed publication configuration and the
minimal agreement revision publication into **LAB `fvyqqudqvizjrxaflhex`**.
The Dashboard may still call this project `USKOCI-PROD`; the exact project ref
and `ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION` marker are authoritative.
DEV `leqcwgzvjsxugfgzdmth` was read only while capturing the reference.

## Exact changes

- Insert `PRESELECTION_QA_V1` version 1 and its five rule references.
- Insert `RS_PUBLICATION_POLICY_MINIMUM` version 1 and its sixteen rule references.
- Preserve every captured policy ID, timestamp, provenance and executable-content
  hash. Both existing documents passed `publication_policy_document` and
  `publication_policy_bundle_ready` on DEV. Their provenance explicitly states
  `legal_certification=false`; this transfer does not reinterpret that status.
- Insert the exact singleton/enabled rows in
  `taxonomy_match_scope_control_v1`, `work_taxonomy_binding_control_v1` and
  `work_taxonomy_review_outbox_control_v1`.
- Add only `public.agreement_invalidations_v1` to `supabase_realtime`. Its two
  columns are `agreement_id` and `revision`. Message bodies, precise locations,
  media references and other tables are not published by this package.

The V2 catalog remains the LAB catalog, with 369 established nodes and fingerprint
`cdd57193ec74a835a930af6ccb3237a6cde34478a172cede71405583bf2ff935`.
No DEV category identity, review receipt, account or business row is copied.

The existing V2 Save/Accept path commits synchronously. The captured outbox trigger
returns for `CATALOG_TREE_V2` reviews or an established ROOT, and its recovery
helper does not create V1 work after that cutover. The binding helper still
rechecks signed owner/receipt/revision data. No routine is replaced or invoked as
a writer here. The restored match-scope row currently has no active SQL caller
in LAB. These flags do not start a worker or reintroduce the retired taxonomy
postsave Edge function/Cron job.

## Apply and rollback order

Apply `scripts/lab/runtime-20261211/` CORE first. Then select the exact LAB ref,
execute this directory's `preflight.sql`, apply `forward.sql` atomically, and run
`readback.sql`. The parent integration agent owns remote application.

For a rollback rehearsal, run this directory's `rollback.sql` **before** rolling
back CORE. `forward.sql` can then be replayed after CORE is reapplied. Rerunning
forward on an already-installed or partially changed configuration deliberately
fails instead of overwriting a newer state.

Preflight and both transaction directions require the captured catalog and
invalidation security surface, eleven exact routine definitions/ACLs, an empty
Auth/Storage environment, an empty HTTP queue, no active Cron, and no erasure
binding. Forward requires the five destination configuration tables and the
Realtime publication to be empty. Rollback requires the exact installed rows
and publication membership; changed policy provenance or additional state is
not deleted. The rollback window therefore ends when persistent user scenarios
or runtime activation begin; do not remove those guards to force a rollback.

Both transactions preserve the legal/retention counts and leave all external
integration switches untouched. They do not make legal acceptance ready, bind
erasure, enable export/closure workers, enable paid AI, send push/email, or
enable Cron. Existing RLS restricts revision rows to authorized agreement
participants and is checked before and after the change.

## R10 digest composition

`agreement_invalidation_surface_v1()` includes publication membership, and
`closure_source_digest_v5()` includes that surface. Adding or removing the
publication intentionally changes the source digest. This package asserts that
the source/invalidation digest changes while the erasure and schema digests
remain unchanged **within its transaction**, and that legal/retention/binding
counts do not change.

There is no hardcoded global source digest because CORE changes it first.
Record the current source/erasure/schema values from `readback.sql` after each
stage. No new erasure binding or R10 GO is written. The old native checkpoint's
hardcoded source digest is a historical preimage after this planned change.

## Reproducibility and evidence

`captured-reference.json` contains only the nonsecret reviewed reference rows,
target catalog identity and relevant security/function metadata. `build.cjs`
checks its SHA256 before generating the four SQL scripts and `manifest.json`.
It has no network or database client.

```sh
node scripts/lab/runtime-config-20261211/build.cjs
node --test scripts/lab-runtime-config.test.cjs
```

Local execution passed **9/9** checks: exact forward/rollback/replay, both executable
policy hashes, preserved V2 catalog, participant-only invalidation RLS, and
rejection of wrong target, catalog drift, message-body publication and changed
review provenance. The PGlite fixture executes the actual captured table
constraints and relevant routines, with modeled Auth/closure prerequisites.
Its scoped digest fixture exercises the real invalidation surface; it is not
the complete R10/GoTrue/client/Edge qualification.

The final generated `preflight.sql` also passed on native LAB in a **read-only**
transaction before CORE application. `qualification.json` preserves that result
and its exact SQL hash. No remote forward, rollback or replay was performed by
the author of this package. Those outcomes must be recorded by the integrator.
