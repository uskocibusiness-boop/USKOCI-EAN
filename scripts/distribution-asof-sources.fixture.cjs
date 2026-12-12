'use strict';
const {PGlite}=require('@electric-sql/pglite');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const base=path.join(__dirname,'lab/distribution-integral-20261211');
const inventory=JSON.parse(fs.readFileSync(path.join(base,'async-input-inventory.json'),'utf8')).journal_relations;
const catalog=JSON.parse(fs.readFileSync(path.join(__dirname,'../supabase/schema/current/r10-digest-structure-preimage-20261211.json'),'utf8')).schemaTables;
const id=n=>`20000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const A=id(1),B=id(2),PROFILE=id(3),REVIEW=id(4),REQUEST=id(5),CATEGORY=id(6),NEED=id(7),AGREEMENT=id(8);
const samples=[
 {id:PROFILE,account_id:A,kind:'WORKER',profile_status:'ACTIVE',radius_km:30,operating_country_code:'RS',worker_dispatch_eligible_since:'2026-12-01T00:00:00Z'},
 {worker_profile_id:PROFILE,worker_account_id:A,proactive_notifications:true,approximate_lat:44.80,approximate_lng:20.40},
 {review_id:REVIEW,account_id:A,client_request_id:REQUEST,created_at:'2026-12-01T00:00:00Z',receipt:{saved:true,authoritative:true,profileStatus:'ACTIVE',profileId:PROFILE,biography:'NEVER_STORE_THIS'}},
 {id:REVIEW,account_id:A,envelope:{profile:{workAreas:[{kind:'CITY',sourceRef:'osm:relation:123',label:'NEVER_STORE_THIS',providerResponse:'NEVER_STORE_THIS'}],biography:'NEVER_STORE_THIS'},conversation:'NEVER_STORE_THIS'}},
 {worker_account_id:A,category_id:CATEGORY,execution_scope:'ON_SITE',source_review_id:REVIEW,source_request_key:REQUEST,confirmed_at:'2026-12-02T00:00:00Z',active:true,handoff:{required:false}},
 {worker_account_id:A,category_id:CATEGORY,confirmed_at:'2026-12-02T00:00:00Z',excluded:false,origin:'WORKER_CONFIRMED',updated_at:'2026-12-02T00:00:00Z'},
 {owner_account_id:A,request_key:REQUEST,source_review_id:REVIEW,purpose:'WORKER_CAPABILITY',catalog_version:1,result:{schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items:[{categoryId:CATEGORY,mode:'ON_SITE',handoff:null,description:'NEVER_STORE_THIS'}],chat:'NEVER_STORE_THIS'}},
 {owner_account_id:A,request_key:REQUEST,source_review_id:REVIEW,profile_id:PROFILE,catalog_version:1,bound_at:'2026-12-02T00:00:00Z',result:{status:'BOUND_WORKER_SERVICES_V2',privateNote:'NEVER_STORE_THIS'}},
 {worker_profile_id:PROFILE,worker_account_id:A,modes:['ON_SITE'],consent_source:'EXPLICIT_PROFILE_REVIEW',confirmed_at:'2026-12-02T00:00:00Z'},
 {id:id(10),worker_account_id:A,worker_profile_id:PROFILE,agreement_id:AGREEMENT,state:'BLOCKING',starts_at:'2026-12-14T10:00:00Z',ends_at:'2026-12-14T11:00:00Z'},
 {account_id:A,lineage:'DEV_ACCEPTANCE_QA'},
 {blocker_account_id:A,blocked_account_id:B,active:true},
 {id:id(13),need_id:NEED,worker_account_id:A,status:'SUBMITTED',created_at:'2026-12-02T00:00:00Z',submitted_against_need_revision:1,response_kind:'OFFER'},
 {id:id(14),need_id:NEED,need_revision:1,worker_account_id:A},
];
const read=name=>fs.readFileSync(path.join(base,name),'utf8');
async function fixture({seed=true}={}){
 const db=new PGlite();
 try{
  await db.exec('CREATE SCHEMA private;CREATE ROLE anon;CREATE ROLE authenticated;CREATE ROLE service_role;');
  await db.exec(`CREATE FUNCTION private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb) RETURNS boolean
   LANGUAGE sql STABLE AS $$ SELECT current_setting('uskoci.fixture_closure_certificate',true)='allowed' $$;`);
  for(const s of inventory){
   const actual=catalog.find(t=>t.table===s.relation);assert.ok(actual,s.relation);
   // The batch receipt has a verified business UNIQUE key rather than its id
   // primary key. Both are valid immutable row identities for factual history.
   assert.ok(actual.constraints.some(c=>c===`PRIMARY KEY (${s.key.join(', ')})`||c===`UNIQUE (${s.key.join(', ')})`),s.relation+' source key');
   const required=new Set([...s.key,...s.projected_fields.map(f=>f.split('.')[0].split('[')[0])]);
   const columns=actual.columns.filter(c=>required.has(c[0]));assert.equal(columns.length,required.size);
   await db.exec(`CREATE TABLE ${s.relation}(${columns.map(([name,type])=>name+' '+type).join(',')},unrelated_document jsonb,PRIMARY KEY(${s.key.join(',')}));`);
  }
  await db.exec(read('asof-sources.sql'));await db.exec(read('asof-source-triggers.sql'));
  await db.exec(`CREATE TABLE private.fixture_publications(name text PRIMARY KEY,
   snapshot pg_snapshot NOT NULL DEFAULT pg_current_snapshot(),publisher xid8 NOT NULL DEFAULT pg_current_xact_id(),
   barrier bigint NOT NULL DEFAULT nextval('private.dispatch_match_fact_order_v1'));`);
  if(seed)for(let i=0;i<inventory.length;i++)await db.query(`INSERT INTO ${inventory[i].relation} SELECT (jsonb_populate_record(NULL::${inventory[i].relation},$1::jsonb)).*`,[JSON.stringify({...samples[i],unrelated_document:{secret:'NEVER_STORE_THIS'}})]);
  return db;
 }catch(error){await db.close();throw error;}
}
const publish=(db,name)=>db.query('INSERT INTO private.fixture_publications(name) VALUES($1)',[name]);
const rows=async(db,source,name,accounts=null,need=null)=>(await db.query(`SELECT value FROM private.fixture_publications p
 CROSS JOIN LATERAL private.dispatch_match_fact_rows_v1($1::smallint,p.snapshot,p.publisher,p.barrier,$3::uuid[],$4::uuid) f(value)
 WHERE p.name=$2 ORDER BY value::text`,[source,name,accounts,need])).rows.map(r=>r.value);
module.exports={fixture,publish,rows,read,inventory,samples,id,A,B,PROFILE,REVIEW,REQUEST,CATEGORY,NEED,AGREEMENT,base};
