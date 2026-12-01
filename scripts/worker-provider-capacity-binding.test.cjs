'use strict';
// Isolated SQL candidate proof with synthetic rows; not live DEV or Android.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const {pgcrypto}=require('@electric-sql/pglite/contrib/pgcrypto');
const source=fs.readFileSync(path.join(__dirname,'sql/worker_provider_capacity_binding_candidate.sql'),'utf8');
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const A=id(1),P=id(2),R=id(3),K=id(4),C=id(5),D=id(6);
const row=(service,categoryId,capacity,previousRevision=0)=>({service,categoryId,capacity,previousRevision});
async function fixture(){
 const db=new PGlite({extensions:{pgcrypto}});
 await db.exec(`
 create schema private;create schema extensions;create extension pgcrypto with schema extensions;
 create role anon;create role authenticated;create role service_role;
 create table private.worker_ai_reviews(id uuid primary key,account_id uuid,base_hash text,envelope jsonb,created_at timestamptz,expires_at timestamptz);
 create table private.worker_ai_saves(review_id uuid primary key,account_id uuid,client_request_id uuid,receipt jsonb,created_at timestamptz);
 create table private.work_taxonomy_review_batches_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,purpose text,result jsonb,plans jsonb,review_digest text,catalog_version bigint);
 create table private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,result jsonb,primary key(owner_account_id,request_key));
 create table private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,revision int,previous_revision int,client_request_id uuid,declared_at timestamptz,primary key(account_id,revision),unique(account_id,client_request_id),check(capacity in ('PRIVATE','BUSINESS')));
 create table private.fixture_services(account_id uuid,category_id uuid);
 create function private.provider_service_categories_v1(a uuid) returns table(category_id uuid,label text) language sql stable as $$select category_id,'fixture' from private.fixture_services where account_id=a$$;
 `);
 await db.exec(source);
 await db.query('insert into private.fixture_services values($1,$2),($1,$3)',[A,C,D]);
 const seed=async(rows,options={})=>{
  const skills=options.skills??['Krečenje','Časovi'];
  const plans=options.plans??[{service:'Krečenje',categoryId:C,action:'REUSE_EXISTING',mode:'ON_SITE'},{service:'Časovi',categoryId:D,action:'REUSE_EXISTING',mode:'REMOTE'}];
  const e={reviewId:R,accountId:A,profileId:P,classificationState:'READY',canAccept:true,profile:{skills},classificationCandidates:plans,...(options.legacy?{}:{providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',reviewedProviderCapacities:rows})};
  const digest=(await db.query("select encode(extensions.digest(($1::jsonb||jsonb_build_object('baseHash','base'))::text,'sha256'),'hex') as value",[JSON.stringify(e)])).rows[0].value;
  e.displayedContentDigest=options.badDigest?'bad':digest;
  await db.query("insert into private.worker_ai_reviews values($1,$2,'base',$3,now()-interval '2 minutes',now()+interval '2 minutes')",[R,A,JSON.stringify(e)]);
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,$4,now()-interval '1 minute')",[R,A,K,JSON.stringify({profileId:P,accountId:A,reviewId:R,saved:true,authoritative:true,profileStatus:'ACTIVE'})]);
  await db.query("insert into private.work_taxonomy_review_batches_v1 values($1,$2,$3,'WORKER_CAPABILITY',$4,$5,$6,1)",[A,K,R,JSON.stringify({status:'COMMITTED',items:options.items??plans}),JSON.stringify(plans),e.displayedContentDigest]);
 };
 const bind=()=>db.query('insert into private.work_taxonomy_worker_bindings_v1 values($1,$2,$3,$4,1,$5)',[A,K,R,P,JSON.stringify({status:'BOUND_WORKER_SERVICES',workerProfileId:P})]);
 const declarations=async()=>(await db.query('select category_id,capacity,revision,previous_revision from private.provider_capacity_declarations_v1 order by revision')).rows;
 const prior=()=>db.query("insert into private.provider_capacity_declarations_v1 values($1,$2,'PRIVATE',1,0,$3,now()-interval '1 day')",[A,C,id(9)]);
 return {db,seed,bind,declarations,prior};
}
const run=(name,fn)=>test(name,async()=>{const f=await fixture();try{await fn(f)}finally{await f.db.close()}});
run('two services commit independent declarations with global monotonic versions',async f=>{
 await f.seed([row('Krečenje',C,'PRIVATE'),row('Časovi',D,'BUSINESS')]);await f.bind();
 assert.deepEqual(await f.declarations(),[{category_id:C,capacity:'PRIVATE',revision:1,previous_revision:0},{category_id:D,capacity:'BUSINESS',revision:2,previous_revision:0}]);
});
run('a later bad declaration rolls back the entire binding and every declaration',async f=>{
 await f.seed([row('Krečenje',C,'PRIVATE'),row('Časovi',D,'UNKNOWN')]);await assert.rejects(f.bind(),/CAPACITY_REVIEW_INVALID/);
 assert.deepEqual(await f.declarations(),[]);
 assert.equal((await f.db.query('select count(*)::int n from private.work_taxonomy_worker_bindings_v1')).rows[0].n,0);
});
run('stale review cannot override current service revision',async f=>{
 await f.prior();await f.seed([row('Krečenje',C,'BUSINESS'),row('Časovi',D,'PRIVATE')]);
 await assert.rejects(f.bind(),/PROVIDER_CAPACITY_STALE/);assert.equal((await f.declarations()).length,1);
});
run('unchanged confirmation does not create a new version',async f=>{
 await f.prior();await f.seed([row('Krečenje',C,'PRIVATE',1),row('Časovi',D,'BUSINESS')]);await f.bind();
 assert.deepEqual((await f.declarations()).map(x=>x.revision),[1,2]);
});
run('changed capacity appends revision without altering historic declaration',async f=>{
 await f.prior();await f.seed([row('Krečenje',C,'BUSINESS',1),row('Časovi',D,'PRIVATE')]);await f.bind();
 assert.deepEqual((await f.declarations()).map(x=>[x.capacity,x.previous_revision]),[['PRIVATE',0],['BUSINESS',1],['PRIVATE',0]]);
});
run('wrong canonical identity cannot be confirmed',async f=>{
 await f.seed([row('Krečenje',D,'PRIVATE'),row('Časovi',D,'BUSINESS')]);await assert.rejects(f.bind(),/CAPACITY_CANONICAL_SERVICE_MISMATCH/);assert.deepEqual(await f.declarations(),[]);
});
run('legacy review cannot bind or manufacture a capacity',async f=>{
 await f.seed([],{legacy:true});await assert.rejects(f.bind(),/CAPACITY_REVIEW_REQUIRED/);assert.deepEqual(await f.declarations(),[]);
});
run('digest tampering is rejected',async f=>{
 await f.seed([row('Krečenje',C,'PRIVATE'),row('Časovi',D,'BUSINESS')],{badDigest:true});await assert.rejects(f.bind(),/CAPACITY_REVIEW_INVALID/);
});
run('new category binds only to the committed ID',async f=>{
 const plans=[{service:'Krečenje',action:'CREATE_NEW_BRANCH',mode:'ON_SITE'}];
 await f.seed([row('Krečenje',null,'PRIVATE')],{skills:['Krečenje'],plans,items:[{service:'Krečenje',categoryId:C,mode:'ON_SITE'}]});
 await f.bind();assert.equal((await f.declarations())[0].category_id,C);
});
run('BOTH produces one declaration, not two',async f=>{
 const plans=[{service:'Krečenje',categoryId:C,action:'REUSE_EXISTING',mode:'ON_SITE'},{service:'Krečenje',categoryId:C,action:'REUSE_EXISTING',mode:'REMOTE'}];
 await f.seed([row('Krečenje',C,'PRIVATE')],{skills:['Krečenje'],plans});await f.bind();assert.equal((await f.declarations()).length,1);
});
run('newer confirmed profile prevents delayed old binding',async f=>{
 await f.seed([row('Krečenje',C,'PRIVATE'),row('Časovi',D,'BUSINESS')]);
 await f.db.query("insert into private.worker_ai_saves values($1,$2,$3,$4,now())",[id(12),A,id(13),JSON.stringify({profileId:P})]);
 await assert.rejects(f.bind(),/CAPACITY_NEWER_SAVE_EXISTS/);assert.deepEqual(await f.declarations(),[]);
});

run('application-only declaration is promoted only on signed profile binding',async f=>{
 await f.prior();
 await f.db.query("update private.provider_capacity_declarations_v1 set declaration_scope='APPLICATION' where account_id=$1",[A]);
 await f.seed([row('Krečenje',C,'PRIVATE',1),row('Časovi',D,'BUSINESS')]);await f.bind();
 const scopes=(await f.db.query('select declaration_scope from private.provider_capacity_declarations_v1 where category_id=$1 order by revision',[C])).rows;
 assert.deepEqual(scopes.map(x=>x.declaration_scope),['APPLICATION','PROFILE']);
});


// Execute the real receipt-capacity review/context functions. The fixture models
// only dependencies of these two functions, not the whole Save or marketplace.
test('receipt review accepts only exact owned current snapshot; other services survive',async()=>{
 const db=new PGlite();
 const interview=fs.readFileSync(path.join(__dirname,'sql/worker_provider_capacity_interview_candidate.sql'),'utf8');
 const eligibility=fs.readFileSync(path.join(__dirname,'sql/worker_provider_capacity_eligibility_candidate.sql'),'utf8');
 const extract=(source,signature)=>{const start=source.indexOf(signature);assert.ok(start>=0);const end=source.indexOf('\nREVOKE ALL ON FUNCTION',start);assert.ok(end>start);return source.slice(start,end);};
 const APP=id(30),NEED=id(31),CID=id(32),OTHER=id(33);
 try{
  await db.exec(`create schema private;
   create table private.worker_ai_sessions(account_id uuid,conversation_id uuid,open_request_id uuid,profile_id uuid,candidate jsonb,revision int,provider_capacity_draft jsonb default '[]');
   create table private.worker_ai_turns(conversation_id uuid);
   create table public.marketplace_responses(id uuid,worker_account_id uuid,worker_profile_id uuid,need_id uuid,submitted_against_need_revision int,current_version int,response_kind text,status text,withdrawn_at timestamptz,submitted_at timestamptz);
   create table public.needs(id uuid,revision int,category_id uuid,execution_location_mode text);
   create table private.response_application_snapshots(response_id uuid,response_version int,worker_profile_id uuid,provider_capacity_category_id uuid,provider_capacity_revision int,provider_capacity text);
   create table private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,revision int,declaration_scope text);
   create table private.work_taxonomy_categories(id uuid,label text);
   create table private.fixture_services(account_id uuid,category_id uuid,label text);
   create function private.provider_service_categories_v1(a uuid) returns table(category_id uuid,label text) language sql stable as $$select category_id,label from private.fixture_services where account_id=a$$;
   create function private.worker_ai_service_mode_context_v1(a uuid,c uuid) returns jsonb language sql stable as $$select jsonb_build_object('savedServices',coalesce(jsonb_agg(jsonb_build_object('service',label,'categoryId',category_id)),'[]'::jsonb),'draftServices','[]'::jsonb) from private.fixture_services where account_id=a$$;
   create function private.taxonomy_normalize_v1(v text) returns text language sql immutable as $$select lower(trim(v))$$;
   create function private.validate_worker_areas_v1(v jsonb) returns jsonb language sql immutable as $$select v$$;`);
  const snapStart=eligibility.indexOf('CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(');
  const snapEnd=eligibility.indexOf('$function$;',snapStart)+11;
  assert.ok(snapStart>=0&&snapEnd>snapStart);await db.exec(eligibility.slice(snapStart,snapEnd));
  await db.exec(extract(interview,'CREATE FUNCTION private.worker_provider_capacity_context_v1('));
  await db.exec(extract(interview,'CREATE FUNCTION private.worker_provider_capacity_review_v1('));
  const profile={skills:['Časovi','Krečenje'],displayName:'Fixture',location:{city:'Novi Sad',operatingCountryCode:'RS'},workAreas:[]};
  const doc={profile,classificationState:'READY',missingRequired:[],classificationCandidates:[{service:'Časovi',mode:'REMOTE',categoryId:C,action:'REUSE_EXISTING',reason:`APPLICATION_SERVICE:${APP}:2`},{service:'Krečenje',mode:'ON_SITE',categoryId:D,action:'REUSE_EXISTING',reason:'PRESERVE_CONFIRMED_SERVICE'}],reviewedServiceModes:[{service:'Časovi',mode:'REMOTE'},{service:'Krečenje',mode:'ON_SITE'}]};
  await db.query('insert into private.worker_ai_sessions(account_id,conversation_id,open_request_id,profile_id,candidate,revision) values($1,$2,$3,$4,$5,1)',[A,CID,APP,P,JSON.stringify(profile)]);
  await db.query("insert into public.marketplace_responses values($1,$2,$3,$4,1,2,'OFFER','SUBMITTED',null,now())",[APP,A,P,NEED]);
  await db.query("insert into public.needs values($1,1,$2,'REMOTE')",[NEED,C]);
  await db.query("insert into private.response_application_snapshots values($1,2,$2,$3,1,'PRIVATE')",[APP,P,C]);
  await db.query("insert into private.provider_capacity_declarations_v1 values($1,$2,'PRIVATE',1,'APPLICATION'),($1,$3,'BUSINESS',2,'PROFILE')",[A,C,D]);
  await db.query("insert into private.work_taxonomy_categories values($1,'Časovi'),($2,'Krečenje')",[C,D]);
  await db.query("insert into private.fixture_services values($1,$2,'Krečenje')",[A,D]);
  const review=async(d=doc)=>(await db.query('select private.worker_provider_capacity_review_v1($1,$2,$3::jsonb) as v',[A,CID,JSON.stringify(d)])).rows[0].v;
  const accepted=await review();assert.equal(accepted.canAccept,true);assert.deepEqual(accepted.reviewedProviderCapacities,[row('Časovi',C,'PRIVATE',1),row('Krečenje',D,'BUSINESS',2)]);
  const blocked=async(d=doc)=>{const v=await review(d);assert.equal(v.canAccept,false);assert.equal(v.reviewedProviderCapacities.find(x=>x.service==='Časovi')?.capacity,'UNKNOWN');assert.equal(v.reviewedProviderCapacities.find(x=>x.service==='Krečenje')?.capacity,'BUSINESS');};
  const withReason=reason=>({...doc,classificationCandidates:[{...doc.classificationCandidates[0],reason},doc.classificationCandidates[1]]});
  await blocked(withReason(`APPLICATION_SERVICE:${APP}:1`));await blocked(withReason(`APPLICATION_SERVICE:${OTHER}:2`));await blocked(withReason('PRESERVE_CONFIRMED_SERVICE'));
  await db.query('update public.marketplace_responses set current_version=3');await blocked();await db.query('update public.marketplace_responses set current_version=2');
  await db.query('update public.needs set revision=2');await blocked();await db.query('update public.needs set revision=1');
  await db.query('update private.response_application_snapshots set worker_profile_id=$1',[OTHER]);await blocked();await db.query('update private.response_application_snapshots set worker_profile_id=$1',[P]);
  await db.query('insert into private.worker_ai_turns values($1)',[CID]);await blocked();await db.exec('delete from private.worker_ai_turns');
  await db.query("insert into private.provider_capacity_declarations_v1 values($1,$2,'BUSINESS',3,'APPLICATION')",[A,C]);await blocked();
  assert.equal((await db.query('select count(*)::int n from private.provider_capacity_declarations_v1')).rows[0].n,3);
 }finally{await db.close()}
});

// Old installed clients may still read declarations: application-only rows
// must remain distinct even when the category exists in their current profile.
test('legacy service declaration reader never exposes application-only status as profile status',async()=>{
 const db=new PGlite();
 try{
  await db.exec(`create schema private;
    create table private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,revision int,declared_at timestamptz default now(),declaration_scope text);
    create table private.fixture_services(account_id uuid,category_id uuid,label text);
    create function private.provider_service_categories_v1(a uuid) returns table(category_id uuid,label text) language sql stable as $$select category_id,label from private.fixture_services where account_id=a$$;
    create function private.provider_capacity_actor_v1() returns uuid language sql stable as $$select '${A}'::uuid$$;`);
  const eligibility=fs.readFileSync(path.join(__dirname,'sql/worker_provider_capacity_eligibility_candidate.sql'),'utf8');
  const start=eligibility.indexOf('CREATE OR REPLACE FUNCTION public.rpc_list_my_service_capacity_v1()');
  const end=eligibility.indexOf('END $legacy_capacity_reader$;',start)+'END $legacy_capacity_reader$;'.length;
  assert.ok(start>=0&&end>start);await db.exec(eligibility.slice(start,end));
  await db.query("insert into private.fixture_services values($1,$2,'Časovi'),($1,$3,'Krečenje')",[A,C,D]);
  await db.query("insert into private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,declaration_scope) values($1,$2,'PRIVATE',1,'APPLICATION'),($1,$3,'BUSINESS',2,'PROFILE'),($1,$3,'PRIVATE',3,'APPLICATION')",[A,C,D]);
  const result=(await db.query('select public.rpc_list_my_service_capacity_v1() as v')).rows[0].v;
  assert.deepEqual(result.services.map(x=>[x.categoryId,x.capacity,x.revision]),[[C,'UNKNOWN',0],[D,'BUSINESS',2]].sort((x,y)=>result.services.findIndex(s=>s.categoryId===x[0])-result.services.findIndex(s=>s.categoryId===y[0])));
 }finally{await db.close()}
});
