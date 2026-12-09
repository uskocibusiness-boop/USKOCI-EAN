'use strict';
// Load qualification 09.12: candidate loops and "Za mene" ask the matcher only about workers/tasks on the task's service path.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = fs.readFileSync(path.join(__dirname, 'sql/perf_match_prefilter_20261209.sql'), 'utf8');
const rollback = fs.readFileSync(path.join(__dirname, 'sql/perf_match_prefilter_20261209.rollback.sql'), 'utf8');
const body = name => { const i = sql.indexOf('CREATE OR REPLACE FUNCTION ' + name); assert.ok(i >= 0, name); return sql.slice(i, sql.indexOf('$function$', sql.indexOf('AS $function$', i) + 14)); };

test('the matcher stays the authority: every loop still calls it, the pre-filter only narrows who is asked', () => {
  for (const f of ['private.candidate_profile_ids(', 'private.candidate_profile_ids_v1b(']) {
    const b = body(f);
    assert.equal((b.match(/private\.dispatch_cheap_candidate_admitted\(/g) || []).length, f.endsWith('v1b(') ? 3 : 3, f);
    assert.equal((b.match(/cats is null or exists\(select 1 from private\.taxonomy_confirmed_worker_modes_v1 m where m\.worker_account_id = [a-z._]+ and m\.active and m\.category_id = any\(cats\)\)/g) || []).length, 3, f);
    assert.match(b, /cats := private\.need_service_path_categories_v1\(n\.id\);/);
  }
  const d = body('public.rpc_discovery_v1(');
  assert.equal((d.match(/\(for_me_cats is null or [nb]\.category_id=any\(for_me_cats\)\) and public\.discovery_for_me_v1\([nb]\.id\)/g) || []).length, 2);
});

test('no V2 catalog means no filter (null), and the service path is the one the matcher walks (parent_id, both scopes)', () => {
  const h = body('private.need_service_path_categories_v1(');
  assert.match(h, /node_kind='ROOT'\) then null/);
  assert.match(h, /taxonomy_service_path_witness_v2\(n\.category_id,'ON_SITE'\)/);
  assert.match(h, /taxonomy_service_path_witness_v2\(n\.category_id,'REMOTE'\)/);
  const f = body('public.discovery_for_me_categories_v1(');
  assert.match(f, /m\.worker_account_id=auth\.uid\(\) and m\.active/);
  assert.match(f, /join d on c\.parent_id=d\.id/);
});

test('grants: the task-path helper is internal; the caller helper is for authenticated only; rollback removes both', () => {
  assert.match(sql, /revoke all on function private\.need_service_path_categories_v1\(uuid\) from public, anon, authenticated, service_role;/);
  assert.match(sql, /revoke all on function public\.discovery_for_me_categories_v1\(\) from public, anon;/);
  assert.match(sql, /grant execute on function public\.discovery_for_me_categories_v1\(\) to authenticated, service_role;/);
  assert.equal((sql.match(/PERF_PREIMAGE_CHANGED/g) || []).length, 3);
  assert.match(rollback, /drop function private\.need_service_path_categories_v1\(uuid\);/);
  assert.match(rollback, /drop function public\.discovery_for_me_categories_v1\(\);/);
});
