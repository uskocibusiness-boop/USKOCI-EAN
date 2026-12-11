# DEV-schema PostgreSQL lab (R10 composition proof)

The 11 December reproducibility checkpoint is now tracked in
`scripts/lab/checkpoint-20261211/` (55 generated structural, reference-seed,
forward, rollback and replay SQL/JSON files). These files are a pinned
development LAB *basis*, not a certified clean installation package. The
pinning generators and SOURCE_ONLY candidates remain in their existing
locations; never run a generated LAB script against DEV or a future PROD.

## Hosted USKOČI LAB, 11.12.2026

The hosted native replay is now at seven of seven guarded DEV-baseline stages
on the isolated LAB, with 167 application tables and 787 application functions.
The source and all generated SQL hashes are recorded in `CODEX_PLAN_RADA.md`.
The baseline is a DEV structural preimage, not the final clean installer.
`build_hosted_baseline.py`, `build_hosted_v2_seed.py`,
`build_hosted_worker_probe.py`, and `build_hosted_triage_probe.py` use pinned
inputs and `pglast` to prepare small LAB-only transactions outside Git. The
original SOURCE_ONLY candidates stay fenced. Before remote execution, verify
the exact LAB project ref, marker, empty Auth/Storage and disabled Cron. A
failed migration must be treated as an atomic failure and read back before
proceeding. The V1 retirement initially stopped at the R10 inventory
postflight because the two closure digests still named retired RPCs.
`build_hosted_v1_r10_probe.py` now composes full pinned R10 definitions with
the retirement in one LAB-only transaction. `build_hosted_v1_r10_rollback.py`
restores Worker, both R10 definitions and the V1 chain in the required order.
Native forward, rollback and replay succeeded with identical final body hashes
and digests. This does not activate legal/retention/closure policies or qualify
client/Edge flows. LAB Edge functions remain no-network stubs; no Auth or paid
AI calls have been exercised.

The DEV closure dataset catalog contains 15 non-user reference classes and
127 relation names. Its pinned JSON lives in this directory; use
`build_hosted_closure_reference.py` for a guarded LAB seed. After that seed,
`build_hosted_wi62_pending_probe.py` and its rollback generator compose the
existing SOURCE_ONLY WI-62 retirement with the four V1 R10 signatures already
absent. Native forward, rollback and replay completed on LAB, leaving 126
catalog relations and no old pending-review tables/helpers/triggers. This
proves that DDL chain only; closure/export execution remains unqualified.

`build_hosted_orphan_retirement.py` rehearses the two already prepared V1
grammar and capability-tier retirement pairs with exact source pins. Both
pairs completed native forward, rollback and replay; the four functions are
absent on LAB and R10 digests did not change.

The same pinned generator now supports `--kind saved_remote` for the orphaned
V1 remote-only classifier. Native forward, exact-body rollback and replay
succeeded on LAB. Its final routine count is 756 (after the five availability
functions were also retired), and all three R10 digests remain unchanged.

The former `fvyqqudqvizjrxaflhex` project is now an isolated development LAB
by explicit owner decision. `leqcwgzvjsxugfgzdmth` remains read-only. Verify the
exact project ref before **every** remote operation; the Dashboard may still show
the historical name `USKOCI-PROD`.

`build_hosted_district_seed.py` extracts only the 25 public Serbian district
polygons from the tracked 2026-11-22 migration, with a pinned source hash and
the DEV EWKB fingerprint. The LAB migration
`hosted_lab_district_reference_seed_20261211` succeeded. Readback gave 25 valid
districts and the same fingerprint as read-only DEV:
`c1f800218e17cfa100e6ecea6ec62fa1`. Native PostGIS probes resolved Novi
Sad to RS-06, Beograd to RS-00, and Niš to RS-20; Vojvodina and Beograd area
matches followed their actual polygons, while REMOTE did not use an area.
This qualifies the district-reference data and those pure functions only; it
does not qualify end-to-end matching or dispatch.

`hosted_lab_dispatch_config_20261211.sql` adds just the current non-secret
`match_v1_dispatch` technical row needed by the active dispatch writer. Its
LAB preflight/postflight passed; no old urgency, charging, or payment switches
were copied. Cron remains inactive and push Edge remains a 410 stub. The row
alone is not dispatch qualification.

`build_hosted_worker_availability_retirement.py` pins and composes the two
SOURCE_ONLY Worker availability retirement candidates into a single LAB-only
DDL migration. It checks the exact LAB marker, five preimage definitions and
ACLs, closed R10 gates, routine count and all three R10 digests before and
after `DROP ... RESTRICT`. Migration
`hosted_lab_worker_availability_retirement_20261211` succeeded; readback
confirmed five functions absent, 757 remaining public/private routines, zero
active SQL callers and unchanged R10 digests. The candidate fences remain in
Git; the generated applied SQL is outside Git. This is not a Worker business
scenario or an Auth/dispatch/release qualification.

The first rollback-only synthetic `auth.users` insert exposed a real startup
failure: `guard_profile_write` validated Worker `skills` against the retired
Need key `need.required_skills`. The full SOURCE_ONLY replacement
`scripts/sql/guard_profile_signup_v2_20261211.candidate.sql` removes that
incorrect cross-domain loop; it retains the profile's ownership, state,
country and rating guards. `build_hosted_profile_guard_probe.py` pins its
LAB forward and exact preimage rollback. Native forward, rollback and replay
succeeded. `hosted_lab_auth_bootstrap_rollback_20261211.sql` then verified one
synthetic account, two profiles, a DRAFT Worker, no direct authenticated
Worker edit and no outbound queue item; all rows were rolled back. The R10
digests changed because they include the profile trigger body; policy bindings
remain inactive. This does not test GoTrue, SMTP or real session renewal.

The owned Worker edit reader was reduced to the ten fields consumed by
`decodeOwnedWorkerProfile`. The previous RPC calculated a retired team-capacity
document and sent equipment fields that the app discards. The pinned source
and `build_hosted_worker_profile_reader.py` were applied to LAB, rolled back to
the exact previous body, and replayed. The synthetic Auth bootstrap probe now
checks the reader under an `authenticated` JWT context and then rolls back all
rows. This qualifies that reader contract only; it does not establish a signed
Worker activation or the end-to-end matching path.

Run the read-only `hosted_lab_native_readback_20261211.sql` after these
reference seeds and each subsequent LAB DDL block. It checks the LAB marker,
empty Auth/Storage, inactive Cron, polygon fingerprint, V2 reachability and
the minimal reference rows. `checkpoint_pass=true` means only those listed
invariants passed; it is not an end-to-end product qualification.

Use `python scripts/lab/read_only_export_query.py` to emit the catalog-only
export query without installing a temporary function. Keep captured chunks and
assembled `schema_export.json` outside Git. `assemble_schema_export.py` rebuilds
the input to this directory's existing loader; `assemble_catalog_capture.py`
rebuilds the R01 bootstrap-generator input. Neither assembler connects to a
database or includes business/Auth rows. `verify_snapshot.py` checks every
untracked snapshot file against its SHA256 manifest before destructive work.

The LAB overlay `hosted_lab_isolation_20261211.sql` checks for empty Auth and
Storage, inactive Cron, and the expected push trigger. It marks the database as
LAB and disables the trigger that would otherwise wake live push transport on a
synthetic notification insert. All 13 old LAB Edge functions have separately
been replaced by the no-network `edge_disabled` stub with JWT verification; 12
prior sources are backed up locally outside Git. The unknown `cf-inject-qz3qzv`
source could not be retrieved. Do not exercise Auth signup/email or paid AI until
SMTP/hooks and any remaining external integrations have been verified. Restore
only qualified Edge source when the corresponding synthetic integration test is
ready. The old Docker instructions below are historical local-lab instructions,
not a current-schema or final-installer verdict.

Reproduces the exact DEV `public`/`private`/`rls_private` schema (no account rows) in `supabase/postgres:17.6.1.054`
to compose SQL candidates, verify preimages, generate and prove a rollback before any hosted write.

1. Export (temporary DEV function, QA-account only, dropped right after): `dev_schema_export_fn.sql` → `$LAB_DIR/lab/dev_schema.json`;
   reference/config rows (taxonomy, registries, policies; no account-linked tables) → `$LAB_DIR/lab/dev_reference.json`.
2. `LAB_DIR=… scripts/lab/lab_rebuild.sh` builds the lab (`lab_fixups.sql` adds what GoTrue/Storage create on hosted DEV).
3. `scripts/lab/snap.sh before.json`; `compose.py` applies only reviewed unfenced SQL (one transaction per file; SOURCE_ONLY fences are never removed),
   `snap.sh after.json`, `make_rollback.py before.json after.json rollback.sql`, apply rollback, snapshot and compare.
Proof of 08.12.2026: function fingerprint lab base = DEV `1ed265d3…|783`; after the package lab = DEV `c3734e6a…|799`.

## Plain PostgreSQL 17 variant (09.12.2026)
When `supabase/postgres` cannot be pulled (registry data/rate limits), `lab_rebuild_pg.sh` builds the same lab on PostgreSQL 17
from apt.postgresql.org (+ PostGIS, pg_cron). `supabase_shim.py` creates the Supabase platform layer from
`supabase_platform_meta.json` (roles; auth/storage/vault/net structure exported from DEV, no rows); `auth.uid()/role()/jwt()`
read `request.jwt.claims` as on hosted Supabase, `net.http_post` records instead of sending. It is not GoTrue, Storage or pg_net.
Export without a DEV function: run the `labx_export.sql` expression and the reference-table query read-only through the
management API. Parity proof 09.12.2026: 799/799 function bodies md5-identical to DEV, 175 tables, 176 triggers, 81 policies;
loader problems 7 (pg_net replaced by the shim; 6 constraint-trigger rows created by the trigger section).
