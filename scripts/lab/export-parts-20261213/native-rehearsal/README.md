# Isolated native SQL006 + WI70 rehearsal

This harness composes the two reviewed packages on the fresh runner's own,
empty PostgreSQL 17/Supabase Docker stack. It does not apply a hosted migration,
create a LAB marker, publish legal policies, advance readiness, copy business
rows, or modify the canonical current-LAB capture.

## Runner API

Import `harness.py` and call:

```python
receipt = qualify_candidate(runner, installed_capture, installed_manifest)
```

The call belongs after the existing 773-function install, complete catalog
parity, reference seed, real Storage bucket provisioning and native baseline
seals, and before any candidate HTTP request. `installed_capture` is the `data`
object returned by the real metadata capture; `installed_manifest` is its real
generator result. No projected capture is accepted in their place.

The module verifies the pinned original 773 source, both package manifests and
every package member. It independently regenerates the supplied baseline's
manifest and requires exact application-object parity. Before SQL execution it
also rechecks the runner's private transport, source/stack/container/daemon
identity, pinned image and real Docker ownership proof. The SQL itself requires
literal loopback TCP, the actual non-superuser PostgreSQL 17 authority contract,
no `uskoci_lab` schema or marker, no Auth/Storage business fixture, no export
rows and no Cron jobs. Every phase keeps all four R10 bindings NULL and the
original readiness function false.

## Exact composition and OID seals

Only three adaptations of the SHA-pinned hosted sources are permitted:

1. Remove their single outer BEGIN/COMMIT when composing one transaction.
   The SQL006 rollback's transaction-local `check_function_bodies=off` is reset
   to `on` at its removed COMMIT boundary. Initial admission and every phase
   require and record `on`; candidate replay never inherits disabled checks.
2. Replace their exact LAB-target block with the stricter owned-local target
   admission. All source, ACL, argument, dependency, Cron, producer-lease,
   rollback-data and business guards remain in the executed source.
3. Replace SQL006's two hosted seal constants with the real local baseline and
   the existing read-only SQL006 digest projection on that same native catalog.

This third adaptation is required because R10 incorporates native role,
language and argument/result type OIDs. It does not copy a hosted hash or alter
the R10 functions. The complete expected metadata image is independently
derived from the pinned baseline and exact reviewed definitions before DDL.
Every phase compares the entire normalized capture, including full function
definitions, routine metadata/ACL/effective privileges, application and managed
catalog fields, plus Storage configuration. Only observation time, transaction
read-only status and redundant section summary hashes are omitted from that
same-instance comparison. SQL006's original hosted/projected hashes remain
separate fields in the receipt.

The phase order is:

`BASELINE → SQL006_FORWARD → SQL006_RESTORED → SQL006_FINAL → WI70_FORWARD → WI70_MANUAL_ROLLBACK → WI70_SAVEPOINT_RESTORED → WI70_FINAL`.

SQL006 executes exact forward/rollback/forward. WI70 first sets a savepoint,
executes forward and its full guarded manual rollback, and proves restored
functions/ACL/schema/buckets/seals. At that point PostgreSQL legitimately retains
only dropped slots 26–28; every original `pg_attribute` field must still match.
Returning to the savepoint must then restore **all** `pg_attribute` rows and
`relnatts` exactly. A final forward must produce the same full candidate metadata
and the same three local seals before the only COMMIT.

The first WI70 postimage's three nonsecret hashes cross the savepoint through a
psql `\gset` variable. They are not recomputed as an arbitrary final expectation.
Strictly ordered JSON phase receipts preserve the manual-rollback proof even
though its temporary database state is subsequently rolled back. Failure output
retains only whitelisted counts, booleans and hashes; an unconfirmed transport
outcome is not labeled a successful rollback or commit.

After COMMIT a separate connection checks the actual runtime seals. The runner
then captures and compares the entire actual postimage again, builds its native
manifest/cohort and admits HTTP. Expected application counts are 773 → 769 → 771,
with 169 relations throughout. A native result remains explicitly
`ISOLATED_NATIVE_REHEARSAL`; it is neither current LAB evidence nor readiness
attestation.

## Targeted checks and current evidence boundary

```sh
python scripts/lab/export-parts-20261213/native-rehearsal/test_harness.py
node --test scripts/lab/export-parts-20261213/native-rehearsal/catalog-roundtrip.test.cjs
```

Eight Python admission/source/transform checks and four PGlite catalog checks
passed locally. The latter verify actual function/column canonicalization,
manual rollback's exact dropped-slot boundary, complete savepoint restoration,
and rejection of changed original attributes and a hosted marker. They do not
stand in for native Docker/PG17 execution. That execution and its actual JSON
receipt belong to the isolated runner; this local session has no Docker daemon
or native psql. Existing multipart lifecycle/HTTP tests remain the authority for
behavior beyond this empty-schema SQL rehearsal.
