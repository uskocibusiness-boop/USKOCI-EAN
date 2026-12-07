'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const read=p=>fs.readFileSync(path.join(__dirname,p),'utf8');
const candidate=read('sql/ai13_catalog_structure_v2.candidate.sql'),rollback=read('sql/ai13_catalog_structure_v2.rollback.sql');
const guard=/DO \$ai13_source_only\$[\s\S]*?\$ai13_source_only\$;/;
const seed=JSON.parse(read('catalog/uskoci_catalog_v2_seed.candidate.json'));
async function setup(){
 const db=new PGlite();
 await db.exec("create schema private; create role anon; create role authenticated; create role service_role; create table private.work_taxonomy_control(singleton boolean primary key,catalog_version bigint); insert into private.work_taxonomy_control values(true,1); create table private.work_taxonomy_categories(id uuid primary key,parent_id uuid references private.work_taxonomy_categories(id),label text not null,state text not null); create table private.work_taxonomy_category_modes(category_id uuid references private.work_taxonomy_categories(id),execution_scope text check(execution_scope in ('ON_SITE','REMOTE')),primary key(category_id,execution_scope));");
 return db;
}
const boundSnapshot=async db=>(await db.query('select private.taxonomy_catalog_snapshot_v2() as value')).rows[0].value;
const snapshot=async db=>(await boundSnapshot(db)).snapshot;
const ancestry=async(db,id,mode)=>(await db.query('select category_id::text as "categoryId",depth,mode_supported as "modeSupported" from private.taxonomy_service_ancestors_v2($1,$2)',[id,mode])).rows;
test('AI-13.5 source-only guard aborts before any DDL; rollback preserves typed data',async()=>{
 const db=await setup();
 try{
  assert.match(candidate,guard);assert.match(rollback,guard);
  await assert.rejects(db.exec(candidate),/AI13_SOURCE_ONLY_INTEGRAL_REVIEW_REQUIRED/);
  await db.exec('ROLLBACK');
  assert.equal((await db.query("select count(*)::int as n from information_schema.columns where table_schema='private' and table_name='work_taxonomy_categories' and column_name='node_kind'")).rows[0].n,0);
  await db.exec(candidate.replace(guard,''));
  await db.exec(rollback.replace(guard,''));
  assert.equal((await db.query("select to_regprocedure('private.taxonomy_catalog_snapshot_v2()') as v")).rows[0].v,null);
 }finally{await db.close()}
});
test('AI-13.5 SQL snapshot and ancestry agree with JS for the entire candidate seed',async()=>{
 const db=await setup();
 try{
  await db.exec(candidate.replace(guard,''));
  await assert.rejects(snapshot(db),/CATALOG_V2_NODE_INVALID/);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) select id,\"parentId\",label,'ESTABLISHED',kind from jsonb_to_recordset($1::jsonb) as x(id uuid,\"parentId\" uuid,label text,kind text)",[JSON.stringify(seed.nodes)]);
  await db.query("insert into private.work_taxonomy_category_modes select (n->>'id')::uuid,m from jsonb_array_elements($1::jsonb) n cross join lateral jsonb_array_elements_text(n->'modes') m",[JSON.stringify(seed.nodes)]);
  const actual=await snapshot(db),{validateCatalogTreeV2,catalogServiceAncestorsV2}=await import('../supabase/functions/_shared/catalogTreeV2.mjs');
  const tree=validateCatalogTreeV2(actual),reference=validateCatalogTreeV2(seed);
  assert.equal(tree.byId.size,seed.nodes.length);
  for(const n of seed.nodes){
   assert.deepEqual(tree.byId.get(n.id),reference.byId.get(n.id));
   for(const mode of n.modes)assert.deepEqual(await ancestry(db,n.id,mode),catalogServiceAncestorsV2(reference,n.id,mode),n.label+' '+mode);
   if(n.kind!=='SERVICE')assert.deepEqual(await ancestry(db,n.id,'ON_SITE'),[]);
  }
  const root=seed.rootId,group=seed.nodes.find(n=>n.kind==='GROUP'),service=seed.nodes.find(n=>n.kind==='SERVICE');
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[group.id]);
  await assert.rejects(snapshot(db),/CATALOG_V2_NODE_INVALID/);
  await db.query("delete from private.work_taxonomy_category_modes where category_id=$1",[group.id]);
  await db.query("update private.work_taxonomy_categories set node_kind=null where id=$1",[service.id]);
  await assert.rejects(snapshot(db),/CATALOG_V2_NODE_INVALID/);
  await db.query("update private.work_taxonomy_categories set node_kind='SERVICE' where id=$1",[service.id]);
  await db.query("update private.work_taxonomy_categories set parent_id=id where id=$1",[group.id]);
  await assert.rejects(snapshot(db),/CATALOG_V2_DISCONNECTED/);
  await db.query("update private.work_taxonomy_categories set parent_id=$2 where id=$1",[group.id,root]);
  assert.equal((await snapshot(db)).nodes.length,seed.nodes.length);
  for(const role of ['anon','authenticated','service_role']){
   const row=(await db.query("select has_function_privilege($1,'private.taxonomy_catalog_snapshot_v2()','EXECUTE') as snap,has_function_privilege($1,'private.taxonomy_service_ancestors_v2(uuid,text)','EXECUTE') as scope",[role])).rows[0];
   assert.deepEqual(row,{snap:false,scope:false});
  }
  await assert.rejects(db.exec(rollback.replace(guard,'')),/AI13_ROLLBACK_REQUIRES_DATA_RESTORE/);
  await db.exec('ROLLBACK');assert.equal((await snapshot(db)).nodes.length,seed.nodes.length);
 }finally{await db.close()}
});

test('AI-13.6 SQL snapshot fingerprint changes with each semantic fact even without a version bump',async()=>{
 const db=await setup();
 try{
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',group='00000000-0000-4000-8000-000000000002',service='00000000-0000-4000-8000-000000000003';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values ($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Grupa radova','ESTABLISHED','GROUP'),($3,$2,'Usluga test','ESTABLISHED','SERVICE')",[root,group,service]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[service]);
  const {validateBoundCatalogTreeV2,validateBoundCatalogProposalV2}=await import('../supabase/functions/_shared/catalogTreeV2.mjs');
  const initial=await boundSnapshot(db),tree=validateBoundCatalogTreeV2(initial);
  assert.match(initial.catalogFingerprint,/^[0-9a-f]{64}$/);
  assert.deepEqual(await boundSnapshot(db),initial);
  const proposal={schema:'CATALOG_PROPOSAL_V2',version:tree.version,catalogFingerprint:tree.catalogFingerprint,action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:service};
  assert.equal(validateBoundCatalogProposalV2(tree,proposal).categoryId,service);
  let previous=initial.catalogFingerprint;
  for(const [statement,params] of [
   ["update private.work_taxonomy_categories set label='Usluga promenjena' where id=$1",[service]],
   ["update private.work_taxonomy_categories set parent_id=$2 where id=$1",[service,root]],
   ["insert into private.work_taxonomy_category_modes values($1,'REMOTE')",[service]],
   ["update private.work_taxonomy_categories set node_kind='SERVICE' where id=$1",[group]],
  ]){
   await db.query(statement,params);
   if(params[0]===group)await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[group]);
   const next=await boundSnapshot(db);
   assert.equal(next.snapshot.version,initial.snapshot.version);
   assert.notEqual(next.catalogFingerprint,previous);
   assert.throws(()=>validateBoundCatalogProposalV2(validateBoundCatalogTreeV2(next),proposal),/STALE_OR_INVALID_CATALOG_BINDING/);
   previous=next.catalogFingerprint;
  }
  await db.query("update private.work_taxonomy_control set catalog_version=2");
  assert.notEqual((await boundSnapshot(db)).catalogFingerprint,previous);
 }finally{await db.close()}
});

test('AI-13.9 shared catalog writer fence rejects stale typed content, stale version and V1 binding; no public grant',async()=>{
 const db=await setup();
 try{
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',service='00000000-0000-4000-8000-000000000002';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values ($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Usluga test','ESTABLISHED','SERVICE')",[root,service]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[service]);
  const current=await boundSnapshot(db);
  const lock=async(version,fingerprint)=>(await db.query('select private.taxonomy_lock_bound_catalog_v2($1,$2) as value',[version,fingerprint])).rows[0].value;
  assert.deepEqual(await lock(1,current.catalogFingerprint),current);
  await assert.rejects(lock(null,current.catalogFingerprint),/CATALOG_V2_BINDING_INVALID/);
  await assert.rejects(lock(1,null),/CATALOG_V2_BINDING_INVALID/);
  await assert.rejects(lock(1,'a'.repeat(32)),/CATALOG_V2_BINDING_INVALID/);
  await assert.rejects(lock(2,current.catalogFingerprint),/CATALOG_V2_BINDING_STALE/);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'REMOTE')",[service]);
  await assert.rejects(lock(1,current.catalogFingerprint),/CATALOG_V2_BINDING_STALE/);
  const after=await boundSnapshot(db);
  assert.deepEqual(await lock(1,after.catalogFingerprint),after);
  await db.query("update private.work_taxonomy_control set catalog_version=2 where singleton");
  await assert.rejects(lock(1,after.catalogFingerprint),/CATALOG_V2_BINDING_STALE/);
  assert.deepEqual(await lock(2,(await boundSnapshot(db)).catalogFingerprint),await boundSnapshot(db));
  for(const role of ['anon','authenticated','service_role']){
   assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_lock_bound_catalog_v2(bigint,text)','EXECUTE') as v",[role])).rows[0].v,false);
  }
  const attrs=(await db.query("select provolatile,prosecdef from pg_proc where oid='private.taxonomy_lock_bound_catalog_v2(bigint,text)'::regprocedure")).rows[0];
  assert.deepEqual(attrs,{provolatile:'v',prosecdef:false});
 }finally{await db.close()}
});

test('AI-13.11 SQL snapshot rejects reserved catch-all in Serbian Cyrillic and bad label lengths/whitespace',async()=>{
 const db=await setup();
 try{
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',service='00000000-0000-4000-8000-000000000002';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values ($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Usluga test','ESTABLISHED','SERVICE')",[root,service]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[service]);
  assert.equal((await snapshot(db)).nodes.length,2);
  for(const label of ['AB','x'.repeat(121),'Ostalo','Остало',' Naziv','Naziv\t']){
   await db.query("update private.work_taxonomy_categories set label=$1 where id=$2",[label,service]);
   await assert.rejects(snapshot(db),/CATALOG_V2_NODE_INVALID/);
  }
 }finally{await db.close()}
});
