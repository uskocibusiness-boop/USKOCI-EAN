'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const root = path.resolve(__dirname, '..');
const preimage = fs.readFileSync(path.join(root, 'supabase/schema/current/private.push_suppression__66c27c9913c2a3f0.sql'), 'utf8');
const candidate = fs.readFileSync(path.join(__dirname, 'sql/push_block_recheck_20261211.candidate.sql'), 'utf8');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const REQUESTER = id(1), WORKER = id(2), NEED = id(3), EVENT = id(4), DELIVERY = id(5);

test('PUSH block recheck preserves claim behavior and suppresses a queued event after a pair block', async () => {
  const db = new PGlite();
  try {
    await db.exec(`
      create schema private;
      create table public.needs(id uuid primary key, requester_account_id uuid);
      create table public.user_activity_events(id uuid primary key, recipient_user_id uuid, recipient_role text,
        event_type text, entity_type text, entity_id uuid, entity_version int, read_at timestamptz);
      create table public.notification_deliveries(id uuid primary key, event_id uuid, recipient_user_id uuid,
        recipient_role text, channel text, state text, expires_at timestamptz);
      create table public.marketplace_responses(need_id uuid, worker_account_id uuid, submitted_against_need_revision int,
        response_kind text, status text, created_at timestamptz, id uuid);
      create table private.account_blocks(blocker uuid, blocked uuid, active boolean);
      -- This fixture models the existing safety_event_blocked boundary. Its real implementation
      -- resolves the peer and takes the shared pair lock against rpc_set_account_block.
      create function private.safety_event_blocked(e public.user_activity_events) returns boolean language sql stable as $$
        select case when e.event_type in ('AGREEMENT_CANCELLED','NEED_CANCELLED','EXECUTION_STATE_CHANGED','COMPLETION_REQUIRED','RECOVERY_OPENED')
          then false else exists(
            select 1 from public.needs n join private.account_blocks b
              on ((b.blocker=n.requester_account_id and b.blocked=e.recipient_user_id)
                or (b.blocker=e.recipient_user_id and b.blocked=n.requester_account_id)) and b.active
            where e.entity_type='NEED' and n.id=e.entity_id) end$$;
      create function private.push_preference_suppression_v1(uuid,text,text,timestamptz) returns text language sql stable as $$select null::text$$;
    `);
    await db.exec(preimage + ';');
    await db.exec(`revoke all on function private.push_suppression(public.notification_deliveries) from public;
      grant execute on function private.push_suppression(public.notification_deliveries) to postgres;`);
    await db.query('insert into public.needs values ($1,$2)', [NEED, REQUESTER]);
    await db.query("insert into public.user_activity_events values ($1,$2,'WORKER','OPPORTUNITY_AVAILABLE','NEED',$3,1,null)", [EVENT,WORKER,NEED]);
    await db.query("insert into public.notification_deliveries values ($1,$2,$3,'WORKER','PUSH','QUEUED',now()+interval '1 hour')", [DELIVERY,EVENT,WORKER]);
    const suppression = async () => (await db.query('select private.push_suppression(d) as reason from public.notification_deliveries d where id=$1',[DELIVERY])).rows[0].reason;
    assert.equal(await suppression(), null);
    await db.query('insert into private.account_blocks values ($1,$2,true)', [REQUESTER,WORKER]);
    assert.equal(await suppression(), null, 'old function misses a block after enqueue');
    await assert.rejects(db.exec(candidate), /PUSH_BLOCK_RECHECK_SOURCE_ONLY/);
    await db.exec(candidate.replace(/^DO \$source_only\$[^\n]*\n/m, ''));
    assert.equal(await suppression(), 'ACCOUNT_BLOCKED');
    await db.query('update private.account_blocks set active=false');
    assert.equal(await suppression(), null, 'unblocked pair still passes');
    await db.query('update public.user_activity_events set read_at=now() where id=$1',[EVENT]);
    assert.equal(await suppression(), 'ALREADY_SEEN');
  } finally {
    await db.close();
  }
});
