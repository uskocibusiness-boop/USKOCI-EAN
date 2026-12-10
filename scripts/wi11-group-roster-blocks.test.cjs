'use strict';
// WI-11 / F-307: the group roster leaves out a person blocked in either direction. The preimage is the byte-exact DEV
// body (md5 checked); private.safety_pair_blocked is the DEV body; other helpers are bounded stubs.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8').replace(/\r\n/g, '\n');
const preFile = read('scripts/sql/wi11_dev_preimage_20261204.sql');
const preimage = preFile.slice(preFile.indexOf('\n') + 1);
const candidate = read('scripts/sql/wi11_group_roster_blocks_20261204.candidate.sql');
const rollback = read('scripts/sql/rollback_wi11_group_roster_blocks_20261204.sql');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const PRE = '63d83fc150b35536b3a5f343249b8c8c';
const uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const R = uid(1), W1 = uid(2), W2 = uid(3), NEED = uid(10), G = uid(20), A1 = uid(30), A2 = uid(31);

async function db() {
  const d = new PGlite();
  await d.exec(`
    create schema private; create schema auth;
    do $$ begin
      if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
      if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
    end $$;
    create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
    create table public.agreements (id uuid primary key, need_id uuid, requester_account_id uuid, worker_account_id uuid, status text default 'CONFIRMED');
    create table public.agreement_execution (agreement_id uuid, state text, problem_opened_at timestamptz);
    create table public.needs (id uuid primary key, title text, status text, requester_profile_id uuid);
    create table public.app_profiles (id uuid primary key, display_name text);
    create table private.group_conversations_v5 (id uuid primary key, need_id uuid, requester_account_id uuid);
    create table private.group_memberships_v5 (group_id uuid, account_id uuid, profile_id uuid, ended_sequence bigint);
    create table private.group_messages_v5 (id uuid, group_id uuid);
    create table private.group_message_visibility_v5 (message_id uuid, account_id uuid, read_at timestamptz);
    create table private.account_blocks (blocker_account_id uuid, blocked_account_id uuid, active boolean);
    create function private.closure_account_restricted(a uuid) returns boolean language sql as $$ select false $$;
    create function private.group_member_v5(g private.group_conversations_v5, u uuid) returns boolean language sql as
      $$ select g.requester_account_id=u or exists(select 1 from private.group_memberships_v5 m where m.group_id=g.id and m.account_id=u) $$;
    create function private.group_can_send_v5(g private.group_conversations_v5, u uuid) returns boolean language sql as $$ select true $$;
    CREATE OR REPLACE FUNCTION private.safety_pair_blocked(a uuid, b uuid)
     RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
    AS $function$ select exists(select 1 from private.account_blocks x where x.active
     and ((x.blocker_account_id=a and x.blocked_account_id=b) or (x.blocker_account_id=b and x.blocked_account_id=a))); $function$;`);
  await d.exec(preimage + ';');
  await d.query("insert into public.needs values ($1,'Selidba','SELECTION',$2)", [NEED, R]);
  await d.query("insert into public.app_profiles values ($1,'Ana'),($2,'Boban'),($3,'Ceca')", [R, W1, W2]);
  await d.query('insert into private.group_conversations_v5 values ($1,$2,$3)', [G, NEED, R]);
  await d.query('insert into private.group_memberships_v5 values ($1,$2,$2,null),($1,$3,$3,null)', [G, W1, W2]);
  await d.query('insert into public.agreements values ($1,$3,$4,$5),($2,$3,$4,$6)', [A1, A2, NEED, R, W1, W2]);
  return d;
}
async function roster(d, who, agreement) {
  await d.exec(`select set_config('test.uid','${who}',false)`);
  const r = await d.query('select public.rpc_read_group_context_v5($1,$2,null) v', [who, agreement]);
  return r.rows[0].v.group.members.map(m => m.accountId).sort();
}
const block = (d, a, b, active = true) => d.query('insert into private.account_blocks values ($1,$2,$3)', [a, b, active]);
const fnMd5 = async d => md5((await d.query(
  "select pg_get_functiondef('public.rpc_read_group_context_v5(uuid,uuid,uuid)'::regprocedure) d")).rows[0].d);

test('preimage is the byte-exact DEV body', () => { assert.equal(md5(preimage), PRE); });

test('defect reproduced on preimage: a person I blocked is still listed', async () => {
  const d = await db(); await block(d, W1, W2);
  assert.deepEqual(await roster(d, W1, A1), [R, W1, W2].sort());
});

test('candidate hides a block in either direction; self always listed; inactive block does not hide', async () => {
  const d = await db(); await d.exec(candidate);
  assert.deepEqual(await roster(d, W1, A1), [R, W1, W2].sort(), 'no block: unchanged');
  await block(d, W1, W2);
  assert.deepEqual(await roster(d, W1, A1), [R, W1].sort(), 'blocker does not see the blocked');
  assert.deepEqual(await roster(d, W2, A2), [R, W2].sort(), 'blocked does not see the blocker');
  assert.deepEqual(await roster(d, R, A1), [R, W1, W2].sort(), 'an unrelated member sees both');
  await d.exec('update private.account_blocks set active=false');
  assert.deepEqual(await roster(d, W1, A1), [R, W1, W2].sort(), 'lifted block: listed again');
});

test('response shape, ACL and preflight/rollback', async () => {
  const d = await db(); await d.exec(candidate);
  await d.exec(`select set_config('test.uid','${R}',false)`);
  const v = (await d.query('select public.rpc_read_group_context_v5($1,$2,null) v', [R, A1])).rows[0].v;
  assert.deepEqual(Object.keys(v.group).sort(), ['canSend','groupId','management','managementNextId','members','role','terminal','title','unreadCount']);
  const acl = (await d.query("select proacl::text a from pg_proc where oid='public.rpc_read_group_context_v5(uuid,uuid,uuid)'::regprocedure")).rows[0].a;
  assert.match(acl, /authenticated=X/); assert.doesNotMatch(acl, /anon=X|(^|[{,])=X/);
  await d.exec(rollback); assert.equal(await fnMd5(d), PRE);
  const drift = await db(); await drift.exec(preimage.replace('declare u uuid', 'declare /*x*/ u uuid') + ';');
  await assert.rejects(drift.exec(candidate), /WI11_PREIMAGE_DRIFT/);
});
