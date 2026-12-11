# Isolated LAB AI runtime integration — 11 December 2026

Target: `fvyqqudqvizjrxaflhex`, with the authoritative
`ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION` marker. This package contains
complete current function definitions and an exact reversal. It does not
contact a database, deploy Edge functions, enable Cron, call Gemini, create
persistent accounts, or activate privacy/retention certificates by itself.

## Included behavior

- AI01: an owner can remove the last Worker service through the existing signed
  review and Save transaction. It withdraws capabilities/modes and removes the
  empty global mode choice without damaging saved command history.
- AI05: the signed Worker Save revalidates referenced catalog identities/modes
  after an unrelated catalog generation change, rather than rejecting solely
  on a global version comparison.
- AI04: confirmed Need pins produce a pending barrier for prepared review/Save,
  durable prepared assistant-result recovery, and one idempotent assistant
  event. New state is admitted into the existing owner export, erasure scope,
  relation catalog, and retention schema inventory.

Three composition fixes are explicit, complete SQL definitions:

1. `resolved-taxonomy-validator.sql` starts from the actual LAB body and changes
   only the empty Worker slot rule. The historical AI01 candidate would restore
   an obsolete rejection of already-fulfilled `EXTEND_MODE`, and a retired
   lexical ban. Neither regression is installed.
2. `resolved-pin-location-writer.sql` settles a stale pending pin when the owner
   confirms a REMOTE or other no-pin location. The historical durable candidate
   left `PENDING` with `revision=null` and blocked later review. Prepared answer
   history is retained within the admitted privacy inventory.
   The current native `LOCATION_VERSION_CONFLICT` / `PT409` error contract is
   preserved rather than inheriting the historical candidate's SQLSTATE change.
3. `resolved-erasure-program.sql` adds the nine otherwise uncovered changed V2
   helpers and pin producers/readers to the current required-function inventory.
   Missing producer functions now invalidate that digest; function metadata,
   owner and ACL become part of the existing R10 digest. This admits inventory,
   without manufacturing a ready certificate or policy binding.

The four previously installed C01/P01/P02 routines and existing guard/readers,
Worker retirements, cancellation behavior, and public profile reader are
protected by the captured preimage checks. This package does not change them.

## Files and order

`lab-preimages.json` is a read-only native capture of the initial 25 reviewed
functions (complete definitions, source MD5, definition MD5, owner and ACL),
plus the three closure integrity digests and AI_VOLATILE relation list.
`erasure-preimage.json` adds the complete current erasure-program definition.
There are 17 replacements and five new routines in the final composition.

`build.py` pins every source SHA256 and selects complete statements with the
PostgreSQL parser. It checks the expected statement inventory, refuses changed
function options, and removes only the two explicitly reviewed source fences
and nested transaction boundaries from the generated package.

Use `preflight.sql`, then qualify `native-rollback-probe.sql` as **one call and
one transaction**, then `forward.sql` as one transaction. Use `readback.sql`
after installation. The separate `runtime-config-20261211` package follows the
core. Reverse that order for rollback, then use `rollback.sql` as one call.
The signed Need paths also require the reviewed 24-row `need_fact_registry`
reference seed in `runtime-reference-20261211`, applied before the probe/core.

The native probe creates synthetic Auth/Worker/Need rows only inside its final
ROLLBACK transaction. It tests signed empty-service Save and replay, populated
Worker Save after catalog version drift, changed digest refusal, real owned
location normalization and Save, pending review denial, role isolation,
prepared-result recovery/conflict, owner export/erasure projection, foreign
owner refusal, assistant replay, and REMOTE supersession. There are no provider
or network calls. Read back empty Auth/Storage/net and original integrity
digests after the probe to confirm rollback.

Rollback deliberately refuses a different runtime body/ACL, active bindings,
nonempty Auth/Storage/network queues, or surviving pin-event data. It does not
silently discard application data after use.

## Local verification

With Python `pglast` 7.x available:

```sh
python scripts/lab/runtime-20261211/test_build.py
python scripts/lab/runtime-20261211/build.py
node --test scripts/lab/runtime-20261211/pin-coherence.test.cjs
node --test scripts/lab/runtime-20261211/native-fixture-contract.test.cjs scripts/lab/runtime-20261211/postimage-guard.test.cjs
node --test scripts/worker-v2-review-activation-integration.test.cjs scripts/wi16-confirmed-pin-event.test.cjs scripts/worker-provider-capacity-save.test.cjs
```

The current local checks passed 7 generator checks, 4 pin/fixture/metadata tests, and 19
connected existing tests. The pin tests are also reached through the normal
`scripts/*.test.cjs` npm/CI glob. The controlled AI05 turn witness is checked
against every native NOT NULL and CHECK constraint captured for its table.
The metadata test rejects nine separate changes to function cost/security,
defaults, nullability, columns, constraints, indexes, triggers and ACLs, restoring
and rechecking the admitted state after each transaction rollback.

## Native qualification and final metadata seal

On 11 December 2026, the coordinator executed the native rehearsal
`lab_runtime_ai01_ai04_ai05_rollback_rehearsal_3_20261211` against the isolated
LAB. Every AI01/AI05/AI04 assertion passed and the final transaction rolled back.
The coordinator then rechecked the original baseline and installed the core.
Native readback passed with 167 application tables, 761 application routines,
zero Auth users, zero Storage objects and an empty network queue. The captured
record is `native-installed-readback.json`.

| Native operation | Exact executed SHA256 | Result |
| --- | --- | --- |
| Behavioral rehearsal | `d76ab2b5fbc6e449a22b1a8af53cffbc09e0b8f0b860b2aa9a9af1c9ca06f0df` | All assertions passed; final `ROLLBACK` |
| Installed forward | `767753e63ee438aab2543a4bd1579ff2c053d9950c674db7b72ae5a68bd7ddd9` | Committed; exact postflight/readback passed |

The final generated files add full native definition MD5 checks for the five
new functions, plus the complete new table/column/constraint/index/trigger/ACL
descriptor seal. All 37 executable application DDL/DML statements are identical
to the installed forward. The generator pins the native readback file itself;
`postimage-guard.sql` performs the added checks as a read-only transaction.
`NOT NULL` is sealed by the column metadata; PostgreSQL 18's duplicate constraint
representation is excluded so local PostgreSQL 18 and native PostgreSQL 17
describe the same admitted surface.

Immediate post-core integrity observations were:

| Inventory | Native digest |
| --- | --- |
| Source | `2b8da32984779e01632e8a3e86b22091aaae1bdd87cc1a90dd4c1d6457f4efa9` |
| Erasure | `07ebf661d72085f8439747d9b600d699623abb02f555ddd78a7f748db0f8506c` |
| Schema | `06750b804278390cf22ec9c7bf827a2bb607f486912db5d88b3178779c203968` |
| New pin surface | `d17b257002ced440945e5c707dbaee95362e74ea3f86481386fcce751ffdc23b` |

Later configuration/publication packages can change the global source or
erasure observations; the scoped pin seal remains unchanged. This evidence
covers the exercised SQL paths and transaction rollback. It does not claim an
Android/device run, provider invocation, or a native execution of the separate
explicit `rollback.sql` script after installation.

The final sealed `readback.sql` (SHA256
`71a2cddf61a9313e8fb821d5f5b95c838feab4fe1f8a554643b12245b7572303`)
subsequently passed as a native read-only transaction after configuration.
The five full function definitions and pin surface matched exactly. Realtime
membership changed the global source digest to
`210ec520a8cbe1bba224ae01239c78eefe733a54d6a5ebc59a7362e4d602d02b`;
erasure and schema retained the post-core values. The canonical publication
package introduced no further source/erasure change. These coordinator results
are recorded in `native-qualification.json`.

## Privacy qualification boundary

The package expands the existing R10 inventories. Its source, erasure and
schema digests therefore change. `retention_ai_source_ready()` still contains
the historical reviewed source seal, so the installer explicitly verifies that
it remains false. Closure, erasure and export policy bindings remain absent.
No hash is substituted to manufacture readiness, and no R10 GO is claimed.
Qualification of those capabilities requires the complete substantive lifecycle
proof, effective reviewed policy inputs and actual native results.
