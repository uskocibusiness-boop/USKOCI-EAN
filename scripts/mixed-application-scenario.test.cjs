'use strict';
// Dopuna 10 t.28: the mixed application flow is qualified in the lab through the real server functions.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const s = fs.readFileSync(path.join(__dirname, 'lab/scenarios/mixed_application.sql'), 'utf8');
test('the mixed scenario runs the real capacity, submit and select functions with every trigger on', () => {
  assert.match(s, /SET LOCAL session_replication_role = origin;/);
  assert.match(s, /public\.rpc_get_application_provider_capacity_v1\(need, 1, wonp\)/);
  assert.match(s, /public\.rpc_submit_response_with_scope_v2\(need,1,wonp,1,1500,[^\n]*'ON_SITE'\)/);
  assert.match(s, /public\.rpc_submit_response_with_scope_v2\(need,1,wrep,1,1500,[^\n]*'REMOTE'\)/);
  assert.match(s, /'mixed_task_application_without_mode_refused', e = 'APPLICATION_EXECUTION_SCOPE_REQUIRED'/);
  assert.match(s, /= 'PHYSICAL,REMOTE', null\);/);
  assert.match(s, /'exact_address_only_on_site'/);
  assert.match(s, /\nROLLBACK;\n$/);
});
