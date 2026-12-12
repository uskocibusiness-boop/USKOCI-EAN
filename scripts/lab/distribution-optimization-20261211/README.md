# SQL-M02 — historical input-optimization comparator

**Status after source checkpoint `f6a4c08201a3932bad661e1ce9030966906b1da1`:
historical comparator only. This is NOT the current as-of-publication installer.**
Its native measurement files were prepared but **never executed**. The owner has
confirmed that publication must not wait for full recipient calculation. The
authoritative continuation is the `asof-*` source in
`../distribution-integral-20261211`; faster synchronous capture would not satisfy
that contract. This package changes no installed application function. There is
no `forward.sql`.

Do not compose this package's `compiled.sql` with the asynchronous installer. It
would replace its current/as-of wrappers with the earlier batch owners. In
particular, this comparator's calendar-input helper reads the live calendar;
the new historical path must retain `worker_calendar_source_v1` and its explicit
historical calendar. The shared context code, temporal facts and indexed current
taxonomy adapter in the newer continuation must be preserved.

The previous 12,000-worker capture took 6,936.686 ms; its batch fit took
6,011.025 ms. The saved EXPLAIN covered the taxonomy subquery (about 427 ms),
not the entire fit. That evidence does not establish which remaining component
dominates, and a new timing must not be inferred from source changes.

## Concrete source change

The existing batch repeatedly rereads the same Need and requester world for each
worker. Its calendar helper also asks a second helper to reread that Need. The
geography helper rereads saved work areas and preferences even though the batch
already owns the profile and preference join. Those repeated acquisitions move
into the one statement:

- One materialized Need context computes its time bounds, requester world and
  confirmed private point. The existing scalar calendar entry point and the
  batch use one shared context/calendar owner. Fixed point versus fixed window,
  flexible free subintervals, relative terms and deadlines are retained.
- Saved work areas are selected by the exact previous review ordering. Preference
  coordinates come from the existing join. One shared geography owner retains
  installed M01 semantics: CITY uses the confirmed private start or declared
  serviceArea; other areas keep their previous precision. No invented radius,
  current worker location or public-point CITY fallback is added.
- The worker visibility world still comes from its canonical owner. Only the
  common requester's world is computed once.

The taxonomy batch, original audience capture, current eligibility, first-refusal
ordering, account/task delivery dedupe and response suppression remain intact.
The experiment still performs membership capture during publication and is
therefore superseded by the asynchronous continuation. Its pure task-bound
precomputation and component profiler may inform a later measured optimization
of the active semantic owner, with its historical inputs and contract pins
preserved. They are not an alternative current execution path.

## Proof and execution boundary

`lab-dependencies.json` contains actual read-only LAB definitions and metadata.
`definitions.sql` supplies shared input owners; `build.cjs` composes them with
exact anchors from the preserved experiment. `manifest.json` binds all sources,
generated files and the new regression test. Regeneration:

```sh
node scripts/lab/distribution-optimization-20261211/build.cjs
node --test scripts/distribution-optimization.test.cjs
```

The local test compares real old/new scalar, time and geography bodies. Taxonomy
facts and PostGIS rectangle leaves are explicitly controlled. It covers 128 fit
combinations, actual calendar union and half-open boundaries, relative/deadline
terms, world/block/identity gates, source ordering, exact CITY/serviceArea points,
dispatch suppression and ACLs. It is not native PostGIS or concurrency evidence.

`native-component-measurement.sql` and its 12,000-worker variant run only inside
an isolated LAB transaction. The initial current-schema fixture and canonical
legacy aliases come from the prior experiment. Original geography and calendar
bodies are separately aliased before replacement so scalar parity cannot pass
by accidentally comparing the new helper against itself.

The probe consumes every measured scalar result, reports separate before/after
component times, checks all 2,002 or 24,002 original scalar JSON pairs, verifies
capture/current-refusal/late-admission behavior, and records the entire optimized
fit's native EXPLAIN ANALYZE. It deliberately ends with
`M02_OPT_MEASUREMENT_ROLLBACK` only after those assertions. Any earlier exception
is a failed probe. No provider, emitter or worker is called; no schema, fixture,
configuration or runtime function would survive rollback. These files remain
unexecuted historical diagnostics; the current asynchronous implementation must
be qualified through its own publisher, source, context and queue proofs.

The newer native current-adapter report measures ten bounded scalar calls on a
12,000-profile fixture, with exact JSON parity. It does not attribute a remaining
time-context hotspot or measure complete asynchronous throughput. No additional
speculative port was made. No native performance, R13, R10, deployed M02 or
release PASS is claimed for this comparator.
