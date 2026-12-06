'use strict';
// WI-38 / F-083: rpc_send_group_message_v5 bumps the existing Agreement reread hint for each eligible member Agreement.
// Exact DEV preimage + package in PGlite; tables and helpers reduced to what these bodies use.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const preFile = read('wi38_group_send_dev_preimage_20261204.sql'), pre = preFile.slice(preFile.indexOf('\n') + 1);
const pkg = read('wi38_group_send_invalidation_hint_20261204.sql'), rollback = read('rollback_wi38_group_send_invalidation_hint_20261204.sql');
const SIG = 'public.rpc_send_group_message_v5(uuid,uuid,uuid,text)';
const id = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const REQ = id(1), W1 = id(2), W2 = id(3), W3 = id(4), W4 = id(5), W5 = id(6), G = id(100);
const A1 = id(201), A2 = id(202), A3 = id(203), A4 = id(204), A5 = id(205);

async function db() {
  const d = new PGlite();
  await d.exec(`create role authenticated; create role service_role; create schema private; create schema extensions; create schema auth;
    create function auth.uid() returns uuid language sql as $$ select nullif(current_setting('test.uid', true),'')::uuid $$;
    create function extensions.digest(b bytea, alg text) returns bytea language sql as $$ select sha256(b) $$;
    create table public.agreements(id uuid primary key, requester_account_id uuid not null, worker_account_id uuid not null, status text);
    create table public.agreement_invalidations_v1(agreement_id uuid primary key, revision bigint not null);
    create publication supabase_realtime for table public.agreement_invalidations_v1;
    create table private.group_conversations_v5(id uuid primary key, requester_account_id uuid, sequence bigint not null default 0);
    create table private.group_memberships_v5(group_id uuid, agreement_id uuid, account_id uuid, profile_id uuid, joined_sequence bigint, ended_sequence bigint, joined_at timestamptz, ended_at timestamptz);
    create table private.group_messages_v5(id uuid primary key default gen_random_uuid(), group_id uuid, sequence bigint, sender_account_id uuid,
      client_request_id uuid, body text, body_sha256 text, created_at timestamptz default now());
    create table private.group_message_visibility_v5(message_id uuid, account_id uuid, read_at timestamptz);
    create table private.blocked(a uuid, b uuid); create table private.restricted(a uuid);
    create function private.group_member_v5(g private.group_conversations_v5, u uuid) returns boolean language sql as $$
      select u=g.requester_account_id or exists(select 1 from private.group_memberships_v5 t where t.group_id=g.id and t.account_id=u and t.ended_sequence is null) $$;
    create function private.group_can_send_v5(g private.group_conversations_v5, u uuid) returns boolean language sql as $$ select private.group_member_v5(g,u) $$;
    create function private.closure_assert_open(a uuid, b uuid) returns void language sql as $$ select $$;
    create function private.safety_pair_key(a uuid, b uuid) returns bigint language sql as $$ select 1::bigint $$;
    create function private.closure_account_key(a uuid) returns bigint language sql as $$ select 2::bigint $$;
    create function private.closure_account_restricted(a uuid) returns boolean language sql as $$ select exists(select 1 from private.restricted r where r.a=$1) $$;
    create function private.safety_pair_blocked(a uuid, b uuid) returns boolean language sql as $$ select exists(select 1 from private.blocked x where (x.a,x.b) in (($1,$2),($2,$1))) $$;
    create function private.group_message_receipt_v5(m private.group_messages_v5, replay boolean) returns jsonb language sql as $$ select jsonb_build_object('sequence',m.sequence,'replay',replay) $$;
    insert into private.group_conversations_v5 values ('${G}','${REQ}',0);
    insert into public.agreements values ('${A1}','${REQ}','${W1}','CONFIRMED'),('${A2}','${REQ}','${W2}','SUPERSEDED'),('${A3}','${REQ}','${W3}','COMPLETED'),
      ('${A4}','${REQ}','${W4}','CONFIRMED'),('${A5}','${REQ}','${W5}','CONFIRMED');
    insert into private.group_memberships_v5(group_id,agreement_id,account_id,joined_sequence,ended_sequence) values
      ('${G}','${A1}','${W1}',0,null),('${G}','${A2}','${W2}',0,null),('${G}','${A3}','${W3}',0,null),('${G}','${A4}','${W4}',0,null),('${G}','${A5}','${W5}',0,1);
    insert into public.agreement_invalidations_v1 values ('${A2}',7);`);
  await d.exec(pre);
  await d.exec(`revoke all on function ${SIG} from public; grant execute on function ${SIG} to authenticated, service_role;`);
  return d;
}
const send = async (d, user, key, body = 'Zdravo') => {
  await d.query(`select set_config('test.uid',$1,false)`, [user]);
  return (await d.query(`select public.rpc_send_group_message_v5($1,$2,$3,$4) r`, [user, G, key, body])).rows[0].r;
};
const hints = async d => Object.fromEntries((await d.query('select agreement_id, revision from public.agreement_invalidations_v1 order by 1')).rows
  .map(r => [r.agreement_id, Number(r.revision)]));

test('preimage is exact; package applies with the stated post md5 and refuses a second run; rollback restores', async () => {
  assert.equal(md5(pre), '8c91547c0d0111f8e069383b1944a1fa');
  const d = await db();
  await d.exec(pkg);
  const post = (await d.query(`select pg_get_functiondef('${SIG}'::regprocedure) f`)).rows[0].f;
  assert.equal(md5(post), pkg.match(/Expected post md5 ([0-9a-f]{32})/)[1]);
  await assert.rejects(d.exec(pkg), /WI38_GROUP_SEND_PREIMAGE_DRIFT/);
  await d.exec(rollback);
  assert.equal(md5((await d.query(`select pg_get_functiondef('${SIG}'::regprocedure) f`)).rows[0].f), '8c91547c0d0111f8e069383b1944a1fa');
});

test('a group message hints every eligible member Agreement once; terminal, ended, blocked and restricted are skipped', async () => {
  const before = await db();
  await send(before, REQ, id(900));
  assert.deepEqual(await hints(before), { [A2]: 7 }, 'the preimage writes no hint');

  const d = await db(); await d.exec(pkg);
  await d.exec(`insert into private.blocked values ('${REQ}','${W4}')`);
  await send(d, REQ, id(901));
  assert.deepEqual(await hints(d), { [A1]: 1, [A2]: 8 }, 'CONFIRMED gets a new row, SUPERSEDED is bumped; COMPLETED, ended and blocked are not');
  await send(d, REQ, id(901));
  assert.deepEqual(await hints(d), { [A1]: 1, [A2]: 8 }, 'an idempotent replay adds no hint');
  await send(d, W4, id(902));
  assert.deepEqual(await hints(d), { [A1]: 2, [A2]: 9, [A4]: 1 }, "the sender's own Agreement is hinted even when blocked with the requester");
  await d.exec(`insert into private.restricted values ('${W1}')`);
  await send(d, W2, id(903));
  assert.deepEqual(await hints(d), { [A1]: 2, [A2]: 10, [A4]: 2 }, 'a closure-restricted party gets no hint');
  const visible = (await d.query('select count(*)::int n from private.group_message_visibility_v5')).rows[0].n;
  assert.ok(visible > 0, 'message visibility is still written as before');
});
