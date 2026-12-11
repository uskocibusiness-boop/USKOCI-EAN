'use strict';
// The actual native-probe helper must satisfy the real existing activation
// trigger for both one and several occupied places. This is a fixture check;
// publication/selection and hosted native execution keep separate evidence.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const root=path.resolve(__dirname,'..');
const probe=fs.readFileSync(path.join(__dirname,'lab/group-media-20261211/behavioral-probe.sql'),'utf8');
const helper=probe.match(/CREATE FUNCTION pg_temp\.group_media_add_member[\s\S]*?\$f\$;/)[0];
const guard=fs.readFileSync(path.join(root,'supabase/schema/current/private.require_connection_activation_for_new_agreement__74b1bd18b51ade3d.sql'),'utf8');
const R='00000000-0000-4000-8000-00000000bb01',W1='00000000-0000-4000-8000-00000000bb02',W2='00000000-0000-4000-8000-00000000bb03';
test('native group fixture binds activation units to the actual selected headcount without weakening the trigger',async()=>{
 const db=new PGlite();try{
  await db.exec(`create schema private;create schema extensions;create temp table group_media_probe(name text,doc jsonb);
   create function extensions.digest(t text,alg text)returns bytea language sql as $$select sha256(convert_to(t,'UTF8'))$$;
   create table public.app_profiles(id uuid default gen_random_uuid(),account_id uuid,kind text);
   insert into public.app_profiles(account_id,kind)values('${R}','REQUESTER'),('${W1}','WORKER'),('${W2}','WORKER');
   create table public.marketplace_responses(id uuid,need_id uuid,worker_account_id uuid,worker_profile_id uuid,response_kind text,status text,submitted_against_need_revision int,price_rsd numeric,price_basis text,covered_slots int);
   create table public.marketplace_response_versions(response_id uuid,version int,need_revision int,price_rsd numeric,covered_slots int,content_hash text,price_basis text);
   create table public.need_selections(id uuid,need_id uuid,need_revision int,selected_by_account_id uuid,client_request_id text,covered_slots int,response_id uuid,worker_account_id uuid,worker_profile_id uuid,selection_mode text);
   create table public.agreements(id uuid,need_id uuid,selection_id uuid,selected_response_id uuid,requester_account_id uuid,requester_profile_id uuid,worker_account_id uuid,worker_profile_id uuid,current_version int,status text);
   create table public.agreement_versions(agreement_id uuid,version int,status text,terms jsonb,content_hash text,created_by_account_id uuid);
   create table public.agreement_execution(agreement_id uuid,agreement_version int,mode text,state text);
   create table private.connection_policy_versions(policy_key text,version int,policy_snapshot jsonb,beneficiary_role text,activation_reason text,charge_mode text,unit_basis text,platform_cost_rsd numeric);
   insert into private.connection_policy_versions values('REQUESTER_SELECTION_V1',1,'{}','REQUESTER','SELECTION','PROMOTIONAL_FREE','HEADCOUNT',0);
   create table private.connection_activations(requester_account_id uuid,beneficiary_account_id uuid,client_request_id text,request_hash text,policy_key text,policy_version int,policy_snapshot jsonb,activation_reason text,need_id uuid,need_revision int,selection_id uuid,agreement_id uuid,response_id uuid,response_version int,response_content_hash text,worker_account_id uuid,worker_profile_id uuid,units int,platform_cost_rsd numeric,state text);
  `);
  await db.exec(guard+';'+helper);
  await db.exec('create constraint trigger activation after insert on public.agreements deferrable initially deferred for each row execute function private.require_connection_activation_for_new_agreement();');
  await db.exec('begin');
  await db.query('select pg_temp.group_media_add_member($1,2),pg_temp.group_media_add_member($2,1)',[W1,W2]);
  await db.exec('set constraints all immediate');
  assert.deepEqual((await db.query('select a.units,s.covered_slots from private.connection_activations a join public.need_selections s on s.id=a.selection_id order by a.units')).rows,[{units:1,covered_slots:1},{units:2,covered_slots:2}]);
  await db.exec('rollback');
  const bad=helper.replace('CREATE FUNCTION','CREATE OR REPLACE FUNCTION').replace("worker,worker_profile,slots,0,'SATISFIED'","worker,worker_profile,1,0,'SATISFIED'");
  assert.notEqual(bad,helper);await db.exec(bad);await db.exec('begin');
  await db.query('select pg_temp.group_media_add_member($1,2)',[W1]);
  await assert.rejects(db.exec('set constraints all immediate'),error=>error.message==='CONNECTION_ACTIVATION_REQUIRED'&&error.detail==='activation_binding_mismatch');
  await db.exec('rollback');
 }finally{await db.close();}
});
