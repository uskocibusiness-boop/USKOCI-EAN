# R53 completed Agreement content successor

This is a separate successor source to the actual qualified797 native archive from run49202158145, source d093c99a04555ca22a532c7984c8885554993b80. It does not alter that immutable archive or the approved15 policy rules. The Git object pins and exact dependency list are in review-input.json. Source preparation is not a hosted deployment or runtime qualification.

## Business scope

The existing marketplace retention tick now processes the ordinary content of a proved COMPLETED private Agreement after one calendar year in UTC. Both Agreement and execution must be COMPLETED, execution.version must match current_version, and the canonical completed_at must be finite. Creation/update timestamps never substitute for completion.

A shared group remains useful while its Need or any linked Agreement remains active. Group content is admitted only after the Need is terminal and every historical linked Agreement has a proved completed clock. Its deadline is the latest such completed_at plus one calendar year UTC. An active, cancelled, missing-clock or mismatched-version Agreement preserves the shared group. Cancellation is deliberately not admitted to this period without the separately pending policy interpretation.

A sender's job covers only that sender's ordinary messages and chat-media assets. It removes body/photo/voice content through a fixed marker and exact attachment detachment; sender/client command identity remains an anti-replay receipt. Agreement terms, their task photos, reviews and independent support evidence retain their existing distinct purposes.

## Existing execution owner

No Cron or new worker is introduced. Retention jobs and retention_storage_actions gain the narrow Agreement/group subject and agreement-voice bucket. The existing account-closure worker retains the same action JSON and public RPC signatures, with exact task/private/group photo/voice namespace validation in the linked Edge change.

The SQL executor mints only fixed-row certificates: backend PID, transaction ID, relation OID, operation and complete before/after hashes. Public, authenticated and service_role cannot execute the new private helpers. Existing immutable guards admit the exact certificate; their ordinary authorization remains.

Storage deletion requires the exact dispatched action, current policy/source, canonical due scope, owner and path, settled producer and fresh hold/evidence checks. Metadata absence is verified before deleting the asset record. first_dispatched_at survives recovery and permanently retires that exact path; late providers and new support references cannot resurrect it. An unknown outcome remains pending. The unchanged15-minute recovery issues a new attempt only when a genuine object is still present.

All current participants' account-wide holds and persisted READY/EXECUTING/FAILED closure states protect shared processing. Active closure executions are checked separately. A CLOSED peer does not retain another still-open owner's content forever. Independent evidence media remains; unrelated AI-conversation-only holds do not cover chat voice.

Parent/action scans do not impose a pre-lock100 candidate cutoff. Busy or closing subjects cannot hide a later independent one. Asset work selects eligible records before the100-row mutation budget, excludes already queued non-VERIFIED objects, and reports remaining protected/pending work. Maintenance and Edge work remain bounded.

## Canonical cancellation timestamp

cancellation-clock.sql adds only canonical cancellation clock/source columns and a guarded server transition timestamp. Historical backfill accepts a surviving exact Agreement/version cancellation event or accepted mutual-cancellation receipt. Conflicting or missing evidence leaves NULL. It never uses updated_at or manufactures an observation date.

The existing reader prefers this canonical clock. Its legacy display fallback stays compatible with the current non-null client timestamp contract; that fallback is never a retention or export authority. Export adds canonical cancelledAt with NULL for unknown history, and ownRetentionJobs agreementId/groupId under the unchanged account ownership filter.

## Source and qualification boundary

The package contains6 SQL files. Installation order inside one owned migration transaction is schema.sql, cancellation-clock.sql, new-functions.sql, integrations.sql, export.sql, grants.sql. The actual count is expected to change797→812 functions; application relation count stays170 including views/sequences. All15 new helpers and the existing cancellation reader are included in the source/erasure program. The source list has253 exact signatures. Existing privacy/source readiness remains closed until a new actual source and export-projection hash is measured and admitted.

The initial focused behavior suite uses the existing explicitly declared PGlite managed-platform fixture. It verifies the797 preimage against the actual native artifact, applies these exact reviewed SQL blobs, exercises real RPCs/constraints/triggers, temporarily admits the exact local source seal for rollback-only semantic work, restores readinessfalse and proves exact797 full-catalog savepoint rollback. prepare(existingDb) accepts a real query/exec adapter so native execution can reuse the same cases.

Run:

    USKOCI_AGREEMENT_CONTENT_PROOF=/absolute/output/proof.json node --test scripts/lab/r10-agreement-content-20261214/behavior.test.cjs

The proof includes10 actual cases, four original private/group RPC projections for both participants, the authenticated V4 retentionStatus with readinessfalse, actual before/after/rollback counts,6 real own-account export snapshots checked for the new fields, and explicit platform seams. SQL Storage metadata deletion is not a binary Storage HTTP or GoTrue proof. Native execution and hosted calls remain false/zero in this first fixture report.

The linked client-projections test consumes those original RPC results; the existing Edge and retention-contract suites and TypeScript check cover the associated wire integration. No visual redesign is part of this source.
