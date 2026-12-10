'use strict';
// Dopuna 10 t.14 / WI-62: the shared matcher decides by the V2 tree only; the V1 lexical machinery is gone.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const s = fs.readFileSync(path.join(__dirname, 'sql/match_v2_only_20261210.sql'), 'utf8');

test('no V1 branch, word stem, free-text skill or exclusion is left in the matcher', () => {
  const body = s.slice(s.indexOf('CREATE OR REPLACE FUNCTION private.worker_need_fit_v1('), s.indexOf('drop function'))
    .split('\n').filter(line => !line.trim().startsWith('--')).join('\n');
  for (const gone of ['v_v2', 'work_kinds_v5', 'lower_arr', 'taxonomy_scope_eligible_v1', 'required_skill', 'p.exclusions', 'p.skills']) {
    assert.ok(!body.includes(gone), gone);
  }
  assert.match(body, /v_on_tier:=private\.taxonomy_scope_fit_v2\(n\.id,p\.account_id,'ON_SITE'\);/);
  assert.match(body, /area:=v_remote_tier IN \('EXACT','INHERITED_STANDARD'\);/);
  for (const f of ['taxonomy_scope_eligible_v1(uuid,uuid)', 'work_kinds_v5(text[])', 'lower_arr(text[])']) {
    assert.ok(s.includes(`drop function private.${f};`), f);
  }
  assert.match(s, /delete from private\.marketplace_config where key like 'work_kind%';/);
  assert.match(s, /V1M_PREIMAGE_CHANGED/);
});

test('the lab equivalence compares both matcher modes and the match detail', () => {
  const e = fs.readFileSync(path.join(__dirname, 'lab/scenarios/v2_only_equivalence.sql'), 'utf8');
  assert.match(e, /a\.md is distinct from b\.md/);
  assert.match(e, /\\i scripts\/sql\/match_v2_only_20261210\.rollback\.sql/);
});
