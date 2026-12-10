'use strict';
// R10 re-seal package 2026-12-05: WI-34 send recheck, WI-37/FA-027 photo context NULL actor and WI-33/F-360 safety
// delivery reason, applied together while every R10 gate stays closed. Preimages = exact DEV bodies; gates and
// dependencies are stand-ins. No pin, binding or readiness literal is written.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = f => fs.readFileSync(path.join(__dirname, 'sql', f), 'utf8');
const body = f => { const s = read(f); return s.slice(s.indexOf('\n') + 1); };
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const pkg = read('r10_reseal_package_20261205.sql');
const rollback = read('rollback_r10_reseal_package_20261205.sql');
const PARTS = [
  { key: 'suppression', sig: 'private.push_suppression(notification_deliveries)', pre: 'wi34_push_suppression_dev_preimage_20261204.sql',
    preMd5: '71cd0cd83db42b2da3c65b919aac8c8f', cand: 'wi34_push_suppression_one_rule_20261204.candidate.sql' },
  { key: 'photo', sig: 'private.agreement_photo_context_v5(uuid,uuid,integer,boolean)', pre: 'wi37_photo_context_dev_preimage_20261204.sql',
    preMd5: 'ba30d6019f4b233e032496cf2ff4a57c', cand: 'wi37_photo_context_null_actor_20261204.candidate.sql' },
  { key: 'safety', sig: 'private.safety_guard_delivery()', pre: 'f360_safety_delivery_dev_preimage_20261205.sql',
    preMd5: 'e4de630880bc9b21e13e3ee8209d15fb', cand: 'f360_safety_delivery_keeps_closing_reason_20261205.candidate.sql' },
];
const POST = Object.fromEntries([...pkg.match(/Expected post md5 (.*)/)[1].matchAll(/(\w+)=([0-9a-f]{32})/g)].map(m => [m[1], m[2]]));
// The live DEV closure guard (md5 a4fac1d46924c4b7b620357e943c5736), unchanged by the package: it fires first by name.
const CLOSURE_GUARD = `CREATE OR REPLACE FUNCTION private.closure_guard_delivery()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare e public.user_activity_events;
begin
 if auth.role()='service_role' then
  if TG_OP in ('UPDATE','DELETE') and private.closure_redaction_allowed_v5(TG_RELID,TG_OP,to_jsonb(OLD),case when TG_OP='UPDATE' then to_jsonb(NEW) else null end) then
   if TG_OP='DELETE' then return OLD;end if;return NEW;
  end if;
 end if;

 select * into e from public.user_activity_events where id=new.event_id;
 if found and private.closure_event_restricted(e) then new.state:='SUPPRESSED';new.suppression_reason:='ACCOUNT_CLOSING';end if;
 return new;
end;
$function$
`;

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth;
    create table private.gate(binding text, ready boolean); insert into private.gate values (null, false);
    create function private.data_export_policy_binding() returns text language sql stable as $$ select binding from private.gate $$;
    create function private.closure_binding_v5() returns text language sql stable as $$ select null::text $$;
    create function private.closure_erasure_binding_v5() returns text language sql stable as $$ select null::text $$;
    create function private.retention_execution_binding() returns text language sql stable as $$ select null::text $$;
    create function private.retention_ai_source_ready() returns boolean language sql stable as $$ select ready from private.gate $$;
    create function auth.role() returns text language sql stable as $$ select 'authenticated'::text $$;
    create function private.closure_redaction_allowed_v5(o oid, op text, a jsonb, b jsonb) returns boolean language sql as $$ select false $$;
    create function private.push_preference_suppression_v1(u uuid, r text, t text, at timestamptz) returns text language sql as $$ select null::text $$;
    create table public.notification_preferences(user_id uuid, role_context text);
    create table public.user_activity_events(id uuid primary key, recipient_user_id uuid, recipient_role text, event_type text,
      closing boolean default false, blocked boolean default false);
    create table public.notification_deliveries(id uuid primary key default gen_random_uuid(), event_id uuid, recipient_user_id uuid,
      recipient_role text, channel text default 'PUSH', priority text, state text default 'CREATED', suppression_reason text,
      expires_at timestamptz default now() + interval '1 day');
    create function private.closure_event_restricted(e public.user_activity_events) returns boolean language sql as $$ select e.closing $$;
    create function private.safety_event_blocked(e public.user_activity_events) returns boolean language sql as $$ select e.blocked $$;
    create table public.agreements(id uuid primary key, requester_account_id uuid not null, worker_account_id uuid not null, status text, current_version int);`);
  for (const p of PARTS) await d.exec(body(p.pre));
  await d.exec(CLOSURE_GUARD);
  for (const p of PARTS) await d.exec(`revoke all on function ${p.sig} from public`);
  await d.exec(`create trigger pre_v3_closure_delivery before insert on public.notification_deliveries for each row execute function private.closure_guard_delivery();
    create trigger pre_v3_safety_delivery before insert on public.notification_deliveries for each row execute function private.safety_guard_delivery();`);
  return d;
}
const md5Of = async (d, s) => md5((await d.query(`select pg_get_functiondef('${s}'::regprocedure) x`)).rows[0].x);
let n = 0;
async function reason(d, { closing, blocked, state = 'CREATED', given = null }) {
  const id = `00000000-0000-4000-8000-${String(++n).padStart(12, '0')}`;
  await d.query('insert into public.user_activity_events(id, closing, blocked) values ($1,$2,$3)', [id, closing, blocked]);
  const r = await d.query(`insert into public.notification_deliveries(event_id, state, suppression_reason) values ($1,$2,$3)
    returning state, suppression_reason`, [id, state, given]);
  return `${r.rows[0].state}/${r.rows[0].suppression_reason}`;
}

test('preimages are byte-exact DEV bodies and the package reaches exactly its declared post md5s with unchanged ACLs', async () => {
  for (const p of PARTS) assert.equal(md5(body(p.pre)), p.preMd5, p.pre);
  assert.equal(md5(CLOSURE_GUARD), 'a4fac1d46924c4b7b620357e943c5736');
  const d = await db();
  await d.exec(pkg);
  for (const p of PARTS) {
    assert.equal(await md5Of(d, p.sig), POST[p.key], p.key);
    assert.equal(read(p.cand).match(/Expected post md5 ([0-9a-f]{32})/)[1], POST[p.key], p.cand);
    assert.equal((await d.query(`select proacl::text a from pg_proc where oid='${p.sig}'::regprocedure`)).rows[0].a, '{postgres=X/postgres}');
  }
});

test('the package contains each reviewed candidate body verbatim and writes no pin, binding, readiness, trigger or grant', () => {
  for (const p of PARTS) {
    const c = read(p.cand); assert.ok(pkg.includes(c.slice(c.indexOf('-- Expected post md5')).replace(/\n+$/, '')), p.cand);
  }
  assert.doesNotMatch(pkg, /create\s+or\s+replace\s+function\s+private\.(data_export_policy_binding|closure_binding_v5|closure_erasure_binding_v5|retention_execution_binding|retention_ai_source_ready|closure_source_digest_v5|closure_erasure_program_digest_v5|closure_schema_digest_v5_139|data_export_projection_sha_v5)\b/i);
  assert.doesNotMatch(pkg, /\b(create|drop|alter)\s+(trigger|table)\b|\bgrant\b|\brevoke\b/i);
});

test('F-360: a closing account keeps ACCOUNT_CLOSING after the package; every other outcome is unchanged', async () => {
  const before = await db(), after = await db(); await after.exec(pkg);
  assert.equal(await reason(before, { closing: true, blocked: true }), 'SUPPRESSED/ACCOUNT_BLOCKED', 'the preimage overwrote the closing reason');
  assert.equal(await reason(after, { closing: true, blocked: true }), 'SUPPRESSED/ACCOUNT_CLOSING');
  for (const d of [before, after]) {
    assert.equal(await reason(d, { closing: true, blocked: false }), 'SUPPRESSED/ACCOUNT_CLOSING');
    assert.equal(await reason(d, { closing: false, blocked: true }), 'SUPPRESSED/ACCOUNT_BLOCKED');
    assert.equal(await reason(d, { closing: false, blocked: true, state: 'SUPPRESSED', given: 'PUSH_OFF' }), 'SUPPRESSED/ACCOUNT_BLOCKED');
    assert.equal(await reason(d, { closing: false, blocked: false }), 'CREATED/null');
  }
});

test('the package refuses while any R10 gate is open, on a missing helper and on a drifted preimage, changing nothing', async () => {
  const d = await db();
  await d.exec(`update private.gate set binding='x'`);
  await assert.rejects(d.exec(pkg), /R10_RESEAL_EXPECTED_CLOSED_GATES/);
  await d.exec(`update private.gate set binding=null, ready=true`);
  await assert.rejects(d.exec(pkg), /R10_RESEAL_EXPECTED_CLOSED_GATES/);
  await d.exec(`update private.gate set ready=false`);
  await d.exec(body(PARTS[2].pre).replace('declare e public.user_activity_events;', 'declare e public.user_activity_events; -- x'));
  await assert.rejects(d.exec(pkg), /R10_RESEAL_PREIMAGE_DRIFT/);
  await d.exec(body(PARTS[2].pre));
  await d.exec(`drop function private.push_preference_suppression_v1(uuid,text,text,timestamptz)`);
  await assert.rejects(d.exec(pkg), /R10_RESEAL_MISSING_DEPENDENCY/);
  for (const p of PARTS) assert.equal(await md5Of(d, p.sig), p.preMd5, p.key);
});

test('rollback restores all three preimages and refuses unless the live bodies are the package post-images', async () => {
  const d = await db();
  await assert.rejects(d.exec(rollback), /R10_RESEAL_ROLLBACK_DRIFT/);
  await d.exec(pkg);
  await d.exec(rollback);
  for (const p of PARTS) assert.equal(await md5Of(d, p.sig), p.preMd5, p.key);
});
