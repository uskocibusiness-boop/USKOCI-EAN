'use strict';
// WI-62 / Dopuna 9 t.22: a dead RPC (it deleted from a table that no longer exists) is removed; R01 keeps its anon refusal
// on the live function the app uses to leave a conversation.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = (f) => fs.readFileSync(path.join(__dirname, f), 'utf8');

test('the drop is guarded by the exact old body and the absence of the table it used', () => {
  const s = read('sql/wi62_dead_intake_delete_20261210.sql');
  assert.match(s, /'7dbde5135f188385a767b379ee51d1ba'/);
  assert.match(s, /to_regclass\('public\.need_facts_v2'\) is not null/);
  assert.match(s, /drop function public\.rpc_delete_abandoned_intake_conversation\(uuid\);/);
  const rb = read('sql/wi62_dead_intake_delete_20261210.rollback.sql');
  assert.match(rb, /grant execute on function public\.rpc_delete_abandoned_intake_conversation\(uuid\) to authenticated, service_role;/);
});

test('no app or Edge code calls the removed function, and R01 refuses anon on the live one', () => {
  const r01 = read('r01-ordinary-auth-boundary.cjs');
  assert.match(r01, /rpc\('anon-private-delete-negative', null, 'rpc_ai_abandon_need_conversation_v2', \{ p_conversation_id: a\.conversationId \}\)/);
  assert.match(r01, /check\('anon-conversation-delete-denied', r, denied\)/);
  const grep = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((d) => {
    const p = path.join(dir, d.name);
    if (d.isDirectory()) return d.name === 'node_modules' ? [] : grep(p);
    return /\.(ts|tsx)$/.test(d.name) && fs.readFileSync(p, 'utf8').includes('rpc_delete_abandoned_intake_conversation') ? [p] : [];
  });
  assert.deepEqual([...grep(path.join(__dirname, '..', 'src')), ...grep(path.join(__dirname, '..', 'supabase', 'functions'))], []);
});
