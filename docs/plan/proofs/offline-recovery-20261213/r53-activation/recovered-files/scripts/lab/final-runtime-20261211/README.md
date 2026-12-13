# Composed runtime inventory and export validation — 11 December 2026

**Dopuna 13.12.2026:** R53 pravni par je objavljen u izolovanom LAB-u. Aktuelno
izvršno povezivanje, otkriven nedostajući tehnički inventar 15 klasa, pregledan
export-only payload i stvarna preostala source/Edge granica nalaze se u
[`activation/README.md`](activation/README.md). Kanonski kandidat ostaje postojeći
`legal-internal/retention-policy-candidate-20261130.json`; ova dopuna ne predstavlja
R10 aktivaciju niti traži novo odobrenje već prihvaćenog sadržaja. Istorijski
preflight i probe ispod opisuju tačan zahvat od 11.12, ne sadašnje uslove objave.

This package is for the existing isolated LAB `fvyqqudqvizjrxaflhex`. It
changes three existing functions after the account, Auth, SQL-M01 and group-media
packages have been installed. SQL-M02 is not included: its new publication
snapshot remains subject to a separate native performance decision.

## Concrete changes

`private.data_export_policy_binding()` currently requires exactly 81 datasets,
although the captured current catalog has 75 and the accepted group-media change
adds one. A complete 76-dataset policy is therefore rejected. The replacement
requires exactly one explicit decision for every current catalog key, refuses
an empty or duplicate-key catalog, and retains existing privacy-document,
content-hash, field, ownership-projection and lifetime validation. Group media
must explicitly declare `bytesIncluded` in its export field set.

The existing outer source inventory is extended from 141 to 168 explicit
identities. The erasure-program inventory also explicitly requires all 38
functions changed or introduced by the accepted account/Auth/M01/group cohort.
Missing functions return no digest; owner, ACL, security and source remain bound
by the actual digest program. This is source coverage, not an erasure-success
certificate.

`private.retention_ai_source_ready()` is preserved byte-for-byte. Its captured
native structural predicates all passed; only the historical source seal failed.
No approved digest literal, policy, document, retention interval, acceptance row
or source-certificate row is changed by the forward migration. All operational
R10 bindings remain closed.

## Execution order

The root coordinator owns remote changes. Before each call verify the actual
Supabase project identity. Every script additionally requires the exact LAB
environment marker, empty Auth/Storage/HTTP-queue state, no active legal document
or retention policy, and closed readiness/bindings.

1. Run `preflight.sql`. It checks captured original function bodies/owners/ACLs,
   the untouched readiness predicate and all 38 installed cohort function bodies.
2. Run `native-rollback-probe.sql`. It applies the three definitions, restores
   and checks the exact original definitions, replays the forward definitions,
   then executes the actual group business fixture and composed privacy probes.
   The final `ROLLBACK` removes every business and synthetic policy row and all
   temporary source/ACL mutations.
3. Only after that succeeds, run `forward.sql` and `readback.sql`. The readback
   proves exact new sources, cohort pins, catalog/projection digests, empty data
   and closed R10 bindings. Save the actual execution responses alongside this
   source. `rollback.sql` restores only these three preimages and refuses a
   nonempty or activated target.

The synthetic probe explicitly labels its document and policy
`SYNTHETIC-ROLLBACK-20261211`, uses a `.invalid` URL, and creates no user acceptance
or durable source/erasure certificate. It tests the complete export policy,
actual account-owned group PHOTO/VOICE projection, private-field exclusion,
required data-class rules, invalid policy controls, missing producer and changed
producer ACL. A valid synthetic export policy must not open erasure or retention.
Native Storage byte transfer, Auth deletion and a complete erasure lifecycle are
still separate qualifications.

## Reproduction and local evidence

Run `build.py` with Python and `pglast` 7.x. It has no network or database calls.
The independent input pin is in `lab-preimage.json`; `catalog-preimage.json`
contains the exact current taxonomy export helpers. Source paths and hashes are
recorded in `manifest.json`. Regeneration derives function identities and bodies
with the PostgreSQL parser and fails on overlapping ownership.

`node --test scripts/final-runtime-privacy.test.cjs` passes 3/3 tests. These tests
run the captured and repaired validators with current catalog definitions and
real policy table constraints. They reproduce the 81-versus-76 defect, execute
the native policy negative controls and prove that rollback removes all
synthetic legal/policy rows. The local projection-digest seam is explicitly
limited to catalog SHA-256; it is not native R10 or Supabase platform evidence.
The TAP output is `local-tests.tap`.

The first native inventory negative control exposed an unqualified composite
type inherited from account-integral source. Under the actual digest
`search_path=pg_catalog`, `notification_preferences` did not resolve. The
generator now records `public.notification_preferences`, and a real
`to_regprocedure` test covers all 38 signatures in that exact search path. Both
source digests must be non-NULL before a fixture or forward commit. The ACL-drift
negative assertion remains unchanged.

## Clean-base continuation

After the final accepted native cohort is stable, use the existing read-only
`scripts/bootstrap/capture-metadata.sql` in one catalog snapshot. Keep the raw
capture private and independently record its SHA-256. Reuse
`scripts/bootstrap/generate.py` and its publication scanner to generate the full
application DDL, exact ACL/RLS and coverage manifest in a new directory outside
the repository. The generator deliberately admits only historical inventory
shapes. Review the new object delta and add only the exact verified tuple; do not
replace that gate with arbitrary count acceptance.

The existing `system-reference-seed.sql` supplies only the reviewed V2 system
taxonomy, Serbia market and free first-release connection policy. It contains
no Auth/business data, legal activation, provider credential or AI budget reset.
The captured application installer remains local-only, empty-target and
platform-guarded. A fresh Supabase PostgreSQL 17/PostGIS runtime must prove its
installation and parity. No local native PostgreSQL binary or container runtime
was available in this execution environment; PGlite results are not substituted
for that proof. Never replay the historical LAB cleanup to obtain a fresh base.

## Legal activation boundary

The November quarantine is historical. The central plan's **5 December O-09**
entry and `22_ODLUKE_VLASNIKA.csv` record the owner's later confirmation that a
lawyer approved all four current HTML documents. All four current byte hashes
match that approval exactly. **O-10** already confirms the principal 30-day,
3-year, 1-year and 7-day periods. Do not ask the owner to approve those identical
documents or principal periods again. `legal-approval-continuity.json` records
the exact authority and pins.

The approved files still contain draft/publication-state labels; verified HTTPS
publication, version/effective-date metadata, processor evidence and executable
retention coverage remain separate work. The existing AI retention adapter only
executes `AI_ABANDONED_UNBOUND`; policy rows alone cannot implement every period.
LAB currently has no active legal document, retention policy or erasure-source
binding. This three-function package installs none. The existing owner-directed
`OWNER_AF_D22_EVENT_ERASURE_V1` closure adapter explicitly has
`legalPolicyAttested=false`; its technical qualification is distinct from legal
retention-policy publication and must not be stalled solely by that publication.
