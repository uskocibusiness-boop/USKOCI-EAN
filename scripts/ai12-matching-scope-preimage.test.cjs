'use strict';
// AI-12.7: isolate live SQL functions, NOT a simulated matcher implementation.
// These are preimage observations, not desired behavior. Keep this baseline
// when the new shared confirmed-scope ancestor resolver is qualified.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const snapshot=JSON.parse(fs.readFileSync(path.join(__dirname,'sql/ai12_matching_dev_preimage_20261207.json'),'utf8'));
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const ROOT=id(1),SECTOR=id(2),PARENT=id(3),CHILD=id(4),OTHER=id(5),ACCOUNT=id(101),NEED=id(201),REVIEW=id(301),REQUEST=id(302);
const handoff={required:true,shippingCountries:['RS']};
async function fixture(){
 const d=new PGlite();
 await d.exec("create schema private;"+
 "create table private.work_taxonomy_categories(id uuid primary key,parent_id uuid,state text);"+
 "create table private.work_taxonomy_category_modes(category_id uuid,execution_scope text);"+
 "create table private.work_taxonomy_worker_capabilities(worker_account_id uuid,category_id uuid,excluded boolean,allow_related_offers boolean);"+
 "create table private.work_taxonomy_standard_coverage(parent_category_id uuid,child_category_id uuid,evidence_ref text);"+
 "create table private.work_taxonomy_relations(source_id uuid,target_id uuid,relation text,verification text,evidence_ref text,version integer);"+
 "create table private.work_taxonomy_related_acceptances(worker_account_id uuid,source_category_id uuid,target_category_id uuid,relationship_version integer);"+
 "create table public.needs(id uuid primary key,category_id uuid,revision integer,execution_location_mode text);"+
 "create table public.need_requirement_details(need_id uuid,handoff jsonb);"+
 "create table private.work_taxonomy_need_snapshots(need_id uuid,need_revision integer,category_id uuid,reviewed_by_requester boolean,classification_state text);"+
 "create table private.worker_execution_mode_choices(worker_account_id uuid,modes text[],confirmed_at timestamptz);"+
 "create table private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,active boolean,handoff jsonb);"+
 "create table private.worker_ai_saves(account_id uuid,review_id uuid,client_request_id uuid);");
 for(const r of snapshot.routines)await d.exec(r.definition);
 for(const [child,parent] of [[ROOT,null],[SECTOR,ROOT],[PARENT,SECTOR],[CHILD,PARENT],[OTHER,SECTOR]]){
   await d.query("insert into private.work_taxonomy_categories values($1,$2,'ESTABLISHED')",[child,parent]);
   for(const mode of ['ON_SITE','REMOTE'])await d.query('insert into private.work_taxonomy_category_modes values($1,$2)',[child,mode]);
 }
 await d.query("insert into private.work_taxonomy_standard_coverage values($1,$2,'MANUAL_FIXTURE')",[PARENT,CHILD]);
 await d.query("insert into public.needs values($1,$2,1,'STATIONARY')",[NEED,CHILD]);
 await d.query("insert into private.work_taxonomy_need_snapshots values($1,1,$2,true,'CONFIRMED')",[NEED,CHILD]);
 await d.query("insert into private.worker_execution_mode_choices values($1,ARRAY['ON_SITE','REMOTE']::text[],now())",[ACCOUNT]);
 await d.query('insert into private.worker_ai_saves values($1,$2,$3)',[ACCOUNT,REVIEW,REQUEST]);
 await addService(d,PARENT);
 return d;
}
async function addService(d,category){
 await d.query('insert into private.work_taxonomy_worker_capabilities values($1,$2,false,false)',[ACCOUNT,category]);
 for(const mode of ['ON_SITE','REMOTE'])await d.query('insert into private.taxonomy_confirmed_worker_modes_v1 values($1,$2,$3,$4,$5,true,$6::jsonb)',[ACCOUNT,category,mode,REVIEW,REQUEST,mode==='REMOTE'?JSON.stringify(handoff):null]);
}
const tier=async(d,category=CHILD)=>(await d.query('select private.taxonomy_requirement_tier_inherited_v1($1,$2) v',[category,ACCOUNT])).rows[0].v;
const scope=async d=>(await d.query('select private.taxonomy_scope_eligible_v1($1,$2) v',[NEED,ACCOUNT])).rows[0].v;
const fits=async d=>(await d.query('select private.taxonomy_handoff_fit_v1($1,$2) v',[NEED,ACCOUNT])).rows[0].v;
test('matching preimages preserve exact read-only DEV function hashes',()=>{
 for(const r of snapshot.routines)assert.equal(crypto.createHash('md5').update(r.definition,'utf8').digest('hex'),r.md5,r.name);
 assert.equal(snapshot.routines.length,6);
});
test('PREIMAGE reproduces signed ancestor coverage accepted by taxonomy tier but rejected by exact scope gate',async()=>{
 const d=await fixture();
 try{
   assert.equal(await tier(d),'INHERITED_STANDARD');
   assert.equal(await scope(d),false);
   assert.equal(await tier(d,OTHER),'NO_SAFE_MATCH');
   await addService(d,CHILD);
   assert.equal(await tier(d),'EXACT');
   assert.equal(await scope(d),true);
   await d.query("update private.taxonomy_confirmed_worker_modes_v1 set active=false where category_id=$1 and execution_scope='ON_SITE'",[CHILD]);
   assert.equal(await scope(d),false);
 }finally{await d.close()}
});
test('PREIMAGE reproduces exact-ID remote handoff filter even when a signed ancestor covers the child',async()=>{
 const d=await fixture();
 try{
   await d.query("update public.needs set execution_location_mode='REMOTE' where id=$1",[NEED]);
   await d.query('insert into public.need_requirement_details values($1,$2::jsonb)',[NEED,JSON.stringify(handoff)]);
   assert.equal(await tier(d),'INHERITED_STANDARD');
   assert.equal(await scope(d),false);
   assert.equal(await fits(d),false);
   await addService(d,CHILD);
   assert.equal(await scope(d),true);
   assert.equal(await fits(d),true);
   await d.query("update private.taxonomy_confirmed_worker_modes_v1 set handoff=$2::jsonb where category_id=$1 and execution_scope='REMOTE'",[CHILD,JSON.stringify({required:true,shippingCountries:['DE']})]);
   assert.equal(await fits(d),false);
 }finally{await d.close()}
});
