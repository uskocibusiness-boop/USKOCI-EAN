'use strict';
// Dopuna 9 t.21: two measured dispatch bottlenecks removed without changing any outcome (lab and DEV equivalence).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = (f) => fs.readFileSync(path.join(__dirname, f), 'utf8');

test('the shared matcher reads the place first only for the boolean match, through one place helper', () => {
  const s = read('sql/match_geo_first_20261210.sql');
  assert.match(s, /is distinct from '6939ae719a183c179a3400cfd2fdc091' then raise exception 'GF_PREIMAGE_CHANGED'/);
  assert.match(s, /IF v_v2 AND p_first_refusal AND n\.execution_location_mode<>'REMOTE' THEN\n\s+v_geo:=private\.worker_need_geo_area_v1\(n,p\)/);
  // outside the area an on-site task still matches through its REMOTE alternative
  assert.match(s, /v_geo\.area IS NOT TRUE\n\s+AND private\.taxonomy_scope_fit_v2\(n\.id,p\.account_id,'REMOTE'\) NOT IN \('EXACT','INHERITED_STANDARD'\)/);
  assert.match(s, /RETURN jsonb_build_object\('matches',false,'area',false\);/);
  // the place predicate exists once
  assert.equal((s.match(/worker_area_fit_v1\(v_saved_areas/g) || []).length, 1);
  assert.match(s, /REVOKE ALL ON FUNCTION private\.worker_need_geo_area_v1\(public\.needs, public\.app_profiles\) FROM PUBLIC, anon, authenticated;/);
  const rb = read('sql/match_geo_first_20261210.rollback.sql');
  assert.match(rb, /DROP FUNCTION private\.worker_need_geo_area_v1\(public\.needs, public\.app_profiles\);/);
});

test('the task scans read the one time rule from the row columns', () => {
  const s = read('sql/time_rule_scans_20261210.sql');
  for (const f of ['requeue_changed_worker_profiles_v1', 'requeue_open_needs_for_worker_v5', 'expire_lifecycle']) {
    assert.match(s, new RegExp(`CREATE OR REPLACE FUNCTION private\\.${f}\\(`));
  }
  assert.doesNotMatch(s, /need_search_time_admitted_v1\([nx]\.id/);
  assert.equal((s.match(/public\.need_time_open_v1\(n\.schedule_kind,n\.starts_at,n\.ends_at,n\.published_at,n\.task_timezone,/g) || []).length, 4);
  assert.equal((s.match(/public\.need_time_open_v1\(x\.schedule_kind/g) || []).length, 1);
});

test('the lab keeps an equivalence scenario and a real multi-cycle queue drain', () => {
  const e = read('lab/scenarios/geo_first_equivalence.sql');
  assert.match(e, /a\.quick is distinct from b\.quick or a\.full_detail is distinct from b\.full_detail/);
  const d = read('lab/load/queue_drain.sh');
  assert.match(d, /private\.marketplace_tick\(\$BATCH, \$at\)/);
  assert.match(d, /duplicates=/);
});
