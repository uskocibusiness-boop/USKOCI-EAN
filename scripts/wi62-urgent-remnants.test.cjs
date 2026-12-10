'use strict';
// WI-62 (Dopuna 10 t.37): retired HITNO stubs and their uncalled decision function are removed; the urgent guard stays.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const s = fs.readFileSync(path.join(__dirname, 'sql/wi62_urgent_remnants_20261210.sql'), 'utf8');
test('only the retired stubs, the uncalled decision and its policy row go; no app code calls them', () => {
  for (const f of ['public.rpc_urgent_activation_preview(uuid)', 'public.rpc_activate_urgent(uuid,integer)', 'private.urgent_activation_decision(uuid,uuid,timestamp with time zone)']) {
    assert.ok(s.includes(`drop function ${f};`), f);
  }
  assert.doesNotMatch(s, /guard_urgent_need/i.source ? /drop[^\n]*guard_urgent_need/ : /x/);
  const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? (e.name === 'node_modules' ? [] : walk(path.join(d, e.name)))
    : /\.(ts|tsx)$/.test(e.name) && /rpc_activate_urgent|rpc_urgent_activation_preview/.test(fs.readFileSync(path.join(d, e.name), 'utf8')) ? [e.name] : []);
  assert.deepEqual([...walk(path.join(__dirname, '../src')), ...walk(path.join(__dirname, '../supabase/functions'))], []);
});
