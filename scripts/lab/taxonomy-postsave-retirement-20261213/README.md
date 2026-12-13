# AI-006 / SQL-014: post-Save taxonomy retirement preflight

Status: **read-only inventory, no forward/rollback and no LAB deployment**. Run
`preflight.sql` against the intended LAB project before preparing one coordinated
retirement with R10. This is deliberately not a migration.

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
