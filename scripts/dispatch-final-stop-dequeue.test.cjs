'use strict';
// Dopuna 9 t.10/14: a dispatch wave stopped for a final reason leaves the queue; retryable reasons keep their back-off.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const sql = fs.readFileSync(path.join(__dirname, 'sql/dispatch_final_stop_dequeue_20261210.sql'), 'utf8');
const scenario = fs.readFileSync(path.join(__dirname, 'lab/scenarios/cancel_edges.sql'), 'utf8');

test('only final stops dequeue; SLOTS_FILLED, no candidates and the ceiling keep retrying', () => {
  assert.match(sql, /elsif reason in \('NEED_NOT_OPEN','REMAINING_SEARCH_CLOSED','SEARCH_WINDOW_CLOSED'\) then[\s\S]{0,400}delete from private\.dispatch_schedule where need_id = r\.need_id;/);
  assert.doesNotMatch(sql, /reason in \([^)]*SLOTS_FILLED/);
  assert.match(sql, /next_run_at = p_at \+ make_interval\(\s*mins => least\(360/);
  assert.match(sql, /DQ_PREIMAGE_CHANGED/); assert.match(sql, /DQ_POSTIMAGE_CHANGED/);
});

test('the lab scenario checks all three edges of cancelling a Dogovor against the owner decisions', () => {
  for (const k of ['past_open', 'flex_closed', 'live_open']) assert.match(scenario, new RegExp(k));
  assert.match(scenario, /public\.rpc_cancel_agreement\(a2, 'Lab: poslednji Dogovor uz zatvorenu potragu'\)/);
  assert.match(scenario, /need='flex_closed' AND closed AND NOT queued AND covered=0/);
  assert.match(scenario, /need='live_open' AND NOT closed AND queued/);
});
