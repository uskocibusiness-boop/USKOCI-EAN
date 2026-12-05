'use strict';
// R10 re-seal package 2026-12-04: guard_need_write price_basis + WI-31 + WI-32 applied together while every R10 gate stays
// closed. Preimages = exact DEV bodies; gates and dependencies are stand-ins. No pin, binding or readiness literal is written.
const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');

const read = rel => fs.readFileSync(path.join(__dirname, '..', rel), 'utf8');
const body = f => { const s = read(f); return s.slice(s.indexOf('\n') + 1); };
const md5 = t => crypto.createHash('md5').update(t, 'utf8').digest('hex');
const pkg = read('scripts/sql/r10_reseal_package_20261204.sql');
const rollback = read('scripts/sql/rollback_r10_reseal_package_20261204.sql');
const guardPre = body('scripts/sql/r10_guard_need_write_dev_preimage_20261204.sql');
const guardCand = read('scripts/sql/r10_guard_need_write_price_basis_20261204.candidate.sql');
const PRE = [guardPre, ...['wi31_worker_context_dev_preimage_20261204.sql', 'wi32_taxonomy_claim_dev_preimage_20261204.sql',
  'wi32_taxonomy_bind_dev_preimage_20261204.sql'].map(f => body('scripts/sql/' + f))];
const SIG = { guard: 'private.guard_need_write()', worker_context: 'public.rpc_read_worker_ai_context_service(uuid,uuid)',
  claim: 'public.rpc_taxonomy_claim_reviewed_batches_service(integer)', bind: 'public.rpc_taxonomy_bind_ready_reviews_service(integer)' };
const POST = Object.fromEntries([...pkg.match(/Expected post md5 (.*)/)[1].matchAll(/(\w+)=([0-9a-f]{32})/g)].map(m => [m[1], m[2]]));
const A = '00000000-0000-4000-8000-000000000001', P = '00000000-0000-4000-8000-000000000002', N = '00000000-0000-4000-8000-000000000003';

async function db() {
  const d = new PGlite();
  await d.exec(`create schema private; create schema auth; create role service_role;
    create table private.gate(binding text, ready boolean); insert into private.gate values (null, false);
    create function private.data_export_policy_binding() returns text language sql stable as $$ select binding from private.gate $$;
    create function private.closure_binding_v5() returns text language sql stable as $$ select null::text $$;
    create function private.closure_erasure_binding_v5() returns text language sql stable as $$ select null::text $$;
    create function private.retention_execution_binding() returns text language sql stable as $$ select null::text $$;
    create function private.retention_ai_source_ready() returns boolean language sql stable as $$ select ready from private.gate $$;
    create function auth.role() returns text language sql stable as $$ select 'authenticated'::text $$;
    create function private.closure_redaction_allowed_v5(o oid, op text, a jsonb, b jsonb) returns boolean language sql as $$ select false $$;
    create table public.app_profiles(id uuid, account_id uuid, kind text);
    create table public.agreements(need_id uuid); create table public.need_selections(need_id uuid);
    create table public.marketplace_responses(need_id uuid, status text);
    create table public.needs(id uuid, requester_account_id uuid, requester_profile_id uuid, status text, revision int default 1,
      task_country_code text, task_timezone text, title text, description text, category text, required_slots int, mode text,
      requester_price_rsd int, price_basis text, required_skills text[], required_tools text[], required_vehicles text[],
      required_licenses text[], minimum_experience_years int, verified_identity_required boolean, schedule_kind text,
      starts_at timestamptz, ends_at timestamptz, execution_location_mode text, approximate_lat numeric, approximate_lng numeric,
      approximate_city text, approximate_area text, public_photo_paths text[], response_deadline timestamptz, published_at timestamptz,
      urgent boolean default false, urgent_activated_at timestamptz, urgent_expires_at timestamptz, urgent_policy_version text,
      updated_at timestamptz);
    create table private.work_taxonomy_review_outbox_v1(id uuid primary key, owner_account_id uuid, request_key uuid, source_review_id uuid,
      purpose text, plans jsonb, state text, attempts integer default 0, lease_token uuid, lease_until timestamptz, retry_after timestamptz,
      error_code text, result jsonb, created_at timestamptz, updated_at timestamptz, binding_state text, binding_attempts integer default 0,
      binding_retry_after timestamptz, binding_error_code text, binding_result jsonb);`);
  for (const p of PRE) await d.exec(p);
  for (const s of Object.values(SIG)) await d.exec(`revoke all on function ${s} from public`);
  for (const s of [SIG.worker_context, SIG.claim, SIG.bind]) await d.exec(`grant execute on function ${s} to service_role`);
  await d.exec(`create trigger guard before insert or update on public.needs for each row execute function private.guard_need_write()`);
  await d.query('insert into public.app_profiles values ($1,$2,$3)', [P, A, 'REQUESTER']);
  await d.exec(`begin; select set_config('uskoci.need_lifecycle','PUBLISH',true);
    insert into public.needs(id,requester_account_id,requester_profile_id,status,title,price_basis,published_at)
    values ('${N}','${A}','${P}','PUBLISHED','Selidba','FIXED',now()); commit;`);
  return d;
}
const md5Of = async (d, s) => md5((await d.query(`select pg_get_functiondef('${s}'::regprocedure) x`)).rows[0].x);
const basisOnly = d => d.exec(`update public.needs set price_basis='HOURLY_PER_PERSON' where id='${N}'`);

test('preimages are byte-exact DEV bodies and the package reaches exactly its declared post md5s', async () => {
  assert.equal(md5(guardPre), 'd1fec6f65f020c12c1317e50444465c3');
  const d = await db();
  await d.exec(pkg);
  for (const [k, s] of Object.entries(SIG)) assert.equal(await md5Of(d, s), POST[k], k);
  assert.equal(guardCand.match(/Expected post md5 ([0-9a-f]{32})/)[1], POST.guard);
  const acl = (await d.query(`select p.oid::regprocedure::text s, proacl::text a from pg_proc p where proname in
    ('guard_need_write','rpc_read_worker_ai_context_service','rpc_taxonomy_claim_reviewed_batches_service','rpc_taxonomy_bind_ready_reviews_service') order by 1`)).rows;
  assert.deepEqual(acl.map(r => r.a), ['{postgres=X/postgres}', '{postgres=X/postgres,service_role=X/postgres}',
    '{postgres=X/postgres,service_role=X/postgres}', '{postgres=X/postgres,service_role=X/postgres}']);
});

test('the package contains each reviewed candidate body verbatim and writes no pin, binding or readiness', () => {
  for (const f of ['r10_guard_need_write_price_basis_20261204.candidate.sql', 'wi31_worker_context_single_mode_read_20261204.candidate.sql',
    'wi32_taxonomy_queue_claim_20261204.candidate.sql']) {
    const c = read('scripts/sql/' + f).slice(read('scripts/sql/' + f).indexOf('-- Expected post md5')).replace(/;\n*$/, '');
    assert.ok(pkg.includes(c), f);
  }
  assert.doesNotMatch(pkg, /create\s+or\s+replace\s+function\s+private\.(data_export_policy_binding|closure_binding_v5|closure_erasure_binding_v5|retention_execution_binding|retention_ai_source_ready|closure_source_digest_v5|closure_erasure_program_digest_v5|closure_schema_digest_v5_139|data_export_projection_sha_v5)\b/i);
});

test('a basis-only edit of a PUBLISHED need passed the preimage guard and is refused after the package', async () => {
  const d = await db();
  await basisOnly(d);
  await d.exec(`update public.needs set price_basis='FIXED' where id='${N}'`);
  await d.exec(pkg);
  await assert.rejects(basisOnly(d), /PUBLIC_NEED_EDIT_REQUIRES_CONFIRM_COMMAND/);
  await d.exec(`begin; select set_config('uskoci.need_lifecycle','CONFIRM_EDIT',true);
    update public.needs set status='DRAFT', revision=revision+1, published_at=null, price_basis='HOURLY_PER_PERSON' where id='${N}'; commit;`);
  await basisOnly(d).then(() => d.exec(`update public.needs set price_basis='FIXED' where id='${N}'`));
  assert.equal((await d.query(`select status, revision, price_basis from public.needs`)).rows[0].status, 'DRAFT');
});

test('the package refuses while any R10 gate is open and on a drifted preimage, changing nothing', async () => {
  const d = await db();
  await d.exec(`update private.gate set binding='x'`);
  await assert.rejects(d.exec(pkg), /R10_RESEAL_EXPECTED_CLOSED_GATES/);
  await d.exec(`update private.gate set binding=null, ready=true`);
  await assert.rejects(d.exec(pkg), /R10_RESEAL_EXPECTED_CLOSED_GATES/);
  await d.exec(`update private.gate set ready=false`);
  await d.exec(PRE[1].replace('declare doc jsonb;', 'declare doc jsonb; -- x'));
  await assert.rejects(d.exec(pkg), /R10_RESEAL_PREIMAGE_DRIFT/);
  assert.equal(await md5Of(d, SIG.guard), 'd1fec6f65f020c12c1317e50444465c3');
});

test('rollback restores all four preimages and refuses unless the live bodies are the package post-images', async () => {
  const d = await db();
  await assert.rejects(d.exec(rollback), /R10_RESEAL_ROLLBACK_DRIFT/);
  await d.exec(pkg);
  await d.exec(rollback);
  const pre = ['d1fec6f65f020c12c1317e50444465c3', '94b1cd81c5fcf1775638f2c3f0ea4aa7', 'c611f8702573e9b25eff08623e58618d', 'e86cdfd3a83f88313c39b4985cef27d1'];
  assert.deepEqual(await Promise.all(Object.values(SIG).map(s => md5Of(d, s))), pre);
  await basisOnly(d);
});
