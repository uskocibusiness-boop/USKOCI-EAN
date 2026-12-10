# DEV-schema PostgreSQL lab (R10 composition proof)

Reproduces the exact DEV `public`/`private`/`rls_private` schema (no account rows) in `supabase/postgres:17.6.1.054`
to compose SQL candidates, verify preimages, generate and prove a rollback before any hosted write.

1. Export (temporary DEV function, QA-account only, dropped right after): `dev_schema_export_fn.sql` → `$LAB_DIR/lab/dev_schema.json`;
   reference/config rows (taxonomy, registries, policies; no account-linked tables) → `$LAB_DIR/lab/dev_reference.json`.
2. `LAB_DIR=… scripts/lab/lab_rebuild.sh` builds the lab (`lab_fixups.sql` adds what GoTrue/Storage create on hosted DEV).
3. `scripts/lab/snap.sh before.json`, apply with `compose.py` (one transaction per file, source-only RAISE fences removed),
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
