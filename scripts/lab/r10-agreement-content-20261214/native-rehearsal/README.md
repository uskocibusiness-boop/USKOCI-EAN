# Agreement content native rehearsal

## First actual native execution and Storage fixture repair

Run [49228113530](https://github.com/uskocibusiness-boop/USKOCI-EAN/actions/runs/49228113530),
source `862ba568949be56273c78f9eb2a9b805dabde955`, remains FAILED. Its original
ZIP and all17 unchanged members are preserved under `../ci/run-49228113530`.
It connected to actual PostgreSQL17.12 as the non-superuser role, passed seven
business scenarios, and restored the full797 catalog after the812 transaction.
Three scenarios hit the managed Storage API-only DELETE guard in their
explicit metadata-only provider fixture. Cleanup succeeded; HTTP was not run.

The fixture now reproduces the exact transaction-local provider context used
by [Storage setScope](https://github.com/supabase/storage/blob/bea22428d93e82b58260f6abf50ad7ee406ff881/src/internal/database/connection.ts)
and the official [withDeleteEnabled test helper](https://github.com/supabase/storage/blob/bea22428d93e82b58260f6abf50ad7ee406ff881/src/test/utils/storage.ts).
It observes the installed enabled `storage.protect_delete()` guard, then
separately proves ordinary direct DELETE fails with42501 and provider-context
DELETE before application dispatch fails with55000/IMMUTABLE. Positive metadata
deletions follow the actual application dispatch. A nested savepoint restores
the provider flag on both success and rejection; no trigger, role, application
definition or global setting is changed. The proof explicitly labels this as a
rollback-only SQL metadata seam. Actual binary Storage/HTTP remains a required
later stage, and this repair itself is not recorded as native PASS.

This harness continues the existing owned Supabase PostgreSQL 17 runner from
the actual native797 qualification at run `49202158145`, source
`d093c99a04555ca22a532c7984c8885554993b80`. It does not install or qualify a
hosted target. The original six reviewed SQL files remain unchanged.

## Contract

`harness.py` exports the same integration surface as the preceding R10 harness:

- `qualified_baseline()` returns the pinned797 installer, provenance, coverage,
  reference SQL, buckets, runtime metadata and complete prior qualification.
- `normalize_capture()` removes only the three existing observation fields.
- `expected_states(installed)['AGREEMENT_AFTER']` projects the complete reviewed
  expected812 catalog over the verified native797 capture.
- `qualify_candidate(runner, installed, installed_manifest)` first calls
  `runner.agreement_native_behavior(proof_path)` for the existing ten cases,
  then executes the native replay and returns the common qualification receipt.

The runner scenario is `agreement-content-candidate`. The receipt schema is
`USKOCI_ISOLATED_AGREEMENT_CONTENT_REHEARSAL_V1`, its status is
`ISOLATED_NATIVE_AGREEMENT_CONTENT_REHEARSAL_PASS`, and its scope is
`ISOLATED_NATIVE_REHEARSAL`. Native execution additionally requires the existing
private Docker ownership descriptor and transport; a caller-supplied URL or
PGlite result cannot satisfy the admission checks.

The existing continuation branch admits this scenario only with the exact push
message `Qualify isolated Agreement content 20261214`, or a workflow dispatch
whose reviewed SHA matches the checkout and whose scenario explicitly selects
this candidate. The owned runner enters only its verified database network
namespace and drops back to its original UID/GID before starting Node. The
private descriptor is never included in an artifact. An absent/invalid native
descriptor cannot turn this invocation into the PGlite path.

## Independent catalog expectation

`derive-catalog.cjs` executes the exact six reviewed SQL files with function
body validation enabled on the existing disposable PGlite797 fixture. It first
matches all797 routine metadata hashes and every changed existing catalog
object against the qualified native797 provenance. Its output is explicitly
`DERIVED_EXPECTATION_NOT_NATIVE_PROOF` and is hash-pinned by the native harness.

The bounded footprint is27 changed routines,15 added private routines, four
columns on two existing tables, eight constraints, three indexes and one
cancellation-clock trigger. Policy metadata and all other catalog objects
are preserved. PG18-only NOT NULL constraint rows are not projected into PG17;
column nullability remains compared in full.

The native harness checks the complete projected catalog at every SQL phase
and again through an independent read-only capture after COMMIT. No expected
row is obtained from the observed native812 after-image.

## Execution order and restoration

The existing business fixture requires797 and runs before the final install.
Its actual pg.Client provenance must match the owned stack and source. All ten
scenario names,797/812/797 counts, source restoration and closed readiness are
checked. Before and after the outer business ROLLBACK, independent queries
compare counts and canonical row-set SHA256 values for all160 application
tables plus the six exercised managed tables. This includes reference,
configuration, policy and source-attestation rows. No table contents appear
in that public rollback receipt. PostgreSQL sequence progression is excluded
because `nextval` is not transactional.

The following SQL session checks797 baseline,812 forward, exact SAVEPOINT
rollback797 and replay812. It compares full `pg_attribute` restoration and
replay plus the schema, source, erasure and export-projection seals. Only the
second reviewed forward pass commits. An independent postcommit capture and
runtime readback must still show812 routines,170 relations,160 tables, four
unbound bindings and readiness false.

The business suite exercises Storage SQL guards and metadata with its declared
seams; HTTP binary-Storage and GoTrue claims belong to the existing subsequent
runner lifecycle. No synthetic reference row, approved policy change, source
activation or new cancellation retention period is retained by this harness.

After the final812 commit, `approved-config` captures the real projection and
12 configuration pins and generates the separate812 policy candidate. Its
native scoped test rolls back all policy/reference/audit changes. The full raw
catalog capture stays private; the source contract, capture hash, generated SQL
and actual result are retained as proof artifacts.

The subsequent `http-content.cjs` scenario reuses the existing real Auth actors
in a separate completed business context. It uploads, reads and retires four
actual private/group PHOTO/VOICE objects through the existing Edge worker. A
controlled interruption after dispatch must leave all four objects present;
the existing recovery period then allows new attempts and verified HTTP
absence. No synthetic absence is inserted. Closure finally verifies that only
the exact two previously frozen opaque retention receipts remain, with their
private content redacted. The cancelled historical Agreement in the older
HTTP context remains protected by the unchanged completed-only contract.

## Targeted source checks

```sh
node --test scripts/lab/r10-agreement-content-20261214/native-rehearsal/catalog-projector.test.cjs
python -m unittest discover -s scripts/lab/r10-agreement-content-20261214/native-rehearsal -p 'test_*.py'
```

These source checks establish reproducibility and rejection boundaries. A
native PASS requires the owned-stack workflow to execute the harness.

## Second native execution: business PASS, replay admission failed

Run49230108953, exact source `0ab3de29db572ea1f2ddb5caf18fa526000d8aab`,
proved all10 business scenarios and full outer catalog/row rollback. The actual
managed guard body matches upstream MD5 `998d324ea2b1abc49351e8c2367b5796`;
provider context calls/restorations are7/7 and both negative guards passed.
The later native replay script returned success, but Python exact phase-pair
comparison refused it with `EXACT_REPLAY_RESTORE_MISMATCH`. The original19-file
archive does not contain those phase rows, so their values are not invented.
The run remains FAILED, without HTTP/config or complete812 qualification.
The next observation records real phase digests before admission, plus per-field
physical catalog digests to identify the difference. Exact parity is unchanged.

## Exact PostgreSQL17 attribute-version replay boundary

The original20-file run49231016936 archive identifies only `attoptions` as
the forward/replay difference; baseline raw restoration, complete metadata,
definitions, allfour seals, physical layout and the other25 fields match.
It remains FAILED and contains no original pg_attver values.

The PostgreSQL17 upstream commit `bcbcbd5a23c6740a55d024a5e24c003fc1f2891a`
explains that ADD COLUMN assigns a fresh internal WAL-LSN `pg_attver`, which
advances despite rollback. The shared proof now records the original raw hashes
and allfour actual LSNs. Only `retention_jobs.agreement_id/group_id` and
`agreement_execution.cancelled_at/cancelled_at_source` may carry exactlyone
valid nonzero internal option, with an increasing version on replay.
Every other field/option and the full remaining physical image stay exact;
baseline/savepoint comparison stays fully raw. The engine safety setting must
remain `composite_type_mismatch=error`. No production SQL, role, trigger or
engine safety setting is modified. Native actual-values confirmation is still
required; local admission5tests/11negative variants do not provide it.

The first implementation of that proof boundary (run49232323614, source
`07bb40e5fcbf782d76b42fe76b389706401bad05`) remains FAILED and archived with
all21 original members: SQL rejected the option format before firstforward
receipt. The primary `reloptions.c:attoptions_set_version` serializes WALLSN
using unsigned decimal `%llu`, not slash notation. The corrected guard records
that exact decimal token, admits only1..2^64-1 and compares integer values.
Allother physical protections remain unchanged. Five local admissiontests with
13negative variants and SQL/PLpgSQL parsing pass; actualnative stillrequired.
