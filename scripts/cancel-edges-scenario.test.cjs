'use strict';
// Dopuna 9 t.14: cancelling a Dogovor at the edges of the search (lab scenario through the real functions).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const scenario = fs.readFileSync(path.join(__dirname, 'lab/scenarios/cancel_edges.sql'), 'utf8');

test('the lab scenario checks all three edges of cancelling a Dogovor against the owner decisions', () => {
  for (const k of ['past_open', 'flex_closed', 'live_open']) assert.match(scenario, new RegExp(k));
  assert.match(scenario, /public\.rpc_cancel_agreement\(a2,'Lab: poslednji Dogovor uz zatvorenu potragu',\(select current_version from public\.agreements where id=a2\)\)/);
  assert.match(scenario, /need='flex_closed' AND closed AND NOT queued AND covered=0/);
  assert.match(scenario, /need='live_open' AND NOT closed AND queued/);
});
