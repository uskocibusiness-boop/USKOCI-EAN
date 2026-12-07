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
const snapshot=async db=>(await db.query('select private.taxonomy_catalog_snapshot_v2() as value')).rows[0].value;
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
