'use strict';
// Dopuna 9 t.13: one time rule for one task and for every listed row; lists stop showing a task whose own time passed.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = fs.readFileSync(path.join(__dirname, 'sql/time_rule_readers_20261210.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(__dirname, 'sql/time_rule_readers_20261210.rollback.sql'), 'utf8');
const fn = name => { const i = sql.indexOf('CREATE OR REPLACE FUNCTION ' + name); assert.ok(i >= 0, name); return sql.slice(i, sql.indexOf('$function$', sql.indexOf('AS $function$', i) + 14)); };

test('need_search_time_admitted_v1 delegates to the one row rule; no second copy of the rule', () => {
  const b = fn('private.need_search_time_admitted_v1(');
  assert.match(b, /return public\.need_time_open_v1\(n\.schedule_kind,n\.starts_at,n\.ends_at,n\.published_at,n\.task_timezone,p_at\);/);
  assert.doesNotMatch(b, /relative_schedule_end_v5|FIXED_WINDOW/);
});

test('the row rule is inlinable (plain SQL, no SET, not definer) and keeps the time semantics, never a deadline', () => {
  const h = fn('public.need_time_open_v1(');
  assert.doesNotMatch(h, /SECURITY DEFINER|SET search_path/);
  assert.match(h, /LANGUAGE sql\n STABLE/);
  assert.match(h, /when p_kind = 'FIXED_WINDOW' then coalesce\(pg_catalog\.isfinite\(coalesce\(p_ends,p_starts\)\) and p_at < coalesce\(p_ends,p_starts\), false\)/);
  assert.match(h, /when p_kind in \('FLEXIBLE','REMOTE_ANYTIME'\) then true/);
  assert.doesNotMatch(h, /response_deadline|p_deadline/);
});

test('list, map, places and "Za mene" apply it; a direct open by link does not', () => {
  const d = fn('public.rpc_discovery_v1(');
  assert.equal((d.match(/request_mode in \('PAGE','MAP','PLACES'\) and n\.published_at<=through_at and public\.need_time_open_v1\(n\.schedule_kind,n\.starts_at,n\.ends_at,n\.published_at,n\.task_timezone,time_at\)\)/g) || []).length, 2);
  assert.match(d, /request_mode='EXACT_PUBLIC' and n\.id=need_id or/);
  const l = fn('public.rpc_list_open_tasks_v3(');
  assert.equal((l.match(/and public\.need_time_open_v1\(m\.schedule_kind,m\.starts_at,m\.ends_at,m\.published_at,m\.task_timezone,statement_timestamp\(\)\)/g) || []).length, 3);
});

test('grants and rollback', () => {
  assert.match(sql, /grant execute on function public\.need_time_open_v1\(text,timestamptz,timestamptz,timestamptz,text,timestamptz\) to authenticated, service_role;/);
  assert.match(sql, /revoke all on function public\.need_relative_schedule_end_v1\(text,timestamptz,text\) from public, anon;/);
  assert.match(rollback, /drop function public\.need_time_open_v1/);
  assert.match(rollback, /drop function public\.need_relative_schedule_end_v1/);
  assert.equal((sql.match(/TIME_PREIMAGE_CHANGED/g) || []).length, 3);
});
