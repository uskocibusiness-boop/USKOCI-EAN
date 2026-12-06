#!/usr/bin/env bash
# WI-12 / F-358 native concurrency proof (real PostgreSQL, two sessions). Not part of `npm test` (needs a local server).
# Claim session: data_export_lock -> later UPDATE to PROCESSING (closure trigger takes the shared closure fence).
# Closure session: exclusive closure fence -> UPDATE of the same request row.
# Preimage: deadlock (40P01). Candidate: no deadlock; closure waits for the claim and then proceeds.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${PG_BIN:-/usr/lib/postgresql/16/bin}"
RUNAS="${PG_RUNAS:-postgres}"
WORK="$(mktemp -d)"; chmod 777 "$WORK"; PORT="${PG_PORT:-55432}"
as() { if [ "$(id -u)" = 0 ]; then su -s /bin/bash "$RUNAS" -c "$*"; else bash -c "$*"; fi; }
cleanup() { as "$BIN/pg_ctl -D $WORK/data -m immediate stop" >/dev/null 2>&1 || true; rm -rf "$WORK"; }
trap cleanup EXIT
as "$BIN/initdb -D $WORK/data -U postgres -A trust" >/dev/null
as "$BIN/pg_ctl -D $WORK/data -o '-p $PORT -c listen_addresses=127.0.0.1 -c unix_socket_directories=$WORK -c deadlock_timeout=200ms' -l $WORK/log start -w" >/dev/null
PSQL="psql -X -q --set=client_min_messages=warning -h 127.0.0.1 -p $PORT -U postgres -d postgres -v ON_ERROR_STOP=1"
U=00000000-0000-4000-8000-000000000001; R=00000000-0000-4000-8000-000000000010
setup() {
$PSQL <<SQL
set client_min_messages=warning; drop schema if exists private cascade; drop schema if exists auth cascade; drop table if exists public.data_export_requests, public.app_accounts cascade;
create schema private; create schema auth;
create function auth.role() returns text language sql stable as \$\$ select coalesce(nullif(current_setting('test.role',true),''),'service_role') \$\$;
create table public.app_accounts(id uuid primary key);
create table public.data_export_requests(id uuid primary key, account_id uuid, status text);
create table private.retention_policy_sets(x int); create table private.retention_policy_rules(x int);
create table private.retention_data_classes(x int); create table private.legal_document_versions(x int);
create function private.closure_account_key(a uuid) returns bigint language sql immutable strict as \$\$ select hashtextextended('uskoci:account-closure:'||a::text,10121) \$\$;
create function private.closure_account_restricted(a uuid) returns boolean language sql as \$\$ select false \$\$;
CREATE OR REPLACE FUNCTION private.closure_assert_open(a uuid, b uuid DEFAULT NULL::uuid) RETURNS void LANGUAGE plpgsql AS \$f\$
declare u uuid; begin
 for u in select distinct x from unnest(array[a,b]) x where x is not null order by x loop
  perform pg_advisory_xact_lock_shared(private.closure_account_key(u));
  if private.closure_account_restricted(u) then raise exception 'ACCOUNT_CLOSING' using errcode='42501'; end if;
 end loop; end; \$f\$;
-- The DEV trigger fences only a new PROCESSING claim of a non-service writer path; for the proof the fence is always taken on PROCESSING.
create function private.closure_guard_owned_write() returns trigger language plpgsql as \$f\$ begin
 if new.status='PROCESSING' then perform private.closure_assert_open(new.account_id); end if; return new; end \$f\$;
create trigger pre_v3_closure_export_claim before insert or update on public.data_export_requests for each row execute function private.closure_guard_owned_write();
insert into public.app_accounts values ('$U'); insert into public.data_export_requests values ('$R','$U','REQUESTED');
SQL
}
run() { # $1 = sql file to install as data_export_lock
  setup; $PSQL -f "$1" >/dev/null
  ( $PSQL -c "begin; select (private.data_export_lock('$R',null,false)).id; select pg_sleep(0.6); update public.data_export_requests set status='PROCESSING' where id='$R'; commit;" >"$WORK/a.out" 2>&1; echo "exit=$?" >>"$WORK/a.out" ) &
  A=$!
  sleep 0.2
  ( $PSQL -c "begin; select pg_advisory_xact_lock(private.closure_account_key('$U')); select pg_sleep(0.1); update public.data_export_requests set status='CANCELLED' where id='$R'; commit;" >"$WORK/b.out" 2>&1; echo "exit=$?" >>"$WORK/b.out" ) &
  B=$!
  wait $A; wait $B
  if grep -qi "deadlock detected" "$WORK/a.out" "$WORK/b.out"; then echo DEADLOCK; else echo "NO_DEADLOCK final=$($PSQL -tAc "select status from public.data_export_requests where id='$R'")"; fi
}
PRE="$WORK/pre.sql"; tail -n +2 "$ROOT/scripts/sql/wi12_export_lock_dev_preimage_20261204.sql" > "$PRE"; echo ';' >> "$PRE"
CAND="$WORK/cand.sql"; sed '/^DO \$wi12_lock_preflight\$/,/^END \$wi12_lock_preflight\$;/d' "$ROOT/scripts/sql/wi12_export_lock_order_20261204.candidate.sql" > "$CAND"
chmod 644 "$PRE" "$CAND"
echo "preimage: $(run "$PRE")"
echo "candidate: $(run "$CAND")"
