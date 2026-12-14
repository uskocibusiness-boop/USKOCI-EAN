# Native Agreement content qualification

This package continues from the actual native797 archive from run49202158145
and the separately archived scoped SQL/client/Edge/TypeScript PASS from
run49219749468. Native812 execution has not been asserted by these source files.
Only an original successful run with its generated proofs can qualify the source.

The existing fresh Docker runner owns the stack, its real PostgreSQL17 catalog,
Storage, Auth, Edge and cleanup. Its only new scenario is
r10-agreement-content-candidate. The authorized push marker is
"Qualify native R10 agreement content 20261214" on
work/r10-agreement-content-20261214. No hosted project credentials or DEV writes
are used.

## Execution boundary

1. Validate the pinned native797 SQL, provenance, reference seed and original
   qualification, plus the actual scoped36-test evidence. Install that one
   consolidated source and provision the same three private buckets through
   the local Storage API.
2. Inspect the exact owned database container, daemon and network namespace.
   A private0600 descriptor carries only its local database connection and
   identity to the separately locked pg8.23.1 test adapter. Host Node enters
   that container network namespace, drops to the runner UID/GID, and connects
   through127.0.0.1:5432 as the existing non-superuser postgres role. API keys
   never enter that descriptor or child environment.
3. Run the same ten behavior scenarios against that797 connection. The fixture
   applies the same six reviewed SQL files inside its transaction, exercises
   the real business functions, and restores the whole797 catalog. Run the
   existing three client tests against this native run's four original message
   pages and restored V4 retention status.
4. In a second persistent native Client, capture797, apply812, and admit the
   actual first native postimage against the exact reviewed object/body change
   set. Restore the real SAVEPOINT and compare all797 metadata, physical
   attributes and four seals. Replay the same SQL and require identical812
   metadata and physical structure, with only the documented new-column
   pg_attver version advances described below. Then COMMIT. A separate owned
   psql connection captures the committed result.
5. Generate the812 consolidated SQL/provenance from the committed capture.
   The reference seed remains byte-identical to the qualified797 seed.
   The actual812 export projection digest is recorded independently.
6. Run the existing HTTP/Auth lifecycle on812. Its added agreement retention
   case uploads private/group photos and voice through the real media owner,
   completes the real Agreements, runs the actual Storage retention worker,
   proves four positive object absences, and preserves the original active
   voice object with matching app/service HTTP bytes. The existing closure
   readback also proves the three new opaque retention receipts were canonically
   redacted after their owners closed. Original application source and readiness
   are restored before the final catalog comparisons.
7. Destroy only this job's owned stack. Keep safe original proofs and generated
   reconstruction source. Delete local runtime keys, raw captures and private
   descriptors during the existing cleanup.

## Evidence meaning

Native attempt49224770146 admitted the real PostgreSQL17 transport and restored
797 after the successor fixture, but passed only7/10 business cases. Its three
failures came from the pinned Storage platform's direct-DELETE guard. That run
does not qualify812 and its original failing TAP/proof remain preserved.

The shared fixture now models only the documented Storage v1.106.5 database
context around one parameterized object-metadata deletion. It verifies the
original guard body and enabled statement trigger, uses the provider's
transaction-local storage.allow_delete_query setting, and restores the denying
context and existing role through a SAVEPOINT on success and failure. An unset
custom setting can become an empty string; both deny deletion and the proof
does not claim their byte identity. The case still proves bare SQL receives42501
and the application rejects deletion before dispatch even inside that API
database context. No trigger is disabled, no role is elevated, and all six
production SQL files remain unchanged. The ten business expectations remain;
transport call sites and an additional platform assertion are explicitly
different source bytes. The nativeStorageMetadataContext proof records this
metadata-only seam and its restoration counts. Physical object deletion still
requires the separate four-shape real HTTP/Storage case above.

The four structural phases are AGREEMENT_BASELINE797, AGREEMENT_FORWARD812,
AGREEMENT_SAVEPOINT_RESTORED797 and AGREEMENT_FINAL812. They count797/812
application routines, specifically796/811 functions plus the unchanged one
procedure, and170 application relations. The raw797 SAVEPOINT restoration must
match every physical attribute, including reserved versions and dropped-column
positions. Native run49229145262 passed all10 business and3 original-RPC client
tests, then correctly stopped before COMMIT: its forward/replay812 images differed
only in the four pg_attver values for the newly appended columns.

PostgreSQL17.12 deliberately gives a new ADD COLUMN a rollback-resistant WAL-LSN
version stored as unsigned decimal pg_attver inside pg_attribute.attoptions.
The exact upstream authority is commit702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85:
[attribute versioning](https://github.com/postgres/postgres/blob/702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85/src/backend/catalog/README.attver.md),
[ADD COLUMN](https://github.com/postgres/postgres/blob/702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85/src/backend/commands/tablecmds.c),
and [version serialization](https://github.com/postgres/postgres/blob/702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85/src/backend/access/common/reloptions.c).

The bounded replay comparator permits this one reserved option to advance only
for private.retention_jobs.agreement_id/group_id (positions22/23) and
public.agreement_execution.cancelled_at/cancelled_at_source (positions12/13).
Each column and physical position must be absent in797, have its reviewed name
and built-in type on both812 images, and carry exactly one canonical nonzero
uint64 version that strictly increases. Every original raw physical attribute
must still match797; all other812 options, attributes, OIDs, order and dropped
positions must remain exact. No catalog value or PostgreSQL safety mechanism is
changed. Temporary comparison copies replace only those four reserved values
with one marker; their canonical structural hashes must match. Both original,
different raw physical hashes, all four actual version pairs and original
field-level diagnostics remain in the proof and receipt. There is no claim of
raw forwardReplayExact or inverse-DROP physical restoration.

physical-replay.test.cjs exercises the observed version pairs and uint64 upper
boundary, and rejects original-column changes, reused baseline positions,
unrelated options, type/OID/drop-position drift and invalid or non-advancing
versions. These focused tests do not replace the actual native SQL/HTTP run.

Native run49231483943 passed41 Node and32 Python preflight checks, then all10
business and3 original-RPC client cases. It still stopped before COMMIT with
the same four reserved-version differences and no physicalReplay receipt.
The original failure recorded ERR_ASSERTION without the exact assertion site.
Source review found a deterministic comparator type error: native
to_jsonb(pg_attribute) represents oid fields as JSON strings, while the
comparator and its synthetic fixture expected numeric atttypid values.
PostgreSQL17.12's
[type categorizer](https://github.com/postgres/postgres/blob/702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85/src/backend/utils/adt/jsonfuncs.c)
classifies oid as JSONTYPE_OTHER, and the
[JSONB encoder](https://github.com/postgres/postgres/blob/702b3dc86d35bcc08c8e23cffa3c4d9fe9d32c85/src/backend/utils/adt/jsonb.c)
serializes that category as a string. The corrected comparator requires the
exact strings "2950", "1184" and "25". The four existing tests now model this
wire format and reject numeric type substitutions. No raw value, capture hash,
normalization boundary or business SQL changes. Failures additionally expose
a static assertion identifier and this file's numeric source location, without
printing Node's potentially large actual/expected catalog dump. These changes
remain source-reviewed until the next actual run; no812 PASS is inferred.

catalog_contract.py normalizes only captured_at, transaction_read_only and
normalized_sections. It preserves all other metadata, verifies every one of
the42 reviewed function bodies and exact function authority/settings, and rejects
changes outside the declared15 added functions,27 replaced functions,4 added
columns, constraints, indexes and trigger. The first admitted native postimage
is the reference for exact replay and independent post-COMMIT comparison; it is
not a predicted PGlite postimage.

This qualification keeps permanent readiness false and admits no hosted policy,
PROD, external provider, physical-device or store release claim. The archived797
approved configuration cannot be represented as an812 configuration; a successor
configuration must consume these original812 proofs after a successful run.

## Consolidated-source admission after native5

Run49233513387 on sourcedf4b62f98966fdd80a1e87f6a64d87756d663f28 produced
an original PASS for all four native phases, committed812, preserved exact797
SAVEPOINT metadata/physical attributes, and admitted only the four documented
new-column version advances. Its ten business and three original-RPC client
tests also passed. The parent wrote the SQL rehearsal and independent post-COMMIT
parity receipts before consolidated-source generation. The overall run then
failed with BootstrapError; it did not execute HTTP/Auth and does not qualify
the final812 installation package.

The generator's isolated inventory allowlist still contained771/795/797 and
omitted the newly proven812/170/160/0 tuple. Its modern sequence branch likewise
omitted812 despite the unchanged ten sequence definitions. The repair admits
only that exact isolated tuple and keeps the existing global M02 sequence and
all nine owned sequences exact. Default/current LAB inventory admission is
unchanged. Two targeted existing-framework tests reject wrong scopes, adjacent
routine/relation/table/view counts and changed/missing/extra/unowned sequences.
The harness pins and records both modified generator sources. A BootstrapError
now leaves a safe public failure receipt containing its static code, generator
line numbers and metadata census, without the raw capture or exception values.
This source repair is not a new runtime result; successful original generation,
HTTP/Storage/Auth and cleanup evidence still must follow.
