# LAB export outcome — 11.12.2026.

## Current boundary

The captured claim returned `EXPORT_SNAPSHOT_TOO_LARGE` without changing the
receipt. Both direct retries and global maintenance could leave the same
oversized request in `REQUESTED` indefinitely. The first SQL test executes that
captured definition and reproduces the failure twice before testing the delta.

This package closes that lifecycle failure through the existing SQL owner,
worker, service and export screen. It preserves the existing **8,388,608-byte**
artifact/Storage/client boundary. It does **not** qualify delivery of a complete
export above that boundary. That remaining WI-70 requirement stays open.

**Source, local integration, native rollback/replay and durable LAB SQL apply
are verified. The export Edge v13 runtime is byte-for-byte verified from remote
checkpoint a0db801; authenticated HTTP and physical-device qualification remain pending.**
`native-execution.json` records the successful native replay, durable forward
and exact readback. The installed claim body is
`10f6b04f90bd008cd95ede956c1eedb7`; the forward SHA256 is
`18b04d7f35eebba977b2584a6688d171d53b8295e1c9089eb79c21d8110793ef`.
Readback confirms zero Auth users, requests, artifacts and Storage objects, with
the export policy still inactive. No synthetic fixture or policy was retained.

## Authoritative result and retry

Only `public.rpc_claim_data_export(uuid,uuid)` changes. An oversized snapshot
atomically sets the existing receipt to `FAILED`, supplies `completed_at` and
`failure_code=EXPORT_SNAPSHOT_TOO_LARGE`, clears any automatic next attempt and
records the existing `DATA_EXPORT_ATTEMPT_FAILED` audit event. It does not create
an artifact or increment the count of Storage attempts. A global claim continues
to another eligible request in its existing bounded batch.

If an earlier producer lease expired with an unknown Storage outcome, the same
artifact identity and path remain recorded. Existing cleanup becomes due, and
any download grant is cleared. No speculative file deletion or alternative
Storage owner is introduced.

The unchanged request RPC replays the same client key as the same terminal
receipt. An explicit new user action supplies a new key. The worker returns the
bounded `SNAPSHOT_TOO_LARGE` reason without Storage I/O. The screen reads the
authoritative status after every successful `NOT_READY` preparation response.
If that read fails, it requires refresh before another write; it does not infer
`FAILED` from the Edge response. A response for the previous receipt cannot be
attached to a newer one.

A confirmed READY or terminal receipt also supersedes the worker's earlier
transient refusal. An uncertain completion that actually committed cannot leave
a retry warning beside an authoritative ready copy.

The persisted terminal reason remains visible after remount, stops the old
prepare action and opens the existing private `PRIVACY_RIGHTS` support route.
Support navigation submits no message and does not create another export.

## Source, qualification and reproducibility

`preimage-readback.json` was captured read-only from exact LAB
`fvyqqudqvizjrxaflhex`, with its isolated-LAB environment marker and zero export
requests/artifacts. It matches the pre-existing lifecycle capture at
`../final-runtime-20261211/lifecycle-preimage.json`. The generator pins that file's
SHA256 and the live function body/owner/ACL/search path. Four adjacent contracts
remain unchanged: request, status, lock and snapshot. CREATE OR REPLACE preserves
the claim's service-only ACL and postgres owner.

Run `python scripts/lab/export-outcome-20261211/build.py` from the repository to
reproduce the SQL and `manifest.json`. No remote operation occurs in the builder.
The generated stages are:

1. `preflight.sql`: exact target and five source/ACL/owner checks.
2. `native-replay-probe.sql`: candidate, exact rollback and reapply; native
   authenticated/service roles, synthetic Auth sessions, real request/status/
   claim/locking/constraints; terminal replay, explicit new key, the exact byte
   boundary, multibyte overflow, global progression, unknown artifact cleanup,
   policy refusal and forbidden caller.
3. `forward.sql`: the one-function durable delta, only after the native probe.
4. `readback.sql`: read-only exact source/ACL/owner checks and safe aggregate
   counts.
5. `rollback.sql`: restores the exact old function. It does not erase committed
   receipt outcomes or reopen failed requests.

The native probe deliberately substitutes **only its snapshot payload** within
a savepoint to reach the exact byte boundaries. It uses the existing complete
final-runtime policy fixture and the actual policy validator. Those synthetic
policy rows are not legal approval or activation. Snapshot definition, Auth
rows, policy rows, requests and artifacts are all restored by `ROLLBACK TO`
before the final source readback, and the whole probe ends in `ROLLBACK`.
Preconditions reject a populated LAB fixture surface. No Storage HTTP, email,
paid provider or production operation is part of the probe.

## Local evidence

`local-tests.tap` contains **23/23 PASS**, exit 0, from:

- `scripts/export-outcome-sql.test.cjs`: 8 tests against captured/candidate SQL,
  real request/artifact DDL and constraints. Policy, snapshot payload, digest and
  audit sink are explicit local fixtures. This is not native crypto evidence.
- `scripts/export-outcome-flow.test.cjs`: 8 tests executing the real Edge handler,
  strict client decoder and mounted route/editor/presentation at inert network
  and native UI boundaries, including lost readback and retired screen ownership.
- `scripts/privacy-support-entry.test.cjs`: 7 existing private-support regression
  tests, including account/draft ownership.

TypeScript `--noEmit` passes. `local-proof.json` records the tested source hashes,
TAP hash and exact scope. The prior 3292/3295 global run is unchanged; no new full
suite or APK was run for this block. Final qualification still requires the
integral source checkpoint and the explicit CI build gate.

The first native probe refused its global scenario because several requests in
one multi-command call shared `statement_timestamp()`; random UUID tie-breaking
could legitimately place the small request first. Only the fixture was changed
to explicitly place the oversized request first, as the local test already did.
The same global progression assertion then passed with native probe SHA256
`9b93ecd7dfc4382b09d0580b6541cf70dcdea53f3800b0b0dbbb8bffa660877b`.
The production SQL did not change between those probes.
