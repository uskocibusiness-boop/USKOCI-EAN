# SQL-M02 — original publication audience, measured continuation

This folder belongs to existing SQL-M02 / WI-33/34 / O-10. It is **not a
deployable migration**. It preserves a concrete executable experiment and its
proof boundary instead of replacing the existing plan.

The existing `worker_dispatch_eligible_since` is a first-activation clock. It
cannot establish whether a service, mode, work area, account world, identity,
opt-in, block or calendar was eligible at a later task publication. Capturing
those facts during a later drain has the same race.

`compiled.sql` evaluates the canonical matcher in one statement snapshot
inside the task's atomic publication transition. It stores only original
account/profile membership and an empty-audience witness. The existing dispatch
reader revalidates those members using the same eligibility rule. Later
profile changes cannot add a member. Need revisions cannot overwrite the
original audience, and the account/task delivery dedupe remains in force.
No rank, local/REMOTE preference, business wave or recipient ceiling is added.

This exact strategy adds synchronous work to publication. R13 prohibits
**expensive** matching there. Therefore there is deliberately no `forward.sql`,
no deployment switch and no claim of a completed SQL-M02 fix. Before choosing
this strategy, execute the native rollback-only measurement and assess actual
publication cost at realistic scale. A late asynchronous audience or a timestamp
shortcut is not a valid substitute if this strategy is too expensive.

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

The current revision is awaiting a successful native timing result and realistic
load qualification. The failures above cannot be turned into a PASS by changing
the configured publication timeout or by adding a recipient ceiling.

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

If native cost is acceptable, remaining proof must cover actual signed canonical
and AI publication, simultaneous edits and publication, both execution scopes,
task revisions, real dispatch chunks/recovery and original audience set equality
at 12,000 or more workers. Capture latency must be judged against the existing
R13 publication requirement, separately from total delivery throughput.

## Privacy integration boundary

`dispatch_publications_v1` belongs to its requester through `needs`. Requester
export may include its own aggregate header, not identities of all recipients.
`dispatch_publication_members_v1` is a personal account/task relationship. Before
permanent installation it requires own-worker export scope, removal of an
account's membership on closure, retained-task semantics, source inventory and
the real schema/erasure qualification. FK cascade on physical account deletion
is proven locally; that is **not** a complete closure or R10 proof. Root composes
this with the newer group-media privacy definitions; no old privacy body should
overwrite that package. No global R10 controls or certificates are changed here.
