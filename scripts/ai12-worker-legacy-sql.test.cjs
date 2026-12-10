'use strict';
// AI-12 source-only SQL qualification. Real pre/post function definitions;
// the surrounding geography dependencies are explicit stand-ins. No hosted DB.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const read=name=>fs.readFileSync(path.join(__dirname,'sql',name),'utf8');
const candidate=read('ai12_retired_worker_profile_fields.candidate.sql');
const rollback=read('ai12_retired_worker_profile_fields.rollback.sql');
function definition(file,name){
  const start=file.indexOf('CREATE OR REPLACE FUNCTION '+name+'(');
  assert.ok(start>=0,'actual routine '+name);
  const end=file.indexOf('$function$;',start);
  assert.ok(end>start);
  return file.slice(start,end+'$function$;'.length);
}
const pre=definition(rollback,'private.worker_ai_patch'),post=definition(candidate,'private.worker_ai_patch');
const writer=definition(candidate,'public.rpc_save_worker_availability');
const md5=value=>crypto.createHash('md5').update(value.slice(0,-1)+'\n','utf8').digest('hex');
const base={displayName:'Milan',bio:'Stari opis',skills:['Lektura'],location:{operatingCountryCode:'RS',city:'Novi Sad',radiusKm:20,approximatePosition:null},workAreas:[],tools:['istorijski podatak'],vehicles:[],licenses:[],teamCapacity:1,availability:{timezone:'Europe/Belgrade',availableNow:false,rules:[],windows:[]}};
async function database(){
 const d=new PGlite();
 await d.exec("create schema private; create schema extensions; create function extensions.gen_random_uuid() returns uuid language sql as $$ select pg_catalog.gen_random_uuid() $$;"+
 " create function private.validate_worker_areas_v1(v jsonb) returns jsonb language plpgsql as $$ begin if jsonb_typeof(v) is distinct from 'array' then raise exception 'AREA_FIXTURE_INVALID' using errcode='22023'; end if; return v; end $$;"+
 " create function private.require_location_country(v jsonb) returns void language plpgsql as $$ begin if v is distinct from '\"RS\"'::jsonb then raise exception 'COUNTRY_FIXTURE_INVALID' using errcode='22023'; end if; end $$;"+
 " create function private.normalize_worker_ai_availability(pid uuid,aid uuid,v jsonb) returns jsonb language sql as $$ select v $$;");
 return d;
}
const apply=async(d,patch,manual=false)=>(await d.query('select private.worker_ai_patch($1::jsonb,$2::jsonb,null,null,$3) result',[JSON.stringify(base),JSON.stringify(patch),manual])).rows[0].result;
test('AI-12 SQL exact draft pre/post definitions match recorded DEV and candidate hashes',()=>{
 assert.equal(md5(pre),'be02113a7793650154d3879aabf05dc1');
 assert.equal(md5(post),'8535434122e3f35070bdeb7b485c6f7d');
 assert.equal(md5(writer),'e86abfee414e3ef314a5d68574b76067');
});
test('AI-12 SQL active facts retain byte-equivalent JSON semantics after retirement',async()=>{
 const d=await database();
 try{
   const cases=[{}, {displayName:'  Novi naziv  ',bio:'  Radim lekturu.  '},{skills:['Lektura','Prevođenje']},{location:{city:'Beograd'}},{location:{radiusKm:30}},{workAreas:[{kind:'CITY',city:'Novi Sad'}]}];
   await d.exec(pre);const old=[];
   for(const patch of cases)old.push(await apply(d,patch));
   await d.exec(post);
   for(let i=0;i<cases.length;i++){
     const value=await apply(d,cases[i]);assert.deepEqual(value,old[i]);
     for(const key of ['tools','vehicles','licenses','teamCapacity','availability'])assert.deepEqual(value[key],base[key]);
   }
 }finally{await d.close()}
});
test('AI-12 SQL obsolete modifications fail closed; existing fields remain unchanged',async()=>{
 const d=await database();
 try{
   await d.exec(pre);
   assert.equal((await apply(d,{availability:{availableNow:true}})).availability.availableNow,true);
   assert.equal((await apply(d,{teamCapacity:2})).teamCapacity,2);
   assert.deepEqual((await apply(d,{licenses:['legacy']})).licenses,['legacy']);
   await d.exec(post);
   for(const patch of [{availability:{availableNow:true}},{teamCapacity:2},{licenses:['legacy']},{tools:[]},{vehicles:[]},{unknown:'x'}]){
     await assert.rejects(apply(d,patch),{code:'22023'});
     await assert.rejects(apply(d,patch,true),{code:'22023'});
   }
   assert.deepEqual(await apply(d,{}),base);
   await d.exec(writer);
   await assert.rejects(d.query('select public.rpc_save_worker_availability(null,null)'),{code:'55000',message:'WORKER_AVAILABILITY_RETIRED'});
 }finally{await d.close()}
});
test('AI-12 SQL keeps input, location and manual-area safety boundaries',async()=>{
 const d=await database();
 try{
   await d.exec(post);
   for(const patch of [{bio:7},{displayName:'a\u0001b'},{skills:['']},{location:{radiusKm:0}},{location:{operatingCountryCode:'XX'}},{location:{approximatePosition:{latitude:45.25,longitude:19.84}}},{workAreas:{}}]){
     await assert.rejects(apply(d,patch),{code:'22023'});
   }
   await assert.rejects(apply(d,{workAreas:[]},true),{code:'22023'});
   const fixed=await apply(d,{location:{approximatePosition:{latitude:45.25,longitude:19.84}}},true);
   assert.deepEqual(fixed.location.approximatePosition,{latitude:45.25,longitude:19.84});
 }finally{await d.close()}
});
test('AI-12 SQL specimen intentionally refuses direct execution inside the transaction',async()=>{
 const guard=candidate.match(/DO \$ai12_source_only\$[\s\S]*?\$ai12_source_only\$;/)?.[0];
 assert.ok(guard&&candidate.indexOf('BEGIN;')<candidate.indexOf(guard));
 const d=new PGlite();
 try{
   await d.exec('BEGIN;');
   await assert.rejects(d.exec(guard),/AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED/);
   await assert.rejects(d.exec('CREATE TABLE public.ai12_guard_probe(id integer)'),{code:'25P02'});
   await d.exec('ROLLBACK;');
   assert.equal((await d.query("select to_regclass('public.ai12_guard_probe') as v")).rows[0].v,null);
 }finally{await d.close()}
});

test('AI-12 manual RPC source preserves pre/post hash and closes the parallel profile-fact patch',async()=>{
 const prior=definition(rollback,'public.rpc_patch_worker_ai');
 const narrowed=definition(candidate,'public.rpc_patch_worker_ai');
 assert.equal(md5(prior),'5984312022e3362d53c07dcb67d06c3e');
 assert.equal(md5(narrowed),'a06686ee34ffd31efdf2904f3559c8a8');
 const d=await database();
 const account='00000000-0000-4000-8000-000000000001',conv='00000000-0000-4000-8000-000000000002',profile='00000000-0000-4000-8000-000000000003';
 try{
   await d.exec(`create schema auth;
   create function auth.uid() returns uuid language sql as $$select nullif(current_setting('app.test_user',true),'')::uuid$$;
   create function private.closure_assert_open(uuid) returns void language plpgsql as $$begin return; end$$;
   create function private.worker_ai_source_hash(uuid) returns text language sql as $$select 'source'::text$$;
   create table private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,safety text,revision integer,base_hash text,candidate jsonb,provider_capacity_draft jsonb);
   create table public.ai_conversations(id uuid,status text);
   create table private.worker_ai_turns(conversation_id uuid,state text);
   create function private.worker_provider_capacity_draft_next_v1(jsonb,jsonb,jsonb,jsonb,text) returns jsonb language sql as $$select $1$$;
   create function private.worker_ai_document(uuid) returns jsonb language sql as $$select candidate from private.worker_ai_sessions where conversation_id=$1$$;`);
   await d.query('insert into private.worker_ai_sessions values ($1,$2,$3,\'ALLOW\',1,\'source\',$4::jsonb,\'{}\')',[conv,account,profile,JSON.stringify(base)]);
   await d.query("insert into public.ai_conversations values ($1,'OPEN')",[conv]);
   await d.query("select set_config('app.test_user',$1,false)",[account]);
   await d.exec(post);
   await d.exec(narrowed);
   const call=(patch,rev=1)=>d.query('select public.rpc_patch_worker_ai($1::uuid,$2,$3::jsonb) result',[conv,rev,JSON.stringify(patch)]);
   for(const patch of [{},{bio:'new'},{skills:['x']},{location:{city:'Beograd'}},{workAreas:[]},{displayName:'M',bio:'new'},{displayName:' '},{displayName:7},[],null]){
     await assert.rejects(call(patch),{code:'22023'});
   }
   assert.deepEqual((await d.query('select candidate,revision from private.worker_ai_sessions')).rows[0],{candidate:base,revision:1});
   await assert.rejects(call({displayName:'Novo'},0),{code:'PT409'});
   await d.query("insert into private.worker_ai_turns values ($1,'PROCESSING')",[conv]);
   await assert.rejects(call({displayName:'Novo'}),{code:'55000'});
   await d.exec('delete from private.worker_ai_turns');
   await d.query("select set_config('app.test_user',$1,false)",[profile]);
   await assert.rejects(call({displayName:'Novo'}),{code:'42501'});
   await d.query("select set_config('app.test_user',$1,false)",[account]);
   assert.deepEqual((await call({displayName:'Novo'})).rows[0].result,{...base,displayName:'Novo'});
   assert.equal((await d.query('select revision from private.worker_ai_sessions')).rows[0].revision,2);
   // Service-only underlying patch retains legitimate AI facts.
   assert.equal((await apply(d,{bio:'Novi opis'})).bio,'Novi opis');
 }finally{await d.close()}
});

test('AI-12.12 three private retired routines: exact preimages, restrictive drops and rollback order',()=>{
 const snapshot=JSON.parse(read('ai12_retirement_dev_preimage_20261207.json'));
 const drop=read('ai12_dead_private_routines.candidate.sql'), undo=read('ai12_dead_private_routines.rollback.sql');
 assert.deepEqual(snapshot.targets.map(x=>x.name),['expire_urgent','schedule_fit','worker_available_periods']);
 for(const row of snapshot.targets){
  assert.equal(crypto.createHash('md5').update(row.def).digest('hex'),row.md5);
  assert.equal(row.acl,'{postgres=X/postgres}');
  assert.ok(drop.includes('DROP FUNCTION '+row.signature+' RESTRICT;'));
  assert.ok(drop.includes(row.md5));
  assert.ok(undo.includes(row.def.trimEnd()+';'));
  assert.ok(undo.includes('REVOKE ALL ON FUNCTION '+row.signature+' FROM PUBLIC, anon, authenticated, service_role;'));
 }
 assert.ok(drop.indexOf('DROP FUNCTION private.schedule_fit(')<drop.indexOf('DROP FUNCTION private.worker_available_periods('));
 assert.ok(undo.indexOf('CREATE OR REPLACE FUNCTION private.worker_available_periods(')<undo.indexOf('CREATE OR REPLACE FUNCTION private.schedule_fit('));
 for(const s of [drop,undo])assert.ok(s.indexOf('AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED')<s.indexOf('COMMIT;'));
 assert.doesNotMatch(drop,/DROP FUNCTION private\.(worker_need_time_tier_v1|worker_calendar_conflict|guard_urgent_need|guard_availability_timezone)/);
});

test('AI-12.14 retired permanent team-capacity writer cannot mutate an owned profile; legal capacity remains separate',async()=>{
 const old=definition(rollback,'public.rpc_save_worker_capacity'), closed=definition(candidate,'public.rpc_save_worker_capacity');
 assert.equal(md5(old),'890754e50d39dc80e1f147a6d4037423');assert.equal(md5(closed),'6d9b532c25c672c715722844bf8fcbd5');
 assert.ok(candidate.includes('{postgres=X/postgres,service_role=X/postgres}'));assert.ok(rollback.includes('{postgres=X/postgres,service_role=X/postgres}'));
 const d=await database();
 try{
   await d.exec("create table public.app_profiles(id uuid,team_capacity integer); insert into public.app_profiles values ('00000000-0000-4000-8000-000000000001',3);");
   await d.exec(closed);
   for(const value of [null,1,2,50,{teamCapacity:4}])await assert.rejects(d.query('select public.rpc_save_worker_capacity($1,$2::jsonb)',['a'.repeat(64),JSON.stringify(value)]),{code:'55000',message:'WORKER_TEAM_CAPACITY_RETIRED'});
   assert.deepEqual((await d.query('select team_capacity from public.app_profiles')).rows,[{team_capacity:3}]);
   const guard=rollback.match(/DO \$ai12_source_only\$[\s\S]*?\$ai12_source_only\$;/)?.[0];
   assert.ok(guard&&rollback.indexOf('BEGIN;')<rollback.indexOf(guard));
   await d.exec('BEGIN;'); await assert.rejects(d.exec(guard),/AI12_SOURCE_ONLY_R10_REVIEW_REQUIRED/);
   await d.exec('ROLLBACK;');
 }finally{await d.close()}
});


test('integral candidate postimages do not restore retired availability or urgency routines',()=>{
 const snapshot=JSON.parse(read('ai12_ai16_integral_dev_preimage_20261207.json'));
 const obsolete=/\b(?:normalize_worker_ai_availability|expire_urgent|schedule_fit|worker_available_periods)\s*\(/i;
 let checked=0;
 for(const file of snapshot.candidates){
  const sql=fs.readFileSync(path.join(__dirname,'..',file),'utf8');
  // Scan concrete CREATE function bodies, not the preimage/drop/rollback guards.
  // This is a supplemental dependency check; dynamic patches and full DB execution
  // remain covered separately and are still required before deployment.
  const definitions=[...sql.matchAll(/\bCREATE(?: OR REPLACE)? FUNCTION\s+([a-z_][a-z_0-9.]+)\s*\([\s\S]*?\bAS\s+(\$[a-z_0-9]*\$)([\s\S]*?)\2\s*;/gi)];
  if(!file.endsWith('ai12_dead_private_routines.candidate.sql'))assert.ok(definitions.length,file);
  for(const [,name,,body] of definitions){
   assert.doesNotMatch(body,obsolete,file+' '+name);
   checked++;
  }
 }
 assert.ok(checked>=61,'must inspect the concrete candidate function bodies');
});

test('AI12 cleanup postimages are the exact guarded inputs of the three superseding V2 writers',()=>{
 for(const [name,signature,next] of [
  ['public.rpc_save_worker_ai_review','public.rpc_save_worker_ai_review(uuid,text,uuid)','ai15_worker_save_v2.candidate.sql'],
  ['public.rpc_prepare_worker_ai_review_taxonomy','public.rpc_prepare_worker_ai_review_taxonomy(uuid,integer,boolean)','ai16_owned_review_prepare_v2.candidate.sql'],
  ['public.rpc_prepare_worker_ai_review_taxonomy_confirmed','public.rpc_prepare_worker_ai_review_taxonomy_confirmed(uuid,integer,boolean,jsonb)','ai16_owned_review_prepare_v2.candidate.sql'],
 ]){
  const postimage=md5(definition(candidate,name));
  const guard="md5(pg_get_functiondef('"+signature+"'::regprocedure)) IS DISTINCT FROM '"+postimage+"'";
  assert.ok(candidate.includes(guard),signature+' AI12 exact postimage');
  assert.ok(read(next).includes(guard),signature+' successor must require the exact cleaned postimage');
  assert.doesNotMatch(definition(read(next),name),/\b(?:normalize_worker_ai_availability|expire_urgent|schedule_fit|worker_available_periods)\s*\(/i);
 }
});
