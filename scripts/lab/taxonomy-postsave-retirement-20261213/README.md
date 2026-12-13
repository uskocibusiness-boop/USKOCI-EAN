# AI-006 / SQL-014: post-Save taxonomy retirement preflight

**Historical partial package:** the later LAB ledger `20261213141036` already
retired the remaining outbox chain. Its recovered source and readback are in
`../taxonomy-postsave-final-retirement-20261213/`. The preflight below addresses
the earlier state and must not be rerun as a current-state read on the upgraded
LAB, because it intentionally references the now-removed relations.

Status: **two producer triggers retired on LAB, ledger `20261213122038`**. Run
`preflight.sql` against the intended LAB project before a coordinated full
retirement with R10. The two producer triggers can be retired independently;
the outbox/control, RPCs, inactive Cron, 410 Edge slugs, and closure/export
inventory remain for the later connected change.

Readback on `fvyqqudqvizjrxaflhex` (2026-12-13): one established V2 ROOT,
zero `private.work_taxonomy_review_outbox_v1` rows, enabled control row, and
two enabled producer triggers (`taxonomy_enqueue_need_accepted_v1` on
`private.ai_task_review_commands`, `taxonomy_enqueue_worker_saved_v1` on
`private.worker_ai_saves`). The producer returns before enqueue on V2/ROOT.
The `uskoci_taxonomy_postsave_tick_prod` Cron job is inactive. Deployed Edge
slugs `uskoci-taxonomy-postsave-worker` v12 and `cf-inject-qz3qzv` v3 are
410 `USKOCI_LAB_INTEGRATION_DISABLED` stubs. The old paged catalog query
was already retired separately; do not restore it.

The remaining outbox RPCs are referenced by both
`private.closure_source_digest_v5()` and
`private.closure_erasure_program_digest_v5()`. The outbox relation is explicitly
listed by `private.closure_taxonomy_inventory_v1()`, redaction relation/scope/
patch functions, and the source/schema digest. A standalone `DROP TABLE` or
`DROP FUNCTION` would leave R10 and account export/closure inconsistent. The
reviewed-batch and signed need/worker bindings are active V2 authorities;
do not remove them because their names resemble the legacy outbox.

For the coordinated change: first confirm the live V2 signed Save/Publish
path and no external caller of the old RPCs or 410 slugs; remove the two
producer triggers and old claim/bind-ready/reconcile/finalize chain; remove
only the empty outbox/control relations and the inactive Cron/410 slugs;
update closure/export inventories and R10 source/erasure/schema digests with
an exact rollback preimage; then run native fresh/upgrade, signed Save, account
export/closure, R10, and LAB readback. Existing `scripts/ai13-catalog-structure-v2.test.cjs`
still creates legacy producer fixtures and needs a business-contract update
in that same change. No production user data requires preserving the empty
outbox, but R10 remains a real security boundary.

## Executed partial step after SQL-018

`producer-triggers-forward.sql` removes only `taxonomy_enqueue_need_accepted_v1`
and `taxonomy_enqueue_worker_saved_v1` from their exact parent tables. Both
currently have `tgenabled='O'`, invoke the same helper body (`prosrc` MD5
`3fd66fb507b1aed3ad7af101daa4a889`), and the V2/ROOT helper returns before
enqueue. The outbox is still empty. `producer-triggers-rollback.sql` recreates
the exact two trigger definitions. Both scripts require empty R10 seals and
NULL bindings and check the pre/post schema, source, and erasure digests.

Current LAB preimage after SQL-018: schema
`1880d4ea235d274b4d59f4c8c4d05499cb1209ab293317853d43f08468b27a97`,
source `66e2532bc05e86df91bd3768945afaecb939cec894dce5c215584807729192e9`,
erasure `9b08c2a37c3f91df768f638242b0cf5f7c7944fa070b5bd4ef725459b2c92184`.
The first read-only projection after dropping only these triggers was incomplete:
it modeled the schema digest but missed indirect source and erasure inputs.
The actual values were obtained inside a deliberately aborting LAB transaction.
The post-drop digests are schema
`842c5a508e3ed157a4779d745ce73e9422ce96404edefc75ea6fead3b4f2b46a`
source `3387dab2eddd2cf53675997d3487e25302336fc87aa3d385b0fd4f85a8e78206`
and erasure `8fad599ecfd65e5cef506440d1ec2d16376e63e3273ddd710b2baaed9be670eb`.
The first forward attempt failed at postflight and rolled back; the subsequent
diagnostic deliberately raised an exception after both drops and also rolled
back. The corrected forward and rollback pin all three measured digests.

`node --test scripts/lab/taxonomy-postsave-retirement-20261213/producer-triggers.test.cjs`
checks the exact DDL scope and a local PGlite forward/rollback roundtrip. The
first hosted application failed postflight and rolled back; an intentionally
aborting diagnostic transaction exposed the three exact post-drop digests.
The corrected package was then applied to LAB and read back with both triggers
absent and the outbox still empty. Neither diagnostic left a ledger entry.
