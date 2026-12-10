'use strict';
// Dopuna 9 t.15/t.16: concurrent selection with every business trigger on (lab scenarios through the real functions).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const lab = (f) => fs.readFileSync(path.join(__dirname, 'lab', f), 'utf8');

test('the last-place race keeps the exact-place trigger on and checks both outcomes and the grant', () => {
  const s = lab('scenarios/last_slot_race.sh');
  assert.doesNotMatch(s, /disable trigger/i);
  assert.match(s, /channel='EXACT_LOCATION' and g\.status='GRANTED'/);
  assert.match(s, /"\$check" = "1\/1\/1\/1" \] && \[ \$won = 1 \] && \[ \$named = 1 \]/);
});

test('the selection races cover a retried request, a withdrawal and closing the search, all triggers on', () => {
  const s = lab('scenarios/selection_races.sh');
  assert.doesNotMatch(s, /disable trigger|session_replication_role/i);
  for (const k of ['RETRY', 'WITHDRAW', 'CLOSE']) assert.match(s, new RegExp(`"${k} `));
  assert.match(s, /rpc_withdraw_response\(/);
  assert.match(s, /rpc_close_remaining_search\(/);
  assert.match(s, /"SELECTED\/1"\)[^\n]*\n?[^\n]*"WITHDRAWN\/0"/);
  assert.match(s, /"2\/false"\)[^\n]*"1\/true"/);
});

test('the synthetic tasks carry the real public geography and a confirmed exact place', () => {
  const s = lab('load/seed.sql');
  assert.match(s, /'mode','STATIONARY','start',jsonb_build_object\('city',city\)/);
  assert.doesNotMatch(s, /'points',jsonb_build_array\(jsonb_build_object\('lat'/);
  assert.match(s, /insert into public\.need_sensitive\(need_id, exact_address, exact_lat, exact_lng, resolved_location\)/);
  assert.match(s, /private\.normalize_resolved_location\(/);
});
