'use strict';
// Dopuna 9 t.9 and t.18: remote waves used the shared service-path pre-filter (package kept as history; the waves were retired by
// Dopuna 10, dispatch_all_relevant_20261210.sql); blocking is a hard refusal of the shared matcher.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = f => fs.readFileSync(path.join(__dirname, f), 'utf8');
const rw = read('sql/remote_wave_prefilter_20261210.sql'), bl = read('sql/match_block_hard_20261210.sql');

test('remote waves: same pre-filter as the other candidate loops, keyset order and the full matcher unchanged', () => {
  assert.match(rw, /cats := private\.need_service_path_categories_v1\(n\.id\);/);
  assert.match(rw, /and \(cats is null or exists\(select 1 from private\.taxonomy_confirmed_worker_modes_v1 m\s+where m\.worker_account_id = p\.account_id and m\.active and m\.category_id = any\(cats\)\)\)/);
  assert.match(rw, /order by p\.id\s+limit chunk/);
  assert.match(rw, /private\.dispatch_cheap_candidate_admitted\(n\.id, r\.profile_id\)/);
  assert.match(rw, /private\.match_detail\(n\.id, r\.profile_id\)/);
  assert.match(rw, /RW_PREIMAGE_CHANGED/);
});

test('blocking: one hard reason in the shared matcher, checked in both directions by the existing pair rule', () => {
  assert.match(bl, /if private\.safety_pair_blocked\(n\.requester_account_id,p\.account_id\) then hard:=array_append\(hard,'ACCOUNT_BLOCKED'\); end if;/);
  assert.match(bl, /BL_PREIMAGE_CHANGED/);
  const scenario = read('lab/scenarios/block_matching.sql');
  assert.match(scenario, /the owner blocks the worker/);
  assert.match(scenario, /no match after unblock/);
});
