# SQL-M02 durable LAB install package

**Current LAB status (2026-12-12):** this historical install package was
applied once to `fvyqqudqvizjrxaflhex` as migration `20261212150211` and
passed exact postflight readback. The installation steps and qualification
boundary below describe the package *before* application; do not run
`forward.sql` again on LAB. Subsequent changes require a new qualified,
reproducible SQL package against the active definitions. The latest M02
checkpoint is recorded in `docs/plan/CODEX_PLAN_RADA.md`.

This directory is the single generated SQL package for the isolated LAB project
`fvyqqudqvizjrxaflhex`. It composes the seven pinned M02 sources, bounded
fact GC, and the existing R10 closure/export definitions into one transaction.
No M02 relation or policy binding was installed while preparing this package.
DEV `leqcwgzvjsxugfgzdmth` remains read-only.

## Source and preimage

- Build from this directory's `build.cjs` with
  `node scripts/lab/distribution-integral-20261211/durable-install/build.cjs`.
  The script reads pinned source and exact LAB function preimages, verifies the
  seven source hashes and GC hash, and regenerates all SQL plus `manifest.json`.
  It does not connect to a database.
- The source qualification is CI run `48986961885` at
  `1cfa6952b888d18d7231c9a8f3e0ecf1de093789`: native two-session
  publication/edit and publication/GC races plus native R10 export/hold/erasure
  behavior passed in a disposable PG17/PostGIS stack. These results are in
  `native-race/`, `native-r10-behavior/`, and the run artifacts.
- On 2026-12-12 the hosted LAB read-only preflight returned
  `M02_DURABLE_PREFLIGHT_PASS`. The exact marker, PostgreSQL role and version,
  14 source relations, zero Auth/accounts/needs, empty HTTP queue, admitted
  Cron set, absent M02 objects, null R10 bindings, 19 pinned function bodies,
  existing `needs_enqueue_dispatch` trigger, and absent locality columns
  were checked. The three previously uncaptured replacement function bodies
  are in `extra-preimages-20261212.json`; the others are in the existing
  `lab-preimages.json` and `r10-preimages-20261212.json`.

## Execution order

1. Confirm the intended project ID is exactly `fvyqqudqvizjrxaflhex`,
   retain a fresh structural preimage, verify the five output SHA256 values
   against `manifest.json`, and run `preflight.sql` as a read-only call.
   Stop on any result other than `M02_DURABLE_PREFLIGHT_PASS`.
2. Apply `forward.sql` as **one** SQL call/transaction. It repeats the
   preflight guard after locking the source relations against concurrent writes
   in the same transaction and must return
   `M02_DURABLE_FORWARD_PASS` with a committed transaction. An exception
   aborts the entire install.
3. Run `postflight.sql` in a separate read-only call. Require
   `M02_DURABLE_POSTFLIGHT_PASS`, then record the exact LAB readback.

`forward.sql` retains the existing null R10 closure, erasure, and export
policy bindings. It installs their M02 relation scope and export projection
without inventing a policy certificate or activating a new public entry point.
The three M02 relations have RLS and no `anon`, `authenticated`, or
`service_role` grants. It does not add a source backfill or retain test-data
compatibility; nonempty source relations fail preflight.

For an immediate empty-LAB reversal, run `rollback.sql` as one transaction,
then `rollback-postflight.sql` in a separate read-only call. Rollback refuses
any Auth account, need, M02 row, changed M02 function body, or active R10
binding. It restores exact original function definitions and the original
need trigger, removes the M02 triggers, functions, columns, tables and sequence,
and asserts the preimage hashes before committing. If durable use has generated
rows, preserve them and prepare a separate data-aware reversal; never force
the empty-LAB rollback.

## Qualification boundary at package preparation

The native source proof was on disposable local PostgreSQL/PostGIS. The signed
queue fixture confirmed signed admission and replay dedupe, but reported zero
delivery events in that fixture. The R10 behavior proof covered direct export,
scope, hold and erasure predicates; it did not run the full closure action
worker or activate R10 policy bindings. At package preparation, the package
had not yet been executed on hosted LAB. Its preflight was then a read-only
result; the durable execution and exact postflight are recorded in the latest
central M02 checkpoint.
