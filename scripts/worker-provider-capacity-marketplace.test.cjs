'use strict';
// Actual release-pinned submit/readback/stale/select SQL, on the existing R07
// fixture. Auth, matcher, closure and contact dependencies are explicit stubs.
// This is not hosted Auth, concurrent PG17, or Android acceptance.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{randomUUID}=require('node:crypto');
const {createPriceFixture}=require('./r07-price-fixture.cjs');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const source=load('worker_provider_capacity_eligibility_candidate.sql');
const pre=JSON.parse(load('worker_provider_capacity_release_20261130.preimage.json'));
const cat='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',other='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
async function fixture(){
 const f=await createPriceFixture();try{
 await f.db.exec(f.candidate);
 await f.db.exec(`create schema rls_private;
 create function rls_private.viewer_block_counterparties() returns uuid[] language sql stable as $$select '{}'::uuid[]$$;
 create function private.closure_assert_open(uuid) returns void language plpgsql as $$begin end$$;
 create function private.text_has_contact_v1(text) returns boolean language sql immutable as $$select false$$;
 create function private.worker_saved_areas_v1(uuid) returns jsonb language sql stable as $$select '[]'::jsonb$$;
 create function private.validate_worker_areas_v1(jsonb) returns jsonb language sql immutable as $$select $1$$;
 create table private.fixture_services(account_id uuid,category_id uuid,label text);
 create function private.provider_service_categories_v1(a uuid) returns table(category_id uuid,label text) language sql stable as $$select category_id,label from private.fixture_services where account_id=a$$;
 create function private.provider_capacity_actor_v1() returns uuid language sql stable as $$select auth.uid()$$;
 create table private.provider_capacity_declarations_v1(account_id uuid not null, revision int not null check(revision>0), capacity text not null check(capacity in ('PRIVATE','BUSINESS')),client_request_id uuid not null,declared_at timestamptz not null default clock_timestamp(),category_id uuid,previous_revision int check(previous_revision>=0 and previous_revision<revision),declaration_scope text not null default 'PROFILE' check(declaration_scope in ('PROFILE','APPLICATION')),primary key(account_id,revision),unique(account_id,client_request_id));
 alter table private.response_application_snapshots add column provider_capacity text check(provider_capacity in ('PRIVATE','BUSINESS')),add column provider_capacity_revision int,add column provider_capacity_category_id uuid;
 `);
 const sigs=['public.rpc_submit_response(','public.rpc_read_response_submit_result(','private.provider_service_capacity_snapshot_v1(','public.rpc_list_my_service_capacity_v1(','public.rpc_select_response(','public.rpc_resolve_stale_response_after_need_edit(','public.rpc_list_need_candidates(','public.rpc_list_need_candidates_page('];
 for(const prefix of sigs){const fn=pre.functions.find(x=>x.signature.startsWith(prefix));assert.ok(fn,prefix);await f.db.exec(fn.definition);assert.equal(await f.value('select md5(prosrc) as value from pg_proc where oid=to_regprocedure($1)',[fn.signature]),fn.body_md5);}
 await f.db.exec(source);
 const need=async(category=cat,basis='TOTAL')=>{const n=await f.need(basis,1200,2);await f.db.query('update public.needs set category_id=$2 where id=$1',[n,category]);return n;};
 const submit=(n,capacity,revision,key=randomUUID(),needRev=1)=>f.value("select public.rpc_submit_response_with_capacity_v1($1,$2,$3,2,1200,null,null,'',$4,$5,$6) as value",[n,needRev,f.PROFILE,key,capacity,revision]);
 const read=(n,capacity,revision,key,needRev=1)=>f.value("select public.rpc_read_response_submit_result_with_capacity_v1($1,$2,$3,2,1200,null,null,'',$4,$5,$6) as value",[n,needRev,f.PROFILE,key,capacity,revision]);
 const stale=async(n,r,category=cat)=>{await f.db.query('update public.needs set revision=revision+1,category_id=$2 where id=$1',[n,category]);await f.db.query("update public.marketplace_responses set status='STALE_REVIEW_REQUIRED' where id=$1",[r.responseId]);};
 const resolve=(r,needRev,action,capacity,revision,key=randomUUID())=>f.value("select public.rpc_resolve_stale_response_after_need_edit($1,$2,$3,$4,$5,null,null,null,null,'',$6,$7) as value",[r.responseId,r.version,needRev,key,action,capacity,revision]);
 const snapshot=r=>f.value('select jsonb_build_object(\'capacity\',provider_capacity,\'revision\',provider_capacity_revision,\'categoryId\',provider_capacity_category_id) as value from private.response_application_snapshots where response_id=$1 and response_version=$2',[r.responseId,r.version]);
 await f.actor(f.WORKER);return {...f,need,submit,read,stale,resolve,snapshot};
 }catch(e){await f.db.close();throw e;}
}
test('exact signed application status survives retry, stale KEEP, new category and selection',async()=>{
 const f=await fixture();try{
 const n=await f.need();const key=randomUUID();
 await assert.rejects(f.submit(n,null,null),/APPLICATION_PROVIDER_DECLARATION_REQUIRED/);
 assert.equal(await f.value('select count(*)::int as value from private.provider_capacity_declarations_v1'),0);
 const r=await f.submit(n,'PRIVATE',0,key);assert.deepEqual(r.providerCapacity,{capacity:'PRIVATE',revision:1,categoryId:cat});
 assert.deepEqual(await f.snapshot(r),r.providerCapacity);assert.equal(await f.value('select private.provider_service_capacity_snapshot_v1($1,$2) as value',[f.WORKER,cat]),null);
 assert.deepEqual(await f.submit(n,'PRIVATE',0,key),{...r,idempotentReplay:true});
 assert.deepEqual((await f.read(n,'PRIVATE',0,key)).result,{...r,idempotentReplay:true});
 await assert.rejects(f.read(n,'BUSINESS',0,key),/IDEMPOTENCY_KEY_REUSED/);
 await f.stale(n,r);const keep=await f.resolve(r,2,'KEEP',null,1);assert.equal(keep.version,2);assert.deepEqual(await f.snapshot(keep),r.providerCapacity);
 await f.stale(n,keep,other);await assert.rejects(f.resolve(keep,3,'KEEP',null,1),/APPLICATION_PROVIDER_DECLARATION_REQUIRED/);
 const changed=await f.resolve(keep,3,'KEEP','BUSINESS',0);assert.deepEqual(await f.snapshot(changed),{capacity:'BUSINESS',revision:2,categoryId:other});assert.deepEqual(await f.snapshot(r),r.providerCapacity);
 await f.actor(f.REQUESTER);const agreement=await f.select(n,changed);assert.ok(agreement);
 const terms=await f.value('select terms as value from public.agreement_versions where agreement_id=$1 and version=1',[agreement]);assert.deepEqual(terms.providerCapacity,await f.snapshot(changed));assert.equal(terms.price_rsd,1200);assert.equal(terms.priceBasis,'TOTAL');assert.equal(terms.currency,'RSD');assert.equal(terms.response_version,changed.version);
 }finally{await f.db.close();}
});
test('confirmed profile declaration is reused; stale or foreign inputs never write',async()=>{
 const f=await fixture();try{
 await f.db.query("insert into private.fixture_services values($1,$2,'Selidbe')",[f.WORKER,cat]);
 await f.db.query("insert into private.provider_capacity_declarations_v1(account_id,revision,capacity,client_request_id,category_id,previous_revision,declaration_scope) values($1,1,'BUSINESS',$2,$3,0,'PROFILE')",[f.WORKER,randomUUID(),cat]);
 const n=await f.need();
 await assert.rejects(f.submit(n,'PRIVATE',1),/PROVIDER_CAPACITY_STALE/);
 await assert.rejects(f.submit(n,null,0),/PROVIDER_CAPACITY_STALE/);
 await f.actor(f.FOREIGN);await assert.rejects(f.submit(n,'PRIVATE',0),/PROFILE_NOT_OWNED_BY_ACCOUNT/);
 await f.actor(f.WORKER);const key=randomUUID();const r=await f.submit(n,null,1,key);
 assert.deepEqual(r.providerCapacity,{capacity:'BUSINESS',revision:1,categoryId:cat});
 await f.actor(f.FOREIGN);assert.deepEqual(await f.read(n,null,1,key),{found:false,authoritative:true,result:null});
 await f.actor(f.WORKER);assert.equal(await f.value('select count(*)::int as value from private.provider_capacity_declarations_v1'),1);
 assert.equal(await f.value('select count(*)::int as value from public.marketplace_responses'),1);
 }finally{await f.db.close();}
});
test('withdraw does not require a new declaration and application history is immutable',async()=>{
 const f=await fixture();try{
 const n=await f.need();const r=await f.submit(n,'PRIVATE',0);await f.stale(n,r,other);
 await assert.rejects(f.resolve(r,2,'WITHDRAW','BUSINESS',0),/APPLICATION_PROVIDER_DECLARATION_INVALID/);
 const w=await f.resolve(r,2,'WITHDRAW',null,null);assert.equal(w.status,'WITHDRAWN');
 assert.deepEqual(await f.snapshot(r),r.providerCapacity);
 assert.equal(await f.value('select count(*)::int as value from private.provider_capacity_declarations_v1'),1);
 await assert.rejects(f.submit(n,'BUSINESS',0,randomUUID(),2),/APPLICATION_WITHDRAWN_FINAL/);
 }finally{await f.db.close();}
});
