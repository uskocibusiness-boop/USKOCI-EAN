# Group media closure and composed R10 lifecycle

This follow-on changes three existing closure functions and the existing
`uskoci-account-closure-worker/closure.ts` path validator. It follows the
installed final-runtime source `58ea7b41ff6892005f6202a4dc8b5249b352e52e5d91f0341b43d3ab5a00005b`.
SQL-M02 is not included. The separate large-export repair was installed before
the successful bounded native probe; its changed claim function was exercised
and preserved, not replaced by this package.

## Fixed behavior

- Closure start and dispatch apply exact scoped evidence protection to both
  `profile-media` and `agreement-voice`. Group voice is no longer queued for an
  inadmissible destructive request while its concrete message is evidence.
- Start explicitly inventories owned group media, including objects which are
  known by their durable upload row but absent from Storage metadata.
- Claim rechecks the same owned paths before relational/Auth work. A separately
  resolved evidence hold can therefore resume cleanup. The existing unique
  generation/bucket/path identity preserves prior verified and unknown actions.
- The worker accepts the existing `group-voice-v5` M4A namespace under the same
  exact account/asset/hash checks as private agreement voice.

The SQL adds no table or function and no readiness/source seal. All three
existing functions are already in the explicit R10 source inventory. The
separate old 15-minute exact-path Storage reconciliation behavior is preserved.

## Native qualification order

The root coordinator verifies project `fvyqqudqvizjrxaflhex` before each remote
operation. Run `preflight.sql`, then `native-rollback-probe.sql`. Only successful
completion of that bounded native probe admits this three-function `forward.sql`, followed by exact `readback.sql` and
saving its actual responses. No script resets LAB or accesses DEV.

The native probe first applies, exactly rolls back and replays the three
definitions. Its entire fixture is under a savepoint and final outer `ROLLBACK`.
It uses actual native roles, session rows, RLS, constraints, triggers and the
installed business RPCs for:

1. Existing group PHOTO/VOICE membership, visibility, upload admission and
   unknown-outcome handling.
2. Complete current export-policy validation, actual owned AI pin/location and
   group-media projections, request/claim/complete/replay, foreign denial,
   exact grant resolution and revoke/late-confirm refusal.
3. Actual observed AI abandonment and a one-second explicitly synthetic policy;
   hold, stale attempt and policy-race refusal, then atomic deletion and replay.
   No retention trigger is disabled and no abandonment time is backdated.
4. A real support command retaining the exact group voice. Ordinary relational
   work completes while the scoped evidence and Auth identity remain protected.
   This branch is rolled back; rollback is not represented as a legal hold
   release or support-case disposal.
5. Separate unheld PHOTO and VOICE closures through actual preparation, review,
   start, claim and dispatch. A false Storage absence is rejected. The managed
   platform refuses direct metadata DELETE, so these branches correctly stop at
   `STORAGE_API_REQUIRED`; neither relational work nor Auth deletion starts.
6. A separate synthetic account which owns no Storage object closes through
   every compiled real redaction step, synthetic Auth evidence completion and
   final receipt/replay. Its AI messages, structured facts and pin pending/results
   disappear; its pseudonymous conversation header is retained by the existing
   contract. The media branches' objects and unrelated identities remain intact.

### Explicit test-input boundary

`technical-fixture.sql` temporarily replaces only the historical expected source
constant in the otherwise unchanged `retention_ai_source_ready()` predicate
with the exact candidate digest. It verifies the full predicate, confirms that
this replacement cannot change the digest being compared, and supplies the
matching `closure_erasure_source_v5` row only inside the rolled-back fixture.
The wrong-seal negative still fails closed. This is a qualification input, not
a durable success certificate, legal approval or an admitted production seal.
The permanent forward migration contains neither operation.

### Actual managed Storage boundary

The first full native attempt (exact SHA-256
`7200f85d2e7eeb57c83be8c0b964566eaa3b0b20ac8b00a7cf9ae4b257335652`)
failed and rolled back: `storage.protect_delete()` raises SQLSTATE 42501 for a
direct Storage metadata DELETE. `native-full-storage-attempt.sql` preserves that
exact failed source. The guard is not disabled, its API settings are not spoofed,
and no object is renamed, hidden or marked absent to manufacture a result.
The revised probe qualifies concrete scheduling, holds, authorization and
ordinary relational erasure while explicitly keeping full R10/Storage HTTP
qualification false. The candidate three-function repair may be assessed on
that bounded evidence; it does not certify real media deletion.

Redaction certificates are created and consumed only by the actual guarded
redaction RPC. The driver never fabricates a redaction certificate or writes an
action/step to VERIFIED. The managed Storage refusal is an explicit negative
control. Auth completion independently rejects a live identity and a remaining session
before the synthetic Auth readback is supplied. These external-result seams
are **SQL metadata qualification**, not physical Storage bytes, GoTrue HTTP
deletion, real JWT verification or phone qualification. Those remain separate
end-to-end tests using the deployed services.

The native group fixture adds an explicitly empty `scope_note` to its synthetic
agreement terms at creation. This is legitimate known-empty input. The actual
historical unknown-attribution exception remains unchanged.

## Reproduction and local evidence

Run `build.py` with Python and pglast 7.x. It pins the exact 103-function
read-only capture in `../lifecycle-preimage.json`, the installed runtime/cohort,
the three before/after bodies with owner and ACL, and the actual Edge source.
All generated SQL is parsed before writing the manifest.

`node --test scripts/closure-group-storage-lifecycle.test.cjs scripts/group-media-closure.test.cjs`
passes **7/7**; output is `local-tests.tap`. The three SQL tests exercise actual
captured/repaired functions and the media protection predicate in PGlite with
explicit technical-seal/session/relational seams. The four Edge tests execute
the actual worker and transport validators with controlled RPC/HTTP responses.
They prove concrete scheduling, scoped refusal, exact namespace admission and
unknown-result reconciliation. They are not substituted for the native probe.

## Recorded LAB installation

`native-execution.json` records a successful bounded native probe, forward and
exact readback on LAB. Migration `20261211214642`,
`lab_group_closure_integral_20261211`, installed only the three function changes.
Readback observed source
`cd36a85e344bbf51e25734c6bec542ec953a3680df4cf23824018871d6dba2a8`
and erasure
`e045da417614a5e8568267572e42f6992c46aa601ef88219731eb11aad71fc5f`.
Auth users and Storage objects were both zero; retention readiness remained
false and the erasure binding null. The exact forward, probe and readback hashes
are pinned in that saved response and matched by the generated manifest.

The generator describes its reproducible source output and references the
separate execution evidence; regenerating source cannot itself certify a remote
execution. Full R10, Storage HTTP, Auth HTTP and physical device qualification
remain false in this LAB evidence. The existing O-09/O-10 approvals and
publication-state boundaries remain recorded in the parent package.

## Real HTTP continuation without extracting server credentials

`http-media.cjs` provides a separate runnable `prepare` / `qualify` driver.
`prepare /absolute/private/scratch/directory` creates four random passwords and
their bcrypt hashes in mode-0600 files under a mode-0700 directory outside the
repository. The root coordinator may execute the generated private `seed.sql`
only after verifying the exact LAB and an operational real cleanup transport.
The seed itself requires the actually qualified closure binding, the installed
closure repair and an empty LAB. It does not activate that binding. Auth users
and email identities are confirmed synthetic fixtures; no email is sent and no
session is manufactured. Store the returned public context as `context.json`
and only the LAB publishable/anon key as `publishable.json` (`{"key":"..."}`).

`qualify /absolute/private/scratch/directory` signs in through actual GoTrue,
keeps the returned JWTs only in memory, and calls the deployed media Edge:
group image sanitization/upload/replay/attach/owner+peer read/foreign denial,
group voice exact binary roundtrip, and private voice with the synthetic Android
mdta fixture. It writes only non-secret observations. Its final state remains
`HTTP_MEDIA_PASS_CLEANUP_PENDING` until real cleanup and empty readback are
separately recorded. It never uploads a server key, changes R10 or deletes
Storage metadata to pretend that actual objects were deleted. A partial run
keeps the private fixture journal and credentials for accountable cleanup.

The direct LAB HTTP path was reachable during read-only checking (unauthenticated
Auth health returned 401). The concrete cleanup prerequisite is still the
existing internal closure worker's legitimate server transport plus
`USKOCI_ACCOUNT_CLOSURE_WORKER_ENABLED=true`. Ordinary users cannot bypass the
group-media Storage restrictive policy. Do not commit the Auth fixture until
that prerequisite is available, and do not add a test-only authorization bypass.
