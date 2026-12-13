# Closure retention receipt: exact 797 source reproduction

This is a relational PGlite reproduction of the business source from native run
49153325199 (`4316cf2d10f67f2cace74f082bcdb7bb645f7985`). It is not an additional
native, Auth, HTTP, or physical Storage qualification. No hosted project was
contacted or changed.

The immutable native artifact application SQL has SHA-256
`d544cbc36d37d6b07058cc6b7851618fef05f1ddf75e1b02d2aadfdfef085547`.
The probe compares all 797 application routine bodies against that artifact
before running either scenario. It reuses the existing relational fixture with
its documented managed Auth/Storage tables and fail-closed PostGIS seams.
The exact source readiness constant is temporarily adapted by the existing
fixture helper; all structural checks remain enabled and the original source is
restored before transaction rollback. No business predicate is stubbed.

Both cases create a real canonical cancelled need, run its actual retention
claim/execute through `SUCCEEDED`, and then invoke the actual account closure
prepare, review, start, claim, dispatch and 99 service redaction steps. The probe
never inserts a closure certificate or marks a relational action successful.
A single VERIFIED Storage action is explicit post-HTTP metadata fixture input;
its deletion demonstrates the relational cleanup, not physical object absence.

## Confirmed cause of the native assertion failure

The normal successful retention result becomes exactly
`{"erasedBy":"AF-D22"}`. `source_scope` and `mutation_certificate` become SQL
NULL. The row remains as one `SUCCEEDED` / `RETENTION_END` command receipt.
Its account/need/attempt identities, state, policy IDs/digests and source digest
remain unchanged. Storage actions, objects and redaction certificates are all
zero. The canonical redaction patch returns NULL for that safe receipt.
Therefore the native assertion requiring zero terminal retention jobs does not
represent the current command receipt contract.

For this terminal dataset, `source_sha256` is the hash of the reviewed candidate
metadata: schema tag, need/account IDs, status, revision, server terminal time,
clock source and location/content erasure timestamps. It does not contain or
hash narrative text, coordinates or Storage paths. It is not the application
source-program digest; the two meanings must not be conflated. The pre-existing
abandoned-AI candidate has a separate content-derived digest contract and is not
the new terminal job examined here.

## Additional confirmed SQL defect

The negative case changes only the synthetic successful job's result into a
marker with extra private keys, while `source_scope` and `mutation_certificate`
are already NULL. All actual closure calls still report relational `VERIFIED`.
The extra result keys survive, and the canonical patch returns NULL. The final
`t @> p` containment test accepts the marker as a subset of a dirty result.

This needs an exact per-column equality correction in the production closure
patch, not only a stronger test assertion. The root agent was notified before
any production or native-driver edit. The original RED result is preserved in
`source-probe.json`; it logs field names and booleans, never private payloads.

Original RED proof SHA-256:
`4d3703e64097e4ef436bc5a8f2a373a0e1f379bb6d99335dd7458ba5cb5d2d46`.
Probe SHA-256:
`22e47dac9be00e93729071ae6ae4b5bb688553fe5f4ee8d1008905ba6706b5d9`.

## Reviewed correction and unchanged RED/GREEN regression

The production author corrected exactly two active helpers through the canonical
retention package generator: `closure_redaction_patch_v5` and
`closure_taxonomy_patch_v1`. Both now compare each complete replacement column
with `IS DISTINCT FROM`, preserving the existing ownership, holds, operation
selection and certificate checks. The reviewed manifest is
`f6ddb34a989d493144b7b1365f6a039185d2ca2e85241d81c699d0ab47394359`.

The portable `native-rehearsal/closure-receipt.test.cjs` checks all 797 routine
bodies against the original native artifact, allowing only those two reviewed
manifest successors. Its baseline mode reinstalls exactly the two original
helper definitions and checks all 797 original bodies before execution.

The identical test then produced:

| Source | Ordinary result | Retention marker with private extras | Taxonomy plan/plans with already-erased digests |
| --- | --- | --- | --- |
| Immutable original native source | PASS | FAIL: private keys remain | FAIL: private plan/plans remain |
| Reviewed two-helper successor | PASS | PASS | PASS |

Every scenario invokes all actual preparation/start/claim/dispatch/redaction
RPCs and 99 relational steps. Successful cases then use an explicitly synthetic
Auth metadata deletion seam followed by the actual complete/finalize RPCs.
No test manually marks a closure execution or relational action successful.

The final native driver now freezes exactly one terminal receipt's 17 allowed
metadata columns for the retention actor before closure. After closure it
requires the same metadata, the complete known 21-column table shape, an exact
AF-D22 result, NULL scope/certificate, no remaining canonical patch, the expected
owner CLOSED, the need absent, and zero Storage actions/objects. Readback counts
and booleans are saved with OBSERVED status before assertions. No receipt,
Storage path or private scope is logged by that native readback.

Actual SQL negative controls reject a dirty result, dirty scope, changed attempt
identity and a missing receipt. They do not loosen a count or trust the same
redaction predicate alone. The same-attempt retention replay remains an erased
receipt with `idempotentReplay:true`; it does not revive work.

| Evidence | SHA-256 |
| --- | --- |
| `immutable-baseline-red.json` | `341e08c697de6630c290bd4f17208df6984931dd247a7a0cd8514941ccbae311` |
| `immutable-baseline-red.tap` | `bd38cd3f4d1f5ec64320334928050973776b46d9e5d031eb1ffca80671f7abfc` |
| `reviewed-successor-green.json` | `315109ca21a5bc82517981e4ebbc35bc16598bbbb4998453bed2b1541c922e28` |
| `reviewed-successor-green.tap` | `7717747b9b88003c6fd4089a32e89e3ee016722aec0c7f629400d7fb61981936` |

The RED test failure log includes only explicitly synthetic input strings and
fixture UUIDs; its original bytes are retained. JSON proofs contain field names,
counts and booleans only. GREEN is **3/3 relational source PASS**, not native
HTTP qualification or hosted application. A subsequent native run must still
exercise the final HTTP, Auth, catalog and seal checks.
