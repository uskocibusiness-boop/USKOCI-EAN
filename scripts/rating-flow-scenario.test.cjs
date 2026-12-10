'use strict';
// Dopuna 9 t.19: completion and blind ratings through the real functions (lab scenario).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const s = fs.readFileSync(path.join(__dirname, 'lab/scenarios/rating_flow.sql'), 'utf8');

test('the rating scenario runs the real completion and review path and checks every refusal by name', () => {
  assert.match(s, /public\.rpc_mark_work_done\(agr, ver\)/);
  assert.match(s, /public\.rpc_confirm_completion\(agr, ver\)/);
  for (const k of ['REVIEW_NOT_COMPLETED', 'REVIEW_ALREADY_SUBMITTED', 'REVIEW_NOT_ALLOWED']) assert.match(s, new RegExp(`e = '${k}'`));
  assert.match(s, /'first_review_hidden_until_counterpart', rep_mid->'reviewCount' = rep_before->'reviewCount'/);
  assert.match(s, /'both_reviews_published', \(rep_after->>'reviewCount'\)::int = \(rep_before->>'reviewCount'\)::int \+ 1/);
  assert.match(s, /\nROLLBACK;\n$/);
});
