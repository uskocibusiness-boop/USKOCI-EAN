'use strict';
// Exercise the real prepared transaction/rollback bytes with 30 pinned bodies
// and ACLs. The older fixture omits unrelated SQL-body dependencies; deferred
// body checking, local matching digest and closed closure adapters are explicit.
// Separate marketplace/Save tests execute the relevant business functions.
const test=require('node:test'),fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {fixture}=require('./worker-draft-activation-fixture.cjs');
const pre=require('./sql/worker_provider_capacity_release_20261130.preimage.json');
const read=n=>fs.readFileSync(path.join(__dirname,'sql','worker_provider_capacity_release_20261130.'+n+'.sql'),'utf8');
test('guarded five-package promotion rolls back exactly and rejects unsafe reversal',async()=>{const f=await fixture();try{
await f.db.exec(`set check_function_bodies=off;
create table private.provider_capacity_declarations_v1(account_id uuid not null,revision int not null check(revision>0),capacity text not null check(capacity in ('PRIVATE','BUSINESS')),client_request_id uuid not null,declared_at timestamptz not null default clock_timestamp(),category_id uuid,previous_revision int check(previous_revision>=0 and previous_revision<revision),primary key(account_id,revision),unique(account_id,client_request_id));
create table private.response_application_snapshots(response_id uuid,response_version int,worker_profile_id uuid,provider_capacity text,provider_capacity_revision int,provider_capacity_category_id uuid);
create table if not exists private.retention_policy_sets(id uuid,retired_at timestamptz,effective_at timestamptz,export_delivery jsonb);
create table if not exists private.legal_document_versions(id uuid,document_kind text,is_active boolean,retired_at timestamptz,published_at timestamptz,effective_at timestamptz,content_sha256 text);
create table if not exists private.closure_source_v5(singleton boolean primary key,sha256 text);
create table if not exists private.closure_erasure_source_v5(singleton boolean primary key,sha256 text);
create or replace function private.closure_source_digest_v5() returns text language sql stable as $$select 'fixture-only-digest'::text$$;
create or replace function private.closure_erasure_program_digest_v5() returns text language sql stable as $$select 'fixture-only-erasure'::text$$;
`);
const staged=fs.readFileSync(path.join(__dirname,'../supabase/migrations/20261129155908_provider_capacity_per_service_staged.sql'),'utf8');
await f.db.exec(staged.slice(staged.indexOf('CREATE FUNCTION private.provider_service_categories_v1('),staged.indexOf('CREATE FUNCTION private.provider_service_capacity_snapshot_v1(')));
for(const fn of pre.functions){await f.db.exec(fn.definition);await f.db.exec('revoke all on function '+fn.signature+' from public,anon,authenticated,service_role');for(const g of fn.acl.matchAll(/(?:\{|,)([a-z_]+)=X\//g))if(g[1]!=='postgres')await f.db.exec('grant execute on function '+fn.signature+' to '+g[1]);assert.equal(await f.value('select md5(prosrc) as value from pg_proc where oid=to_regprocedure($1)',[fn.signature]),fn.body_md5);assert.equal(await f.value('select proacl::text as value from pg_proc where oid=to_regprocedure($1)',[fn.signature]),fn.acl);}
const preflight=read('preflight');const match=preflight.match(/IF (\(SELECT md5\(coalesce\(string_agg\(n\.nspname[\s\S]+?) IS DISTINCT FROM '[a-f0-9]{32}' THEN RAISE EXCEPTION 'CAPACITY_RELEASE_MATCHING_DRIFT'/);assert.ok(match);
const digest=await f.value('select '+match[1]+' as value');assert.match(digest,/^[a-f0-9]{32}$/);const adapt=sql=>sql.replaceAll(pre.environment.matching_digest,digest);
await f.db.exec(adapt(preflight));
const reject=async(sql,pattern)=>{await assert.rejects(f.db.exec(adapt(sql)),pattern);await f.db.exec('rollback');};
const promotion=read('promotion');assert.ok(promotion.trimEnd().endsWith('COMMIT;'));
await reject(promotion.replace(/COMMIT;\s*$/,()=>"DO $$ BEGIN RAISE EXCEPTION 'FIXTURE_LATE_PROMOTION_FAILURE'; END $$; COMMIT;"),/FIXTURE_LATE_PROMOTION_FAILURE/);
await f.db.exec(adapt(preflight));
const install=async()=>{const results=await f.db.exec(adapt(promotion));const post=results.flatMap(r=>r.rows||[]).find(r=>r.capacity_release_postimage)?.capacity_release_postimage;assert.match(post,/^[a-f0-9]{32}$/);return post;};
const post=await install();
await f.db.exec(adapt(read('postflight')));
await reject(promotion,/CAPACITY_RELEASE_PREIMAGE_DRIFT/);
const setPostimage=value=>f.db.query("select set_config('uskoci.capacity_release_postimage',$1,false)",[value]);
await setPostimage('wrong');await reject(read('rollback'),/CAPACITY_ROLLBACK_POSTIMAGE_NOT_VERIFIED/);
await setPostimage(post);
await f.db.exec("insert into private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id) values(gen_random_uuid(),1,'PRIVATE',gen_random_uuid())");
await reject(read('rollback'),/CAPACITY_RELEASE_ACTIVE_WORK_OR_DECLARATIONS/);
await f.db.exec('delete from private.provider_capacity_declarations_v1');
await f.db.exec(adapt(read('postflight')));
await f.db.exec(adapt(read('rollback')));await f.db.exec(adapt(preflight));
assert.equal(await install(),post);await f.db.exec(adapt(read('postflight')));
await setPostimage(post);await f.db.exec(adapt(read('rollback')));await f.db.exec(adapt(preflight));
}finally{await f.db.close()}});
