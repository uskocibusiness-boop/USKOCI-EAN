'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { sqlFixture } = require('./r09-push-fixture.cjs');

const preimage = fs.readFileSync(path.join(__dirname, '../supabase/schema/current/public.rpc_claim_push_transport__a54a14ed8f428773.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/push_inspection_window_20261211.candidate.sql'), 'utf8');

async function scenario(withCandidate) {
  const fixture = await sqlFixture();
  try {
    await fixture.db.exec(fixture.candidate);
    await fixture.db.exec(preimage + ';');
    const noDevice = await fixture.recipient();
    const active = await fixture.recipient();
    await fixture.db.query('update public.notification_push_devices set active=false where user_id=$1', [noDevice.user]);
    for (let i = 0; i < 64; i++) await fixture.delivery(noDevice, { age: 100 });
    const eligible = await fixture.delivery(active);
    if (withCandidate) {
      await assert.rejects(fixture.db.exec(candidate), /PUSH_WINDOW_SOURCE_ONLY/);
      await fixture.db.exec(candidate.replace(/^DO \$source_only\$[^\n]*\n/m, ''));
    }
    const first = await fixture.claim('SEND');
    const suppressed = await fixture.value("select count(*)::integer as value from public.notification_deliveries where suppression_reason='NO_ACTIVE_DEVICE'");
    const pending = await fixture.value('select count(*)::integer as value from public.notification_deliveries where id=$1 and push_started_at is null', [eligible.id]);
    const second = await fixture.claim('SEND');
    return { first, suppressed, pending, second };
  } finally {
    await fixture.db.close();
  }
}

test('a full FIFO inspection window is WAIT rather than false NONE, and the next call claims the 65th delivery', async () => {
  const before = await scenario(false);
  assert.deepEqual(before.first, { kind: 'NONE' }, 'old reader reports an empty queue after 64 no-device deliveries');
  assert.equal(before.suppressed, 64);
  assert.equal(before.pending, 1);
  assert.equal(before.second.kind, 'SEND');

  const after = await scenario(true);
  assert.deepEqual(after.first, { kind: 'WAIT', retryAfterMs: 100 });
  assert.equal(after.suppressed, 64);
  assert.equal(after.pending, 1);
  assert.equal(after.second.kind, 'SEND');
});
