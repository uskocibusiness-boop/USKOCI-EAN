# SQL-M02 — original publication audience, measured continuation

## Active LAB status — 2026-12-12

The durable M02 package in `durable-install/` was installed on the isolated
LAB project `fvyqqudqvizjrxaflhex` by migration `20261212150211` and passed
its exact postflight readback. A later rollback-only signed Publish probe
reached one original member, one opportunity and one in-app event without a
duplicate on replay. See the latest M02 checkpoint in
`docs/plan/CODEX_PLAN_RADA.md`. The dated preparation notes below describe
the source-only state *before* installation. Do not rerun the original
`durable-install/forward.sql` against the active LAB project.

## Historical pre-install preflight — 2026-12-12

The seven pinned as-of source SHA256 values still match `asof-checkpoint.json`.
The focused local suite passed **27/27** sequentially. On the exact LAB project,
the read-only R10 preflight returned `M02_R10_PREFLIGHT_PASS`, and one native SQL
transaction executed the M02/R10 definition replay, restored the original R10
bodies, returned `M02_NATIVE_R10_DEFINITIONS_RESTORED`, then rolled back.
Read-only postflight confirmed all three M02 relations absent, the original
closure/export body hashes, 76 export datasets, and null closure, erasure and
export bindings. Exact source hashes and results are recorded in
`m02-preflight-20261212.json`.

This established source integrity and a reversible definition composition. At
that checkpoint M02 was **uninstalled**. A durable LAB application still required a true native
two-session publication/edit and publication/GC proof; signed canonical and AI
publish through actual queue chunks and outcomes at target scale; actual R10
worker export and owner/peer closure with hold/erasure behavior; then fresh
preimages, a connected migration, rollback plan and exact postflight readback.
The isolated concurrency fixture described below was not run in this checkpoint.

## LAB verification and R10 composition on 2026-12-12

Read-only verification of the explicit LAB project `fvyqqudqvizjrxaflhex`
confirmed the `ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION` marker, zero
pending `net.http_request_queue` requests, no installed
`private.dispatch_publications_v1`, and no active R10 closure, erasure, or
export policy binding. The five execution-owner `prosrc` hashes in
`preflight.sql` still match LAB. The eight R10 function hashes needed for a
future composition are recorded in `r10-readback-20261212.json`; no R10
function was changed. `private.identity_admitted(uuid)` is the installed
immutable `select false` function, so identity-required publication behavior
must be qualified before release if that option is available to users.

The seven as-of SQL sources remain **source only**. The retained
`asof-retention.sql` is an earlier source-only experiment; only its bounded
GC function is selected into generated `asof-gc.sql`. Its separate export and
erasure helpers are not part of the proposed active system. The existing R10
closure and export own those operations.
Their 24 focused PGlite tests passed sequentially on 2026-12-12 with
`node --test --test-concurrency=1 scripts/distribution-asof-{context,fit,queue,retention,sources,taxonomy,witness}.test.cjs`
(Windows PowerShell requires the seven explicit paths). These tests do not
prove the native two-session publication/GC race, full R10 inventory and
export/erasure composition, or a real end-to-end published task. The earlier
parallel run exhausted PGlite WASM memory; the sequential run passed.

`build-r10-composition.cjs` now composes the three M02 relations into the
existing R10 closure relation/scope/patch and service worker, plus three
explicit export datasets, snapshot rows and `OWN_ACCOUNT_V5_20`. It emits
complete functions (`r10-forward.sql`) and exact original definitions
(`r10-rollback.sql`) from `r10-preimages-20261212.json`. The dynamic R10
schema/erasure digests include the changed table/closure program; the export
projection SHA includes the changed catalog and snapshot. No new closure or
export entry point is added. A future policy must explicitly decide all three
new datasets; no policy is activated by this package.

Read-only `r10-preflight.sql` returned `M02_R10_PREFLIGHT_PASS` on LAB. The
entire as-of source, GC, R10 forward, R10 rollback and integrity assertion
chain ran in **one native PostgreSQL LAB transaction** and ended with
`M02_NATIVE_R10_DEFINITIONS_RESTORED`, then `ROLLBACK`. Postflight readback
confirmed that M02 tables do not exist and the preimage R10 bodies and 76-key
export catalog are unchanged. Three focused R10 PGlite tests pass, covering
relation scope, pending audience refusal, a legal hold and catalog/snapshot
agreement. This is a native DDL/replay/rollback proof, not an end-to-end
closure, export or dispatch proof. The complete focused run passed 27/27
sequential tests. `r10-native-proof-20261212.json` records the exact markers,
postflight hashes and limits without personal data or secrets.

Before durable LAB activation, pin current LAB preimages again, run a true
two-session publication/GC/erasure race, and execute synthetic signed publish,
queue, account export and closure through the real workers. The existing
`preflight.sql` must still pass. Do not deploy M02 partially; the current
package has no approved durable forward migration.

This folder belongs to existing SQL-M02 / WI-33/34 / O-10. At the historical
checkpoint described here, **M02 was not installed and this folder was not yet
a deployable migration.** It preserves rejected native
experiments and the connected asynchronous continuation, within the existing
plan. The authoritative current implementation sources are the `asof-*` files;
`compiled.sql` and `batch-matcher.sql` remain historical diagnostic comparators.

## Current saved source checkpoint

- `asof-sources.sql` and `asof-source-triggers.sql`: 14 minimal source-row fact
  projections, immutable versions/tombstones, indexed ownership lookup and exact
  snapshot visibility. No biography, conversation text or provider response is
  copied. A one-time, guarded backfill is separate from publication.
- `asof-taxonomy.sql`: one typed-row taxonomy predicate for both current indexed
  inputs and publication facts. The original indexed scalar route is retained;
  the rejected global scalar plan is not activated.
- `asof-context.sql`: the existing full-fit, geography and calendar business
  bodies with explicit current/as-of input adapters and unchanged refusal order.
- `asof-publication.sql` and `asof-fit.sql`: a small task-only witness records
  `pg_snapshot`, top-level `xid8` and a CACHE 1 sequence barrier. It creates no
  member or delivery. The existing background queue computes UUID-keyset
  technical chunks, records original members, then prunes exact task inputs.
  Snapshot references also pin immutable CITY boundary creation visibility.
- `asof-orchestration.sql`: the existing enqueue and dispatcher owners consume
  original membership and current relevance. Empty technical chunks continue
  immediately. Every retained original member receives a final delivered,
  deduplicated or currently-refused outcome, with existing internal reason codes.
  A delivery outcome means a committed opportunity/event, not physical push.
  An emitter failure rolls back the original-member progress and outcomes.
- `asof-retention.sql` is an **uninstalled, unpinned SOURCE-only companion**.
  It prunes at most 500 old fact versions per call only when no original
  audience is pending, retaining each key's latest version and history under
  active account holds. It also provides private, ungranted own-owner export
  and closure-validated owner/peer erasure helpers. The source trigger now
  suppresses journal writes from R10-certified redaction; publication takes
  the shared GC gate. The seven matching/queue SQL files remain the pinned
  source set. The R10 inventory, export snapshot and erasure steps now have a
  generated source-only composition above; native end-to-end qualification
  remains open.

Local evidence currently covers 19 passing tests across the witness, source,
taxonomy, full-fit, context and actual queue files. This includes 27 independent
taxonomy refusal mutations, 320 exact old/current/factual full-fit JSON pairs,
real PostgreSQL range/time rules, a 50-profile empty chunk followed by a relevant
worker, and before/after-witness activation inside one transaction. The context
fixture replaces only PostGIS geometry primitives with a declared rectangle
stub; the queue fixture records a controlled emitter, not a real push provider.
The TAP files state their respective scopes. These are not native publisher,
native concurrency, R10, device or release qualifications.

Focused companion tests cover bounded pruning, an active publication, a legal
hold, own-worker versus requester export, peer erasure and certified source
redaction. These PGlite checks do not qualify the R10 integration or the native
publication/GC race.

`native-current-adapter-measurement.json` records a real rollback-only 12,000
worker LAB diagnostic of the indexed current taxonomy adapter. Ten spread
profile/refusal calls had zero full-JSON mismatches; new total/max were
134.800/85.436 ms, versus original 618.695/269.199 ms. Cold initial planning
dominated; subsequent new calls were 4.060–9.133 ms. The real LAB preimages and
zero fixture state were read back after rollback. This proves the bounded current
adapter only, not complete asynchronous publication performance.

The actual native MCP two-session probe did not overlap its readiness window;
the publication session correctly refused the missing concurrent writer. It is
not a concurrency PASS. A separate `concurrency-proof/local/` entry preserves
every MVCC assertion and requires real local TCP, PG17, NOSUPERUSER postgres and
`uskoci.r01.bootstrap=LOCAL_ONLY`; it never emulates a hosted LAB marker.

The existing `worker_dispatch_eligible_since` is a first-activation clock. It
cannot establish whether a service, mode, work area, account world, identity,
opt-in, block or calendar was eligible at a later task publication. Capturing
those facts during a later drain has the same race.

The rejected diagnostic `compiled.sql` evaluates the canonical matcher in one statement snapshot
inside the task's atomic publication transition. It stores only original
account/profile membership and an empty-audience witness. The existing dispatch
reader revalidates those members using the same eligibility rule. Later
profile changes cannot add a member. Need revisions cannot overwrite the
original audience, and the account/task delivery dedupe remains in force.
No rank, local/REMOTE preference, business wave or recipient ceiling is added.

That strategy adds synchronous work to publication and is not approved under
the clarified R13 contract, regardless of the smaller benchmark's speed. There
is deliberately no `forward.sql`, deployment switch or completed-M02 claim. A
late current-state audience or timestamp shortcut is not an acceptable substitute.

## Measured failures and the current continuation

The first real LAB helper-loop experiment captured exactly 1,000 members in
**7,689.598 ms**, before the rest of the publication transaction. Its original
audience and current-refusal assertions passed, but it was rejected against the
existing authenticated **8-second** statement limit. Its source and result are
preserved as `rejected-helper-loop*.sql` and
`rejected-sync-loop-measurement.json`; it is not a qualified implementation.

The first shared-batch revision then hit the probe's local **110-second** timeout
while comparing scalar callers. Capture had not yet been measured. That exact
revision and failed stage are preserved as `rejected-batch-or-plan*`. No M02
schema or fixture survived either probe.

The current `batch-matcher.sql` moves the existing taxonomy joins into one
canonical set owner and rebinds `taxonomy_scope_fit_v2` to it. Need admission and
the directional service path are evaluated once per scope. Separate indexed
data-access branches handle the full audience and an explicit small account
set; an optional-array OR is not used across the provenance join graph. The
worker fit scalar and batch contracts also share one owner and one pure JSON
formatter, including the original first-refusal precedence. Publication uses
one `INSERT ... SELECT` of its results. Reputation/score decoration is not an
eligibility predicate and is not recomputed for this membership capture.

The cached-plan revision subsequently passed the 1,000-worker native diagnostic
(`native-cached-measurement.json`): capture 531.614 ms, batch fit 760.357 ms,
2,002 exact JSON pairs without mismatch; ten new scalar calls totaled 50.119 ms
(maximum 5.413 ms), compared with 30.953 ms / maximum 3.275 ms for the original.
This preserves the promising shared matcher and the actual scalar cost tradeoff.

The 12,000-worker diagnostic later captured 12,000 members in 6,936.686 ms,
with batch fit 6,011.025 ms and 24,002 exact JSON pairs without mismatch. It
confirmed that the full scan cannot belong to the user-facing publication
request. Its earlier scalar adaptation also regressed at scale and was replaced
by the narrow indexed adapter described above. All fixture state rolled back.

**The owner clarified R13 again: publication must not wait for full recipient
calculation.** Therefore even a fast synchronous capture is a diagnostic
comparator, not permission to deploy this trigger. The 12,000-worker report is
also a scale measurement only. Increasing a timeout or adding a recipient
ceiling is not an acceptable resolution.

`async-input-inventory.json` records the concrete 14 mutable source relations,
minimal projections, task-only publication witness, shared source adapters and
required native proofs for the continuation. The intended publication writes
one task event plus a PostgreSQL `pg_snapshot`, top-level `xid8` and sequence
barrier, then uses the existing queue. An append-only source-row journal permits
the existing shared matcher to read exact as-of-publication inputs later. It
does not aggregate whole worker profiles during writes, and so does not create
a lost-update race between concurrent service and preference changes. Later
current revalidation remains separate.

`scripts/distribution-asof-witness.test.cjs` proves the PostgreSQL primitives
locally: subsequent commits, original negative membership, own writes on either
side of the publication barrier, DELETE tombstones and transaction/savepoint
rollback. Its in-progress-xid case is explicitly modeled; actual two-session
native commit ordering, complete source capture, bounded background chunks and
privacy integration remain required before activation. No temporal journal or
asynchronous matcher has been installed by these proofs.

## Executable proof

- `lab-preimages.json`: current LAB function definitions read without mutation.
- `build.cjs`: offline generation from pinned current LAB preimages; generates
  the shared owner, scalar wrappers and existing publication-trigger patch.
  `node scripts/lab/distribution-integral-20261211/build.cjs`.
- `preflight.sql`: identity, empty/isolated execution boundary and native pins.
- `native-measurement.sql`: installs the experiment, inserts a controlled 1,000
  worker performance fixture, executes the **real native matcher**, verifies
  1,000 recipients, and always ends in ROLLBACK. It compares 2,002 original
  scalar JSON results against one materialized batch plus the exact shared
  formatter; separately it checks/times ten actual scalar calls across five
  spread profile IDs. Capture, bulk-fit, legacy parity and scalar times are
  reported separately. The final generic `EXPLAIN ANALYZE` summaries show real
  table/index plans for single-account and full-audience access.
  Only bulk fixture insertion bypasses triggers, as in the existing load seed.
  It does not qualify Auth/review/publish writers, actual providers, concurrency,
  device behavior, privacy activation or release. No push emitter is called.
- `native-measurement-report.sql`: the migration API variant raises the explicit
  `M02_MEASUREMENT_ROLLBACK` diagnostic **after** all assertions and metrics. Only
  this exact marker is an expected diagnostic rollback; an earlier SQL error or
  timeout is a failed probe. Prepared EXPLAIN statements are explicitly
  deallocated on both success and exception paths.
- `scripts/distribution-publication-membership.test.cjs`: three PGlite tests use
  the exact generated publication/candidate code with explicit controlled leaf
  eligibility facts. Expected recipients are independently specified. They
  exercise later eligibility changes, current refusal, revision/retry, empty
  original set, atomic failure, restricted access and account deletion cascade.
- `scripts/distribution-batch-fit-parity.test.cjs`: exact original/new scalar JSON
  and original cheap-plus-detail gate equality across 160 combinations of
  execution scope, geography, block, world, identity, calendar, own task and
  profile status; current response/delivery revision and notification-clock gates.
- `scripts/distribution-batch-taxonomy-parity.test.cjs`: the actual original and
  new taxonomy SQL on three accounts and both scopes, with independently expected
  exact/inherited/sibling outcomes and 27 provenance/refusal mutations. Its leaf
  path and handoff providers are controlled fixtures, not real native PostGIS.

The remaining asynchronous proof must cover actual signed canonical
and AI publication, simultaneous edits and publication, both execution scopes,
task revisions, real dispatch chunks/recovery and original audience set equality
at 12,000 or more workers. Capture latency must be judged against the existing
R13 publication requirement, separately from total delivery throughput.

## Privacy integration boundary

`dispatch_match_facts_v1` requires owner/peer erasure and own-owner-only export.
The generated R10 composition wires those operations into the existing closure
and export owners; it is not installed. Authorized source erasure no longer
appends fresh personal tombstones. The generated closure fence also covers a
worker whose closure begins after publication. Pending audiences defer erasure
of their own publication/member rows and fact versions visible in their
original snapshot. An unrelated settled publication or a fact written after
the pending witness does not block closure merely because another task is
draining. The closure worker retains the shared publication/GC advisory lock.

`dispatch_publications_v1` belongs to its requester through `needs`. Requester
export includes its own aggregate header, not identities of all recipients.
`dispatch_publication_members_v1` is a personal account/task relationship;
generated R10 scope and patch remove the account's memberships and constrain
own-worker export. Native source replay and rollback passed, but actual worker
closure/export, signed publish and concurrent operation remain unqualified.
No global R10 controls or certificates were changed in the installed LAB state.
