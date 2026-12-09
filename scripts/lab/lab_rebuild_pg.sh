#!/bin/bash
# Same lab as lab_rebuild.sh, on a plain PostgreSQL 17 + PostGIS + pg_cron (apt.postgresql.org) when the
# supabase/postgres image cannot be pulled. The Supabase platform layer is the lab shim (supabase_shim.py);
# auth/storage/vault/net are structure-compatible stand-ins, not GoTrue, Storage or pg_net.
set -euo pipefail
S=${LAB_DIR:?set LAB_DIR to a work directory}; D=$S/pgdata; PORT=${LAB_PORT:-54329}
BIN=/usr/lib/postgresql/17/bin; DSN=postgresql://supabase_admin:lab@localhost:$PORT/postgres
H=$(dirname "$0")
[ -d "$D" ] && su postgres -c "$BIN/pg_ctl -D $D -m fast stop" >/dev/null 2>&1 || true
rm -rf "$D"; mkdir -p "$D"; chown postgres "$D" "$S"
su postgres -c "$BIN/initdb -D $D -U postgres --auth=trust -E UTF8 --locale=C.UTF-8" >/dev/null
cat >> "$D/postgresql.conf" <<CONF
port=$PORT
listen_addresses='localhost'
shared_preload_libraries='pg_cron,pg_stat_statements'
cron.database_name='postgres'
max_connections=400
shared_buffers=1GB
work_mem=16MB
CONF
su postgres -c "$BIN/pg_ctl -D $D -l $S/pg.log -w start" >/dev/null
psql -q -h localhost -p $PORT -U postgres -d postgres -c "create role supabase_admin superuser login password 'lab'"
python3 -I $H/supabase_shim.py $H/supabase_platform_meta.json | psql -q -v ON_ERROR_STOP=1 "$DSN"
psql -q -v ON_ERROR_STOP=1 "$DSN" -f $H/lab_fixups.sql
psql -q -v ON_ERROR_STOP=1 "$DSN" -f $H/rls_private.sql
python3 -I $H/lab_load.py $S/lab/dev_schema.json $DSN > $S/load.log; head -1 $S/load.log
python3 -I $H/load_ref.py $S/lab/dev_reference.json $DSN > $S/ref.log; wc -l < $S/ref.log
