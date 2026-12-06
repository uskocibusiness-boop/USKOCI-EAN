'use strict';
// WI-52 / F-173 (owner, 05.12.2026): an expired in-app notification stays in the inbox list but is not counted as unread.
// The preimage is the exact DEV body; tables and helpers are stand-ins. Drift refuses; rollback is exact.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const preFile = read('f173_inbox_dev_preimage_20261205.sql'), pre = preFile.slice(preFile.indexOf('\n') + 1);
const pkg = read('f173_inbox_unread_not_expired_20261205.sql'), rollback = read('rollback_f173_inbox_unread_not_expired_20261205.sql');
const POST = pkg.match(/Expected post md5 ([0-9a-f]{32})/)[1];
const SIG = 'public.rpc_list_inbox(text,integer,timestamp with time zone,uuid)';
const ME = '00000000-0000-4000-8000-000000000001';
const ev = n => `00000000-0000-4000-8000-${String(100 + n).padStart(12, '0')}`;

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth;
    do $$ begin if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
      if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if; end $$;
    create function auth.uid() returns uuid language sql stable as $$ select '${ME}'::uuid $$;
    create function private.category_of_event(t text) returns text language sql as $$ select 'TASKS'::text $$;
    create table public.user_activity_events(id uuid primary key, recipient_user_id uuid, recipient_role text, event_type text,
      created_at timestamptz, read_at timestamptz, entity_type text, entity_id uuid);
    create table public.notification_deliveries(id uuid primary key default gen_random_uuid(), event_id uuid, recipient_user_id uuid,
      channel text, state text, title text, body text, created_at timestamptz default now(), expires_at timestamptz);
    create table public.needs(id uuid primary key, title text, category text, requester_account_id uuid);
    create table public.marketplace_responses(id uuid primary key, need_id uuid, worker_account_id uuid);
    create table public.agreements(id uuid primary key, need_id uuid, requester_account_id uuid, worker_account_id uuid);`);
  // 1 fresh unread, 2 unread past expires_at, 3 unread in state EXPIRED, 4 unread with no expiry, 5 read, 6 suppressed.
  const rows = [[1, 'CREATED', "now()+interval '1 day'", null], [2, 'CREATED', "now()-interval '1 hour'", null], [3, 'EXPIRED', "now()+interval '1 day'", null],
    [4, 'CREATED', 'null', null], [5, 'CREATED', "now()+interval '1 day'", 'now()'], [6, 'SUPPRESSED', "now()+interval '1 day'", null]];
  for (const [n, state, exp, readAt] of rows) await d.exec(`
    insert into public.user_activity_events values ('${ev(n)}','${ME}','WORKER','X',now()-interval '${n} minutes',${readAt ?? 'null'},'OTHER',null);
    insert into public.notification_deliveries(event_id,recipient_user_id,channel,state,title,body,expires_at) values ('${ev(n)}','${ME}','IN_APP','${state}','T${n}','B',${exp});`);
  await d.exec(pre);
  await d.exec(`revoke all on function ${SIG} from public; grant execute on function ${SIG} to authenticated, service_role;`);
  return d;
}
const fnMd5 = async d => md5((await d.query(`select pg_get_functiondef('${SIG}'::regprocedure) x`)).rows[0].x);
const acl = async d => (await d.query(`select proacl::text a from pg_proc where oid='${SIG}'::regprocedure`)).rows[0].a;
const inbox = async d => (await d.query(`select public.rpc_list_inbox(null,30,null,null) r`)).rows[0].r;

test('expired notifications leave the unread count and stay in the list; nothing else changes', async () => {
  assert.equal(md5(pre), '4897d93c094b6f6d3fe244e8cd0824cf');
  const d = await db();
  const aclBefore = await acl(d), before = await inbox(d);
  assert.equal(before.unreadCount, 4, 'the preimage counts the two expired ones');
  await d.exec(pkg);
  assert.equal(await fnMd5(d), POST);
  assert.equal(await acl(d), aclBefore);
  const after = await inbox(d);
  assert.equal(after.unreadCount, 2, 'fresh + no-expiry only');
  assert.deepEqual(after.items.map(i => i.title), before.items.map(i => i.title), 'the list is the same');
  assert.equal(after.items.length, 5);
});

test('drift is refused; rollback is exact and only from the post-image', async () => {
  const d = await db();
  await assert.rejects(d.exec(rollback), /F173_INBOX_ROLLBACK_DRIFT/);
  await d.exec(pre.replace('v_unread bigint;', 'v_unread bigint; -- x'));
  await assert.rejects(d.exec(pkg), /F173_INBOX_PREIMAGE_DRIFT/);
  await d.exec(pre); await d.exec(pkg); await d.exec(rollback);
  assert.equal(await fnMd5(d), '4897d93c094b6f6d3fe244e8cd0824cf');
  assert.equal((await inbox(d)).unreadCount, 4);
});
