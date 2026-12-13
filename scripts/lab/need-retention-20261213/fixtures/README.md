# Retention execution and catalog fixtures

These fixtures execute the reviewed NEED_TERMINAL_UNAGREED contract. They do
not activate hosted policy or R10 readiness and do not represent native PASS.

## Source and execution boundary

`database.cjs` loads the exact 771-routine application source qualified by native
run 49140327354, SHA256
`e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a`.
It preserves all application function bodies, ACLs, relational constraints,
indexes other than the four spatial indexes, triggers and policies. It applies
the candidate's pinned `schema.sql`, `reference-forward.sql`, and complete
`definitions.sql`, then verifies each declared routine body/owner/ACL. The
closure reference seed is the qualified 15-row/126-relation file; the reviewed
candidate advances it to 127. The typed fact registry comes from the same
qualified reference package.

PGlite 0.5.8 runs PostgreSQL 18.3. Its explicit execution seams are minimal
managed Auth/Storage/Realtime relations and JWT helpers, plus text domains for
four unavailable PostGIS columns. Spatial functions raise
`NATIVE_POSTGIS_REQUIRED`; no test receives an invented successful spatial
result. Policy, hold, source, scope, snapshot, cancellation, expiration and
retention executor functions are not mocked. These are relational and PL/pgSQL
tests; native PG17, real Auth and physical Storage require the isolated runner.

## Portable native behavior

The native runner may execute these files in one owned LOCAL transaction:

1. `BEGIN` and its existing exact target/source ownership guard.
2. `scenario-setup.sql` and `policy.sql`.
3. `SELECT pg_temp.o10_enable_source()`.
4. `behavior.sql`.
5. `SELECT pg_temp.o10_restore_source()` and its source/catalog verification.
6. Read the receipt if needed, then `ROLLBACK`.

None of those files contains `BEGIN`, `COMMIT`, platform mocks or database
connection code. The caller must always roll back on failure. The production
readiness definition stays closed: the temporary admission replaces exactly
its final source-seal literal, preserves every structural predicate, and is
restored byte-for-byte. The source, schema and erasure digests must remain equal
before and after admission/restoration. The fixture policy uses 2,592,000
seconds for NEED_PUBLIC and 604,800 seconds for the independent export copy.
It is explicitly synthetic, not a published legal document.

Historical terminal setup replaces one clock assignment in the real terminal
trigger, executes real `rpc_cancel_need`, and restores its exact definition and
body hash immediately. Mutation APIs never receive a caller-supplied clock.
The separate expiration regression seeds historical PUBLISHED input under one
documented publication-enqueue trigger pause, restores that trigger, then
executes unchanged `expire_lifecycle`; it does not qualify publication or M02.

`behavior.sql` writes ten named results to
`pg_temp.o10_behavior_results(name,result)` and returns
`o10_retention_behavior` with status `O10_RETENTION_BEHAVIOR_PASS`, `checks:10`
and those results. It exercises immediate private-copy removal, real 30-day
deletion, hold/policy/source races, pending Storage parent preservation,
100 retained safety messages without starving a later ordinary copy, actual
owner RLS on retained security content, 90-day security expiry, genuine shared
task references, and an immutable multi-task export generation. The entire
export artifact row, snapshot bytes, part hashes, generation and original
seven-day clocks must remain identical across task deletion. That last check
is SQL generation integrity, not a claim that an HTTP file has been uploaded.

`pg_temp.o10_storage_fixture(account,need,conversation,asset,path,sha256,bytes)`
creates the preterminal task/conversation/READY asset with the supplied real
HTTP identity and exact canonical path. It never inserts `storage.objects`,
deletes a physical object or declares physical absence. The native Storage
helper owns actual upload/GET/delete and positive-absence verification.

## Derived metadata and pure projection

`derive-catalog.cjs` executes the source before/after in PGlite and verifies all
771 routine preimage metadata rows against the native object-provenance file.
Each changed existing object is independently hash checked. The exact three
relation preimages in `qualified-relation-preimages.json` carry catalog metadata
only; their row hashes equal the qualified 771 provenance. The one unchanged
`needs.approx_geog` native column is preserved without projecting the PGlite
placeholder. PG18-only NOT NULL constraint rows are omitted from the PG17
expectation; column nullability remains explicit.

The output is `expected-catalog-delta.json`, status
`DERIVED_EXPECTATION_NOT_NATIVE_PROOF`, bound by
`retentionManifestSha256`, `qualifiedApplicationSha256` and
`qualifiedProvenanceSha256`. The runner verifies the manifest and all its
members before SQL, then passes actual native capture plus that delta to pure
`catalog-projector.cjs` exports:

- `projectExpectedCapture(native771Capture, delta)`.
- `manualRollbackExpectedCapture(native771Capture, delta)`.

Both reject incorrect affected preimages and unsupported scopes. They preserve
all unmentioned native fields, including all spatial/platform metadata, and
leave observation fields for the runner's existing normalization. Manual SQL
rollback predicts only the nine added-column physical holes; savepoint rollback
must restore the exact baseline. Independent native post-COMMIT capture must
equal the projected expectation; self-consistency is not native qualification.

During the parallel worktree stage only, locate the same SHA-pinned baseline
through `USKOCI_RETENTION_BASELINE_ROOT`. Integrated execution uses its own
repository. Targeted commands are:

```sh
node --test scripts/lab/need-retention-20261213/runtime.test.cjs
node --test scripts/lab/need-retention-20261213/catalog-projector.test.cjs
node scripts/lab/need-retention-20261213/fixtures/derive-catalog.cjs --check
```
