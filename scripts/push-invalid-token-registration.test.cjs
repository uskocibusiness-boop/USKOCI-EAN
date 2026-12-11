'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { edgeHarness, sqlFixture } = require('./r09-push-fixture.cjs');

const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const signature = "public.rpc_complete_push_transport(uuid,uuid,text,text)";
const definition = sql => sql.match(/CREATE OR REPLACE FUNCTION public\.rpc_complete_push_transport\([\s\S]*?end \$function\$;/)?.[0];

test('Expo invalid token is isolated to one device on send and receipt', async () => {
  for (const receipt of [false, true]) {
    let sendResponses = 0;
    const h = edgeHarness({ provider: async (call, { isSend, json }) => {
      if (isSend) {
        const invalid = sendResponses++ === 0;
        return json({ data: [{ status: invalid ? 'error' : 'ok',
          ...(invalid ? { details: { error: 'InvalidPushToken' } } : { id: 'ticket_ok' }) }] });
      }
      let receiptIndex = 0;
      const entries = Object.fromEntries(call.args.ids.map(id => {
        const invalid = receiptIndex++ === 0;
        return [id, { status: invalid ? 'error' : 'ok', ...(invalid ? { details: { error: 'InvalidPushToken' } } : {}) }];
      }));
      return json({ data: entries });
    } });
    h.add(receipt ? 'RECEIPT' : 'SEND');
    h.add(receipt ? 'RECEIPT' : 'SEND');
    // The first response is rejected, while the second device remains eligible.
    const result = await (await h.invoke()).json();
    assert.equal(result.processed[receipt ? 'receipt' : 'send'], 2);
    assert.equal(h.completed.filter(x => x.p_result === 'INVALID_PUSH_TOKEN').length, 1);
    assert.equal(h.completed.filter(x => x.p_result === (receipt ? 'PROVIDER_ACCEPTED' : 'TICKET')).length, 1);
    assert.equal(result.systemicSendStop, false);
    assert.equal(h.logs.length, 0);
  }
});

test('SQL retires only the unchanged registration and keeps the provider reason', async () => {
  const f = await sqlFixture();
  try {
    await f.db.exec(f.candidate);
    await f.db.exec(read('../supabase/schema/current/public.rpc_complete_push_transport__4eec7caac66ae35a.sql'));
    const hash = () => f.value(`select md5(pg_get_functiondef('${signature}'::regprocedure)) as value`);
    assert.equal(await hash(), '21937f77924133fad67ead5923403823');
    const source = read('sql/push_invalid_token_registration_20261211.candidate.sql');
    await assert.rejects(f.db.exec(source), /PUSH_INVALID_TOKEN_SOURCE_ONLY/);
    assert.equal(await hash(), '21937f77924133fad67ead5923403823');
    await f.db.exec(definition(source));
    assert.equal(await hash(), 'd7633d67424ef7b4e6305d751e0413af');

    const current = await f.recipient();
    await f.delivery(current);
    const sent = await f.claim('SEND'); await f.begin(sent);
    assert.equal((await f.complete(sent, 'INVALID_PUSH_TOKEN')).state, 'FINAL');
    assert.equal(await f.value('select active as value from notification_push_devices where id=$1', [current.device]), false);
    assert.equal(await f.value('select error_code as value from notification_push_attempts where id=$1', [sent.attemptId]), 'INVALID_PUSH_TOKEN');
    await f.delivery(current);
    assert.deepEqual(await f.claim('SEND'), { kind: 'NONE' });

    const rotated = await f.recipient(); await f.delivery(rotated);
    const inFlight = await f.claim('SEND'); await f.begin(inFlight);
    await f.db.query('update notification_push_devices set revision=revision+1,bound_revision=bound_revision+1 where id=$1', [rotated.device]);
    await f.complete(inFlight, 'INVALID_PUSH_TOKEN');
    assert.equal(await f.value('select active as value from notification_push_devices where id=$1', [rotated.device]), true);

    const receiptActor = await f.recipient(); await f.delivery(receiptActor);
    const ticket = await f.claim('SEND'); await f.begin(ticket); await f.complete(ticket, 'TICKET', 'ticket_invalid');
    await f.db.query("update notification_push_attempts set next_attempt_at=clock_timestamp()-interval '1 second' where id=$1", [ticket.attemptId]);
    const receipt = await f.claim('RECEIPT');
    assert.equal(receipt.attemptId, ticket.attemptId);
    assert.equal((await f.complete(receipt, 'INVALID_PUSH_TOKEN')).state, 'FINAL');
    assert.equal(await f.value('select active as value from notification_push_devices where id=$1', [receiptActor.device]), false);

    const rollback = read('sql/push_invalid_token_registration_20261211.rollback.sql');
    await f.db.exec(definition(rollback));
    assert.equal(await hash(), '21937f77924133fad67ead5923403823');
  } finally { await f.db.close(); }
});
