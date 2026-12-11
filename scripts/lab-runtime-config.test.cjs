'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');

const dir = path.join(__dirname, 'lab/runtime-config-20261211');
const reference = JSON.parse(fs.readFileSync(path.join(dir, 'captured-reference.json'), 'utf8'));
const sql = Object.fromEntries(['preflight', 'forward', 'rollback', 'readback'].map((name) =>
  [name, fs.readFileSync(path.join(dir, `${name}.sql`), 'utf8')]));
const quote = (value) => `'${value.replaceAll("'", "''")}'`;

async function fixture() {
  const db = new PGlite();
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema private; create schema extensions; create schema uskoci_lab;
    create schema auth; create schema storage; create schema cron; create schema net;
    set check_function_bodies=false;
    create function extensions.digest(bytea,text) returns bytea language sql immutable as 'select sha256($1)';
    create table uskoci_lab.environment_marker(project_ref text, purpose text);
    insert into uskoci_lab.environment_marker values('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
    create table auth.users(id uuid); create table storage.objects(id uuid);
    create table cron.job(jobid integer,active boolean); create table net.http_request_queue(id bigint);
    create table private.legal_document_versions(id uuid,is_active boolean);
    create table private.closure_erasure_source_v5(id uuid);
    create table private.retention_policy_sets(id uuid); create table private.retention_policy_rules(id uuid);
    create table private.work_taxonomy_review_outbox_v1(id uuid);
    create table public.agreements(id uuid primary key,status text,requester_account_id uuid,worker_account_id uuid);
    create table public.agreement_messages(id uuid primary key,agreement_id uuid,body text);
    create table public.agreement_invalidations_v1(agreement_id uuid primary key,revision bigint not null);
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    -- These model session/closure prerequisites only. This fixture does not qualify Auth or closure.
    create function private.support_auth_v5(uuid) returns uuid language plpgsql as
      $$begin if $1 is null then raise exception 'AUTH_REQUIRED' using errcode='28000'; end if; return $1; end$$;
    create function private.closure_assert_open(uuid,uuid) returns void language sql as $$select$$;
    create function private.closure_account_restricted(uuid) returns boolean language sql as $$select false$$;
    create publication supabase_realtime;
  `);
  const schema = fs.readFileSync(path.join(__dirname, 'lab/checkpoint-20261211/current-application.sql'), 'utf8');
  const tables = [...Object.keys(reference.runtime_config), 'work_taxonomy_categories',
    'work_taxonomy_category_modes', 'work_taxonomy_control'];
  await db.exec(fs.readFileSync(path.join(__dirname,
    '../supabase/schema/current/private.taxonomy_normalize_v1__d99e8b9934267968.sql'), 'utf8'));
  for (const name of tables) {
    const declaration = schema.match(new RegExp(`CREATE TABLE "private"\\."${name}" \\([\\s\\S]*?\\n\\);`));
    assert(declaration, `captured table ${name}`);
    await db.exec(declaration[0]);
  }
  for (const name of tables) {
    const statements = schema.split('\n').filter((line) =>
      line.startsWith(`ALTER TABLE "private"."${name}" ALTER COLUMN`) && line.includes(' SET DEFAULT ')
      || line.startsWith(`ALTER TABLE "private"."${name}" ADD CONSTRAINT`));
    for (const statement of statements) await db.exec(statement);
  }
  for (const routine of reference.target_surface.routines) {
    await db.exec(routine.definition);
    await db.exec(`revoke all on function ${routine.signature} from public,anon,authenticated,service_role;`);
    for (const match of routine.acl.matchAll(/([^=,{}]+)=X\/[^,}]+/g)) {
      await db.exec(`grant execute on function ${routine.signature} to ${match[1]};`);
    }
  }
  await db.exec(`
    alter table public.agreement_invalidations_v1 enable row level security;
    alter table public.agreement_invalidations_v1 force row level security;
    grant all on public.agreement_invalidations_v1 to postgres;
    grant select on public.agreement_invalidations_v1 to authenticated;
    grant all on public.agreement_invalidations_v1 to service_role;
    create policy agreement_invalidations_read_v1 on public.agreement_invalidations_v1
      for select to authenticated using(public.rpc_agreement_invalidation_visible_v1(agreement_id));
    -- Scoped digest fixture: only the real invalidation surface is under test, not full R10.
    create function private.closure_source_digest_v5() returns text language sql stable as
      $$select encode(sha256(convert_to(private.agreement_invalidation_surface_v1()||':fixture','UTF8')),'hex')$$;
    create function private.closure_erasure_program_digest_v5() returns text language sql stable as
      $$select 'fixture-erasure-unchanged'::text$$;
    create function private.closure_schema_digest_v5_139() returns text language sql stable as
      $$select 'fixture-schema-unchanged'::text$$;
  `);
  const seed = fs.readFileSync(path.join(__dirname, 'lab/checkpoint-20261211/hosted-lab-v2-seed.sql'), 'utf8');
  const nodes = seed.match(/INSERT INTO catalog_v2_seed VALUES\n([\s\S]*?);/);
  const modes = seed.match(/INSERT INTO catalog_v2_seed_modes VALUES\n([\s\S]*?);/);
  assert(nodes && modes);
  await db.exec(`
    create temp table catalog_v2_seed(id uuid,parent_id uuid,node_kind text,label text,depth integer);
    create temp table catalog_v2_seed_modes(category_id uuid,execution_scope text);
    ${nodes[0]}
    ${modes[0]}
    insert into private.work_taxonomy_categories(id,parent_id,node_kind,label,canonical_key,state,source,catalog_version)
      select id,parent_id,node_kind,label,private.taxonomy_normalize_v1(label),'ESTABLISHED','SYSTEM',2
      from catalog_v2_seed order by depth,id;
    insert into private.work_taxonomy_category_modes(category_id,execution_scope,source_ref)
      select category_id,execution_scope,'AI13_CATALOG_V2_SEED_1' from catalog_v2_seed_modes;
    insert into private.work_taxonomy_control(singleton,auto_registration_enabled,max_auto_creates_per_hour,catalog_version,updated_at)
      values(true,false,100,2,now());
  `);
  return db;
}

async function rejected(db, statement, pattern) {
  await assert.rejects(db.exec(statement), pattern);
  await db.exec('rollback;');
}
async function readback(db) {
  const result = await db.exec(sql.readback);
  return result.flatMap((item) => item.rows || []).find((row) => row.runtime_config_readback)?.runtime_config_readback;
}

test('LAB reference config executes exact forward, guarded rollback and replay without exposing messages', async (t) => {
  const db = await fixture();
  try {
    await t.test('read-only preflight accepts captured security and V2 catalog', async () => {
      const results = await db.exec(sql.preflight);
      const actual = results.flatMap((item) => item.rows || []).find((row) => row.runtime_config_preflight)?.runtime_config_preflight;
      assert.equal(actual.config_preflight_pass, true);
      assert.equal(actual.catalog.catalogFingerprint, reference.target_surface.catalog.catalogFingerprint);
    });
    await t.test('wrong marker and already-published message table stop before insertion', async () => {
      await db.exec("update uskoci_lab.environment_marker set project_ref='leqcwgzvjsxugfgzdmth';");
      await rejected(db, sql.forward, /LAB_RUNTIME_CONFIG_WRONG_TARGET/);
      await rejected(db, sql.readback, /LAB_RUNTIME_CONFIG_WRONG_TARGET/);
      await db.exec("update uskoci_lab.environment_marker set project_ref='fvyqqudqvizjrxaflhex'; alter publication supabase_realtime add table public.agreement_messages;");
      await rejected(db, sql.forward, /LAB_RUNTIME_CONFIG_PREFLIGHT_STATE_MISMATCH/);
      assert.equal((await db.query('select count(*)::int as n from private.publication_policy_bundles')).rows[0].n, 0);
      await db.exec('alter publication supabase_realtime drop table public.agreement_messages;');
    });
    await t.test('catalog drift stops transfer instead of substituting DEV catalog identities', async () => {
      await db.exec("update private.work_taxonomy_control set catalog_version=3;");
      await rejected(db, sql.forward, /LAB_RUNTIME_CONFIG_V2_CATALOG_DRIFT/);
      await db.exec("update private.work_taxonomy_control set catalog_version=2;");
    });
    const before = await readback(db);
    await t.test('forward validates both executable reviewed documents and minimal publication', async () => {
      await db.exec(sql.forward);
      const actual = await readback(db);
      assert.equal(actual.installed_config_exact, true);
      assert.equal(actual.publication_exact, true);
      assert.equal(actual.catalog_unchanged, true);
      assert.deepEqual(actual.published, [{ schema: 'public', table: 'agreement_invalidations_v1',
        columns: ['agreement_id', 'revision'], filter: null }]);
      assert.deepEqual(actual.publication_policy_documents.map((row) => [row.policy_id, row.ready, row.executable_valid, row.executable_sha256]),
        reference.policy_execution_readback.map((row) => [row.policy_id, true, true, row.executable_sha256]));
      assert.deepEqual(actual.closed_gates, before.closed_gates);
      assert.notEqual(actual.closure_source_digest, before.closure_source_digest);
      assert.equal(actual.closure_erasure_digest, before.closure_erasure_digest);
      assert.equal(actual.closure_schema_digest, before.closure_schema_digest);
      await rejected(db, sql.forward, /LAB_RUNTIME_CONFIG_PREFLIGHT_STATE_MISMATCH/);
    });
    await t.test('per-event RLS still exposes only participant revision rows', async () => {
      const id = 'f0000000-0000-4000-8000-000000000001';
      const requester = 'f0000000-0000-4000-8000-000000000002';
      const worker = 'f0000000-0000-4000-8000-000000000003';
      const outsider = 'f0000000-0000-4000-8000-000000000004';
      await db.exec(`insert into public.agreements values('${id}','CONFIRMED','${requester}','${worker}');
        insert into public.agreement_invalidations_v1 values('${id}',1);`);
      for (const [actor, expected] of [[requester, 1], [worker, 1], [outsider, 0]]) {
        await db.exec(`select set_config('request.jwt.claim.sub','${actor}',false); set role authenticated;`);
        assert.equal((await db.query('select count(*)::int as n from public.agreement_invalidations_v1')).rows[0].n, expected);
        await db.exec('reset role;');
      }
      await db.exec(`delete from public.agreement_invalidations_v1 where agreement_id='${id}'; delete from public.agreements where id='${id}';`);
    });
    await t.test('modified review provenance refuses destructive rollback', async () => {
      await db.exec("update private.publication_policy_bundles set review_provenance=review_provenance||'{\"unexpected\":true}'::jsonb where policy_id='PRESELECTION_QA_V1';");
      await rejected(db, sql.rollback, /LAB_RUNTIME_CONFIG_PREFLIGHT_STATE_MISMATCH/);
      const captured = reference.runtime_config.publication_policy_bundles.find((row) => row.policy_id === 'PRESELECTION_QA_V1');
      await db.exec(`update private.publication_policy_bundles set review_provenance=${quote(JSON.stringify(captured.review_provenance))}::jsonb where policy_id='PRESELECTION_QA_V1';`);
    });
    await t.test('rollback restores the empty reference preimage and replay is identical', async () => {
      const installed = await readback(db);
      await db.exec(sql.rollback);
      assert.deepEqual(await readback(db), before);
      await db.exec(sql.forward);
      assert.deepEqual(await readback(db), installed);
    });
  } finally {
    await db.close();
  }
});

test('tracked generated SQL matches the pinned source capture and manifest', () => {
  const sha = (bytes) => crypto.createHash('sha256').update(bytes).digest('hex');
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
  assert.equal(sha(fs.readFileSync(path.join(dir, 'captured-reference.json'))), manifest.capture_sha256);
  assert.equal(sha(fs.readFileSync(path.join(dir, 'build.cjs'))), manifest.generator_sha256);
  for (const [name, pin] of Object.entries(manifest.files)) {
    const bytes = fs.readFileSync(path.join(dir, name));
    assert.equal(sha(bytes), pin.sha256, name);
    assert.equal(bytes.length, pin.bytes, name);
  }
});
