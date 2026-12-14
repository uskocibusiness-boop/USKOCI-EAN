# R53 unfinished upload24h — separate827 source

This package implements the already approved `MEDIA_OBJECTS` unfinished-upload period using the existing retention queue, maintenance tick and Storage worker. It does not change any of the fifteen retention classes, the legal identity, policy periods or the first free release.

## Source boundary

The declared preimage is the frozen six-SQL812 Agreement-content package. The local fixture proves that preimage by replaying its exact reviewed files over the independently qualified native797 archive, then checks the actual812 routine/170 relation census. Native812 qualification, capture and export-projection values remain `null` in this prepared review input until their original evidence is available. This package does not infer those values from a proposed source.

Expected postimage is827 application routines (826 functions and one procedure),170 application relations,160 tables. There are15 new private helpers and39 changed existing routines. There are no new tables, schedulers, workers, public RPC signatures or Storage action fields. The current production readiness function and its closed source literal are unchanged.

Apply this separate source, only after its own qualification and current target admission, in this order inside one transaction:

1. `schema.sql`
2. `new-functions.sql`
3. `upload-rpcs.sql`
4. `integrations.sql`
5. `export.sql`
6. `grants.sql`

The target is declared812; this is not a migration that can be replayed on an arbitrary older hosted LAB.

## Exact business scope

| Stored upload | Clock | Eligible states | Physical result |
| --- | --- | --- | --- |
| Owned TASK and AVATAR | finite server `created_at` | PROCESSING or STAGED | FAILED, no output metadata, original input/command identity retained |
| Private Agreement PHOTO | finite immutable `admitted_at` | PROCESSING or STAGED | Same fixed FAILED receipt |
| Private Agreement VOICE | finite immutable `admitted_at` | PROCESSING or STAGED | Same fixed FAILED receipt |
| Group PHOTO and VOICE | finite server `admitted_at` | PROCESSING or STAGED | Same fixed FAILED receipt, including NULL dispatch deadline |

The deadline is exactly86,400 seconds after the original admission clock. No `updated_at` inference or historical backfill is introduced. Unknown/nonfinite clocks remain untouched. READY, FAILED and CANCELLED rows are outside this candidate; an old READY upload is not reclassified as unfinished.

An unfinished upload's period is independent of whether its Agreement later completes. This package does not add any periodic deletion rule for cancelled Agreement content.

## One cleanup owner and recoverable user action

The existing retention job is the durable retirement receipt. It is created only after the real deadline, exact parent/owner identity, holds, evidence, shared-reference and active-closure checks pass under the existing producer/reference locks.

From that committed claim onward, the old upload command reads as the existing terminal FAILED state. Its original input fingerprint, size/type, admission time and client/attempt identity remain for idempotency. A new client key can start a new upload; capacity and LIST queries exclude retired attempts. The client still sees the need to upload again. Existing terminal-parent writing restrictions remain: READ returns the retained receipt, while CLAIM may return the existing parent-not-editable error.

The stored row is not falsely rewritten to a completed cleanup state while asynchronous Storage deletion remains unknown. For a row with an exact canonical object path, the same Storage worker must dispatch its existing action and positively verify absence. Only then may the executor apply its fixed FAILED patch. The per-row certificate binds the backend, transaction, relation and exact before/after hashes. A completed job drops its full `document` copy.

Old STAGE, DISPATCH, SETTLE and output completion cannot revive the retired command, including an otherwise idempotent SETTLE that would have returned early. Original READ/CLAIM transfers contain no staged path/hash/byteSize and use NOT_DISPATCHED with NULL outcome. The exact old Storage path is fenced from the first committed retirement job, even before worker dispatch.

Need or Agreement cleanup that already owns an unfinished asset's queued path completes first. If unfinished cleanup owns first, their existing row blockers defer only that asset until its job succeeds. This prevents a second executor from deleting the row and stranding its pending job. Their exact certificates can clean the minimal receipt later once unfinished work is complete.

Non-SUCCEEDED unfinished work contributes the existing closure PENDING_WORKFLOW blocker. A persisted active closure on a relevant participant blocks new cleanup; an already CLOSED peer does not indefinitely retain another owner's unshared unfinished upload.

## Integration and authority

The new optional strict policy adapter is:

```json
{
  "schemaVersion": 1,
  "adapterVersion": "R53_UNFINISHED_UPLOAD_V1",
  "dataset": "MEDIA_UPLOAD_UNFINISHED",
  "dataClass": "MEDIA_OBJECTS",
  "action": "DELETE_UNFINISHED_MEDIA_PRESERVE_RECEIPT",
  "trigger": "SERVER_UPLOAD_ADMISSION",
  "retentionSeconds": 86400,
  "scope": "PROCESSING_STAGED_ONLY"
}
```

The input's existing MEDIA_OBJECTS and COMMAND_LEDGERS rules are pinned in `review-input.json`. No policy configuration or source readiness is activated by these SQL files. A later configuration must measure this source's actual capture/projection and retain the approved fifteen rules.

V5 status adds the precise fifth dataset and the existing Storage-owner description. Root's connected client contract/service/privacy and two original-projection checks are separately pinned in the review input. The own export catalog/snapshot adds only `mediaAssetId` to existing `ownRetentionJobs`, with the same owner predicate and OWN_ACCOUNT_V5_20 format. It does not expose private relation names or the full authorization document.

The source digest now requires all277 listed routine signatures, including the new helpers and previously unlisted owned upload producers. The erasure program inventory also includes each affected function and the four real row triggers. All fifteen new helpers revoke execution from PUBLIC, anon, authenticated and service_role; existing service-owned entry points remain the API.

## Focused qualification

The shared behavior fixture accepts an existing query/exec database adapter. The default is the already established PGlite PostgreSQL18 relational environment; the existing native PostgreSQL17 adapter can run the same cases later. It does not create a second semantic suite.

```sh
USKOCI_UNFINISHED_UPLOAD_PROOF="$RUNNER_TEMP/unfinished-upload-proof.json" node --test --test-reporter=tap scripts/lab/r10-unfinished-upload-20261214/behavior.test.cjs
USKOCI_UNFINISHED_UPLOAD_PROJECTIONS_PROOF="$RUNNER_TEMP/unfinished-upload-proof.json" node --test --test-reporter=tap scripts/lab/r10-unfinished-upload-20261214/client-projections.cjs
node node_modules/typescript/bin/tsc --noEmit --pretty false
```

Ten connected SQL scenarios cover the six actual forms, finite clock boundaries and READY exclusion, exact holds/evidence/shared facts, blocked-policy and Storage attempt recovery, a protected prefix of101 uploads, active/closed peer closure, closure resumption and both interleaved cleanup-owner orders. There is also a real leased Need scope check for the linked row blocker.

The proof retains the original authenticated disabled/enabled status results, with the enabled result explicitly identified as rollback-only temporary source/policy admission. It retains the complete original READ and CLAIM SQL wrappers for all six forms at MINIMIZED and STORAGE_PENDING phases, plus actual own export request/claim snapshots. The client test sends original receipt subdocuments through the existing application services; it does not invent a public CLAIM flow.

At completion the fixture restores the exact closed827 readiness definition, compares the complete812 catalog after its savepoint rollback, then compares the ancestor797 catalog and rolls back the outer transaction. A missing scenario, hook failure or restoration failure keeps proof status FAILED_OR_INCOMPLETE.

The existing managed Storage metadata helper models the exact transaction-local API database context without changing roles or disabling triggers. These SQL scenarios make no physical-byte deletion or HTTP claim. Actual physical Storage qualification remains a separate native transport requirement. No hosted LAB/DEV/PROD call or paid provider call is made here.

## Prepared-source status

The files were prepared and CJS syntax parsed, with independent source review of the SQL boundaries. No runtime PASS is asserted by this document. The next authorized action is the single scoped CI qualification after root reviews the concrete source and preserves the immutable812 lineage. Original FAIL evidence must be kept if a runtime issue appears.
