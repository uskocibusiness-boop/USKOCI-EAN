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
