'use strict';
// WI-34: one effective push preference. Emission (emit_event), the send recheck (push_suppression candidate) and the
// settings read (rpc_get_notification_preferences default: push OFF without a row) agree for every case. Preimages are
// exact DEV bodies; tables are reduced to the columns these bodies use.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const body = f => { const s = read(f); return s.slice(s.indexOf('\n') + 1); };
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const pkg = read('wi34_push_preference_one_rule_20261204.sql');
const psCand = read('wi34_push_suppression_one_rule_20261204.candidate.sql');
const rollback = read('rollback_wi34_push_preference_one_rule_20261204.sql');
const emitPre = body('wi34_emit_event_dev_preimage_20261204.sql');
const psPre = body('wi34_push_suppression_dev_preimage_20261204.sql');
const EMIT = 'private.emit_event(uuid,text,text,text,uuid,integer,text,text,text,text,jsonb,timestamp with time zone)';
const U = '00000000-0000-4000-8000-000000000001';

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create role anon; create role authenticated; create role service_role;
    create table public.notification_preferences(user_id uuid, role_context text, in_app_enabled boolean not null default true,
      push_enabled boolean not null default false, opportunities_enabled boolean not null default true, responses_enabled boolean not null default true,
      dogovor_enabled boolean not null default true, execution_enabled boolean not null default true, recovery_enabled boolean not null default true,
      account_enabled boolean not null default true, quiet_hours_enabled boolean not null default false, quiet_start time, quiet_end time,
      quiet_timezone text not null default 'Europe/Belgrade', urgent_overrides_quiet_hours boolean not null default false,
      updated_at timestamptz default now(), revision bigint default 0);
    create table public.user_activity_events(id uuid primary key default gen_random_uuid(), recipient_user_id uuid, recipient_role text,
      event_type text, entity_type text, entity_id uuid, entity_version int, urgency text, payload jsonb, dedupe_key text unique);
    create table public.notification_deliveries(id uuid primary key default gen_random_uuid(), event_id uuid, recipient_user_id uuid,
      recipient_role text, channel text, priority text, state text, suppression_reason text, title text, body text, dedupe_key text unique,
      expires_at timestamptz);
    create table public.marketplace_responses(need_id uuid, worker_account_id uuid, submitted_against_need_revision int, response_kind text,
      status text, created_at timestamptz, id uuid);
    create function private.notification_copy_v5(t text) returns text language sql as $$ select t $$;
    create function private.category_of_event(p_event_type text) returns text language sql immutable as $$
      select case when p_event_type='OPPORTUNITY_AVAILABLE' then 'opportunities' when p_event_type like 'RESPONSE\\_%' then 'responses'
        when p_event_type='MESSAGE_RECEIVED' then 'dogovor' else 'account' end $$;
    create function private.in_quiet_hours(p_prefs public.notification_preferences) returns boolean language sql stable as $$
      select case when not p_prefs.quiet_hours_enabled then false when p_prefs.quiet_start is null or p_prefs.quiet_end is null then false
        when p_prefs.quiet_start < p_prefs.quiet_end then (statement_timestamp() at time zone p_prefs.quiet_timezone)::time between p_prefs.quiet_start and p_prefs.quiet_end
        else (statement_timestamp() at time zone p_prefs.quiet_timezone)::time >= p_prefs.quiet_start
          or (statement_timestamp() at time zone p_prefs.quiet_timezone)::time <= p_prefs.quiet_end end $$;`);
  await d.exec(emitPre); await d.exec(psPre);
  await d.exec(`revoke all on function ${EMIT} from public; revoke all on function private.push_suppression(public.notification_deliveries) from public`);
  return d;
}
let n = 0;
async function outcome(d, type = 'MESSAGE_RECEIVED') {
  const key = 'k' + (++n);
  await d.query(`select ${EMIT.replace(/\(.*/, '')}($1,'WORKER',$2,'X',null,1,'t','b',$3,'NORMAL','{}',now()+interval '1 hour')`, [U, type, key]);
  const push = (await d.query(`select state, suppression_reason r from public.notification_deliveries where dedupe_key=$1`, [key + ':push'])).rows[0];
  // The send recheck judges the same delivery as if it were still open.
  const recheck = (await d.query(`select private.push_suppression(row(x.id,x.event_id,x.recipient_user_id,x.recipient_role,x.channel,x.priority,
    'CREATED',null,x.title,x.body,x.dedupe_key,x.expires_at)::public.notification_deliveries) r from public.notification_deliveries x where dedupe_key=$1`, [key + ':push'])).rows[0].r;
  return { emit: push.r, recheck };
}
const nowLocal = async d => (await d.query(`select to_char(now() at time zone 'Europe/Belgrade','HH24:MI') t`)).rows[0].t;
const setRow = (d, cols) => d.exec(`delete from public.notification_preferences; insert into public.notification_preferences(user_id,role_context,${Object.keys(cols)})
  values ('${U}','WORKER',${Object.values(cols).map(v => v === null ? 'null' : typeof v === 'string' ? `'${v}'` : v)})`);

test('preimages are exact DEV bodies; the package and candidate reach their declared post md5s', async () => {
  assert.equal(md5(emitPre), '6816fb465e04b97d5aeaa6649aa96baf');
  assert.equal(md5(psPre), '71cd0cd83db42b2da3c65b919aac8c8f');
  const d = await db(); await d.exec(pkg); await d.exec(psCand);
  const [, e, h] = pkg.match(/Expected post md5 emit_event=([0-9a-f]{32}) helper=([0-9a-f]{32})/);
  assert.equal(md5((await d.query(`select pg_get_functiondef('${EMIT}'::regprocedure) x`)).rows[0].x), e);
  assert.equal(md5((await d.query(`select pg_get_functiondef('private.push_preference_suppression_v1(uuid,text,text,timestamptz)'::regprocedure) x`)).rows[0].x), h);
  assert.equal(md5((await d.query(`select pg_get_functiondef('private.push_suppression(public.notification_deliveries)'::regprocedure) x`)).rows[0].x),
    psCand.match(/Expected post md5 ([0-9a-f]{32})/)[1]);
});

test('before: a missing role row is ON at emission (inherits the other role) while the settings screen shows OFF', async () => {
  const d = await db();
  await d.exec(`insert into public.notification_preferences(user_id,role_context,push_enabled) values ('${U}','REQUESTER',true)`);
  assert.deepEqual(await outcome(d), { emit: null, recheck: null });
});

test('after: emission and the send recheck give the same answer in every case, and match the settings default', async () => {
  const d = await db(); await d.exec(pkg); await d.exec(psCand);
  const t = await nowLocal(d), [hh, mm] = t.split(':').map(Number);
  const at = m => { const x = ((hh * 60 + mm + m) % 1440 + 1440) % 1440; return `${String(Math.floor(x / 60)).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}`; };
  const cases = [
    ['no row for this role (other role ON)', async () => { await d.exec(`delete from public.notification_preferences; insert into public.notification_preferences(user_id,role_context,push_enabled) values ('${U}','REQUESTER',true)`); }, 'PUSH_OFF'],
    ['push off', () => setRow(d, { push_enabled: false }), 'PUSH_OFF'],
    ['push on', () => setRow(d, { push_enabled: true }), null],
    ['category off', () => setRow(d, { push_enabled: true, dogovor_enabled: false }), 'CATEGORY_OFF'],
    ['inside quiet hours', () => setRow(d, { push_enabled: true, quiet_hours_enabled: true, quiet_start: at(-30), quiet_end: at(30) }), 'QUIET_HOURS'],
    ['outside quiet hours', () => setRow(d, { push_enabled: true, quiet_hours_enabled: true, quiet_start: at(60), quiet_end: at(120) }), null],
    ['overnight window containing now', () => setRow(d, { push_enabled: true, quiet_hours_enabled: true, quiet_start: at(-30), quiet_end: at(-60) }), 'QUIET_HOURS'],
    ['equal bounds are no window', () => setRow(d, { push_enabled: true, quiet_hours_enabled: true, quiet_start: at(0), quiet_end: at(0) }), null],
    ['quiet hours disabled', () => setRow(d, { push_enabled: true, quiet_hours_enabled: false, quiet_start: at(-30), quiet_end: at(30) }), null],
  ];
  for (const [name, arrange, expected] of cases) {
    await arrange();
    assert.deepEqual(await outcome(d), { emit: expected, recheck: expected === null ? null : expected }, name);
  }
});

test('IN_APP is unchanged: a missing row still shows the notification in the app', async () => {
  const d = await db(); await d.exec(pkg);
  await d.exec('delete from public.notification_preferences');
  await d.query(`select private.emit_event($1,'WORKER','MESSAGE_RECEIVED','X',null,1,'t','b','inapp','NORMAL','{}',null)`, [U]);
  assert.equal((await d.query(`select state from public.notification_deliveries where dedupe_key='inapp:in_app'`)).rows[0].state, 'CREATED');
  assert.equal((await d.query(`select suppression_reason r from public.notification_deliveries where dedupe_key='inapp:push'`)).rows[0].r, 'PUSH_OFF');
});

test('preflight refuses drift; rollback restores emit_event only while the R10 recheck still uses its own rule', async () => {
  const d = await db();
  await d.exec(emitPre.replace('v_prio text', 'v_prio  text'));
  await assert.rejects(d.exec(pkg), /WI34_EMIT_EVENT_PREIMAGE_DRIFT/);
  const e = await db(); await e.exec(pkg); await e.exec(psCand);
  await assert.rejects(e.exec(rollback), /WI34_ROLLBACK_DRIFT/);
  const f = await db(); await f.exec(pkg); await f.exec(rollback);
  assert.equal(md5((await f.query(`select pg_get_functiondef('${EMIT}'::regprocedure) x`)).rows[0].x), '6816fb465e04b97d5aeaa6649aa96baf');
  assert.equal((await f.query(`select to_regprocedure('private.push_preference_suppression_v1(uuid,text,text,timestamptz)') x`)).rows[0].x, null);
});
