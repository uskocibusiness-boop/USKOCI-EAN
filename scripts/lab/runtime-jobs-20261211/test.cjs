'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const root=path.resolve(__dirname,'../../..');
const capture=JSON.parse(fs.readFileSync(path.join(__dirname,'captured-reference.json'),'utf8'));
const files=fs.readdirSync(__dirname).filter(n=>n.endsWith('.sql'));
const sql=Object.fromEntries(files.map(n=>[n.replace('.sql',''),fs.readFileSync(path.join(__dirname,n),'utf8')]));
const quote=x=>`'${String(x).replaceAll("'","''")}'`;
const sourceDir=path.join(root,'supabase/schema/current');
const source=name=>{
 const entries=fs.readdirSync(sourceDir).filter(n=>n.startsWith(name+'__')&&n.endsWith('.sql'));
 assert.equal(entries.length,1,name);return fs.readFileSync(path.join(sourceDir,entries[0]),'utf8')+';';
};
const md5=x=>crypto.createHash('md5').update(x).digest('hex');
async function run(db,query){try{return await db.exec(query);}catch(error){const e=new Error(error.message);e.code=error.code;throw e;}}
async function rejected(db,query,pattern){await assert.rejects(run(db,query),pattern);await db.exec('ROLLBACK;');}
async function fixture(){
 const db=new PGlite();
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema private;create schema uskoci_lab;create schema cron;create schema net;create schema vault;
 set check_function_bodies=false;set cron.timezone='GMT';
 create table uskoci_lab.environment_marker(project_ref text,purpose text);
 insert into uskoci_lab.environment_marker values('fvyqqudqvizjrxaflhex','ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION');
 -- Disposable control-plane fixture only: metadata is not an installed scheduler/network extension.
 insert into pg_catalog.pg_extension(oid,extname,extowner,extnamespace,extrelocatable,extversion)
 values(900001,'pg_cron',(select oid from pg_roles where rolname='postgres'),'cron'::regnamespace,false,'1.6.4'),
 (900002,'pg_net',(select oid from pg_roles where rolname='postgres'),'net'::regnamespace,false,'0.20.4');
 create sequence cron.fixture_job_id start 20;
 create table cron.job(jobid bigint primary key default nextval('cron.fixture_job_id'),jobname text unique not null,
 schedule text not null,command text not null,database text default 'postgres',username text default 'postgres',
 nodename text default 'localhost',nodeport integer default 5432,active boolean default true);
 create function cron.schedule(job_name text,job_schedule text,job_command text) returns bigint language plpgsql as $$
 declare result bigint;begin insert into cron.job(jobname,schedule,command) values(job_name,job_schedule,job_command)
 returning jobid into result;return result;end$$;
 create function cron.alter_job(job_id bigint,active boolean) returns void language plpgsql as $$
 begin update cron.job j set active=alter_job.active where j.jobid=job_id;
 if not found then raise exception 'FIXTURE_JOB_NOT_FOUND';end if;end$$;
 create function cron.unschedule(job_name text) returns boolean language plpgsql as $$
 declare n integer;begin delete from cron.job where jobname=job_name;get diagnostics n=row_count;return n=1;end$$;
 create table vault.secrets(name text primary key,fixture_value text);
 create view vault.decrypted_secrets as select name,fixture_value as decrypted_secret from vault.secrets;
 insert into vault.secrets values('uskoci_edge_base_url','https://fvyqqudqvizjrxaflhex.supabase.co');
 create table net.http_request_queue(id bigint);
 create table private.legal_document_versions(is_active boolean);
 create table private.retention_policy_sets(id uuid);create table private.retention_policy_rules(id uuid);
 create table private.closure_erasure_source_v5(id uuid);create table private.data_export_artifacts(id uuid);
 create table public.data_export_requests(status text);create table private.closure_executions_v5(state text);
 create table private.push_runtime_readiness(singleton boolean,sender_version text,observation text,observed_at timestamptz,last_success_at timestamptz);
 create table private.marketplace_config(key text primary key,value jsonb);
 create table public.notification_deliveries(id bigint,channel text,state text);
 create function private.data_export_policy_binding() returns jsonb language sql as $$select null::jsonb$$;
 create function private.closure_erasure_binding_v5() returns jsonb language sql as $$select null::jsonb$$;
 -- Scoped digest sentinels model the real trigger-state transition, not full R10 qualification.
 create function private.closure_schema_digest_v5_139() returns text language sql as $$select 'fixture-schema'$$;
 create function private.closure_erasure_program_digest_v5() returns text language sql as
 $$select 'fixture-erasure:'||tgenabled::text from pg_trigger where tgrelid='public.notification_deliveries'::regclass and tgname='trg_wake_push_on_delivery'$$;
 create function private.closure_source_digest_v5() returns text language sql as $$select 'fixture-source:'||private.closure_erasure_program_digest_v5()$$;
 `);
 const historical=fs.readFileSync(path.join(root,'scripts/bootstrap/production-taxonomy-cron-dormant-20261110.sql'),'utf8').match(/\$cmd\$([\s\S]*?)\$cmd\$/)[1];
 for(const job of capture.lab.jobs){
  const command=job.safe_command.startsWith('[redacted:')?historical:job.safe_command;
  assert.equal(md5(command),job.command_md5);
  await db.query('insert into cron.job(jobid,jobname,schedule,command,active) values($1,$2,$3,$4,$5)',[job.jobid,job.jobname,job.schedule,command,job.active]);
 }
 await db.query('insert into private.marketplace_config values($1,$2)', ['match_v1_dispatch',capture.seal.matching_config]);
 for(const pin of capture.seal.routines){
  const signature=pin.signature.includes('.')?pin.signature:'public.'+pin.signature;
  await db.exec(source(signature.split('(')[0]));
  const kind=pin.kind==='p'?'PROCEDURE':'FUNCTION';
  await db.exec(`REVOKE ALL ON ${kind} ${signature} FROM PUBLIC,anon,authenticated,service_role;`);
  for(const match of pin.acl.matchAll(/([^=,{}]+)=X\/[^,}]+/g))await db.exec(`GRANT EXECUTE ON ${kind} ${signature} TO ${match[1]};`);
 }
 await db.exec(capture.lab.push_trigger[0].definition+';');
 return db;
}
test('scheduler mutations use supported APIs; no direct managed Cron writes or credential literals',()=>{
 for(const [name,statement] of Object.entries(sql)){
  assert.doesNotMatch(statement,/LOCK\s+TABLE\s+cron\.job|(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+cron\.job\b/i,name);
  assert.doesNotMatch(statement,/GRANT\b|ALTER\s+.*OWNER\s+TO|vault\.(?:create_secret|update_secret)/i,name);
  if(name.includes('forward')||name.includes('rollback'))assert.match(statement,/uskoci:lab-runtime-jobs:20261211/,name);
 }
 assert.match(sql['database-forward'],/'call private\.dispatch_drain_v1\(\)'/);
 assert.match(sql['database-forward'],/DISABLE TRIGGER trg_wake_push_on_delivery/);
 assert.match(sql['workers-forward'],/ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED/);
 assert.match(sql['workers-rollback'],/DISABLE TRIGGER trg_wake_push_on_delivery/);
 assert.equal(sql['database-native-rehearsal'],sql['database-forward'].replace(/COMMIT;\n$/,'ROLLBACK;\n'));
});
test('exact generated control-plane SQL transitions safely and rejects false readiness',async t=>{
 const db=await fixture();
 try{
  await t.test('exact captured preimage and native-rehearsal end at unchanged baseline',async()=>{
   await run(db,sql['database-preflight']);await run(db,sql['database-native-rehearsal']);await run(db,sql['database-preflight']);
   assert.equal((await db.query('select count(*)::int n from cron.job where active')).rows[0].n,0);
  });
  await t.test('DB activation restores dispatch/expiry/cleanup and closes instant push independently of keys',async()=>{
   await run(db,sql['database-forward']);await run(db,sql['database-readback']);
   const names=(await db.query('select jobname from cron.job where active order by jobname')).rows.map(r=>r.jobname);
   assert.deepEqual(names,['uskoci_cron_log_cleanup','uskoci_dispatch_drain','uskoci_marketplace_tick']);
   assert.equal((await db.query("select tgenabled from pg_trigger where tgname='trg_wake_push_on_delivery'")).rows[0].tgenabled,'D');
   assert.equal((await db.query('select count(*)::int n from net.http_request_queue')).rows[0].n,0);
   await rejected(db,sql['database-forward'],/ORIGINAL_STATE_MISMATCH/);
  });
  await t.test('workers refuse missing key, publishable key, absent/disabled/stale observation',async()=>{
   await rejected(db,sql['workers-forward'],/SERVER_WORKER_KEY_REQUIRED/);
   await db.exec("insert into vault.secrets values('uskoci_edge_worker_key','sb_publishable_fixture_not_a_server_key');");
   await rejected(db,sql['workers-forward'],/SERVER_WORKER_KEY_REQUIRED/);
   await db.exec("update vault.secrets set fixture_value='sb_secret_fixture_only_not_a_real_key' where name='uskoci_edge_worker_key';");
   await rejected(db,sql['workers-forward'],/ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED/);
   await db.exec("insert into private.push_runtime_readiness values(true,'PRE_V3_PUSH_READINESS_V1','PROBE_DISABLED',now(),null);");
   await rejected(db,sql['workers-forward'],/ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED/);
   await db.exec("update private.push_runtime_readiness set observation='PROBE_ENABLED',observed_at=now()-interval '6 minutes';");
   await rejected(db,sql['workers-forward'],/ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED/);
  });
  await t.test('a simulated fresh observation unlocks both paths; rollback disables periodic and instant wake',async()=>{
   await db.exec("update private.push_runtime_readiness set observed_at=now();");
   await run(db,sql['workers-forward']);await run(db,sql['workers-readback']);
   assert.equal((await db.query("select tgenabled from pg_trigger where tgname='trg_wake_push_on_delivery'")).rows[0].tgenabled,'O');
   assert.equal((await db.query("select active from cron.job where jobname='uskoci_edge_workers'")).rows[0].active,true);
   await run(db,sql['workers-rollback']);await run(db,sql['database-readback']);
   assert.equal((await db.query("select tgenabled from pg_trigger where tgname='trg_wake_push_on_delivery'")).rows[0].tgenabled,'D');
  });
  await t.test('database rollback requires key removal and preserves unmodified legacy job commands',async()=>{
   await rejected(db,sql['database-rollback'],/WORKER_KEY_MUST_BE_ABSENT/);
   await db.exec("delete from vault.secrets where name='uskoci_edge_worker_key';");
   await run(db,sql['database-rollback']);await run(db,sql['database-preflight']);
   assert.equal((await db.query('select count(*)::int n from cron.job')).rows[0].n,3);
  });
 }finally{await db.close();}
});
