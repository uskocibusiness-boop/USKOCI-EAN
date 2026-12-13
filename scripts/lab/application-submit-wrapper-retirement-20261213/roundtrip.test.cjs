'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const here = __dirname;
const read = name => fs.readFileSync(path.join(here, name), 'utf8');
const image = JSON.parse(read('preimage.json'));
const functions = image.functions.filter(f => f.definition);
const legacy = ['rpc_submit_response', 'rpc_submit_response_with_capacity_v1',
  'rpc_read_response_submit_result', 'rpc_read_response_submit_result_with_capacity_v1'];
const canonical = ['rpc_submit_response_with_scope_v2', 'rpc_read_response_submit_result_with_scope_v2'];
const actor = '10000000-0000-4000-8000-000000000001';
const other = '10000000-0000-4000-8000-000000000002';
const need = '20000000-0000-4000-8000-000000000001';
const profile = '30000000-0000-4000-8000-000000000001';

function acl(f) {
  const roles = [...f.acl.matchAll(/(?:\{|,)([a-z_]+)=X\/postgres/g)].map(m => m[1]);
  return `ALTER FUNCTION ${f.signature} OWNER TO postgres;
    REVOKE ALL ON FUNCTION ${f.signature} FROM PUBLIC,anon,authenticated,service_role;
    ${roles.map(r => `GRANT EXECUTE ON FUNCTION ${f.signature} TO ${r};`).join('\n')}`;
}
async function fixture() {
  const db = new PGlite();
  await db.exec(`CREATE SCHEMA private; CREATE SCHEMA auth;
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
      SELECT nullif(current_setting('sql006.account',true),'')::uuid $$;
    CREATE TABLE private.response_submit_commands(worker_account_id uuid,client_request_id text,request_hash text,result jsonb,
      PRIMARY KEY(worker_account_id,client_request_id));
    SET check_function_bodies=off;`);
  for (const f of functions) await db.exec(f.definition.trimEnd() + ';\n' + acl(f));
  await db.query("SELECT set_config('sql006.account',$1,false)", [actor]);
  return db;
}
async function metadata(db) {
  const names = functions.map(f => f.name);
  return (await db.query(`SELECT n.nspname AS schema,p.proname AS name,md5(pg_get_functiondef(p.oid)) AS definition_md5,
      md5(p.prosrc) AS body_md5,pg_get_userbyid(p.proowner) AS owner,p.proacl::text AS acl
    FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE p.proname=ANY($1::text[]) ORDER BY n.nspname,p.proname`, [names])).rows;
}
function change(file, marker) {
  const text = read(file);
  return text.slice(text.indexOf(`-- BEGIN SQL006 ${marker}`), text.indexOf(`-- END SQL006 ${marker}`));
}
async function result(db, name, args) {
  const casts = ['uuid','integer','uuid','integer','integer','timestamptz','timestamptz','text','text','text','integer','text'];
  return (await db.query(`SELECT public.${name}(${args.map((_,i) => `$${i+1}::${casts[i]}`).join(',')}) AS result`, args)).rows[0].result;
}
async function insertReceipt(db, key, capacity = null, revision = null, scope = null) {
  const args = [need, 1, profile, 1, 1200, null, null, ' original note \n', key, capacity, revision, scope];
  // Independent ledger fixture: no submit is replayed or simulated. The real
  // captured readers must locate the original command after wrapper removal.
  const input = { needId:need, needRevision:1, workerProfileId:profile, coveredSlots:1, priceRsd:1200,
    proposedStartAt:null, proposedEndAt:null, scopeNote:args[7],
    ...(capacity === null ? {} : {providerCapacityDeclaration:capacity}),
    ...(revision === null ? {} : {expectedCapacityRevision:revision}),
    ...(scope === null ? {} : {executionScope:scope}) };
  const saved = { responseId:key, applicationPriceBasis:'TOTAL', currency:'RSD', priceRsd:1200,
    ...(scope === null ? {} : {executionScope:scope}) };
  await db.query(`INSERT INTO private.response_submit_commands VALUES($1,$2,
    encode(sha256(convert_to(($3::jsonb)::text,'UTF8')),'hex'),$4::jsonb)`, [actor,key,JSON.stringify(input),JSON.stringify(saved)]);
  return args;
}

test('source package changes only four legacy endpoints and the exact R10 inventory', () => {
  const forward = read('forward.sql'), rollback = read('rollback.sql');
  assert.doesNotMatch(forward, /\bCASCADE\b/i);
  assert.deepEqual([...forward.matchAll(/^DROP FUNCTION public\.(\w+)\(/gm)].map(m=>m[1]), legacy);
  assert.deepEqual([...forward.matchAll(/^CREATE OR REPLACE FUNCTION ([\w.]+)\(/gm)].map(m=>m[1]), ['private.closure_erasure_program_digest_v5']);
  const candidate = change('forward.sql','CHANGE');
  for (const name of canonical) assert.match(candidate, new RegExp("'public\\."+name+'\\('));
  for (const name of legacy) assert.doesNotMatch(candidate, new RegExp("'public\\."+name+'\\('));
  for (const text of [forward,rollback]) {
    assert.match(text, /private\.retention_ai_source_ready\(\) IS DISTINCT FROM false/);
    assert.doesNotMatch(text, /CREATE OR REPLACE FUNCTION private\.retention_ai_source_ready/);
    assert.doesNotMatch(text, /INSERT INTO|UPDATE private\.|DELETE FROM/i);
    const push = image.functions.find(f=>f.name==='push_suppression');
    assert.ok(text.includes(push.definition_md5) && text.includes(push.signature));
  }
  const probe = read('native-rollback-probe.sql');
  assert.equal([...probe.matchAll(/^BEGIN;$/gm)].length,1);
  assert.doesNotMatch(probe,/^COMMIT;$/m);
  assert.equal([...probe.matchAll(/^ROLLBACK;$/gm)].length,1);
  assert.ok(probe.indexOf('SQL006_WRONG_LAB') < probe.indexOf('CREATE TEMP TABLE'));
  const qualified = read('native-qualified-forward.sql');
  assert.equal([...qualified.matchAll(/^BEGIN;$/gm)].length,1);
  assert.equal([...qualified.matchAll(/^COMMIT;$/gm)].length,1);
  assert.doesNotMatch(qualified,/^ROLLBACK;$/m);
  assert.ok(qualified.indexOf('SQL006_WRONG_LAB') < qualified.indexOf('CREATE TEMP TABLE'));
  assert.equal([...qualified.matchAll(/-- BEGIN SQL006 CHANGE/g)].length,2);
  assert.equal([...qualified.matchAll(/-- BEGIN SQL006 RESTORE/g)].length,1);
  assert.ok(qualified.indexOf("'FINAL'") < qualified.lastIndexOf('COMMIT;'));
  const manifest = JSON.parse(read('manifest.json'));
  for (const [file,digest] of Object.entries(manifest.files)) assert.equal(createHash('sha256').update(read(file)).digest('hex'),digest,file);
});

test('captured definitions and ordered ACLs return exactly after forward/rollback; canonical bodies never change', async () => {
  const db = await fixture();
  try {
    const before = await metadata(db);
    for (const actual of before) {
      const expected = functions.find(f => f.schema===actual.schema && f.name===actual.name);
      for (const key of ['definition_md5','body_md5','owner','acl']) assert.equal(actual[key],expected[key],actual.name+':'+key);
    }
    await db.exec('BEGIN;\n'+change('forward.sql','CHANGE')+'\nCOMMIT;');
    const after = await metadata(db);
    assert.equal(after.length,before.length-4);
    for (const name of canonical) assert.deepEqual(after.find(f=>f.name===name),before.find(f=>f.name===name));
    const manifest = JSON.parse(read('manifest.json'));
    assert.equal(after.find(f=>f.name==='closure_erasure_program_digest_v5').definition_md5,manifest.changed_erasure_definition_md5);
    await db.exec('BEGIN;\n'+change('rollback.sql','RESTORE')+'\nCOMMIT;');
    assert.deepEqual(await metadata(db),before);
  } finally { await db.close(); }
});

test('lost-response journals keep legacy nullable digests, explicit scope, whitespace, key and actor after retirement', async () => {
  const db = await fixture();
  try {
    const base = await insertReceipt(db,'receipt-base');
    const capacity = await insertReceipt(db,'receipt-capacity','PRIVATE',0);
    const onSite = await insertReceipt(db,'receipt-onsite','PRIVATE',1,'ON_SITE');
    const remote = await insertReceipt(db,'receipt-remote','BUSINESS',2,'REMOTE');
    const baseBefore = await result(db,'rpc_read_response_submit_result',base.slice(0,9));
    const capacityBefore = await result(db,'rpc_read_response_submit_result_with_capacity_v1',capacity.slice(0,11));
    await db.exec('BEGIN;\n'+change('forward.sql','CHANGE')+'\nCOMMIT;');
    assert.deepEqual(await result(db,canonical[1],base),baseBefore);
    assert.deepEqual(await result(db,canonical[1],capacity),capacityBefore);
    for (const args of [onSite,remote]) {
      const receipt = await result(db,canonical[1],args);
      assert.equal(receipt.authoritative,true); assert.equal(receipt.found,true);
      assert.equal(receipt.result.idempotentReplay,true); assert.equal(receipt.result.executionScope,args[11]);
    }
    const normalized = [...base]; normalized[7] = normalized[7].trim();
    await assert.rejects(result(db,canonical[1],normalized),/IDEMPOTENCY_KEY_REUSED/);
    const inventedScope = [...base]; inventedScope[11] = 'ON_SITE';
    await assert.rejects(result(db,canonical[1],inventedScope),/IDEMPOTENCY_KEY_REUSED/);
    const alteredCapacity = [...capacity]; alteredCapacity[10] = 1;
    await assert.rejects(result(db,canonical[1],alteredCapacity),/IDEMPOTENCY_KEY_REUSED/);
    await db.query("SELECT set_config('sql006.account',$1,false)",[other]);
    assert.deepEqual(await result(db,canonical[1],base),{authoritative:true,found:false,result:null});
    await db.query("SELECT set_config('sql006.account','',false)");
    await assert.rejects(result(db,canonical[1],base),/AUTH_REQUIRED/);
    await db.query("SELECT set_config('sql006.account',$1,false)",[actor]);
    await db.exec('BEGIN;\n'+change('rollback.sql','RESTORE')+'\nCOMMIT;');
    assert.deepEqual(await result(db,'rpc_read_response_submit_result',base.slice(0,9)),baseBefore);
    assert.deepEqual(await result(db,canonical[1],remote),{authoritative:true,found:true,result:{responseId:'receipt-remote',applicationPriceBasis:'TOTAL',currency:'RSD',priceRsd:1200,executionScope:'REMOTE',idempotentReplay:true}});
    assert.equal((await db.query('SELECT count(*)::int AS count FROM private.response_submit_commands')).rows[0].count,4);
  } finally { await db.close(); }
});

test('complete deployment script refuses a database without the authorized LAB identity before any DROP', async () => {
  const db = await fixture();
  try {
    const before = await metadata(db);
    await assert.rejects(db.exec(read('forward.sql')),/SQL006_WRONG_LAB/);
    await db.exec('ROLLBACK;');
    assert.deepEqual(await metadata(db),before);
  } finally { await db.close(); }
});
