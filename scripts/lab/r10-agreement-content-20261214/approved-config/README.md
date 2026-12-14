# Native812 approved configuration successor

This directory supplies the missing configuration link for the reviewed
`AGREEMENT_MESSAGES` runtime. It reuses the original R53/O-09/O-10 authority,
the same fifteen policy rules and legal-document identities, and adds the exact
`retention_execution.agreementMessages` object required by
`private.retention_agreement_binding()`.

It requires an **actual native PostgreSQL 17 capture of the installed812
runtime**. There is no PGlite replacement, fabricated projection hash, default
source contract, implicit archived-input fallback or readiness activation.

## Ownership and preserved history

The existing `scripts/lab/r10-approved-config-20261213` package is frozen797
history. Its builder, policy input, generated SQL, manifest and recorded proofs
remain byte-identical. The builder SHA256 remains
`ddeac0d4887289742a8a54b23eddbbdc1f98493ceee84df602ecc875f1f1daa9`.

The successor generator imports that frozen builder's canonical authority
validator and pure JSON helper. The SQL rendering function is an explicit
deployment-generator successor: its census is812, its full configuration pin
set is12, and its publication/readback/retirement checks include the agreement
binding. This avoids mutating a historically pinned builder or rewriting its
SQL output at runtime. The successor reports its own builder hash truthfully.

There is one runtime implementation: the reviewed six SQL files in the parent
package over the qualified797 preimage. This configuration package creates no
functions, tables, Cron entries or alternative retention executor. It inserts
the existing fifteen policy rules, policy metadata and the normal publication
audit into an otherwise empty configuration cohort. Existing canonical class
rows and their timestamps are preserved.

## Exact scope

| Item | Successor behavior |
| --- | --- |
| Agreement content | One UTC calendar year after the canonical completed Agreement clock. The exact adapter object is in `agreement-messages-execution.json`. |
| Shared group content | The parent runtime requires a terminal Need and completed canonical clocks for every linked historical Agreement; one participant's completion cannot expire the group. |
| Cancelled or mutually terminated Agreements | No periodic expiry admission. R53 does not explicitly resolve their period. Their presence does not change the completed-only adapter or create a new approval requirement for it. |
| Agreement core | The original three-year policy text remains unchanged; this package does not implement that additional executor. |
| Media | Only the completed Agreement/group subtypes handled by the existing Storage action owner. Other media subtypes retain their separate implementation gaps. |
| Export | Uses the current native812 projection, including the reviewed successor fields. The archived797 projection is rejected. Existing lifetime limits remain seven days for artifact/snapshot and five minutes for a download. |
| Bindings after configuration | Export, abandoned AI, terminal unagreed Need, closed-account consent and completed Agreement bindings are present. Legacy closure and erasure bindings remain absent. |
| Execution readiness | `private.retention_ai_source_ready()` remains false; both generic and agreement job claims return `SOURCE_NOT_READY`. Source/erasure attestations remain empty. |

The original ZIP is already recovered and byte-identical to the supplied
attachment (`e652e7eeb9e82e2e0074d1494ba74fd0993f0d9b322f2a7aaf2823761d995f6c`).
The existing `1.0-R53-LAB` legal pair and its recorded publication/effective
timestamps are reused. This package neither republishes those documents nor
invents a public launch date, user acceptance or provider fact.

## Native capture and generation

Run this only in the already inspected, disposable native runner. Its owned
transport descriptor must identify the actual DB container/network namespace,
the real native17 postmaster and the source checkout. Run after the successor's
independently checked final812 **COMMIT**, before HTTP/Auth fixture policy or
source-attestation rows are introduced. The behavior suite by itself rolls its
812 fixture back to797 and is therefore not this capture point.

```bash
node scripts/lab/r10-agreement-content-20261214/approved-config/capture.cjs \
  --output-dir /absolute/proof-directory/configuration-input

python scripts/lab/r10-agreement-content-20261214/approved-config/build.py \
  --source-dir /absolute/proof-directory/configuration-input \
  --output-dir /absolute/proof-directory/configuration-generated

python scripts/lab/r10-agreement-content-20261214/approved-config/build.py \
  --source-dir /absolute/proof-directory/configuration-input \
  --output-dir /absolute/proof-directory/configuration-generated --check
```

`USKOCI_AGREEMENT_NATIVE_DB_DESCRIPTOR` is the same protected native descriptor
used by the parent package. No credential belongs in a command argument or
artifact. A caller already holding that native database object can invoke
`captureConfiguration(db, {outputDir, sourceSha})` directly.

The capture helper takes one `REPEATABLE READ READ ONLY` snapshot with
`search_path=pg_catalog`, checks all812 actual routine bodies against the exact
qualified797 source plus reviewed successor files, and captures all12 full
definitions/settings/ACLs. It also captures the current projection and dataset
catalog, the closure catalog, seven NULL bindings and empty policy/source rows.
It rolls back its read-only snapshot and writes fresh, non-overwriting
`native-source-capture.json` and `source-contract.json` files. The artifact is
configuration input evidence, not a claim of the complete native runtime gate.

The generator verifies that capture, its hash chain, complete inventory and
pins, six unchanged reviewed SQL blobs, original R53 bytes and canonical rules.
It writes a separate input, manifest, preflight, publication, readback and
unused-retirement candidate. It applies no SQL. Both source and output
directories must be explicit; writing the frozen797 configuration is rejected.

## Scoped native behavioral check

With the same owned descriptor and installed812 database, set these explicit
paths and run the targeted test:

```bash
USKOCI_AGREEMENT_CONFIG_CAPTURE_DIR=/absolute/proof-directory/configuration-input \
USKOCI_AGREEMENT_CONFIG_GENERATED_DIR=/absolute/proof-directory/configuration-generated \
USKOCI_AGREEMENT_CONFIG_PROOF=/absolute/proof-directory/configuration-proof.json \
USKOCI_AGREEMENT_CONFIG_PYTHON=/absolute/runner/python3 \
node --test scripts/lab/r10-agreement-content-20261214/approved-config/configuration.test.cjs
```

The owned runner supplies its actual `sys.executable` as
`USKOCI_AGREEMENT_CONFIG_PYTHON` through its explicit environment allowlist.
The test requires an absolute existing executable file and does not search
`PATH`; this also works inside the runner's `env -i` network-namespace command.

The test rechecks generation and executes the exact generated statement bodies
and locks in a single `READ COMMITTED` transaction. It uses the recorded R53
metadata, canonical classes and real application/Auth triggers. Its four
scenarios cover native/source/authority admission, five real policy bindings
with readiness still false, the exact completed-only adapter, and guarded
unused retirement after a real accepted export request is rejected as a
retirement candidate.

Fourteen negative controls include the twelfth pin's STRICT/ACL drift, wrong
R53 bytes, canonical class drift, stale797 export projection, two-year/changed
zone variants, cancelled/mutual-termination triggers, missing/additional adapter
fields and duplicate publication. Adapter variants have valid recomputed
content hashes, so their rejection proves the semantic contract is enforced.

Every fixture/configuration write is rolled back. A second read-only snapshot
verifies original policy/legal/reference/audit counts and all812 routine
definitions/owners/ACLs. This is deliberately recorded as
`SCOPED_NATIVE_812_CONFIGURATION_ROLLBACK_ONLY`: the outer generated transaction
envelopes do not run, and no configuration COMMIT, concurrent MVCC, full native
qualification, hosted publication or source readiness is asserted by this
test. The parent native rehearsal owns the actual runtime COMMIT/rollback and
broader SQL/HTTP/Auth/Storage qualification.

Configuration can make the export-request RPC eligible before retention source
attestation. Before any hosted publication, the parent rollout must check the
actual final source cohort and working export transport. This is the existing
deployment condition; it does not authorize inventing provider evidence.
