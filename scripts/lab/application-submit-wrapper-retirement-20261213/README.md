# SQL-006 — one application submit and receipt contract

**SOURCE CANDIDATE. No permanent LAB application has been performed by this package's author.**

Target: isolated LAB `fvyqqudqvizjrxaflhex`; DEV is read-only. Source baseline:
`eb7ee080972e9b1bc13d125d27c2a19f5df2be43`, after the already captured AI-006
retirement. This is a technical package attached to the existing central plan,
not a new work plan or a legal/release approval.

## Exact change

The mobile client already uses `rpc_submit_response_with_scope_v2` and
`rpc_read_response_submit_result_with_scope_v2`, including explicit NULL values
for absent optional arguments. No client or canonical business function changes
are needed. The canonical writer, reader, existing request hashes, price basis,
capacity, scope, immutable journal and replay behavior remain byte-identical.

This package removes four unused public contracts:

- `rpc_submit_response` — 9 arguments, forwards to the capacity wrapper.
- `rpc_submit_response_with_capacity_v1` — 11 arguments, forwards with NULL scope.
- `rpc_read_response_submit_result` — 9 arguments, redundant ledger reader.
- `rpc_read_response_submit_result_with_capacity_v1` — 11 arguments, redundant ledger reader.

`private.closure_erasure_program_digest_v5()` is replaced by one complete
definition. Its three explicit legacy requirements become the canonical
scope-V2 writer and reader. There is no runtime text patch, no CASCADE and no
row deletion. The base legacy reader was not in that explicit inventory.

The client permits nullable legacy journals without inventing an execution
scope. Removing transport adapters does not decide whether a brand-new,
unactivated Worker profile may submit. SQL-019's existing ACTIVE-profile
boundary remains unchanged.

## Fresh evidence and scope

`preimage.json` contains exact function definitions/metadata from the complete
LAB capture at 2026-12-13 14:25:35 UTC, verified by a new narrow read at 14:33:29
UTC. The live caller census returned **4 targets, 0 pg_depend dependents and
0 Cron references**. The complete routine-text census found only the wrapper
forwarding chain, three erasure-digest requirements and an old comment in
`push_suppression`. That comment's whole function now has its own live-verified
definition, owner and ACL pin; it is not an unguarded caller exception.

All 15 pinned routines include definition/owner/ACL checks. `search_path` is
explicitly `pg_catalog`, including metadata capture, because pg_get_functiondef
qualifies composite argument types according to that setting.

`preflight-readback.json` records closed closure/export/retention bindings,
zero source/erasure attestations, zero bound executions, zero active closure
requests and `retention_ai_source_ready=false`. The migration locks the source,
erasure and execution attestations for the transaction. It neither updates the
readiness function nor inserts a legal or source attestation.

## R10 digests

The `digest-preview.json` values were calculated by PostgreSQL in a transaction
that explicitly reported `transaction_read_only=on`. `preview-digests.sql`
projects the one changed function body and the four absent routines into the
real catalog calculation. This is a read-only projection, **not** execution of
the migration or a native rollback proof.

| Digest | Before | Projected after |
|---|---|---|
| Schema | `2ebabe721cbb92bf9ea7a57985d9a45574b73c60e9c176495df894dbb76cd01c` | unchanged |
| Erasure | `bc738509b0c85c9c933acb085ce8f22c25e163ee625c06291e4701b33c222445` | `449fb49d3063be004adc6b8852f0b958c5c46ebddb0080014e3207e47512003d` |
| Source | `91171275dc809a537dd2446bfdbd2ab4682bf9ec73b9797ba973f056642aca84` | `63ce6a46dfe1bdeccff2797050811b5a1ce379e02e2fefa89dcb703c310d6798` |

Actual apply and rollback assert these exact digests. Any relevant drift stops
the whole transaction; it does not rewrite a pin or substitute a calculated
value to make the guard pass. `retention_ai_source_ready` must remain false.

## Verification already performed

`node --test scripts/lab/application-submit-wrapper-retirement-20261213/roundtrip.test.cjs`
executes real captured SQL with PGlite for the stated local scope:

- Exact DROP/restore of all four definitions and ordered ACLs; the canonical
  pair is byte-identical before, during and after the roundtrip.
- Existing lost-response ledger entries remain readable with the canonical
  reader: NULL optional arguments, explicit ON_SITE/REMOTE, PRIVATE/BUSINESS
  and capacity revision zero remain distinct and unchanged.
- Changing original whitespace, inventing a scope or changing the capacity
  revision rejects the old key; another account cannot read that receipt and
  an unauthenticated actor is refused.
- The complete deployment script rejects a database without the LAB identity
  before any DROP. The source check also limits the mutation set, verifies the
  manifest and checks that the native rehearsal cannot COMMIT.

The local fixture does not execute the complete R10 program: unrelated
function dependencies are not recreated, and function-body checking is
disabled only inside that isolated DDL/reader fixture. It is not hosted Auth,
PostgREST, full native PostgreSQL/PostGIS, device or release qualification.

## Review, native rehearsal and controlled application

For one atomic native qualification and application, the reviewed alternative
is `native-qualified-forward.sql`: one BEGIN, the exact guarded forward,
the exact guarded rollback, the exact guarded forward again, then the only
COMMIT. Its temporary trace records BEFORE/FORWARD/RESTORED/FINAL. Any guard or
statement failure aborts the whole transaction. Apply this artifact as one
reviewed migration instead of recording a separate rollback-only rehearsal
as a migration. It has not been executed by this package's author.

The restored legacy functions receive new PostgreSQL OIDs during this
transaction. The affected R10 calculation identifies those functions by
`oid::regprocedure::text`, source and metadata, not their function OID number.
The current dependency census is empty. The canonical pair, changed-in-place
erasure function, role/type/language OIDs and all relations are preserved.
The exact restored digest guard verifies this property on the real database
before the final forward is allowed to run.

1. Review `forward.sql`, `rollback.sql`, the manifest and the exact preimages.
   Re-run `capture-preflight.sql` against the target if unrelated LAB work has
   occurred. Do not adapt fingerprints without reviewing the actual drift.
2. Run the reviewed `native-rollback-probe.sql` on this LAB. It checks identity
   before creating even its temporary trace, executes the exact guarded
   forward and exact guarded rollback, records BEFORE/FORWARD/RESTORED digests,
   and always ends with `ROLLBACK`. No user fixture, provider call, durable
   journal entry or readiness attestation is created. If the runner reports a
   SQL error, issue `ROLLBACK` in that same session before reuse.
3. Verify the probe's three digest rows and a separate persistent readback.
   All four endpoints must still be present and the preimage digests restored
   after the probe. Do not label this step PASS before it is actually run.
4. Apply the exact reviewed `forward.sql` as one controlled migration. Record
   its ledger identifier and verify absence of four legacy functions, both
   canonical definition/ACL pins, unchanged schema, new erasure/source digests
   and all still-closed bindings. Preserve the full source and readback proof.
5. Capture the final runtime for the existing clean installer and qualify its
   fresh/native equivalence. This package does not edit that separate snapshot.

`rollback.sql` restores exact definitions, argument defaults, owner and ACL
ordering. It refuses unrelated current drift and requires the same closed
gates. No commands, receipts or user data are modified in either direction.

Rebuild the reviewed artifacts locally with `python scripts/lab/application-submit-wrapper-retirement-20261213/build_package.py`.
The builder makes no network call and does not connect to a database. Both
native rehearsal and permanent application remain separately evidenced steps.
