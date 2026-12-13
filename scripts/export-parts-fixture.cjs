'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { PGlite } = require('@electric-sql/pglite');
const root = path.resolve(__dirname, '..'), directory = 'scripts/lab/export-parts-20261213/';
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const preimage = JSON.parse(read(directory + 'preimage.json'));
const before = Object.fromEntries(preimage.functions.map(value => [value.name, value]));
const candidate = read(directory + 'definitions.sql');
const definitions = [...candidate.matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)];
const PART = 8388608, uid = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const A = uid(701), B = uid(702), POLICY = uid(710);
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const statement = value => value.trim().replace(/;$/, '') + ';';
const initialLedger = read('supabase/migrations/20260908160000_clean_p2_data_export_requests.sql');
const initialDelivery = read('supabase/migrations/20260910153005_clean_p2_export_delivery_authority.sql');

async function fixture(t, apply = true) {
  const db = new PGlite(); t.after(() => db.close());
  await db.exec(`create schema private; create schema auth; create schema extensions; create schema storage;
    create role anon; create role authenticated; create role service_role;
    create table public.app_accounts(id uuid primary key);
    create table private.retention_policy_sets(id uuid primary key);
    create table private.retention_policy_rules(id uuid); create table private.retention_data_classes(id uuid);
    create table private.legal_document_versions(id uuid);
    create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
    create table storage.objects(bucket_id text,name text);
    insert into storage.buckets values('data-export-artifacts','data-export-artifacts',false,8388608,ARRAY['application/json']);
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
    create function auth.role() returns text language sql stable as $$select current_setting('test.role',true)$$;
    create function private.closure_account_key(u uuid) returns bigint language sql immutable as $$select hashtextextended('closure:'||u::text,0)$$;
    -- PostgreSQL's real SHA256 primitive, checked against Node's independent crypto implementation below.
    create function extensions.digest(value bytea,algorithm text) returns bytea language sql immutable as $$select sha256(value)$$;
    create table private.export_test_events(account_id uuid,event_type text,receipt_id uuid,payload jsonb);
    create function private.audit_marketplace(u uuid,event text,kind text,id uuid,version integer,payload jsonb) returns void language sql as
      $$insert into private.export_test_events values(u,event,id,payload)$$;
    create table private.export_test_source(account_id uuid primary key,payload text not null);
    create function private.data_export_snapshot(u uuid,r uuid,b jsonb,at timestamptz) returns text language sql stable as
      $$select payload from private.export_test_source where account_id=u$$;
    create function private.data_export_policy_binding() returns jsonb language sql stable as $$select case when current_setting('test.policy',true)='off' then null
      else jsonb_build_object('policyId','${POLICY}','sha256',repeat('a',64),'delivery',jsonb_build_object('artifactLifetimeSeconds',604800,'snapshotLifetimeSeconds',604800,'downloadLifetimeSeconds',900)) end$$;
    insert into public.app_accounts values('${A}'),('${B}'); insert into private.retention_policy_sets values('${POLICY}');
    insert into private.export_test_source values('${A}','{"fixture":"original"}'),('${B}','{"fixture":"other"}');`);
  await db.exec(initialLedger.match(/create table public\.data_export_requests \([\s\S]*?\n\);/)[0]);
  await db.exec(initialLedger.match(/create unique index data_export_one_open_request_uq[\s\S]*?;/)[0]);
  await db.exec(initialDelivery.match(/create table private\.data_export_artifacts\([\s\S]*?\n\);/)[0]);
  await db.exec(initialDelivery.match(/alter table public\.data_export_requests\n add column[\s\S]*?;/)[0]);
  for (const name of ['data_export_lock','data_export_descriptor','rpc_request_data_export','rpc_get_data_export_status','rpc_claim_data_export',
    'rpc_complete_data_export','rpc_fail_data_export','rpc_renew_data_export_lease','rpc_authorize_data_export_download','rpc_resolve_data_export_download',
    'rpc_confirm_data_export_download','rpc_claim_data_export_cleanup','rpc_complete_data_export_cleanup','data_export_maintenance','revoke_data_export_receipt']) {
    const f = before[name], args = f.identity_arguments.split(',').filter(Boolean).map(arg => arg.trim().split(' ').slice(1).join(' ')).join(',');
    const sig = `${f.schema}.${f.name}(${args})`;
    await db.exec(statement(f.definition) + `revoke all on function ${sig} from public,anon,authenticated,service_role;`);
    for (const role of ['anon','authenticated','service_role']) if (f.acl.includes(role + '=X/')) await db.exec(`grant execute on function ${sig} to ${role};`);
  }
  const applyCandidate = async () => {
    await db.exec(read(directory + 'schema.sql'));
    for (const [sql, name] of definitions) if (name.includes('data_export')) await db.exec(sql);
    await db.exec(candidate.slice(candidate.indexOf('ALTER FUNCTION private.data_export_part_document')));
  };
  if (apply) await applyCandidate();
  await db.exec(`select set_config('test.uid','${A}',false),set_config('test.role','service_role',false);`);
  const call = async (name, values = []) => (await db.query(`select ${name}(${values.map((_, i) => '$' + (i + 1)).join(',')}) value`, values)).rows[0].value;
  const source = (text, owner = A) => db.query('update private.export_test_source set payload=$1 where account_id=$2', [text,owner]);
  const request = async (key = 'export_parts_request_01', owner = A) => {
    await db.query("select set_config('test.uid',$1,false)", [owner]); return call('public.rpc_request_data_export', [key]);
  };
  const claim = (receipt, owner = A) => call('public.rpc_claim_data_export', [receipt,owner]);
  const ack = (part, advance = true, patch = {}) => call('public.rpc_record_data_export_part', Object.values({receipt:part.receiptId,claim:part.attemptId,
    index:part.partIndex,length:part.partByteLength,sha:part.partSha256,advance,...patch}));
  const complete = part => call('public.rpc_complete_data_export', [part.receiptId,part.attemptId,part.byteLength,part.sha256]);
  const artifact = async () => (await db.query('select * from private.data_export_artifacts order by created_at desc limit 1')).rows[0];
  const receipt = async id => (await db.query('select * from public.data_export_requests where id=$1',[id])).rows[0];
  return { db,call,source,request,claim,ack,complete,artifact,receipt,applyCandidate };
}
function crossing() {
  const prefix='{"value":"'; return prefix + 'a'.repeat(PART - Buffer.byteLength(prefix) - 1) + '😺č"}';
}
function checkPart(part, expected) {
  const bytes=Buffer.from(part.partBase64,'base64'), offset=part.partIndex*PART;
  assert.equal(bytes.length, Math.min(PART,expected.length-offset));
  assert.equal(sha(bytes),sha(expected.subarray(offset,offset+PART)));
  assert.equal(part.partSha256,sha(bytes)); assert.equal(part.sha256,sha(expected)); assert.equal(part.md5,md5(expected));
  assert.equal(part.byteLength,expected.length); assert.equal('snapshotText' in part,false); return bytes;
}

module.exports = { fixture, crossing, checkPart, before, definitions, candidate, read, directory, PART, A, B, POLICY, uid, sha, md5, statement };
