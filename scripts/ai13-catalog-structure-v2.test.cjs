'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {PGlite}=require('@electric-sql/pglite');
const read=p=>fs.readFileSync(path.join(__dirname,p),'utf8');
const candidate=read('sql/ai13_catalog_structure_v2.candidate.sql'),rollback=read('sql/ai13_catalog_structure_v2.rollback.sql');
const guard=/DO \$ai13_source_only\$[\s\S]*?\$ai13_source_only\$;/;
const seed=JSON.parse(read('catalog/uskoci_catalog_v2_seed.candidate.json'));
async function setup(){
 const db=new PGlite();
 await db.exec("create schema private; create role anon; create role authenticated; create role service_role; create table private.work_taxonomy_control(singleton boolean primary key,catalog_version bigint); insert into private.work_taxonomy_control values(true,1); create table private.work_taxonomy_categories(id uuid primary key,parent_id uuid references private.work_taxonomy_categories(id),label text not null,state text not null); create table private.work_taxonomy_category_modes(category_id uuid references private.work_taxonomy_categories(id),execution_scope text check(execution_scope in ('ON_SITE','REMOTE')),primary key(category_id,execution_scope)); create table private.work_taxonomy_review_batches_v1(id uuid primary key default gen_random_uuid(),owner_account_id uuid,request_key uuid,purpose text,source_review_id uuid,review_digest text,plans_digest text,plans jsonb check(jsonb_typeof(plans)='array'),catalog_version bigint,result jsonb,unique(owner_account_id,request_key));");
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


test('AI-14.1 SQL capture preflight accepts owned slots, typed parents and mixed modes without granting or writing',async()=>{
 const db=await setup();
 try{
  // Minimal fixture for existing production uniqueness/normalization schema.
  await db.exec("alter table private.work_taxonomy_categories add column canonical_key text; create table private.work_taxonomy_aliases(normalized_key text); create function private.taxonomy_normalize_v1(text) returns text language sql immutable as 'select lower(btrim($1))';");
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',group='00000000-0000-4000-8000-000000000002',service='00000000-0000-4000-8000-000000000003',child='00000000-0000-4000-8000-000000000004';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind,canonical_key) values ($1,null,'USKOČI','ESTABLISHED','ROOT','uskoci'),($2,$1,'Grupa radova','ESTABLISHED','GROUP','grupa radova'),($3,$2,'Molerski radovi','ESTABLISHED','SERVICE','molerski radovi'),($4,$3,'Krečenje zidova','ESTABLISHED','SERVICE','krečenje zidova')",[root,group,service,child]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE'),($2,'ON_SITE')",[service,child]);
  const env=await boundSnapshot(db);
  const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const base={service:'Molerske usluge',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:service,parentId:'',path:[],ambiguityPrompt:''};
  const remote={...base,mode:'REMOTE',action:'EXTEND_MODE'};
  const slots=[base,remote].map(({service,mode})=>({service,mode}));
  const capture=singlePassCapturePlanV2({envelope:env,purpose:'WORKER_CAPABILITY',expectedItems:slots,decisions:[base,remote]});
  assert.ok(capture);
  const check=async(c,p='WORKER_CAPABILITY',s=slots)=>(await db.query("select private.taxonomy_validate_capture_v2($1::jsonb,$2,$3::jsonb) as v",[JSON.stringify(c),p,JSON.stringify(s)])).rows[0].v;
  assert.deepEqual(await check(capture),capture);
  assert.deepEqual(await boundSnapshot(db),env);
  const edit=(fn)=>{const c=structuredClone(capture);fn(c);return c};
  for(const bad of [
   edit(c=>c.proposals[0].categoryId=group),
   edit(c=>c.proposals[1].action='REUSE_EXISTING'),
   edit(c=>c.proposals[0].version=2),
   edit(c=>c.proposals[0].catalogFingerprint='a'.repeat(64)),
   edit(c=>c.proposals[0].categoryId=child),
   edit(c=>c.proposals[1]=c.proposals[0]),
   edit(c=>c.proposals[0].extra=true),
   edit(c=>c.schema='CATALOG_CAPTURE_V1')
  ])await assert.rejects(check(bad),/CATALOG_V2_/);
  await assert.rejects(check(capture,'NEED_SERVICE'),/CATALOG_V2_CAPTURE_INVALID/);
  await assert.rejects(check(capture,'WORKER_CAPABILITY',[slots[0],slots[0]]),/CATALOG_V2_SLOTS_INVALID/);
  const novel={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:root,path:[{kind:'GROUP',label:'Drago kamenje',modes:[]},{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE']}],ambiguityPrompt:''};
  const novelSlots=[{service:novel.service,mode:novel.mode}];
  const novelCapture=singlePassCapturePlanV2({envelope:env,purpose:'NEED_SERVICE',expectedItems:novelSlots,decisions:[novel]});
  assert.deepEqual(await check(novelCapture,'NEED_SERVICE',novelSlots),novelCapture);
  const badPath=structuredClone(novelCapture);badPath.proposals[0].path[0].modes=['ON_SITE'];
  await assert.rejects(check(badPath,'NEED_SERVICE',novelSlots),/CATALOG_V2_PATH_INVALID/);
  const collision=structuredClone(novelCapture);collision.proposals[0].path[1].label='Molerski radovi';
  await assert.rejects(check(collision,'NEED_SERVICE',novelSlots),/CATALOG_V2_IDENTITY_REVIEW_REQUIRED/);
  await db.query("insert into private.work_taxonomy_aliases values('obrada dijamanata')");
  await assert.rejects(check(novelCapture,'NEED_SERVICE',novelSlots),/CATALOG_V2_IDENTITY_REVIEW_REQUIRED/);
  assert.deepEqual(await boundSnapshot(db),env);
  await db.query("update private.work_taxonomy_categories set label='Drugi naziv' where id=$1",[child]);
  await assert.rejects(check(capture),/CATALOG_V2_BINDING_STALE/);
  for(const role of ['anon','authenticated','service_role'])assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_validate_capture_v2(jsonb,text,jsonb)','EXECUTE') as v",[role])).rows[0].v,false);
 }finally{await db.close()}
});


test('AI-14.2 internal atomic apply reuses canonical IDs, extends mode, creates one typed shared path and rolls back on failure',async()=>{
 const db=await setup();
 try{
  // Model the relevant DEV schema including canonical uniqueness, audit and provenance.
  await db.exec("alter table private.work_taxonomy_categories alter column id set default gen_random_uuid(); alter table private.work_taxonomy_categories add column canonical_key text unique, add column source text, add column catalog_version bigint; alter table private.work_taxonomy_category_modes add column source_ref text; alter table private.work_taxonomy_control add column updated_at timestamptz; create table private.work_taxonomy_aliases(category_id uuid, normalized_key text); create table private.work_taxonomy_audit(action text, category_id uuid references private.work_taxonomy_categories(id), normalized_key text, catalog_version bigint, source_ref text); create function private.taxonomy_normalize_v1(text) returns text language sql immutable as 'select lower(btrim($1))'; create function private.taxonomy_risk_triage_v1(text) returns text language sql immutable as $$select case when $1='Rizična usluga' then 'BLOCKED' else 'LOW_RISK_CANDIDATE' end$$;");
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',service='00000000-0000-4000-8000-000000000002',request='00000000-0000-4000-8000-000000000099';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind,canonical_key) values ($1,null,'USKOČI','ESTABLISHED','ROOT','uskoči'),($2,$1,'Molerski radovi','ESTABLISHED','SERVICE','molerski radovi')",[root,service]);
  await db.query("insert into private.work_taxonomy_category_modes(category_id,execution_scope) values($1,'ON_SITE')",[service]);
  const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const env=await boundSnapshot(db),base={service:'Molerski radovi',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:service,parentId:'',path:[],ambiguityPrompt:''};
  const novel={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:root,path:[{kind:'GROUP',label:'Drago kamenje',modes:[]},{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE','REMOTE']}],ambiguityPrompt:''};
  const decisions=[base,{...base,mode:'REMOTE',action:'EXTEND_MODE'},novel,{...novel,mode:'REMOTE'}];
  const purpose='WORKER_CAPABILITY',slots=decisions.map(({service,mode})=>({service,mode}));
  const capture=singlePassCapturePlanV2({envelope:env,purpose,expectedItems:slots,decisions});
  assert.ok(capture);
  const apply=async(c,s=slots)=>(await db.query("select private.taxonomy_apply_reviewed_capture_v2($1::jsonb,$2,$3::jsonb,$4) as v",[JSON.stringify(c),purpose,JSON.stringify(s),request])).rows[0].v;
  const count=async()=>(await db.query("select count(*)::int n from private.work_taxonomy_audit")).rows[0].n;
  const bad=structuredClone(capture);bad.proposals[2].path[1].label='Rizična usluga';bad.proposals[3].path[1].label='Rizična usluga';
  bad.proposals[2].service=bad.proposals[3].service='Rizična usluga';
  const badSlots=slots.map((s,i)=>i<2?s:{...s,service:'Rizična usluga'});
  await assert.rejects(apply(bad,badSlots),/CATALOG_V2_SAFETY_REVIEW_REQUIRED/);
  assert.deepEqual(await boundSnapshot(db),env);assert.equal(await count(),0);
  // Simulate an unexpected database failure during actual writes, not just validation.
  await db.exec("alter table private.work_taxonomy_audit add constraint fixture_abort check(action<>'AUTO_CREATED')");
  await assert.rejects(apply(capture),/fixture_abort/);
  assert.deepEqual(await boundSnapshot(db),env);assert.equal(await count(),0);
  await db.exec("alter table private.work_taxonomy_audit drop constraint fixture_abort");
  const result=await apply(capture);
  assert.equal(result.createdCount,2);assert.equal(result.extendedCount,1);assert.equal(result.catalogVersion,2);
  assert.equal(result.items[0].categoryId,service);assert.equal(result.items[1].categoryId,service);
  assert.equal(result.items[2].categoryId,result.items[3].categoryId);
  assert.equal(await count(),4);
  const post=await boundSnapshot(db);assert.equal(post.catalogFingerprint,result.catalogFingerprint);
  assert.equal(post.snapshot.nodes.length,4);
  assert.deepEqual(post.snapshot.nodes.find(n=>n.label==='Drago kamenje').modes,[]);
  assert.deepEqual(post.snapshot.nodes.find(n=>n.label==='Obrada dijamanata').modes,['ON_SITE','REMOTE']);
  // Raw mutation is NOT replay authority; existing Save receipt must return before re-entry.
  await assert.rejects(apply(capture),/CATALOG_V2_BINDING_STALE/);
  assert.deepEqual(await boundSnapshot(db),post);assert.equal(await count(),4);
  for(const role of ['anon','authenticated','service_role'])assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_apply_reviewed_capture_v2(jsonb,text,jsonb,uuid)','EXECUTE') as v",[role])).rows[0].v,false);
 }finally{await db.close()}
});


test('AI-14.3 SQL independently rejects unreviewed new path modes and service ancestors even if capture is tampered',async()=>{
 const db=await setup();
 try{
  await db.exec("alter table private.work_taxonomy_categories add column canonical_key text; create table private.work_taxonomy_aliases(normalized_key text); create function private.taxonomy_normalize_v1(text) returns text language sql immutable as 'select lower(btrim($1))';");
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind,canonical_key) values($1,null,'USKOČI','ESTABLISHED','ROOT','uskoči')",[root]);
  const env=await boundSnapshot(db);
  const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const d={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:root,path:[{kind:'GROUP',label:'Drago kamenje',modes:[]},{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE']}],ambiguityPrompt:''};
  const purpose='WORKER_CAPABILITY',slots=[{service:d.service,mode:d.mode}];
  const c=singlePassCapturePlanV2({envelope:env,purpose,expectedItems:slots,decisions:[d]});
  const check=async capture=>(await db.query("select private.taxonomy_validate_capture_v2($1::jsonb,$2,$3::jsonb) as v",[JSON.stringify(capture),purpose,JSON.stringify(slots)])).rows[0].v;
  assert.deepEqual(await check(c),c);
  const mode=structuredClone(c);mode.proposals[0].path[1].modes.push('REMOTE');
  await assert.rejects(check(mode),/CATALOG_V2_NEW_SCOPE_NOT_REVIEWED/);
  const parent=structuredClone(c);parent.proposals[0].path[0]={kind:'SERVICE',label:'Obrada dragog kamenja',modes:['ON_SITE']};
  await assert.rejects(check(parent),/CATALOG_V2_NEW_SCOPE_NOT_REVIEWED/);
  assert.deepEqual(await boundSnapshot(db),env);
 }finally{await db.close()}
});


test('AI-14.4 existing signed review and save receipt authorize V2 catalog commit exactly once; replay after later catalog change',async()=>{
 const db=await setup();
 try{
  await db.exec("create schema extensions; create function extensions.digest(text,text) returns bytea language sql immutable as 'select sha256(convert_to($1,''UTF8''))'; create function extensions.digest(bytea,text) returns bytea language sql immutable as 'select sha256($1)'; create function private.closure_assert_open(uuid) returns void language sql as 'select null::void'; create function private.taxonomy_handoff_valid_v1(jsonb) returns boolean language sql immutable as 'select jsonb_typeof($1)=''object'''; alter table private.work_taxonomy_categories alter column id set default gen_random_uuid(); alter table private.work_taxonomy_categories add column canonical_key text unique, add column source text, add column catalog_version bigint; alter table private.work_taxonomy_category_modes add column source_ref text; alter table private.work_taxonomy_control add column updated_at timestamptz; create table private.work_taxonomy_aliases(category_id uuid,normalized_key text); create table private.work_taxonomy_audit(action text,category_id uuid references private.work_taxonomy_categories(id),normalized_key text,catalog_version bigint,source_ref text); create function private.taxonomy_normalize_v1(text) returns text language sql immutable as 'select lower(btrim($1))'; create function private.taxonomy_risk_triage_v1(text) returns text language sql immutable as $$select 'LOW_RISK_CANDIDATE'::text$$; create table private.worker_ai_reviews(id uuid primary key,account_id uuid,base_hash text,envelope jsonb,expires_at timestamptz,created_at timestamptz not null default '2026-12-06'); create table private.worker_ai_saves(review_id uuid primary key,account_id uuid,client_request_id uuid,created_at timestamptz,receipt jsonb,unique(account_id,client_request_id)); create table private.ai_task_reviews(id uuid primary key,account_id uuid,policy_binding jsonb,envelope jsonb,expires_at timestamptz,created_at timestamptz not null default '2026-12-06'); create table private.ai_task_review_commands(review_id uuid primary key,account_id uuid,client_request_id uuid,state text,created_at timestamptz,unique(account_id,client_request_id)); ");
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',service='00000000-0000-4000-8000-000000000002';
  const owner='00000000-0000-4000-8000-000000000010',other='00000000-0000-4000-8000-000000000011',review='00000000-0000-4000-8000-000000000020',request='00000000-0000-4000-8000-000000000030';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind,canonical_key) values ($1,null,'USKOČI','ESTABLISHED','ROOT','uskoči'),($2,$1,'Molerski radovi','ESTABLISHED','SERVICE','molerski radovi')",[root,service]);
  await db.query("insert into private.work_taxonomy_category_modes(category_id,execution_scope) values($1,'ON_SITE')",[service]);
  const env=await boundSnapshot(db);
  const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const d={service:'Molerski radovi',mode:'REMOTE',action:'EXTEND_MODE',categoryId:service,parentId:'',path:[],ambiguityPrompt:''};
  const slots=[{service:d.service,mode:d.mode}],purpose='WORKER_CAPABILITY';
  const capture=singlePassCapturePlanV2({envelope:env,purpose,expectedItems:slots,decisions:[d]});
  const profile='00000000-0000-4000-8000-000000000040';
  const doc={reviewId:review,accountId:owner,profileId:profile,canAccept:true,classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCatalogVersion:env.snapshot.version,classificationCatalogFingerprint:env.catalogFingerprint,classificationCandidates:capture.proposals.map(p=>({...p,handoff:{required:false}})),profile:{skills:[d.service]},reviewedServiceModes:slots};
  const sign=async(doc)=>(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(($1::jsonb||jsonb_build_object('baseHash','base'))::text,'sha256'),'hex')) as v",[JSON.stringify(doc)])).rows[0].v;
  const signed=await sign(doc);
  await db.query("insert into private.worker_ai_reviews(id,account_id,base_hash,envelope,expires_at) values($1,$2,'base',$3::jsonb,'2027-01-01')",[review,owner,JSON.stringify(signed)]);
  const commit=async(who=owner,req=request,p=purpose,r=review)=>(await db.query("select private.taxonomy_commit_signed_capture_v2($1,$2,$3,$4) as v",[who,req,p,r])).rows[0].v;
  await assert.rejects(commit(),/CATALOG_V2_REVIEW_NOT_BOUND/);
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,'2026-12-07',$4::jsonb)",[review,owner,request,JSON.stringify({saved:true,authoritative:true,reviewId:review,accountId:owner,profileId:profile,profileStatus:'ACTIVE'})]);
  await assert.rejects(commit(other),/CATALOG_V2_REVIEW_NOT_BOUND/);
  await db.exec("update private.worker_ai_saves set created_at='2026-12-05'");
  await assert.rejects(commit(),/CATALOG_V2_REVIEW_NOT_BOUND/);
  await db.exec("update private.worker_ai_saves set created_at='2026-12-07'");
  const tampered=structuredClone(signed);tampered.profile.skills=['Drugi posao'];
  await db.query("update private.worker_ai_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(tampered),review]);
  await assert.rejects(commit(),/CATALOG_V2_REVIEW_NOT_BOUND/);
  const wrongFacts=await sign({...doc,profile:{skills:['Drugi posao']}});
  await db.query("update private.worker_ai_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(wrongFacts),review]);
  await assert.rejects(commit(),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  const badHandoff=await sign({...doc,classificationCandidates:doc.classificationCandidates.map(p=>({...p,handoff:'unconfirmed'}))});
  await db.query("update private.worker_ai_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(badHandoff),review]);
  await assert.rejects(commit(),/CATALOG_V2_REVIEW_HANDOFF_INVALID/);
  await db.query("update private.worker_ai_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(signed),review]);
  assert.deepEqual(await boundSnapshot(db),env);
  // Failure of existing receipt INSERT must roll back catalog mutation.
  await db.exec("alter table private.work_taxonomy_review_batches_v1 add constraint fixture_receipt_abort check(result->>'status'<>'COMMITTED_V2')");
  await assert.rejects(commit(),/fixture_receipt_abort/);
  assert.deepEqual(await boundSnapshot(db),env);
  await db.exec("alter table private.work_taxonomy_review_batches_v1 drop constraint fixture_receipt_abort");
  const receipt=await commit();
  assert.equal(receipt.status,'COMMITTED_V2');assert.equal(receipt.extendedCount,1);
  assert.equal(receipt.items[0].categoryId,service);assert.equal(receipt.requiresBinding,true);
  assert.equal(receipt.notificationAuthority,'NONE');
  assert.deepEqual(receipt.items[0].handoff,{required:false});
  assert.equal(receipt.items[0].scopeWitness.length,1);
  assert.equal(receipt.items[0].scopeWitness[0].categoryId,service);
  assert.match(receipt.items[0].scopeWitness[0].pathFingerprint,/^[0-9a-f]{64}$/);
  await db.exec("update private.work_taxonomy_control set catalog_version=3");
  assert.deepEqual(await commit(),receipt);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_review_batches_v1")).rows[0].n,1);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_audit")).rows[0].n,1);
  // Review approved after expiry or an unrelated request cannot replay.
  await assert.rejects(commit(owner,'00000000-0000-4000-8000-000000000031'),/CATALOG_V2_REVIEW_NOT_BOUND/);
  for(const role of ['anon','authenticated','service_role'])assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_commit_signed_capture_v2(uuid,uuid,text,uuid)','EXECUTE') as v",[role])).rows[0].v,false);
  // NEED uses its distinct historical digest formula and actual location/fact
  // slots. A mismatched extra mode must never be accepted from the proposal.
  const nreview='00000000-0000-4000-8000-000000000021',nrequest='00000000-0000-4000-8000-000000000032',nenv=await boundSnapshot(db);
  const ndecision={...d,mode:'ON_SITE',action:'REUSE_EXISTING'};
  const nslots=[{service:d.service,mode:'ON_SITE'}];
  const nc=singlePassCapturePlanV2({envelope:nenv,purpose:'NEED_SERVICE',expectedItems:nslots,decisions:[ndecision]});
  const ndoc={reviewId:nreview,accountId:owner,canAccept:true,classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCatalogVersion:nenv.snapshot.version,classificationCatalogFingerprint:nenv.catalogFingerprint,classificationCandidates:nc.proposals,reviewedServiceModes:nslots,location:{geography:{mode:'STATIONARY'}},publicProjection:[{key:'need.category',status:'NEEDS_CONFIRMATION',value:d.service}]};
  const signNeed=async(doc)=>(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',$1::jsonb,'policy','{}'::jsonb)::text,'sha256'),'hex')) as v",[JSON.stringify(doc)])).rows[0].v;
  const nbad=await signNeed({...ndoc,location:{geography:{mode:'REMOTE'}}});
  await db.query("insert into private.ai_task_reviews(id,account_id,policy_binding,envelope,expires_at) values($1,$2,'{}',$3::jsonb,'2027-01-01')",[nreview,owner,JSON.stringify(nbad)]);
  await db.query("insert into private.ai_task_review_commands values($1,$2,$3,'ACCEPTED','2026-12-07')",[nreview,owner,nrequest]);
  await assert.rejects(commit(owner,nrequest,'NEED_SERVICE',nreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  await db.query("update private.ai_task_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(await signNeed(ndoc)),nreview]);
  const nr=await commit(owner,nrequest,'NEED_SERVICE',nreview);assert.equal(nr.items[0].categoryId,service);
  assert.equal(nr.catalogVersion,3);assert.equal(nr.createdCount,0);
  assert.equal(Object.hasOwn(nr.items[0],'handoff'),false);
  const rreview='00000000-0000-4000-8000-000000000022',rrequest='00000000-0000-4000-8000-000000000033';
  const rc=singlePassCapturePlanV2({envelope:nenv,purpose:'NEED_SERVICE',expectedItems:[{service:d.service,mode:'REMOTE'}],decisions:[{...d,action:'REUSE_EXISTING'}]});
  const rdoc={...ndoc,reviewId:rreview,location:{geography:{mode:'REMOTE'}},classificationCandidates:rc.proposals,reviewedServiceModes:[{service:d.service,mode:'REMOTE'}],publicProjection:[...ndoc.publicProjection,{key:'need.handoff',status:'NEEDS_CONFIRMATION',value:{required:false}}]};
  const conflict=await signNeed({...rdoc,classificationCandidates:rc.proposals.map(p=>({...p,handoff:{required:true}}))});
  await db.query("insert into private.ai_task_reviews(id,account_id,policy_binding,envelope,expires_at) values($1,$2,'{}',$3::jsonb,'2027-01-01')",[rreview,owner,JSON.stringify(conflict)]);
  await db.query("insert into private.ai_task_review_commands values($1,$2,$3,'ACCEPTED','2026-12-07')",[rreview,owner,rrequest]);
  await assert.rejects(commit(owner,rrequest,'NEED_SERVICE',rreview),/CATALOG_V2_REVIEW_HANDOFF_INVALID/);
  await db.query("update private.ai_task_reviews set envelope=$1::jsonb where id=$2",[JSON.stringify(await signNeed(rdoc)),rreview]);
  const rr=await commit(owner,rrequest,'NEED_SERVICE',rreview);
  assert.deepEqual(rr.items[0].handoff,{required:false});
  assert.deepEqual(await commit(owner,rrequest,'NEED_SERVICE',rreview),rr);
  // Both execution modes must be explicitly signed for the SAME service and
  // physical anchor; REMOTE handoff is required only on the REMOTE item.
  const mreview='00000000-0000-4000-8000-000000000023',mrequest='00000000-0000-4000-8000-000000000034';
  const mslots=[...nslots,{service:d.service,mode:'REMOTE'}];
  const mc=singlePassCapturePlanV2({envelope:nenv,purpose:'NEED_SERVICE',expectedItems:mslots,decisions:[ndecision,{...d,action:'REUSE_EXISTING'}]});
  const mdoc={...rdoc,reviewId:mreview,location:{geography:{mode:'STATIONARY',acceptsRemote:true}},reviewedServiceModes:mslots,classificationCandidates:mc.proposals};
  const putMixed=async doc=>{await db.query("insert into private.ai_task_reviews(id,account_id,policy_binding,envelope,expires_at) values($1,$2,'{}',$3::jsonb,'2027-01-01') on conflict(id) do update set envelope=excluded.envelope",[mreview,owner,JSON.stringify(await signNeed(doc))]);};
  await putMixed({...mdoc,publicProjection:ndoc.publicProjection});
  await db.query("insert into private.ai_task_review_commands values($1,$2,$3,'ACCEPTED','2026-12-07')",[mreview,owner,mrequest]);
  await assert.rejects(commit(owner,mrequest,'NEED_SERVICE',mreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  for(const geography of [{mode:'STATIONARY'},{mode:'STATIONARY',acceptsRemote:false},{mode:'STATIONARY',acceptsRemote:'true'}]){
   await putMixed({...mdoc,location:{geography}});
   await assert.rejects(commit(owner,mrequest,'NEED_SERVICE',mreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  }
  await putMixed({...mdoc,location:{geography:{mode:'REMOTE',acceptsRemote:true}}});
  await assert.rejects(commit(owner,mrequest,'NEED_SERVICE',mreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  for(const mode of ['POINT_TO_POINT','MULTI_STOP']){
   await putMixed({...mdoc,location:{geography:{mode,acceptsRemote:true}}});
   await assert.rejects(commit(owner,mrequest,'NEED_SERVICE',mreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  }
  await putMixed({...mdoc,reviewedServiceModes:[mslots[0],mslots[0]]});
  await assert.rejects(commit(owner,mrequest,'NEED_SERVICE',mreview),/CATALOG_V2_REVIEW_FACTS_INVALID/);
  await putMixed(mdoc);
  const mr=await commit(owner,mrequest,'NEED_SERVICE',mreview);
  assert.deepEqual(mr.items,[{service:d.service,mode:'ON_SITE',categoryId:service},{service:d.service,mode:'REMOTE',categoryId:service,handoff:{required:false}}]);
  assert.deepEqual(await commit(owner,mrequest,'NEED_SERVICE',mreview),mr);
 }finally{await db.close()}
});


test('AI-14.5 scope witness freezes real directional service paths, not unrelated catalog versions or siblings',async()=>{
 const db=await setup();
 try{
  await db.exec(candidate.replace(guard,''));
  const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0');
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Dom i popravke','ESTABLISHED','GROUP'),($3,$2,'Molerski radovi','ESTABLISHED','SERVICE'),($4,$3,'Grupa dekoracija','ESTABLISHED','GROUP'),($5,$4,'Krečenje zidova','ESTABLISHED','SERVICE'),($6,$2,'Keramičarski radovi','ESTABLISHED','SERVICE'),($7,$3,'Savet o bojama','ESTABLISHED','SERVICE')",[1,2,3,4,5,6,7].map(id));
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE'),($2,'ON_SITE'),($3,'ON_SITE'),($4,'REMOTE')",[3,5,6,7].map(id));
  const cover=async(source,mode)=>(await db.query("select private.taxonomy_review_scope_witness_v2($1,$2) as v",[source,mode])).rows[0].v;
  const witness=await cover(id(3),'ON_SITE');
  assert.deepEqual(witness.map(x=>x.categoryId),[id(3),id(5)]);
  assert.ok(witness.every(x=>/^[0-9a-f]{64}$/.test(x.pathFingerprint)));
  assert.deepEqual(await cover(id(2),'ON_SITE'),[]);
  assert.deepEqual(await cover(id(3),'REMOTE'),[]);
  assert.deepEqual((await cover(id(5),'ON_SITE')).map(x=>x.categoryId),[id(5)]);
  const path=async(target)=>(await db.query("select category_id::text id,depth,mode_supported,path_fingerprint from private.taxonomy_service_path_witness_v2($1,'ON_SITE')",[target])).rows;
  const p=(await path(id(5))).find(x=>x.id===id(3));assert.equal(p.depth,2);
  assert.equal(p.path_fingerprint,witness[1].pathFingerprint);
  await db.query("update private.work_taxonomy_categories set label='Druga keramika' where id=$1",[id(6)]);
  await db.exec("update private.work_taxonomy_control set catalog_version=2");
  assert.deepEqual(await cover(id(3),'ON_SITE'),witness);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,$2,'Gletovanje zidova','ESTABLISHED','SERVICE')",[id(8),id(3)]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[id(8)]);
  const expanded=await cover(id(3),'ON_SITE');
  assert.deepEqual(expanded.slice(0,2),witness);assert.equal(expanded.length,3);
  assert.ok(!witness.some(x=>x.categoryId===id(8)));
  await db.query("update private.work_taxonomy_categories set label='Dekorativno krečenje' where id=$1",[id(5)]);
  assert.notEqual((await cover(id(3),'ON_SITE'))[1].pathFingerprint,witness[1].pathFingerprint);
  await db.query("update private.work_taxonomy_categories set parent_id=$2 where id=$1",[id(5),id(6)]);
  assert.ok(!(await cover(id(3),'ON_SITE')).some(x=>x.categoryId===id(5)));
  for(const role of ['anon','authenticated','service_role']){
   assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_review_scope_witness_v2(uuid,text)','EXECUTE') as v",[role])).rows[0].v,false);
   assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_service_path_witness_v2(uuid,text)','EXECUTE') as v",[role])).rows[0].v,false);
  }
 }finally{await db.close()}
});


test('AI-15.1 shared scope fit requires current signed task and active worker scope; future descendants of a broad service match; no sibling, excluded or wrong-mode offers',async()=>{
 const db=await setup();
 try{
  // Representative rows/constraints of the real DEV surfaces; not live binders.
  await db.exec("create table public.needs(id uuid primary key,category_id uuid,revision integer,requester_account_id uuid,execution_location_mode text); create table public.need_requirement_details(need_id uuid primary key,handoff jsonb); create table private.work_taxonomy_need_snapshots(need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,reviewed_by_requester boolean,classification_state text); create table private.work_taxonomy_need_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,result jsonb); create table private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,result jsonb,bound_at timestamptz);  create table private.ai_task_review_commands(review_id uuid,account_id uuid,client_request_id uuid,need_id uuid,need_revision integer,state text); create table private.worker_ai_saves(review_id uuid,account_id uuid,client_request_id uuid,created_at timestamptz,receipt jsonb); create table private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,active boolean,handoff jsonb,confirmed_at timestamptz); create table private.work_taxonomy_worker_capabilities(worker_account_id uuid,category_id uuid,confirmed_at timestamptz,excluded boolean,origin text,updated_at timestamptz); create table private.worker_execution_mode_choices(worker_profile_id uuid,worker_account_id uuid,modes text[],confirmed_at timestamptz,consent_source text); create table public.app_profiles(id uuid primary key,account_id uuid,kind text,profile_status text,radius_km integer,operating_country_code text,city text,skills text[],exclusions text[],rating_worker numeric); create function private.taxonomy_handoff_valid_v1(jsonb) returns boolean language sql immutable as 'select jsonb_typeof($1)=''object'''; create function private.taxonomy_handoff_compatible_v1(jsonb,jsonb) returns boolean language sql immutable as 'select $1=$2';");
  await db.exec(candidate.replace(guard,''));
  const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0');
  const [root,group,broad,child,sibling,grand,owner,worker,profile,review,request]=[1,2,3,4,5,6,11,12,13,14,15].map(id);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Dom i popravke','ESTABLISHED','GROUP'),($3,$2,'Molerski radovi','ESTABLISHED','SERVICE'),($4,$3,'Krečenje zidova','ESTABLISHED','SERVICE'),($5,$2,'Keramičarski radovi','ESTABLISHED','SERVICE'),($6,$4,'Dekorativno krečenje','ESTABLISHED','SERVICE')",[root,group,broad,child,sibling,grand]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE'),($2,'ON_SITE'),($3,'ON_SITE'),($4,'ON_SITE'),($1,'REMOTE'),($2,'REMOTE')",[broad,child,sibling,grand]);
  const cover=async(category,mode)=>(await db.query("select private.taxonomy_review_scope_witness_v2($1,$2) as v",[category,mode])).rows[0].v;
  const on=await cover(broad,'ON_SITE'),remote=await cover(broad,'REMOTE');
  const batch={schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items:[{categoryId:broad,mode:'ON_SITE',scopeWitness:on},{categoryId:broad,mode:'REMOTE',scopeWitness:remote,handoff:{required:false}}]};
  await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,source_review_id,purpose,catalog_version,result) values($1,$2,$3,'WORKER_CAPABILITY',1,$4::jsonb)",[worker,request,review,JSON.stringify(batch)]);
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,statement_timestamp()-interval '1 hour',$4::jsonb)",[review,worker,request,JSON.stringify({saved:true,authoritative:true,profileId:profile,profileStatus:'ACTIVE'})]);
  await db.query("insert into private.work_taxonomy_worker_bindings_v1 values($1,$2,$3,$4,1,'{\"status\":\"BOUND_WORKER_SERVICES_V2\"}',statement_timestamp())",[worker,request,review,profile]);
  await db.query("insert into private.worker_execution_mode_choices select $1,$2,array['ON_SITE','REMOTE'],bound_at,'EXPLICIT_PROFILE_REVIEW' from private.work_taxonomy_worker_bindings_v1",[profile,worker]);
  await db.query("insert into private.work_taxonomy_worker_capabilities select $1,$2,bound_at,false,'WORKER_CONFIRMED',bound_at from private.work_taxonomy_worker_bindings_v1",[worker,broad]);
  await db.query("insert into private.taxonomy_confirmed_worker_modes_v1 select $1,$2,mode,$3,$4,true,case when mode='REMOTE' then '{\"required\":false}'::jsonb else null end,bound_at from private.work_taxonomy_worker_bindings_v1 cross join unnest(array['ON_SITE','REMOTE']) mode",[worker,broad,review,request]);
  await db.query("insert into public.app_profiles values($1,$2,'WORKER','ACTIVE',10,'RS','Novi Sad',ARRAY['Molerski radovi'],'{}',null)",[profile,worker]);
  const bindNeed=async(number,category,scope,revision=1,handoff=null)=>{
   const need=id(number),nr=id(number+100),rq=id(number+200),scopes=Array.isArray(scope)?scope:[scope];
   await db.query("insert into public.needs values($1,$2,$3,$4,$5)",[need,category,revision,owner,scopes.includes('ON_SITE')?'STATIONARY':'REMOTE']);
   if(handoff)await db.query("insert into public.need_requirement_details values($1,$2::jsonb)",[need,JSON.stringify(handoff)]);
   await db.query("insert into private.work_taxonomy_need_snapshots values($1,$2,$3,1,true,'CONFIRMED')",[need,revision,category]);
   await db.query("insert into private.work_taxonomy_need_bindings_v1 values($1,$2,$3,$4,$5,$6,1,$7::jsonb)",[owner,rq,nr,need,revision,category,JSON.stringify({status:'BOUND_NEED_REVISION_V2',executionScopes:scopes})]);
   await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,source_review_id,purpose,catalog_version,result) values($1,$2,$3,'NEED_SERVICE',1,$4::jsonb)",[owner,rq,nr,JSON.stringify({schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items:scopes.map(mode=>({categoryId:category,mode,...(mode==='REMOTE'?{handoff}: {})}))})]);
   await db.query("insert into private.ai_task_review_commands values($1,$2,$3,$4,$5,'PUBLISHED')",[nr,owner,rq,need,revision]);
   return need;
  };
  const exact=await bindNeed(21,broad,'ON_SITE'),narrow=await bindNeed(22,child,'ON_SITE'),other=await bindNeed(23,sibling,'ON_SITE'),deep=await bindNeed(24,grand,'ON_SITE'),rem=await bindNeed(25,child,'REMOTE',1,{required:false}),badHandoff=await bindNeed(26,child,'REMOTE',1,{required:true,shippingCountries:['RS']});
  const fit=async(need,scope='ON_SITE')=>(await db.query("select private.taxonomy_scope_fit_v2($1,$2,$3) as v",[need,worker,scope])).rows[0].v;
  assert.equal(await fit(exact),'EXACT');assert.equal(await fit(narrow),'INHERITED_STANDARD');
  await db.query("update public.app_profiles set profile_status='DRAFT' where id=$1",[profile]);
  assert.equal(await fit(exact),'NO_SAFE_MATCH');
  await db.query("update public.app_profiles set profile_status='ACTIVE' where id=$1",[profile]);
  await db.query("update private.work_taxonomy_worker_capabilities set updated_at=confirmed_at+interval '1 second' where category_id=$1",[broad]);
  assert.equal(await fit(exact),'NO_SAFE_MATCH');
  await db.query("update private.work_taxonomy_worker_capabilities set updated_at=confirmed_at where category_id=$1",[broad]);
  assert.equal(await fit(exact),'EXACT');
  assert.equal(await fit(deep),'INHERITED_STANDARD');assert.equal(await fit(other),'NO_SAFE_MATCH');
  assert.equal(await fit(narrow,'REMOTE'),'NO_SAFE_MATCH');assert.equal(await fit(rem,'REMOTE'),'INHERITED_STANDARD');
  assert.equal(await fit(badHandoff,'REMOTE'),'NO_SAFE_MATCH');
  // Owner 09.12.2026: the live forward package (scope_dynamic_inheritance_20261209.sql) replaces the frozen
  // descendant list with the live path. A SERVICE added under the confirmed broad SERVICE after Save matches;
  // sibling, wrong mode and exclusions stay refused.
  const dyn=read('sql/scope_dynamic_inheritance_20261209.sql');
  await db.exec(dyn.slice(dyn.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2'),dyn.lastIndexOf('COMMIT;')));
  const future=id(9);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,$2,'Gletovanje zidova','ESTABLISHED','SERVICE')",[future,broad]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[future]);
  const later=await bindNeed(29,future,'ON_SITE');
  assert.equal(await fit(later),'INHERITED_STANDARD','a future descendant of the confirmed broad service matches');
  assert.equal(await fit(exact),'EXACT');assert.equal(await fit(narrow),'INHERITED_STANDARD');
  assert.equal(await fit(other),'NO_SAFE_MATCH');assert.equal(await fit(narrow,'REMOTE'),'NO_SAFE_MATCH');
  await db.query("insert into private.work_taxonomy_worker_capabilities select $1,$2,bound_at,true,'WORKER_CONFIRMED',bound_at from private.work_taxonomy_worker_bindings_v1",[worker,future]);
  assert.equal(await fit(later),'NO_SAFE_MATCH','an explicit exclusion on the path still wins');
  await db.query("delete from private.work_taxonomy_worker_capabilities where category_id=$1",[future]);
  const mixed=await bindNeed(28,child,['ON_SITE','REMOTE'],1,{required:false});
  assert.equal(await fit(mixed),'INHERITED_STANDARD');assert.equal(await fit(mixed,'REMOTE'),'INHERITED_STANDARD');
  const admitted=async(need,mode)=>(await db.query('select private.taxonomy_need_scope_admitted_v2($1,$2) v',[need,mode])).rows[0].v;
  assert.equal(await admitted(mixed,'REMOTE'),true);assert.equal(await admitted(mixed,'ON_SITE'),true);assert.equal(await admitted(narrow,'REMOTE'),false);
  // Execute the actual dispatch entry with its real typed scope admission.
  // Fully covered fixture tasks stop at the next existing guard: no delivery,
  // PostGIS or downstream dispatch dependencies are simulated as successes.
  await db.exec(`alter table public.needs add column status text default 'PUBLISHED',add column remaining_search_closed_at timestamptz,add column required_slots integer default 1;
   create table private.taxonomy_match_scope_control_v1(singleton boolean,enabled boolean);
   insert into private.taxonomy_match_scope_control_v1 values(true,false);
   create table public.need_selections(need_id uuid,status text,covered_slots integer);
   create function private.need_search_time_admitted_v1(uuid,timestamptz) returns boolean language sql stable as $f$select true$f$;`);
  const dispatchSql=read('sql/ai16_shared_matching_v2.candidate.sql');
  const dispatchStart=dispatchSql.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_next_wave(');
  const dispatchEnd=dispatchSql.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_remote_wave_v1b(',dispatchStart);
  assert.ok(dispatchStart>=0&&dispatchEnd>dispatchStart);await db.exec(dispatchSql.slice(dispatchStart,dispatchEnd));
  await db.query("insert into public.need_selections values($1,'SELECTED',1),($2,'SELECTED',1)",[mixed,rem]);
  const dispatch=async(n)=>(await db.query('select private.dispatch_next_wave($1) v',[n])).rows[0].v;
  assert.equal((await dispatch(mixed)).reason,'SLOTS_FILLED');assert.equal((await dispatch(rem)).reason,'SLOTS_FILLED');
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{status}','\"BOUND_NEED_REVISION\"') where need_id=$1",[mixed]);
  assert.deepEqual(await dispatch(mixed),{status:'STOPPED',reason:'TAXONOMY_PENDING',inserted:0});
  await db.exec('update private.taxonomy_match_scope_control_v1 set enabled=true');
  assert.equal((await dispatch(mixed)).reason,'TAXONOMY_PENDING','legacy switch cannot bypass the typed binding');
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{status}','\"BOUND_NEED_REVISION_V2\"') where need_id=$1",[mixed]);
  assert.equal((await dispatch(mixed)).reason,'SLOTS_FILLED');
  // Before typed-root cutover the original snapshot gate stays in charge.
  await db.query('update private.work_taxonomy_categories set node_kind=null where id=$1',[root]);
  await db.query("update private.work_taxonomy_need_snapshots set classification_state='PENDING' where need_id=$1",[mixed]);
  assert.equal((await dispatch(mixed)).reason,'TAXONOMY_PENDING');
  await db.exec('update private.taxonomy_match_scope_control_v1 set enabled=false');
  assert.equal((await dispatch(mixed)).reason,'SLOTS_FILLED');
  await db.query("update private.work_taxonomy_categories set node_kind='ROOT' where id=$1",[root]);
  await db.query("update private.work_taxonomy_need_snapshots set classification_state='CONFIRMED' where need_id=$1",[mixed]);
  assert.equal((await dispatch(mixed)).reason,'SLOTS_FILLED');
  // The existing application candidate consumes the same actual V2 receipt,
  // not the superseded public.needs.accepts_remote flag or a worker match.
  const appSql=read('sql/need_mixed_execution_application_candidate.sql');
  const appStart=appSql.indexOf('CREATE FUNCTION private.application_execution_scopes_v1(');
  const appEnd=appSql.indexOf('CREATE OR REPLACE FUNCTION private.agreement_exact_location_applicable_v1(',appStart);
  assert.ok(appStart>=0&&appEnd>appStart);
  await db.exec(appSql.slice(appStart,appEnd));
  const manualOptions=async()=>(await db.query("select private.application_execution_scopes_v1($1,$2,$3::jsonb) v",[mixed,id(99),JSON.stringify({responseAllowed:true,dispatchEligible:false,matchingExecutionScopes:[]})])).rows[0].v;
  assert.deepEqual(await manualOptions(),['ON_SITE','REMOTE']);
  // A signed receipt and an active leaf do not authorize an invalid ancestor
  // path. Admission, manual options and dispatch must all fail together.
  const assertScope=async(need,mode,mixed,scope,match={responseAllowed:true})=>db.query('select private.assert_application_execution_scope_v1($1,$2,$3,$4,$5,$6::jsonb)',[need,id(99),mode,mixed,scope,JSON.stringify(match)]);
  await assertScope(narrow,'STATIONARY',false,'ON_SITE');
  await assertScope(rem,'REMOTE',false,'REMOTE');
  await assertScope(narrow,'STATIONARY',false,null); // historical unscoped selection
  await assert.rejects(assertScope(narrow,'STATIONARY',false,'REMOTE'),/APPLICATION_EXECUTION_SCOPE_INVALID/);
  await assert.rejects(assertScope(narrow,'STATIONARY',false,'ON_SITE',{responseAllowed:false}),/APPLICATION_EXECUTION_SCOPE_INVALID/);
  const rejectedPath=async()=>{
   // The former mixed flag becomes false when the REMOTE path is lost;
   // explicit ON_SITE/REMOTE receipts must not bypass the current binding.
   await assert.rejects(assertScope(mixed,'STATIONARY',false,'ON_SITE'),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
   await assert.rejects(assertScope(mixed,'STATIONARY',false,null),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
   await assert.rejects(assertScope(rem,'REMOTE',false,'REMOTE'),/APPLICATION_EXECUTION_SCOPE_INVALID/);
   for(const mode of ['ON_SITE','REMOTE']){
    assert.equal(await admitted(mixed,mode),false);
    assert.equal(await fit(mixed,mode),'NO_SAFE_MATCH');
   }
   assert.deepEqual(await manualOptions(),[]);
   assert.deepEqual(await dispatch(mixed),{status:'STOPPED',reason:'TAXONOMY_PENDING',inserted:0});
  };
  await db.query("update private.work_taxonomy_categories set state='RETIRED' where id=$1",[group]);
  await rejectedPath();
  await db.query("update private.work_taxonomy_categories set state='ESTABLISHED',parent_id=id where id=$1",[group]);
  await rejectedPath();
  await db.query("update private.work_taxonomy_categories set parent_id=$2,node_kind=null where id=$1",[group,root]);
  await rejectedPath();
  await db.query("update private.work_taxonomy_categories set node_kind='GROUP' where id=$1",[group]);
  assert.deepEqual(await manualOptions(),['ON_SITE','REMOTE']);
  assert.equal((await dispatch(mixed)).reason,'SLOTS_FILLED');
  // Losing only REMOTE admission does not turn a signed BOTH receipt into an
  // implicit ON_SITE application; the worker may explicitly choose ON_SITE.
  await db.query("update public.need_requirement_details set handoff=null where need_id=$1",[mixed]);
  assert.equal(await admitted(mixed,'ON_SITE'),true);assert.equal(await admitted(mixed,'REMOTE'),false);
  assert.deepEqual(await manualOptions(),['ON_SITE']);
  await assert.rejects(assertScope(mixed,'STATIONARY',false,null),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  await assertScope(mixed,'STATIONARY',false,'ON_SITE');
  await assert.rejects(assertScope(mixed,'STATIONARY',false,'REMOTE'),/APPLICATION_EXECUTION_SCOPE_REQUIRED/);
  await db.query("update public.need_requirement_details set handoff='{\"required\":false}' where need_id=$1",[mixed]);
  assert.deepEqual(await manualOptions(),['ON_SITE','REMOTE']);
  // Legacy entry points intentionally delegate null to the shared writers.
  assert.match(appSql,/RETURN public\.rpc_submit_response_with_scope_v2\([^;]+NULL::text\);/);
  assert.match(appSql,/RETURN public\.rpc_resolve_stale_response_with_scope_v2\([^;]+NULL::text\);/);
  assert.doesNotMatch(appSql,/IF p_execution_scope IS NULL THEN RAISE EXCEPTION 'APPLICATION_EXECUTION_SCOPE_REQUIRED'/);
  assert.doesNotMatch(appSql,/\b(?:n|v_need)\.accepts_remote\b/);
  assert.match(appSql,/AGREEMENT_CANCELLED_FINAL/);
  assert.doesNotMatch(appSql,/CREATE OR REPLACE FUNCTION public\.rpc_(?:set_contact_grant|reveal_contact)\(/);
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{executionScopes}','[\"ON_SITE\"]') where need_id=$1",[mixed]);
  assert.equal(await fit(mixed),'INHERITED_STANDARD');assert.equal(await fit(mixed,'REMOTE'),'NO_SAFE_MATCH');assert.equal(await admitted(mixed,'REMOTE'),false);assert.deepEqual(await manualOptions(),['ON_SITE']);
  // Execute actual shared worker matcher and detail against existing signed
  // fixtures. Geography/calendar/reputation are narrow test seams; no claim
  // of full PostGIS or real delivery qualification.
  await db.exec("alter table public.needs add column category text,add column required_skills text[] default '{}',add column verified_identity_required boolean default false,add column task_country_code text,add column approximate_city text,add column approximate_lat numeric,add column approximate_lng numeric,add column starts_at timestamptz; create table public.worker_match_preferences(worker_profile_id uuid primary key,approximate_lat numeric,approximate_lng numeric,timezone text,proactive_notifications boolean); create table public.opportunity_deliveries(worker_account_id uuid,created_at timestamptz); create function private.effective_radius_km(integer) returns numeric language sql immutable as 'select $1::numeric'; create function private.worker_saved_areas_v1(uuid) returns jsonb language sql stable as $$select '[{\"city\":\"Novi Sad\"}]'::jsonb$$; create function private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric) returns boolean language sql immutable as $$select exists(select 1 from jsonb_array_elements($1) a where a->>'city'=$4)$$; create function private.haversine_km(numeric,numeric,numeric,numeric) returns numeric language sql immutable as 'select abs($1-$3)*111'; create function private.accounts_same_world(uuid,uuid) returns boolean language sql stable as $$select current_setting('fixture.world',true) is distinct from 'denied'$$; create function private.identity_admitted(uuid) returns boolean language sql immutable as 'select false'; create function private.lower_arr(text[]) returns text[] language sql immutable as $$select coalesce(array_agg(lower(x)),array[]::text[]) from unnest($1) x$$; create function private.work_kinds_v5(text[]) returns text[] language sql immutable as 'select private.lower_arr($1)'; create function private.worker_need_time_tier_v1(uuid,uuid) returns integer language sql stable as $$select case when current_setting('fixture.calendar',true)='blocked' then null else 2 end$$; create function private.account_reputation(uuid) returns jsonb language sql immutable as $$select '{}'::jsonb$$;");
  const actual=read('sql/ai16_shared_matching_v2.candidate.sql');
  for(const name of ['worker_need_fit_v1','match_detail_without_calendar']){
   const start=actual.indexOf('CREATE OR REPLACE FUNCTION private.'+name+'(');
   assert.ok(start>=0);const end=actual.indexOf('$function$;',actual.indexOf('AS $function$',start));
   await db.exec(actual.slice(start,end+'$function$;'.length));
  }
  await db.exec("create function private.worker_need_match_v1(nid uuid,pid uuid) returns boolean language sql stable security definer set search_path=pg_catalog as $$select coalesce((private.worker_need_fit_v1(nid,pid,true)->>'matches')::boolean,false)$$;");
  await db.query("update public.needs set category='Krečenje zidova',approximate_city='Novi Sad',task_country_code='RS' where id=$1",[mixed]);
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{executionScopes}','[\"ON_SITE\",\"REMOTE\"]') where need_id=$1",[mixed]);
  const full=async()=>(await db.query("select private.worker_need_fit_v1($1,$2,false) v",[mixed,profile])).rows[0].v;
  const detail=async()=>(await db.query("select private.match_detail_without_calendar($1,$2) v",[mixed,profile])).rows[0].v;
  const eligible=async()=>(await db.query("select private.worker_need_match_v1($1,$2) v",[mixed,profile])).rows[0].v;
  assert.deepEqual((await full()).matchingExecutionScopes,['ON_SITE','REMOTE']);
  assert.equal(await eligible(),true);assert.equal((await detail()).dispatchEligible,true);
  // Compose the V2 matcher with the actual R09 dispatch prefilter, not a
  // recreated rule. A matching task remains discoverable even if a push
  // would be redundant, paused or predates the worker activation clock.
  await db.exec(`alter table public.needs add column published_at timestamptz default '2026-12-08T12:00:00Z';
   alter table public.app_profiles add column worker_dispatch_eligible_since timestamptz;
   alter table public.opportunity_deliveries add column need_id uuid,add column need_revision integer;
   create table public.marketplace_responses(id uuid primary key,need_id uuid,worker_account_id uuid,submitted_against_need_revision integer,response_kind text,status text,created_at timestamptz);`);
  const r09=read('../supabase/migrations/20261128183009_r09_withdrawn_final.sql');
  const gateStart=r09.indexOf('CREATE OR REPLACE FUNCTION private.dispatch_cheap_candidate_admitted(');
  const gateEnd=r09.indexOf('$function$;',r09.indexOf('AS $function$',gateStart));
  assert.ok(gateStart>=0&&gateEnd>gateStart);await db.exec(r09.slice(gateStart,gateEnd+'$function$;'.length));
  const gate=async()=>(await db.query("select private.dispatch_cheap_candidate_admitted($1,$2) v",[mixed,profile])).rows[0].v;
  const discoveryOnly=async()=>{assert.equal(await eligible(),true);assert.equal(await gate(),false);};
  await discoveryOnly(); // no activation clock
  await db.query("update public.app_profiles set worker_dispatch_eligible_since='2026-12-08T12:00:00Z' where id=$1",[profile]);
  await discoveryOnly(); // equal publication time is not a new opportunity
  await db.query("update public.app_profiles set worker_dispatch_eligible_since='2026-12-08T11:59:59.999999Z' where id=$1",[profile]);
  assert.equal(await gate(),true);
  await db.query("insert into public.worker_match_preferences(worker_profile_id,timezone,proactive_notifications) values($1,'Europe/Belgrade',false)",[profile]);
  await discoveryOnly();assert.equal((await detail()).dispatchEligible,false);
  await db.query("update public.worker_match_preferences set proactive_notifications=true where worker_profile_id=$1",[profile]);
  assert.equal(await gate(),true);
  const offerId=id(990),oldOfferId=id(991);
  await db.query("insert into public.marketplace_responses values($1,$2,$3,0,'OFFER','SUBMITTED',statement_timestamp())",[offerId,mixed,worker]);
  assert.equal(await gate(),true,'a previous revision offer is not a current offer');
  await db.query("update public.marketplace_responses set submitted_against_need_revision=1 where id=$1",[offerId]);
  await discoveryOnly();
  await db.query("update public.marketplace_responses set submitted_against_need_revision=0,status='WITHDRAWN' where id=$1",[offerId]);
  await db.query("insert into public.marketplace_responses values($1,$2,$3,1,'OFFER','DRAFT',statement_timestamp()+interval '1 second')",[oldOfferId,mixed,worker]);
  await discoveryOnly(); // withdrawal is final, even with a newer draft
  await db.query("delete from public.marketplace_responses where need_id=$1",[mixed]);
  await db.query("insert into public.opportunity_deliveries(worker_account_id,created_at,need_id,need_revision) values($1,statement_timestamp(),$2,0)",[worker,mixed]);
  assert.equal(await gate(),true,'delivery deduplication is scoped to the revision');
  await db.query("update public.opportunity_deliveries set need_revision=1 where need_id=$1",[mixed]);
  await discoveryOnly();
  await db.query("delete from public.opportunity_deliveries where need_id=$1",[mixed]);
  assert.equal(await gate(),true);
  await db.query("update public.needs set approximate_city='Niš' where id=$1",[mixed]);
  assert.deepEqual((await full()).matchingExecutionScopes,['REMOTE']);
  assert.equal(await gate(),true);
  assert.equal((await detail()).dispatchEligible,true);assert.equal((await detail()).distanceToStartKm,null);
  // Continue through the real remote rotation, wave writer and transaction
  // budget. Only the event writer is a recording sink, geography and calendar
  // remain the named synthetic seams; no hosted push or PostGIS claim.
  await db.exec('BEGIN');
  try {
   await db.exec(`alter table public.needs add column approx_geog text,add column title text default 'Krečenje zidova',add column ends_at timestamptz,add column schedule_kind text default 'FLEXIBLE';
    alter table public.marketplace_responses add column covered_slots integer default 1;
    alter table public.opportunity_deliveries add column worker_profile_id uuid,add column dispatch_round_id uuid,add column match_score numeric,add column score_components jsonb,add column reason_codes text[],add column status text,add column expires_at timestamptz,add unique(worker_account_id,need_id,need_revision);
    create table private.marketplace_config(key text primary key,value jsonb);
    insert into private.marketplace_config values('dispatch_normal','{"waveSizes":[1],"targetResponses":1,"windowMinutes":5}'),('match_v1_dispatch','{"mode":"ALL","ceiling":10,"validMinutes":60,"remoteWaves":true,"remoteWaveSize":1,"remoteNextWaveSize":1,"remoteWaveMinutes":5,"remoteStopAfterResponses":2,"remoteCeiling":2,"workerDailyCap":1,"workerNotifyPerTransaction":50}');
    create table public.dispatch_rounds(id uuid primary key,need_id uuid,need_revision integer,round_no integer,urgency text,batch_size integer,target_responses integer,candidate_limit_used integer,budget_source text,status text,deadline_at timestamptz,created_at timestamptz default statement_timestamp(),stop_reason text);
    create table public.user_activity_events(recipient_user_id uuid,recipient_role text,event_type text,created_at timestamptz default statement_timestamp(),entity_id uuid,entity_version integer,dedupe_key text unique,payload jsonb,expires_at timestamptz);
    create function private.worker_calendar_conflict(uuid,timestamptz,timestamptz,uuid) returns boolean language sql stable as $f$select false$f$;
    create function private.emit_event(p_recipient uuid,p_role text,p_event_type text,p_entity_type text,p_entity_id uuid,p_entity_version integer,p_title text,p_body text,p_dedupe_key text,p_urgency text,p_payload jsonb,p_expires_at timestamptz) returns void language sql as $f$insert into public.user_activity_events(recipient_user_id,recipient_role,event_type,entity_id,entity_version,dedupe_key,payload,expires_at) values(p_recipient,p_role,p_event_type,p_entity_id,p_entity_version,p_dedupe_key,p_payload,p_expires_at)$f$;`);
   const retained=JSON.parse(read('sql/r13_native_matcher_20261108.preimage.json')).functions;
   for(const signature of ['private.dispatch_config_v1b(jsonb)','private.match_detail_for_calendar_interval(uuid,uuid,timestamp with time zone,timestamp with time zone)','private.match_detail(uuid,uuid)','private.remote_wave_candidates_v1b(uuid,integer,integer)']){
    const fn=retained.find(f=>f.signature===signature);assert.ok(fn,signature);await db.exec(fn.definition);
   }
   const cap=retained.find(f=>f.signature==='private.worker_notify_room_v1b(uuid,integer)');assert.ok(cap);
   const retire=read('sql/dispatch_retire_urgency_20261119.candidate.sql');
   const capPatch=retire.slice(retire.indexOf('DO $retire_worker_notify_cap$'),retire.indexOf(']; BEGIN',retire.indexOf('DO $retire_worker_notify_cap$')));
   let capDefinition=cap.definition;
   const patches=[...capPatch.matchAll(/\$old\$([\s\S]*?)\$old\$,\$new\$([\s\S]*?)\$new\$/g)];assert.equal(patches.length,2);
   for(const [,before,after] of patches){assert.equal(capDefinition.split(before).length,2);capDefinition=capDefinition.replace(before,()=>after);}
   await db.exec(capDefinition);
   assert.equal((await db.query("select md5(prosrc) v from pg_proc where oid='private.worker_notify_room_v1b(uuid,integer)'::regprocedure")).rows[0].v,'e3e40bcc507bb0a99817d8cdd555dbcc');
   const remoteEnd=dispatchSql.indexOf('$function$;',dispatchSql.indexOf('AS $function$',dispatchEnd));assert.ok(remoteEnd>dispatchEnd);
   await db.exec(dispatchSql.slice(dispatchEnd,remoteEnd+'$function$;'.length));
   await db.query('delete from public.need_selections where need_id=$1',[mixed]);
   const counts=async()=> (await db.query('select (select count(*)::int from public.dispatch_rounds) rounds,(select count(*)::int from public.opportunity_deliveries) deliveries,(select count(*)::int from public.user_activity_events) events')).rows[0];
   const rotated=async()=> (await db.query('select pid::text as pid from private.remote_wave_candidates_v1b($1,1,1)',[mixed])).rows;
   assert.deepEqual(await rotated(),[{pid:profile}]);
   await db.query("insert into public.user_activity_events(recipient_user_id,recipient_role,event_type) values($1,'WORKER','OPPORTUNITY_AVAILABLE')",[worker]);
   assert.deepEqual(await rotated(),[],'daily cap excludes push only');assert.equal(await eligible(),true);
   await db.exec('delete from public.user_activity_events');
   await db.exec("select set_config('v1b.notified','50',true)");
   const deferred=await dispatch(mixed);assert.equal(deferred.deferred,'TRANSACTION_NOTIFY_BUDGET');assert.equal(deferred.inserted,0);
   assert.deepEqual(await counts(),{rounds:0,deliveries:0,events:0});
   await db.exec("select set_config('v1b.notified','0',true)");
   const sent=await dispatch(mixed);assert.equal(sent.status,'SENT');assert.equal(sent.remote,true);assert.equal(sent.inserted,1);
   assert.deepEqual(await counts(),{rounds:1,deliveries:1,events:1});
   const delivery=(await db.query('select worker_account_id::text as account,need_revision as revision,score_components as score from public.opportunity_deliveries')).rows[0];
   assert.equal(delivery.account,worker);assert.equal(delivery.revision,1);assert.deepEqual(delivery.score.matchingExecutionScopes,['REMOTE']);
   const event=(await db.query('select dedupe_key,payload from public.user_activity_events')).rows[0];
   assert.equal(event.dedupe_key,`opp:${mixed}:1:${worker}`);assert.equal(event.payload.needRevision,1);
   assert.equal((await db.query("select current_setting('v1b.notified') v")).rows[0].v,'1');
   assert.equal((await dispatch(mixed)).waiting,true);assert.deepEqual(await counts(),{rounds:1,deliveries:1,events:1});
   await db.exec("update public.dispatch_rounds set created_at=statement_timestamp()-interval '6 minutes'; update public.user_activity_events set created_at=statement_timestamp()-interval '25 hours'");
   assert.deepEqual(await rotated(),[],'delivery dedup survives daily cap expiry');
   assert.equal((await dispatch(mixed)).reason,'NO_ELIGIBLE_CANDIDATES');assert.deepEqual(await counts(),{rounds:2,deliveries:1,events:1});
   await db.exec("update private.marketplace_config set value=jsonb_set(value,'{remoteCeiling}','1') where key='match_v1_dispatch'");
   assert.equal((await dispatch(mixed)).reason,'DELIVERY_CEILING_REACHED');assert.deepEqual(await counts(),{rounds:2,deliveries:1,events:1});
  }finally{await db.exec('ROLLBACK')}
  await db.exec("set fixture.world='denied'");
  assert.equal(await eligible(),false);assert.equal(await gate(),false);assert.equal((await detail()).dispatchEligible,false);
  assert.equal((await detail()).responseAllowed,false);
  assert.ok((await detail()).hardBlockers.includes('OTHER_WORLD'));
  await db.exec("set fixture.world='allowed';set fixture.calendar='blocked'");
  assert.equal(await eligible(),false);assert.equal(await gate(),false);assert.equal((await detail()).dispatchEligible,false);
  await db.exec("set fixture.calendar='open'");
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=false where execution_scope='REMOTE'");
  assert.equal(await eligible(),false);assert.equal(await gate(),false);assert.equal((await detail()).dispatchEligible,false);
  assert.equal((await detail()).responseAllowed,true,'manual application is not a matching grant');
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=true where execution_scope='REMOTE'");
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{executionScopes}','[\"ON_SITE\"]') where need_id=$1",[mixed]);
  // Matching must consume the same handoff that was signed, not merely a compatible mutable row.
  await db.query("update public.need_requirement_details set handoff='{\"required\":true}' where need_id=$1",[rem]);
  await db.exec("update private.taxonomy_confirmed_worker_modes_v1 set handoff='{\"required\":true}' where execution_scope='REMOTE'");
  assert.equal(await fit(rem,'REMOTE'),'NO_SAFE_MATCH');
  await db.query("update public.need_requirement_details set handoff='{\"required\":false}' where need_id=$1",[rem]);
  assert.equal(await fit(rem,'REMOTE'),'NO_SAFE_MATCH');
  await db.exec("update private.taxonomy_confirmed_worker_modes_v1 set handoff='{\"required\":false}' where execution_scope='REMOTE'");
  assert.equal(await fit(rem,'REMOTE'),'INHERITED_STANDARD');
  // A path excluded by the worker prevents broad service fallback.
  await db.query("insert into private.work_taxonomy_worker_capabilities values($1,$2,now(),true,'WORKER_CONFIRMED',now())",[worker,child]);
  assert.equal(await fit(narrow),'NO_SAFE_MATCH');assert.equal(await fit(deep),'NO_SAFE_MATCH');assert.equal(await fit(exact),'EXACT');
  await db.query("delete from private.work_taxonomy_worker_capabilities where category_id=$1",[child]);
  // Owner 09.12.2026: a real new child of the confirmed broad service is covered (live path, no frozen list).
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,$2,'Gletovanje zidova','ESTABLISHED','SERVICE')",[id(7),broad]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[id(7)]);
  const newer=await bindNeed(27,id(7),'ON_SITE');assert.equal(await fit(newer),'INHERITED_STANDARD');
  await db.query("update private.work_taxonomy_categories set label='Druga keramika' where id=$1",[sibling]);
  assert.equal(await fit(narrow),'INHERITED_STANDARD');
  await db.query("update private.work_taxonomy_categories set label='Drugo krečenje' where id=$1",[child]);
  // Renaming a descendant does not change the worker's confirmed broad competence.
  assert.equal(await fit(narrow),'INHERITED_STANDARD');
  await db.query("update private.work_taxonomy_categories set label='Krečenje zidova' where id=$1",[child]);
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=false where execution_scope='ON_SITE'");
  assert.equal(await fit(exact),'NO_SAFE_MATCH');assert.equal(await fit(rem,'REMOTE'),'INHERITED_STANDARD');
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=true where execution_scope='ON_SITE'");
  await db.query("update private.worker_execution_mode_choices set modes=array['REMOTE']");
  assert.equal(await fit(exact),'NO_SAFE_MATCH');
  await db.query("update private.worker_execution_mode_choices set modes=array['ON_SITE','REMOTE']");
  await db.query("update public.needs set revision=2 where id=$1",[narrow]);assert.equal(await fit(narrow),'NO_SAFE_MATCH');
  await db.query("update private.work_taxonomy_need_bindings_v1 set result='{\"status\":\"BOUND_NEED_REVISION\"}' where need_id=$1",[exact]);
  assert.equal(await fit(exact),'NO_SAFE_MATCH');
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,statement_timestamp(),$4::jsonb)",[id(16),worker,id(17),JSON.stringify({saved:true,authoritative:true,profileId:profile,profileStatus:'ACTIVE'})]);
  assert.equal(await fit(rem,'REMOTE'),'NO_SAFE_MATCH');
  for(const role of ['anon','authenticated','service_role'])assert.equal((await db.query("select has_function_privilege($1,'private.taxonomy_scope_fit_v2(uuid,uuid,text)','EXECUTE') as v",[role])).rows[0].v,false);
 }finally{await db.close()}
});

test('AI-15.3 existing owned binding candidate is source-only and pairs V2 with the existing declaration trigger',async()=>{
 const db=await setup();
 try{
  const sql=read('sql/ai15_owned_bindings_v2.candidate.sql');
  await assert.rejects(db.exec(sql),/AI15_OWNED_BINDING_INTEGRAL_REVIEW_REQUIRED/);
  await db.exec('ROLLBACK');
  // Explicit source guards are never removed in deployment; this fixture
  // exercises the real replacement function bodies using representative rows.
  await db.exec("create schema auth; create schema extensions; create function auth.jwt() returns jsonb language sql as $$select '{\"role\":\"service_role\"}'::jsonb$$; create function auth.uid() returns uuid language sql as $$select null::uuid$$; create function extensions.digest(text,text) returns bytea language sql immutable as 'select sha256(convert_to($1,''UTF8''))'; create function private.closure_assert_open(uuid) returns void language sql as 'select null::void'; create function private.taxonomy_normalize_v1(text) returns text language sql immutable as 'select lower(btrim($1))'; create function private.taxonomy_handoff_valid_v1(jsonb) returns boolean language sql as $$select jsonb_typeof($1)='object'$$; create function private.taxonomy_execution_scope_v1(text) returns text language sql as $$select case when $1='REMOTE' then 'REMOTE' when $1='STATIONARY' then 'ON_SITE' end$$; create function private.taxonomy_category_path_valid_v1(uuid) returns boolean language sql as 'select true'; alter table private.work_taxonomy_categories add column canonical_key text; create table private.work_taxonomy_aliases(category_id uuid,normalized_key text); create table private.worker_ai_reviews(id uuid primary key,account_id uuid,base_hash text,envelope jsonb,created_at timestamptz,expires_at timestamptz); create table private.worker_ai_saves(review_id uuid,account_id uuid,client_request_id uuid,created_at timestamptz,receipt jsonb); create table private.ai_task_reviews(id uuid primary key,account_id uuid,envelope jsonb,policy_binding jsonb); create table private.ai_task_review_commands(review_id uuid,account_id uuid,client_request_id uuid,need_id uuid,need_revision integer,state text); create table public.app_profiles(id uuid primary key,account_id uuid,kind text,profile_status text,skills text[],updated_at timestamptz); create table public.needs(id uuid primary key,requester_account_id uuid,revision integer,status text,category_id uuid,category text,execution_location_mode text); create table public.need_requirement_details(need_id uuid primary key,handoff jsonb); create table private.work_taxonomy_need_snapshots(need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,reviewed_by_requester boolean,source text,classification_state text,original_category text,primary key(need_id,need_revision)); create table private.work_taxonomy_need_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,result jsonb,primary key(owner_account_id,request_key)); create table private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,result jsonb,primary key(owner_account_id,request_key)); create table private.work_taxonomy_worker_capabilities(worker_account_id uuid,category_id uuid,confirmed_at timestamptz,allow_related_offers boolean,excluded boolean,origin text,updated_at timestamptz default statement_timestamp(),primary key(worker_account_id,category_id)); create table private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,confirmed_at timestamptz,active boolean,handoff jsonb,primary key(worker_account_id,category_id,execution_scope)); create table private.worker_execution_mode_choices(worker_profile_id uuid primary key,worker_account_id uuid,modes text[],consent_source text,confirmed_at timestamptz,updated_at timestamptz); create table private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,revision integer,previous_revision integer,client_request_id uuid,declared_at timestamptz,declaration_scope text default 'PROFILE'); create function private.provider_service_categories_v1(uuid) returns table(category_id uuid) language sql as $$select distinct cap.category_id from private.work_taxonomy_worker_capabilities cap join private.taxonomy_confirmed_worker_modes_v1 m on m.category_id=cap.category_id and m.worker_account_id=cap.worker_account_id where cap.worker_account_id=$1 and not cap.excluded and m.active$$; ");
  await db.exec(candidate.replace(guard,''));
  await db.exec(sql.replace(/DO \$ai15_owned_binding_source_only\$[\s\S]*?\$ai15_owned_binding_source_only\$;/,'').replace(/DO \$ai15_owned_binding_preimage\$[\s\S]*?\$ai15_owned_binding_preimage\$;/,''));
  await db.exec("create trigger fixture_capacity after insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.worker_provider_capacity_bind_review_v1()");
  await db.exec("alter table private.work_taxonomy_worker_bindings_v1 add column bound_at timestamptz default statement_timestamp(); create table private.worker_ai_sessions(conversation_id uuid,account_id uuid,profile_id uuid,revision integer,candidate jsonb,base_hash text,safety text); create table private.worker_ai_turns(conversation_id uuid); create table private.work_taxonomy_gemini_turn_hints_v1(id uuid primary key,account_id uuid,conversation_id uuid,purpose text,source_fingerprint text,catalog_version bigint,proposals jsonb,catalog_resolution jsonb,created_at timestamptz default statement_timestamp()); create function extensions.digest(bytea,text) returns bytea language sql immutable as 'select sha256($1)'; create function private.worker_ai_source_hash(uuid) returns text language sql stable as $$select 'base'::text$$; create function private.worker_ai_initial(uuid) returns jsonb language sql stable as $$select '{}'::jsonb$$;");

  const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0');
  const [root,broad,child,owner,worker,profile,review,request,need,nreview,nrequest]=[1,2,3,11,12,13,14,15,16,17,18].map(id);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind,canonical_key) values($1,null,'USKOČI','ESTABLISHED','ROOT','uskoči'),($2,$1,'Molerski radovi','ESTABLISHED','SERVICE','molerski radovi'),($3,$2,'Krečenje zidova','ESTABLISHED','SERVICE','krečenje zidova')",[root,broad,child]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE'),($1,'REMOTE'),($2,'ON_SITE')",[broad,child]);
  const cover=async(mode)=>(await db.query("select private.taxonomy_review_scope_witness_v2($1,$2) v",[broad,mode])).rows[0].v;
  // Exercise the actual V2 Edge capture -> existing capacity review shape.
  // The raw decision uses an empty ID; the canonical signed proposal omits it.
  await db.exec("create function private.worker_ai_service_mode_context_v1(uuid,uuid) returns jsonb language sql as $$select '{}'::jsonb$$; create function private.worker_provider_capacity_context_v1(uuid,uuid,jsonb) returns jsonb language sql as $$select '{\"services\":[{\"service\":\"Gletovanje zidova\",\"categoryId\":null,\"capacity\":\"PRIVATE\",\"previousRevision\":0}]}'::jsonb$$; create function private.validate_worker_areas_v1(jsonb) returns jsonb language sql as 'select $1';");
  const env=await boundSnapshot(db),{singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
  const freshService='Gletovanje zidova',freshSlots=[{service:freshService,mode:'REMOTE'}];
  const capture=singlePassCapturePlanV2({envelope:env,purpose:'WORKER_CAPABILITY',expectedItems:freshSlots,decisions:[{service:freshService,mode:'REMOTE',action:'CREATE_CHILD',categoryId:'',parentId:broad,path:[{kind:'SERVICE',label:freshService,modes:['REMOTE']}],ambiguityPrompt:''}]});
  assert.ok(capture);assert.equal(Object.hasOwn(capture.proposals[0],'categoryId'),false);
  const capacityDoc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCandidates:capture.proposals,reviewedServiceModes:freshSlots,profile:{displayName:'Test korisnik',skills:[freshService]},missingRequired:[]};
  const capacityReview=async doc=>(await db.query("select private.worker_provider_capacity_review_v1($1,$2,$3::jsonb) v",[worker,id(99),JSON.stringify(doc)])).rows[0].v;
  const capacityResult=await capacityReview(capacityDoc);
  assert.equal(capacityResult.canAccept,true);
  assert.deepEqual(capacityResult.reviewedProviderCapacities,[{service:freshService,categoryId:null,capacity:'PRIVATE',previousRevision:0}]);
  await assert.rejects(capacityReview({...capacityDoc,classificationCandidates:capture.proposals.map(p=>({...p,categoryId:''}))}),/CAPACITY_CANONICAL_SERVICE_MISMATCH/);
  const service='Molerski radovi',handoff={required:false};
  const modes=[{service,mode:'ON_SITE'},{service,mode:'REMOTE'}];
  const plans=modes.map(m=>({...m,action:'REUSE_EXISTING',categoryId:broad,...(m.mode==='REMOTE'?{handoff}:{})}));
  const items=await Promise.all(modes.map(async m=>({...m,categoryId:broad,scopeWitness:await cover(m.mode),...(m.mode==='REMOTE'?{handoff}:{})})));
  const batch={schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',requiresBinding:true,capabilityAuthority:'NONE',notificationAuthority:'NONE',items};
  await db.query("insert into public.app_profiles values($1,$2,'WORKER','ACTIVE',array[$3],statement_timestamp()-interval '2 hours')",[profile,worker,service]);
  const saved={profileId:profile,accountId:worker,reviewId:review,saved:true,authoritative:true,profileStatus:'ACTIVE'};
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,statement_timestamp()-interval '1 hour',$4::jsonb)",[review,worker,request,JSON.stringify(saved)]);
  const putReview=async capacity=>{
   const doc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',canAccept:true,profileId:profile,accountId:worker,reviewId:review,classificationCandidates:plans,reviewedServiceModes:modes,profile:{skills:[service]},reviewedProviderCapacities:[{service,categoryId:broad,capacity,previousRevision:0}]};
   const signed=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(($1::jsonb||jsonb_build_object('baseHash','base'))::text,'sha256'),'hex')) v",[JSON.stringify(doc)])).rows[0].v;
   await db.query("insert into private.worker_ai_reviews values($1,$2,'base',$3::jsonb,statement_timestamp()-interval '2 hours',statement_timestamp()+interval '1 hour') on conflict(id) do update set envelope=excluded.envelope",[review,worker,JSON.stringify(signed)]);
   await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,source_review_id,purpose,catalog_version,result,review_digest,plans) values($1,$2,$3,'WORKER_CAPABILITY',1,$4::jsonb,$5,$6::jsonb) on conflict(owner_account_id,request_key) do update set review_digest=excluded.review_digest",[worker,request,review,JSON.stringify(batch),signed.displayedContentDigest,JSON.stringify(plans)]);
  };
  const bind=async()=>(await db.query("select private.worker_bind_confirmed_review_v1($1,$2,$3,$4) v",[worker,request,review,profile])).rows[0].v;
  await putReview('UNKNOWN');
  await db.query("update private.work_taxonomy_review_batches_v1 set result=result-'schema'||jsonb_build_object('status','COMMITTED') where request_key=$1",[request]);
  await assert.rejects(bind(),/WORKER_BINDER_ADMISSION_NOT_COMMITTED/);
  assert.equal((await db.query("select count(*)::int n from private.taxonomy_confirmed_worker_modes_v1")).rows[0].n,0);
  await db.query("update private.work_taxonomy_review_batches_v1 set result=$2::jsonb where request_key=$1",[request,JSON.stringify(batch)]);
  await assert.rejects(bind(),/CAPACITY_REVIEW_INVALID/);
  assert.equal((await db.query("select count(*)::int n from private.taxonomy_confirmed_worker_modes_v1")).rows[0].n,0);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_worker_bindings_v1")).rows[0].n,0);
  await putReview('PRIVATE');
  const receipt=await bind();assert.equal(receipt.status,'BOUND_WORKER_SERVICES_V2');assert.equal(receipt.serviceModeCount,2);
  assert.deepEqual(await bind(),receipt);
  assert.deepEqual((await db.query("select capacity,revision from private.provider_capacity_declarations_v1")).rows,[{capacity:'PRIVATE',revision:1}]);
  assert.deepEqual((await db.query("select handoff from private.taxonomy_confirmed_worker_modes_v1 where execution_scope='REMOTE'")).rows[0].handoff,handoff);
  // Read the actual candidate context after a completed V2 Save and again after
  // opening the same persisted choices on an inactive profile. The context is
  // readback only; it cannot activate a profile or grant matching.
  const contextSql=read('sql/ai15_worker_save_v2.candidate.sql');
  const contextStart=contextSql.indexOf('CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1');
  const contextEnd=contextSql.indexOf('CREATE OR REPLACE FUNCTION private.worker_remote_only_activation_ready_v1');
  await db.exec(contextSql.slice(contextStart,contextEnd));
  const ctxId=id(81);
  const candidateProfile={skills:[service]};
  await db.query("insert into private.worker_ai_sessions values($1,$2,$3,1,$4::jsonb,'base','ALLOW')",[ctxId,worker,profile,JSON.stringify(candidateProfile)]);
  const contextRead=async()=>(await db.query("select private.worker_ai_service_mode_context_v1($1,$2) v",[worker,ctxId])).rows[0].v;
  const expectedModes=modes.map(m=>({...m,categoryId:broad,...(m.mode==='REMOTE'?{handoff}:{})}));
  assert.deepEqual((await contextRead()).savedServices,expectedModes);
  await db.query("update public.app_profiles set profile_status='DRAFT' where id=$1",[profile]);
  await db.query("update private.worker_ai_saves set receipt=jsonb_set(receipt,'{profileStatus}','\"DRAFT\"') where review_id=$1",[review]);
  assert.deepEqual((await contextRead()).savedServices,expectedModes);
  assert.equal((await db.query("select profile_status from public.app_profiles where id=$1",[profile])).rows[0].profile_status,'DRAFT');
  // Current-source typed proposal is distinct from the saved authority and a
  // CREATE has no category UUID until the later signed Save.
  const pendingSkill='Gletovanje zidova';
  const pendingCandidate={skills:[service,pendingSkill]};
  await db.query("update private.worker_ai_sessions set candidate=$2::jsonb where conversation_id=$1",[ctxId,JSON.stringify(pendingCandidate)]);
  const source=(await db.query("select encode(extensions.digest(convert_to(candidate::text||'|'||revision::text||'|'||base_hash,'UTF8'),'sha256'),'hex') v from private.worker_ai_sessions where conversation_id=$1",[ctxId])).rows[0].v;
  await db.query("insert into private.work_taxonomy_gemini_turn_hints_v1(id,account_id,conversation_id,purpose,source_fingerprint,catalog_version,proposals,catalog_resolution) values($1,$2,$3,'WORKER_CAPABILITY',$4,$5,$6::jsonb,$7::jsonb)",[id(82),worker,ctxId,source,capture.catalogVersion,JSON.stringify(capture.proposals),JSON.stringify({schema:'CATALOG_CAPTURE_V2',state:'RESOLVED',catalogFingerprint:capture.catalogFingerprint})]);
  const pending=await contextRead();
  assert.deepEqual(pending.savedServices,expectedModes);
  assert.deepEqual(pending.draftServices,capture.proposals.map(p=>({service:p.service,mode:p.mode,categoryId:null,proposal:p})));
  await db.query("update private.work_taxonomy_gemini_turn_hints_v1 set catalog_resolution=jsonb_set(catalog_resolution,'{state}','\"DEFERRED\"') where id=$1",[id(82)]);
  assert.deepEqual((await contextRead()).draftServices,[]);
  await db.query("update public.app_profiles set profile_status='ACTIVE' where id=$1",[profile]);
  await db.query("update private.worker_ai_saves set receipt=jsonb_set(receipt,'{profileStatus}','\"ACTIVE\"') where review_id=$1",[review]);

  const ndoc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCandidates:plans,reviewedServiceModes:modes,location:{geography:{mode:'STATIONARY',acceptsRemote:true}},publicProjection:[{key:'need.category',status:'NEEDS_CONFIRMATION',value:service},{key:'need.handoff',status:'NEEDS_CONFIRMATION',value:handoff}]};
  const nsigned=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',$1::jsonb,'policy','{}'::jsonb)::text,'sha256'),'hex')) v",[JSON.stringify(ndoc)])).rows[0].v;
  await db.query("insert into private.ai_task_reviews values($1,$2,$3::jsonb,'{}')",[nreview,owner,JSON.stringify(nsigned)]);
  await db.query("insert into private.ai_task_review_commands values($1,$2,$3,$4,1,'ACCEPTED')",[nreview,owner,nrequest,need]);
  await db.query("insert into public.needs values($1,$2,1,'DRAFT',null,$3,'STATIONARY')",[need,owner,service]);
  await db.query("insert into public.need_requirement_details values($1,'{\"required\":true}')",[need]);
  await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,source_review_id,purpose,catalog_version,result,review_digest,plans) values($1,$2,$3,'NEED_SERVICE',1,$4::jsonb,$5,$6::jsonb)",[owner,nrequest,nreview,JSON.stringify({...batch,items:[{service,mode:'ON_SITE',categoryId:broad},{service,mode:'REMOTE',categoryId:broad,handoff}]}),nsigned.displayedContentDigest,JSON.stringify(ndoc.classificationCandidates)]);
  const needBind=async()=>(await db.query("select public.rpc_taxonomy_bind_reviewed_need_service($1,$2,$3,$4,1) v",[owner,nrequest,nreview,need])).rows[0].v;
  await db.query("update private.work_taxonomy_review_batches_v1 set result=result-'schema'||jsonb_build_object('status','COMMITTED') where request_key=$1",[nrequest]);
  await assert.rejects(needBind(),/NEED_BINDER_ADMISSION_NOT_COMMITTED/);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_need_bindings_v1 where request_key=$1",[nrequest])).rows[0].n,0);
  await db.query("update private.work_taxonomy_review_batches_v1 set result=result||jsonb_build_object('schema','CATALOG_REVIEW_BATCH_V2','status','COMMITTED_V2') where request_key=$1",[nrequest]);
  await assert.rejects(needBind(),/NEED_BINDER_HANDOFF_STALE/);
  await db.query("update public.need_requirement_details set handoff=$2::jsonb where need_id=$1",[need,JSON.stringify(handoff)]);
  const nr=await needBind();assert.equal(nr.status,'BOUND_NEED_REVISION_V2');assert.equal(nr.categoryId,broad);assert.deepEqual(nr.executionScopes,['ON_SITE','REMOTE']);
  assert.deepEqual(await needBind(),nr);
  // The exact typed application source is evaluated with the REAL admitted
  // Need binding and the existing capacity reviewer, never the raw model.
  await db.exec("alter table private.worker_ai_sessions add column open_request_id uuid; create table public.marketplace_responses(id uuid primary key,worker_account_id uuid,worker_profile_id uuid,need_id uuid,current_version integer,response_kind text,status text,withdrawn_at timestamptz,submitted_at timestamptz,submitted_against_need_revision integer); create table private.response_application_snapshots(response_id uuid,response_version integer,worker_profile_id uuid,provider_capacity_category_id uuid,execution_scope text,provider_capacity_revision integer,provider_capacity text)");
  const appSourceId=id(201),appConv=id(202),appSourceRev=(await db.query("select coalesce(max(revision),0)::int n from private.provider_capacity_declarations_v1 where account_id=$1 and category_id=$2",[worker,broad])).rows[0].n;
  await db.query("insert into private.worker_ai_sessions(account_id,conversation_id,profile_id,open_request_id) values($1,$2,$3,$4)",[worker,appConv,profile,appSourceId]);
  await db.query("insert into public.marketplace_responses values($1,$2,$3,$4,1,'OFFER','SUBMITTED',null,statement_timestamp(),1)",[appSourceId,worker,profile,need]);
  await db.query("insert into private.response_application_snapshots values($1,1,$2,$3,'REMOTE',$4,'PRIVATE')",[appSourceId,profile,broad,appSourceRev]);
  const appEnv=await boundSnapshot(db),appCapture=singlePassCapturePlanV2({envelope:appEnv,purpose:'WORKER_CAPABILITY',expectedItems:modes,decisions:modes.map(m=>({...m,action:'REUSE_EXISTING',categoryId:broad,parentId:'',path:[],ambiguityPrompt:''}))});
  assert.ok(appCapture);
  const appSource={schema:'APPLICATION_SERVICE_SOURCE_V2',applicationId:appSourceId,applicationVersion:1,needId:need,needRevision:1,categoryId:broad,service,applicationScope:'REMOTE',selectedModes:['ON_SITE','REMOTE'],capacity:'BUSINESS',previousRevision:appSourceRev};
  const appDoc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',classificationCandidates:appCapture.proposals,reviewedServiceModes:modes,profile:{displayName:'Test radnik',skills:[service],location:{city:'Novi Sad',operatingCountryCode:'RS'}},activate:false,missingRequired:[],applicationServiceSource:appSource};
  const appReview=async(doc=appDoc)=>(await db.query("select private.worker_provider_capacity_review_v1($1,$2,$3::jsonb) v",[worker,appConv,JSON.stringify(doc)])).rows[0].v;
  const appResult=await appReview();assert.equal(appResult.canAccept,true);
  assert.deepEqual(appResult.reviewedProviderCapacities,[{service,categoryId:broad,capacity:'BUSINESS',previousRevision:appSourceRev}]);
  for(const changed of [{applicationVersion:2},{needRevision:2},{applicationScope:'ON_SITE'},{previousRevision:appSourceRev+1}]){
   const denied=await appReview({...appDoc,applicationServiceSource:{...appSource,...changed}});
   assert.equal(denied.canAccept,false,JSON.stringify(changed));
  }
  await assert.rejects(appReview({...appDoc,applicationServiceSource:{...appSource,selectedModes:['REMOTE','REMOTE']}}),/APPLICATION_SERVICE_TASK_CHANGED/);
  await assert.rejects(appReview({...appDoc,applicationServiceSource:{...appSource,selectedModes:['REMOTE']}}),/APPLICATION_SERVICE_TASK_CHANGED/,'unselected ON_SITE must not be admitted');
  const remoteOnly={...appDoc,classificationCandidates:appDoc.classificationCandidates.filter(p=>p.mode==='REMOTE'),reviewedServiceModes:modes.filter(m=>m.mode==='REMOTE'),applicationServiceSource:{...appSource,selectedModes:['REMOTE']}};
  assert.equal((await appReview(remoteOnly)).canAccept,true,'exact single-mode selection remains valid');
  await db.query("update private.response_application_snapshots set execution_scope=null where response_id=$1",[appSourceId]);
  assert.equal((await appReview()).canAccept,false,'mixed task without saved application scope must not guess');
  await db.query("delete from private.response_application_snapshots where response_id=$1",[appSourceId]);
  await db.query("delete from public.marketplace_responses where id=$1",[appSourceId]);
  await db.query("delete from private.worker_ai_sessions where conversation_id=$1",[appConv]);
  // Integral fixture: execute the actual current candidate Accept with the
  // actual V2 catalog commit, owned binder and typed category trigger.
  // Legacy draft/location/policy writers below are deliberately narrow stubs,
  // not a claim of full hosted schema or full app E2E qualification.
  await db.exec("alter table private.ai_task_reviews add column conversation_id uuid, add column requester_profile_id uuid, add column source_hash text, add column created_at timestamptz default statement_timestamp(), add column expires_at timestamptz; alter table private.ai_task_review_commands add column created_at timestamptz default statement_timestamp(), add column evaluation jsonb, add column published jsonb; alter table public.need_requirement_details add column critical_conditions text[] not null default '{}', add column updated_at timestamptz default statement_timestamp(); alter table private.work_taxonomy_control add column updated_at timestamptz; alter table private.work_taxonomy_categories add column source text, add column catalog_version bigint, add column created_at timestamptz default statement_timestamp(); alter table private.work_taxonomy_category_modes add column source_ref text; create table private.work_taxonomy_audit(action text,category_id uuid,normalized_key text,catalog_version bigint,source_ref text); create or replace function extensions.digest(bytea,text) returns bytea language sql immutable as 'select sha256($1)'; create function private.taxonomy_risk_triage_v1(text) returns text language sql immutable as $$select 'LOW_RISK_CANDIDATE'::text$$; create function private.taxonomy_handoff_display_v1(jsonb) returns text language sql as $$select 'Dogovorena predaja'::text$$; create table public.ai_conversations(id uuid primary key,account_id uuid,bound_need_id uuid); create table public.ai_structured_facts(id uuid primary key,conversation_id uuid,account_id uuid,fact_key text,fact_value jsonb,status text,superseded_at timestamptz); create table private.publication_policy_bundles(id integer); create table private.publication_policy_rule_refs(id integer); create table private.location_market_configs(id integer); create table private.work_taxonomy_review_outbox_control_v1(singleton boolean,enabled boolean); insert into private.work_taxonomy_review_outbox_control_v1 values(true,true); create table private.work_taxonomy_review_outbox_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,purpose text,plans jsonb,unique(owner_account_id,request_key)); create function private.ai_task_review_source(uuid) returns jsonb language sql as $$select '{}'::jsonb$$; create function private.ai_task_review_policy(text) returns jsonb language sql as $$select '{}'::jsonb$$; create function public.rpc_save_need_location_review(uuid,text,jsonb,boolean) returns void language sql as 'select null::void'; create function public.rpc_ai_confirm_fact(uuid) returns uuid language sql as $$update public.ai_structured_facts set status='CONFIRMED' where id=$1 returning id$$; create function private.ai_task_review_command_document(uuid) returns jsonb language sql as $$select jsonb_build_object('needId',need_id,'revision',need_revision,'state',state) from private.ai_task_review_commands where review_id=$1$$;");
  const newNeed=id(31),newReview=id(32),newReq=id(33),conv=id(34),requesterProfile=id(35);
  await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+owner+"'::uuid$$; create or replace function auth.jwt() returns jsonb language sql as $$select '{\"role\":\"authenticated\"}'::jsonb$$; create function public.rpc_save_need_draft_from_review(uuid,uuid,text) returns jsonb language sql as $$insert into public.needs(id,requester_account_id,revision,status,category_id,category,execution_location_mode) values('"+newNeed+"',auth.uid(),1,'DRAFT','"+child+"','Molerski radovi','STATIONARY') returning jsonb_build_object('needId',id,'revision',revision)$$; create function public.rpc_publish_need_canonical(uuid,integer,bigint,timestamptz,text) returns jsonb language sql as $$update public.needs set status='PUBLISHED' where id=$1 and revision=$2 returning jsonb_build_object('needId',id)$$;");
  await db.exec("revoke execute on function public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer) from public,anon,authenticated; grant execute on function public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer) to service_role");
  const acceptSql=read('sql/ai16_need_acceptance_v2.candidate.sql');
  const archive=JSON.parse(read('sql/ai12_ai16_integral_dev_preimage_20261207.json'));
  const legacyWriter=archive.signatures.find(x=>x.signature==='public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb)');
  assert.ok(legacyWriter);
  await db.exec(legacyWriter.definition);
  await db.exec("REVOKE ALL ON FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated,service_role; GRANT EXECUTE ON FUNCTION public.rpc_taxonomy_commit_reviewed_batch_service(uuid,uuid,text,uuid,jsonb) TO service_role;");
  // Real DEV definitions and exact ACLs for the other legacy catalog writers.
  // The representative admission/hint rows and risk-policy fixture are not hosted E2E.
  await db.exec("alter table private.work_taxonomy_control add column auto_registration_enabled boolean default true, add column max_auto_creates_per_hour integer default 10; create table private.work_taxonomy_admissions_v1(id uuid primary key,owner_account_id uuid,status text,plan jsonb,plan_digest text,approved_at timestamptz,expires_at timestamptz,catalog_version bigint,catalog_fingerprint text,result jsonb)");
  for(const sig of ['private.taxonomy_register_low_risk_v1(text,text,boolean)','private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)','public.rpc_taxonomy_commit_admission_service(uuid)']){
   const row=archive.signatures.find(x=>x.signature===sig);assert.ok(row,sig);
   await db.exec(row.definition);
   await db.exec("REVOKE ALL ON FUNCTION "+sig+" FROM PUBLIC,anon,authenticated,service_role");
   if(sig!=='private.taxonomy_resolve_turn_catalog_v1(uuid,text,jsonb,text)')await db.exec("GRANT EXECUTE ON FUNCTION "+sig+" TO service_role");
  }
  await db.exec(acceptSql.replace(/DO \$ai16_source_only\$[\s\S]*?\$ai16_source_only\$;/,'').replace(/DO \$ai16_preimage\$[\s\S]*?\$ai16_preimage\$;/,''));
  // Active typed root blocks all three remaining catalog mutation boundaries.
  const fencedSnapshot=await boundSnapshot(db);
  await assert.rejects(db.query("select private.taxonomy_register_low_risk_v1('Test usluga','LOW_RISK_VERIFIED',true)"),/TAXONOMY_LEGACY_REGISTRATION_RETIRED/);
  const oldHint=id(91),oldAdmission=id(92),oldDigest='b'.repeat(64);
  await db.exec("create or replace function auth.jwt() returns jsonb language sql as $$select '{\"role\":\"service_role\"}'::jsonb$$");
  await db.query("insert into private.work_taxonomy_gemini_turn_hints_v1(id,account_id,catalog_version,proposals) values($1,$2,1,'[]')",[oldHint,owner]);
  const resolveOld=async()=>(await db.query("select private.taxonomy_resolve_turn_catalog_v1($1,$2,'[]','ALLOW') v",[oldHint,oldDigest])).rows[0].v;
  await assert.rejects(resolveOld(),/TURN_LEGACY_CATALOG_RETIRED/);
  assert.equal((await db.query("select catalog_resolution from private.work_taxonomy_gemini_turn_hints_v1 where id=$1",[oldHint])).rows[0].catalog_resolution,null);
  const storedHint={state:'RESOLVED',inputDigest:oldDigest,items:[]};
  await db.query("update private.work_taxonomy_gemini_turn_hints_v1 set catalog_resolution=$2::jsonb where id=$1",[oldHint,JSON.stringify(storedHint)]);
  assert.deepEqual(await resolveOld(),storedHint);
  await db.query("insert into private.work_taxonomy_admissions_v1(id,owner_account_id,status,plan,plan_digest,approved_at,expires_at,catalog_version) select $1,$2,'APPROVED',p,encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),statement_timestamp(),statement_timestamp()+interval '1 hour',1 from (select jsonb_build_object('action','CREATE_CHILD') p) x",[oldAdmission,owner]);
  const commitOld=async()=>(await db.query("select public.rpc_taxonomy_commit_admission_service($1) v",[oldAdmission])).rows[0].v;
  await assert.rejects(commitOld(),/ADMISSION_LEGACY_CATALOG_RETIRED/);
  assert.equal((await db.query("select status from private.work_taxonomy_admissions_v1 where id=$1",[oldAdmission])).rows[0].status,'APPROVED');
  const storedAdmission={admissionId:oldAdmission,categoryId:broad};
  await db.query("update private.work_taxonomy_admissions_v1 set status='COMMITTED',result=$2::jsonb where id=$1",[oldAdmission,JSON.stringify(storedAdmission)]);
  assert.deepEqual(await commitOld(),storedAdmission);
  assert.deepEqual(await boundSnapshot(db),fencedSnapshot);
  await db.query("delete from private.work_taxonomy_gemini_turn_hints_v1 where id=$1",[oldHint]);
  await db.query("delete from private.work_taxonomy_admissions_v1 where id=$1",[oldAdmission]);
  await db.exec("create or replace function auth.jwt() returns jsonb language sql as $$select '{\"role\":\"authenticated\"}'::jsonb$$");

  await db.exec("create trigger fixture_typed_category before insert or update of category on public.needs for each row execute function private.needs_sync_taxonomy_category_trigger_fn(); create trigger fixture_saved_queue after insert on private.ai_task_review_commands for each row execute function private.taxonomy_queue_review_after_save_v1()");
  const current=await boundSnapshot(db);
  const nc=singlePassCapturePlanV2({envelope:current,purpose:'NEED_SERVICE',expectedItems:modes,decisions:modes.map(m=>({...m,action:'REUSE_EXISTING',categoryId:broad,parentId:'',path:[],ambiguityPrompt:''}))});
  assert.ok(nc);
  const fullDoc={...ndoc,accountId:owner,reviewId:newReview,canAccept:true,classificationCatalogVersion:current.snapshot.version,classificationCatalogFingerprint:current.catalogFingerprint,classificationCandidates:nc.proposals};
  const fullSigned=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',$1::jsonb,'policy','{}'::jsonb)::text,'sha256'),'hex')) v",[JSON.stringify(fullDoc)])).rows[0].v;
  await db.query("insert into public.ai_conversations values($1,$2,null)",[conv,owner]);
  await db.query("insert into public.ai_structured_facts values($1,$2,$3,'need.handoff',$4::jsonb,'NEEDS_CONFIRMATION',null)",[id(36),conv,owner,JSON.stringify(handoff)]);
  await db.query("insert into private.ai_task_reviews(id,account_id,envelope,policy_binding,conversation_id,requester_profile_id,source_hash,created_at,expires_at) values($1,$2,$3::jsonb,'{}',$4,$5,encode(extensions.digest('{}'::jsonb::text,'sha256'),'hex'),statement_timestamp()-interval '1 hour',statement_timestamp()+interval '1 hour')",[newReview,owner,JSON.stringify(fullSigned),conv,requesterProfile]);
  const accept=async()=>(await db.query("select public.rpc_accept_ai_task_review($1,$2,$3) v",[newReview,fullSigned.displayedContentDigest,newReq])).rows[0].v;
  // Actual archived legacy admission writer with a valid saved V1 review.
  // A typed root forbids new category writes and the old enqueue trigger.
  const oldPlans=[{service,mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:broad,catalogVersion:1,reason:'fixture legacy review'}];
  const oldDoc={...fullDoc,classificationCatalogFingerprint:'a'.repeat(32),classificationCandidates:oldPlans};
  delete oldDoc.classificationCatalogSchema;
  const oldSigned=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(jsonb_build_object('envelope',$1::jsonb,'policy','{}'::jsonb)::text,'sha256'),'hex')) v",[JSON.stringify(oldDoc)])).rows[0].v;
  await db.query("update private.ai_task_reviews set envelope=$2::jsonb where id=$1",[newReview,JSON.stringify(oldSigned)]);
  await db.query("insert into private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state) values($1,$2,$3,$4,1,'ACCEPTED')",[newReview,owner,newReq,newNeed]);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_review_outbox_v1 where request_key=$1",[newReq])).rows[0].n,0);
  await assert.rejects(db.query("select public.rpc_taxonomy_commit_reviewed_batch_service($1,$2,'NEED_SERVICE',$3,$4::jsonb)",[owner,newReq,newReview,JSON.stringify(oldPlans)]),/BATCH_LEGACY_CATALOG_RETIRED/);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_review_batches_v1 where request_key=$1",[newReq])).rows[0].n,0);
  assert.deepEqual(await boundSnapshot(db),current);
  await db.query("delete from private.ai_task_review_commands where review_id=$1",[newReview]);
  await db.query("update private.ai_task_reviews set envelope=$2::jsonb where id=$1",[newReview,JSON.stringify(fullSigned)]);

  // Same stored review and digest, but legacy catalog schema after typed cutover.
  // No Need, facts confirmation or command may be written.
  await db.query("update private.ai_task_reviews set envelope=envelope-'classificationCatalogSchema' where id=$1",[newReview]);
  await assert.rejects(accept(),/TASK_REVIEW_STALE/);
  assert.equal((await db.query("select count(*)::int n from public.needs where id=$1",[newNeed])).rows[0].n,0);
  assert.equal((await db.query("select count(*)::int n from private.ai_task_review_commands where review_id=$1",[newReview])).rows[0].n,0);
  assert.equal((await db.query("select status from public.ai_structured_facts where id=$1",[id(36)])).rows[0].status,'NEEDS_CONFIRMATION');
  await db.query("update private.ai_task_reviews set envelope=$2::jsonb where id=$1",[newReview,JSON.stringify(fullSigned)]);
  await db.exec("alter table private.work_taxonomy_need_bindings_v1 add constraint fixture_accept_abort check (need_id<>'"+newNeed+"')");
  await assert.rejects(accept(),/fixture_accept_abort/);
  for(const [table,column,value] of [['public.needs','id',newNeed],['private.ai_task_review_commands','review_id',newReview],['private.work_taxonomy_review_batches_v1','request_key',newReq],['public.need_requirement_details','need_id',newNeed]]){
   assert.equal((await db.query("select count(*)::int n from "+table+" where "+column+"=$1",[value])).rows[0].n,0);
  }
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_audit")).rows[0].n,0);
  assert.equal((await db.query("select status from public.ai_structured_facts where id=$1",[id(36)])).rows[0].status,'NEEDS_CONFIRMATION');
  await db.exec("alter table private.work_taxonomy_need_bindings_v1 drop constraint fixture_accept_abort");
  const accepted=await accept();assert.deepEqual(accepted,{needId:newNeed,revision:1,state:'ACCEPTED'});assert.deepEqual(await accept(),accepted);
  assert.equal((await db.query("select category_id from public.needs where id=$1",[newNeed])).rows[0].category_id,broad);
  assert.deepEqual((await db.query("select handoff from public.need_requirement_details where need_id=$1",[newNeed])).rows[0].handoff,handoff);
  assert.equal((await db.query("select count(*)::int n from private.work_taxonomy_review_outbox_v1")).rows[0].n,0);
  assert.deepEqual((await db.query("select result->'executionScopes' scopes from private.work_taxonomy_need_bindings_v1 where request_key=$1",[newReq])).rows[0].scopes,['ON_SITE','REMOTE']);
  // Use the actual existing DEV handoff logic in this integral fixture.
  await db.exec("CREATE OR REPLACE FUNCTION private.taxonomy_handoff_valid_v1(p_value jsonb)\n RETURNS boolean\n LANGUAGE plpgsql\n IMMUTABLE\n SET search_path TO 'pg_catalog'\nAS $function$\nDECLARE v_city text;\nBEGIN\n IF jsonb_typeof(p_value) IS DISTINCT FROM 'object'\n    OR octet_length(p_value::text)>2048\n    OR jsonb_typeof(p_value->'required') IS DISTINCT FROM 'boolean'\n    OR p_value-array['required','shippingCountries','localExchange']<>'{}'::jsonb\n THEN RETURN false; END IF;\n IF p_value->'required'='false'::jsonb THEN RETURN p_value='{\"required\":false}'::jsonb; END IF;\n IF NOT(p_value?'shippingCountries' OR p_value?'localExchange') THEN RETURN false; END IF;\n IF p_value?'shippingCountries' THEN\n   IF jsonb_typeof(p_value->'shippingCountries') IS DISTINCT FROM 'array' THEN RETURN false; END IF;\n   IF jsonb_array_length(p_value->'shippingCountries') NOT BETWEEN 1 AND 32\n     OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_value->'shippingCountries') x(value)\n       WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string' OR x.value#>>'{}' !~ '^[A-Z]{2}$')\n     OR (SELECT count(DISTINCT x.value) FROM jsonb_array_elements(p_value->'shippingCountries') x(value))\n         <>jsonb_array_length(p_value->'shippingCountries')\n   THEN RETURN false; END IF;\n END IF;\n IF p_value?'localExchange' THEN\n   IF jsonb_typeof(p_value->'localExchange') IS DISTINCT FROM 'object'\n     OR NOT((p_value->'localExchange')?&array['countryCode','city'])\n     OR (p_value->'localExchange')-array['countryCode','city']<>'{}'::jsonb\n     OR jsonb_typeof(p_value#>'{localExchange,countryCode}') IS DISTINCT FROM 'string'\n     OR p_value#>>'{localExchange,countryCode}' !~ '^[A-Z]{2}$'\n     OR jsonb_typeof(p_value#>'{localExchange,city}') IS DISTINCT FROM 'string'\n   THEN RETURN false; END IF;\n   v_city:=p_value#>>'{localExchange,city}';\n   IF v_city IS DISTINCT FROM btrim(v_city,\n      U&'\\0009\\000A\\000B\\000C\\000D\\0020\\00A0\\1680\\2000\\2001\\2002\\2003\\2004\\2005\\2006\\2007\\2008\\2009\\200A\\2028\\2029\\202F\\205F\\3000\\FEFF')\n      OR char_length(v_city) NOT BETWEEN 3 AND 120\n      OR v_city ~ ('['||chr(1)||'-'||chr(31)||chr(127)||'-'||chr(159)||'<>0-9]')\n   THEN RETURN false; END IF;\n END IF;\n RETURN true;\nEND $function$;\nCREATE OR REPLACE FUNCTION private.taxonomy_handoff_compatible_v1(need_handoff jsonb, worker_handoff jsonb)\n RETURNS boolean\n LANGUAGE plpgsql\n IMMUTABLE\n SET search_path TO 'pg_catalog'\nAS $function$\nBEGIN\n -- Historical missing data stays unknown; it is never rewritten as shipment\n -- consent. Existing unqualified tasks keep their prior compatibility policy.\n IF need_handoff IS NULL THEN RETURN true; END IF;\n IF NOT private.taxonomy_handoff_valid_v1(need_handoff) THEN RETURN false; END IF;\n IF need_handoff->'required'='false'::jsonb THEN\n   RETURN worker_handoff IS NULL OR (private.taxonomy_handoff_valid_v1(worker_handoff)\n     AND worker_handoff->'required'='false'::jsonb);\n END IF;\n IF worker_handoff IS NULL OR NOT private.taxonomy_handoff_valid_v1(worker_handoff)\n    OR worker_handoff->'required'<>'true'::jsonb THEN RETURN false; END IF;\n RETURN EXISTS(SELECT 1 FROM jsonb_array_elements_text(coalesce(need_handoff->'shippingCountries','[]'::jsonb)) n(country)\n   JOIN jsonb_array_elements_text(coalesce(worker_handoff->'shippingCountries','[]'::jsonb)) w(country) USING(country))\n   OR (need_handoff ? 'localExchange' AND worker_handoff ? 'localExchange'\n     AND need_handoff#>>'{localExchange,countryCode}'=worker_handoff#>>'{localExchange,countryCode}'\n     AND private.taxonomy_normalize_v1(need_handoff#>>'{localExchange,city}')=\n         private.taxonomy_normalize_v1(worker_handoff#>>'{localExchange,city}'));\nEND $function$;");
  const integralFit=async mode=>(await db.query("select private.taxonomy_scope_fit_v2($1,$2,$3) v",[newNeed,worker,mode])).rows[0].v;
  assert.equal(await integralFit('ON_SITE'),'EXACT');assert.equal(await integralFit('REMOTE'),'EXACT');
  // Actual existing revocation helper must retain the signed V2 identity even
  // if a legacy alias collides with the displayed service. No alias can grant
  // another capability, nor may a removed service survive the profile update.
  await db.exec("create function private.closure_taxonomy_profile_erasing_v1(uuid) returns boolean language sql as 'select false'; create table private.work_taxonomy_related_acceptances(worker_account_id uuid,source_category_id uuid)");
  await db.query("insert into private.work_taxonomy_aliases(category_id,normalized_key) values($1,private.taxonomy_normalize_v1($2))",[child,service]);
  const sync=async skills=>(await db.query("select private.sync_worker_skills_to_taxonomy_capabilities($1,$2::text[]) v",[worker,skills])).rows[0].v;
  const retained=await sync([service]);
  assert.deepEqual(retained.retainedExistingCategoryIds,[broad]);
  assert.equal(retained.newCapabilityAuthority,'NONE');
  assert.equal(retained.revokedCount,0);
  assert.equal(await integralFit('ON_SITE'),'EXACT');assert.equal(await integralFit('REMOTE'),'EXACT');
  await assert.rejects(sync([]),/TAXONOMY_PROFILE_SKILLS_MISMATCH/);
  const remoteStart=contextSql.indexOf('CREATE OR REPLACE FUNCTION private.worker_remote_only_activation_ready_v1');
  const remoteEnd=contextSql.indexOf('CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1');
  await db.exec(contextSql.slice(remoteStart,remoteEnd));
  const remoteReady=async()=>(await db.query("select private.worker_remote_only_activation_ready_v1($1,array[$2]) v",[worker,service])).rows[0].v;
  assert.equal(await remoteReady(),false); // both modes
  // Construct a distinct signed remote-only receipt using the same existing
  // binder, then verify that the alias collision cannot block readiness.


  assert.equal((await db.query("select has_function_privilege('authenticated','public.rpc_taxonomy_bind_reviewed_need_service(uuid,uuid,uuid,uuid,integer)','EXECUTE') v")).rows[0].v,false);
  await db.query("update private.ai_task_review_commands set state='EVALUATED',evaluation='{\"decision\":{\"outcome\":\"ALLOW\",\"decisionSequence\":1}}' where review_id=$1",[newReview]);
  const publish=async()=>(await db.query("select public.rpc_publish_accepted_ai_task_review($1,$2) v",[newReview,newReq])).rows[0].v;
  await db.query("update private.ai_task_reviews set envelope=envelope-'classificationCatalogSchema' where id=$1",[newReview]);
  await assert.rejects(publish(),/TASK_REVIEW_STALE/);
  assert.equal((await db.query("select status from public.needs where id=$1",[newNeed])).rows[0].status,'DRAFT');
  await db.query("update private.ai_task_reviews set envelope=$2::jsonb where id=$1",[newReview,JSON.stringify(fullSigned)]);

  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{executionScopes}','[\"ON_SITE\"]') where request_key=$1",[newReq]);
  await assert.rejects(publish(),/TASK_REVIEW_BINDING_REQUIRED/);
  await db.query("update private.work_taxonomy_need_bindings_v1 set result=jsonb_set(result,'{executionScopes}','[\"ON_SITE\",\"REMOTE\"]') where request_key=$1",[newReq]);
  const published=await publish();assert.equal(published.state,'PUBLISHED');assert.deepEqual(await publish(),published);
  await db.query("update public.app_profiles set skills=array[]::text[] where id=$1",[profile]);
  const revoked=await sync([]);
  assert.equal(revoked.revokedCount,1);assert.equal(revoked.assignedCount,0);
  assert.equal(await integralFit('ON_SITE'),'NO_SAFE_MATCH');assert.equal(await integralFit('REMOTE'),'NO_SAFE_MATCH');
  assert.equal(await remoteReady(),false);
  const remoteReview=id(83),remoteRequest=id(84);
  const remoteSlots=[{service,mode:'REMOTE'}];
  const remotePlans=[{service,mode:'REMOTE',action:'REUSE_EXISTING',categoryId:broad,handoff}];
  const remoteDoc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',canAccept:true,profileId:profile,accountId:worker,reviewId:remoteReview,classificationCandidates:remotePlans,reviewedServiceModes:remoteSlots,profile:{skills:[service]},reviewedProviderCapacities:[{service,categoryId:broad,capacity:'PRIVATE',previousRevision:1}]};
  const remoteSigned=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(($1::jsonb||jsonb_build_object('baseHash','base'))::text,'sha256'),'hex')) v",[JSON.stringify(remoteDoc)])).rows[0].v;
  await db.query("update public.app_profiles set skills=array[$2],updated_at=statement_timestamp() where id=$1",[profile,service]);
  await db.query("insert into private.worker_ai_reviews values($1,$2,'base',$3::jsonb,statement_timestamp()-interval '1 hour',statement_timestamp()+interval '1 hour')",[remoteReview,worker,JSON.stringify(remoteSigned)]);
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,statement_timestamp(),$4::jsonb)",[remoteReview,worker,remoteRequest,JSON.stringify({...saved,reviewId:remoteReview})]);
  await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,source_review_id,purpose,catalog_version,result,review_digest,plans) values($1,$2,$3,'WORKER_CAPABILITY',1,$4::jsonb,$5,$6::jsonb)",[worker,remoteRequest,remoteReview,JSON.stringify({...batch,items:[{service,mode:'REMOTE',categoryId:broad,handoff,scopeWitness:await cover('REMOTE')}]}),remoteSigned.displayedContentDigest,JSON.stringify(remotePlans)]);
  // Owner is requester during Need publication; restore the Worker identity.
  await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+worker+"'::uuid$$;");
  const newBound=(await db.query("select private.worker_bind_confirmed_review_v1($1,$2,$3,$4) v",[worker,remoteRequest,remoteReview,profile])).rows[0].v;
  assert.equal(newBound.status,'BOUND_WORKER_SERVICES_V2');
  assert.equal(await remoteReady(),true);
  // Extend the same isolated schema to execute the actual signed Save RPC,
  // catalog commit, binder, legal declaration and the existing queue trigger.
  // Session hash/location/queue transport are deliberately bounded fixtures;
  // the real transactional authority and catalog writes are NOT mocked.
  await db.exec("alter table public.app_profiles alter column profile_status set default 'DRAFT'; alter table public.app_profiles alter column updated_at set default statement_timestamp(); alter table public.app_profiles add column display_name text default '', add column bio text default '', add column city text default '', add column tools text[] default '{}', add column vehicles text[] default '{}', add column licenses text[] default '{}', add column team_capacity integer default 1; alter table private.worker_ai_reviews add column conversation_id uuid, add column revision integer; alter table private.worker_ai_turns add column state text; alter table private.worker_ai_saves alter column created_at set default clock_timestamp(); alter table public.ai_conversations add column purpose text, add column status text, add column completed_at timestamptz; alter table private.work_taxonomy_categories alter column id set default gen_random_uuid(); create table private.fixture_requeues(account_id uuid); create function private.requeue_open_needs_for_worker_v5(uuid) returns integer language plpgsql as $$begin insert into private.fixture_requeues values($1);return 1;end$$; create function private.worker_location_document(uuid) returns jsonb language sql as $$select '{\"city\":\"\",\"operatingCountryCode\":null,\"radiusKm\":15,\"approximatePosition\":null,\"revision\":\"fixture\"}'::jsonb$$; create function public.rpc_save_worker_location(text,jsonb,boolean) returns void language plpgsql as $$begin raise exception 'UNEXPECTED_LOCATION_WRITE';end$$; create or replace function private.worker_ai_initial(uuid) returns jsonb language sql as $$select '{\"availability\":{}}'::jsonb$$;");
  // Existing V1 functions must resolve even in a nonselected SQL branch.
  // Use the actual DEV bodies rather than a permissive fake fingerprint or category reader.
  await db.exec("alter table private.work_taxonomy_aliases add column locale text default 'sr'; drop function private.provider_service_categories_v1(uuid);");
  await db.exec("CREATE OR REPLACE FUNCTION private.taxonomy_admission_fingerprint_v1()\n RETURNS text\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\nSELECT md5(\n coalesce((SELECT string_agg(c.id::text||'/'||c.canonical_key||'/'||\n      coalesce(c.parent_id::text,'ROOT')||'/'||c.state||'/'||c.catalog_version::text,'|' ORDER BY c.id::text)\n      FROM private.work_taxonomy_categories c),'')\n || '#'\n || coalesce((SELECT string_agg(m.category_id::text||'/'||m.execution_scope,'|' ORDER BY m.category_id::text,m.execution_scope)\n      FROM private.work_taxonomy_category_modes m),'')\n || '#'\n || coalesce((SELECT string_agg(a.category_id::text||'/'||a.locale||'/'||a.normalized_key,'|' ORDER BY a.category_id::text,a.locale,a.normalized_key)\n      FROM private.work_taxonomy_aliases a),'')\n);\n$function$;");
  await db.exec("CREATE OR REPLACE FUNCTION private.taxonomy_category_path_valid_v1(p_category_id uuid)\n RETURNS boolean\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\n WITH RECURSIVE ancestry(id,parent_id,visited) AS (\n   SELECT c.id,c.parent_id,ARRAY[c.id] FROM private.work_taxonomy_categories c\n    WHERE c.id=p_category_id AND c.state='ESTABLISHED'\n   UNION ALL\n   SELECT c.id,c.parent_id,a.visited||c.id FROM ancestry a\n     JOIN private.work_taxonomy_categories c ON c.id=a.parent_id AND c.state='ESTABLISHED'\n     WHERE NOT c.id=ANY(a.visited)\n )\n SELECT EXISTS(SELECT 1 FROM ancestry WHERE parent_id IS NULL)\n$function$;");
  await db.exec("CREATE OR REPLACE FUNCTION private.provider_service_categories_v1(a uuid)\n RETURNS TABLE(category_id uuid, label text)\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\n SELECT DISTINCT c.id,c.label\n FROM private.work_taxonomy_worker_capabilities cap\n JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at\n JOIN private.work_taxonomy_categories c ON c.id=cap.category_id AND c.state='ESTABLISHED'\n JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope\n WHERE cap.worker_account_id=a AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded AND cap.updated_at<=m.confirmed_at\n AND private.taxonomy_category_path_valid_v1(c.id)\n AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.account_id=a AND p.kind='WORKER');\n$function$;");
  await db.exec("CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(a uuid, cid uuid)\n RETURNS jsonb\n LANGUAGE sql\n STABLE\n SET search_path TO 'pg_catalog'\nAS $function$\n SELECT jsonb_build_object('capacity',d.capacity,'revision',d.revision,'categoryId',d.category_id)\n FROM private.provider_capacity_declarations_v1 d\n WHERE d.account_id=a AND d.category_id=cid AND d.declaration_scope='PROFILE'\n AND EXISTS(SELECT 1 FROM private.provider_service_categories_v1(a) c WHERE c.category_id=cid)\n ORDER BY d.revision DESC LIMIT 1;\n$function$;");
  await db.exec("CREATE OR REPLACE FUNCTION private.worker_ai_area_source_continuity_v1()\n RETURNS trigger\n LANGUAGE plpgsql\n SECURITY DEFINER\n SET search_path TO 'pg_catalog'\nAS $function$\ndeclare\n  v_conversation_id uuid;\n  v_areas jsonb;\nbegin\n  select r.conversation_id,r.envelope#>'{profile,workAreas}'\n    into v_conversation_id,v_areas\n  from private.worker_ai_reviews r\n  where r.id=new.review_id and r.account_id=new.account_id;\n  if not found then raise exception 'WORKER_AI_SAVE_REVIEW_MISSING' using errcode='23503'; end if;\n  v_areas:=coalesce(v_areas,'[]'::jsonb);\n  update private.worker_ai_sessions s\n     set base_hash=private.worker_ai_source_hash(new.account_id)\n   where s.conversation_id=v_conversation_id and s.account_id=new.account_id\n     and coalesce(s.candidate->'workAreas','[]'::jsonb)=v_areas;\n  if not found then raise exception 'WORKER_AI_SAVED_AREA_SOURCE_MISMATCH' using errcode='PT409'; end if;\n  return new;\nend $function$;");
  await db.exec("CREATE OR REPLACE FUNCTION private.worker_profile_sync_taxonomy_capabilities_trg_fn()\n RETURNS trigger\n LANGUAGE plpgsql\n SECURITY DEFINER\n SET search_path TO 'pg_catalog', 'private'\nAS $function$\nBEGIN\n  IF NEW.kind <> 'WORKER' THEN RETURN NEW; END IF;\n  IF TG_OP = 'UPDATE' AND NEW.skills IS NOT DISTINCT FROM OLD.skills THEN\n    RETURN NEW;\n  END IF;\n  -- No nonempty check: a zero-skill profile must revoke all active categories.\n  PERFORM private.sync_worker_skills_to_taxonomy_capabilities(\n    NEW.account_id, COALESCE(NEW.skills, ARRAY[]::text[])\n  );\n  RETURN NEW;\nEND $function$;");
  await db.exec("create trigger fixture_profile_sync after insert or update of skills on public.app_profiles for each row execute function private.worker_profile_sync_taxonomy_capabilities_trg_fn(); create trigger fixture_worker_area after insert on private.worker_ai_saves for each row execute function private.worker_ai_area_source_continuity_v1(); create trigger fixture_worker_outbox after insert on private.worker_ai_saves for each row execute function private.taxonomy_queue_review_after_save_v1(); create trigger fixture_worker_requeue after insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.taxonomy_signed_binding_requeue_v1();");
  // Match the actual DEV trigger phase (BEFORE binding insert), not a second
  // post-insert implementation of the legal ledger.
  await db.exec("drop trigger fixture_capacity on private.work_taxonomy_worker_bindings_v1; create trigger fixture_capacity before insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.worker_provider_capacity_bind_review_v1();");
  const activateStart=contextSql.indexOf('CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1');
  const saveEnd=contextSql.indexOf('CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service');
  await db.exec(contextSql.slice(activateStart,saveEnd));
  const owner2=id(85),profile2=id(86),conversation2=id(87),review2=id(88),request2=id(89);
  const snapshot2=await boundSnapshot(db);
  const newCapture=singlePassCapturePlanV2({envelope:snapshot2,purpose:'WORKER_CAPABILITY',expectedItems:freshSlots,decisions:[{service:freshService,mode:'REMOTE',action:'CREATE_CHILD',categoryId:'',parentId:broad,path:[{kind:'SERVICE',label:freshService,modes:['REMOTE']}],ambiguityPrompt:''}]});
  assert.ok(newCapture);
  const profileCandidate={displayName:'Novi radnik',bio:'Usluge na daljinu',skills:[freshService],tools:[],vehicles:[],licenses:[],teamCapacity:1,workAreas:[],location:{city:'',operatingCountryCode:null,radiusKm:15,approximatePosition:null},availability:{}};
  const saveDoc={classificationState:'READY',classificationCatalogSchema:'CATALOG_TREE_V2',providerCapacityPolicy:'SIGNED_PROVIDER_CAPACITY_V1',canAccept:true,missingRequired:[],activate:true,profileId:profile2,accountId:owner2,conversationId:conversation2,reviewId:review2,revision:1,classificationCatalogVersion:snapshot2.snapshot.version,classificationCatalogFingerprint:snapshot2.catalogFingerprint,classificationCandidates:newCapture.proposals.map(p=>({...p,handoff})),reviewedServiceModes:freshSlots,profile:profileCandidate,reviewedProviderCapacities:[{service:freshService,categoryId:null,capacity:'PRIVATE',previousRevision:0}]};
  const saveSigned=(await db.query("select $1::jsonb||jsonb_build_object('displayedContentDigest',encode(extensions.digest(($1::jsonb||jsonb_build_object('baseHash','base'))::text,'sha256'),'hex')) v",[JSON.stringify(saveDoc)])).rows[0].v;
  await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+owner2+"'::uuid$$;");
  await db.query("insert into public.ai_conversations(id,account_id,purpose,status) values($1,$2,'PROFILE','OPEN')",[conversation2,owner2]);
  await db.query("insert into private.worker_ai_sessions(conversation_id,account_id,profile_id,revision,candidate,base_hash,safety) values($1,$2,$3,1,$4::jsonb,'base','ALLOW')",[conversation2,owner2,profile2,JSON.stringify(profileCandidate)]);
  await db.query("insert into private.worker_ai_reviews(id,account_id,base_hash,envelope,created_at,expires_at,conversation_id,revision) values($1,$2,'base',$3::jsonb,statement_timestamp()-interval '1 hour',statement_timestamp()+interval '1 hour',$4,1)",[review2,owner2,JSON.stringify(saveSigned),conversation2]);
  const saveWorker=async()=>(await db.query("select public.rpc_save_worker_ai_review($1,$2,$3) v",[review2,saveSigned.displayedContentDigest,request2])).rows[0].v;
  const rowCount=async(table,column,value)=>(await db.query("select count(*)::int n from "+table+" where "+column+"=$1",[value])).rows[0].n;
  // A signed READY review is not permission to write while its session still needs clarification.
  for (const safety of ['CLARIFY','REVIEW','BLOCK']) {
    await db.query("update private.worker_ai_sessions set safety=$2 where conversation_id=$1",[conversation2,safety]);
    await assert.rejects(saveWorker(),/WORKER_AI_STALE/);
    assert.equal(await rowCount('public.app_profiles','id',profile2),0);
    assert.equal(await rowCount('private.worker_ai_saves','review_id',review2),0);
    assert.equal(await rowCount('private.work_taxonomy_review_batches_v1','request_key',request2),0);
    assert.equal(await rowCount('private.provider_capacity_declarations_v1','account_id',owner2),0);
    assert.equal(await rowCount('private.fixture_requeues','account_id',owner2),0);
    assert.deepEqual(await boundSnapshot(db),snapshot2);
  }
  await db.query("update private.worker_ai_sessions set safety='ALLOW' where conversation_id=$1",[conversation2]);
  // Old direct-offer / pre-cutover review must not mutate the canonical profile.
  await db.query("update private.worker_ai_reviews set envelope=envelope-'classificationCatalogSchema' where id=$1",[review2]);
  await assert.rejects(saveWorker(),/WORKER_AI_STALE/);
  assert.equal(await rowCount('public.app_profiles','id',profile2),0);
  assert.equal(await rowCount('private.worker_ai_saves','review_id',review2),0);
  assert.deepEqual(await boundSnapshot(db),snapshot2);
  // A direct-origin receipt cannot use an ordinary profile request key, even
  // if the stored digest is genuine. No additional session or writer is opened.
  const badSource={...saveSigned,activate:false,applicationServiceSource:{schema:'APPLICATION_SERVICE_SOURCE_V2',applicationId:appSourceId}};
  await db.query("update private.worker_ai_reviews set envelope=$2::jsonb where id=$1",[review2,JSON.stringify(badSource)]);
  await assert.rejects(saveWorker(),/APPLICATION_SERVICE_TASK_CHANGED/);
  assert.equal(await rowCount('public.app_profiles','id',profile2),0);
  assert.equal(await rowCount('private.worker_ai_saves','review_id',review2),0);
  await db.query("update private.worker_ai_reviews set envelope=$2::jsonb where id=$1",[review2,JSON.stringify(saveSigned)]);
  await db.exec("alter table private.work_taxonomy_worker_bindings_v1 add constraint fixture_save_abort check(owner_account_id<>'"+owner2+"')");
  await assert.rejects(saveWorker(),/fixture_save_abort/);
  assert.equal(await rowCount('public.app_profiles','id',profile2),0);
  assert.equal(await rowCount('private.worker_ai_saves','review_id',review2),0);
  assert.equal(await rowCount('private.work_taxonomy_review_batches_v1','request_key',request2),0);
  assert.equal(await rowCount('private.provider_capacity_declarations_v1','account_id',owner2),0);
  assert.equal(await rowCount('private.fixture_requeues','account_id',owner2),0);
  assert.deepEqual(await boundSnapshot(db),snapshot2);
  assert.equal((await db.query("select status from public.ai_conversations where id=$1",[conversation2])).rows[0].status,'OPEN');
  await db.exec("alter table private.work_taxonomy_worker_bindings_v1 drop constraint fixture_save_abort");
  const saved2=await saveWorker();assert.equal(saved2.profileStatus,'ACTIVE');assert.equal(saved2.authoritative,true);
  // Match DEV's receipt clock; all synchronous binding witnesses must be at or after it.
  const bindingTimes=(await db.query("select b.bound_at>=s.created_at as ordered, b.bound_at=m.confirmed_at as mode_equal, b.bound_at=c.confirmed_at as cap_equal, b.bound_at=choice.confirmed_at as choice_equal, c.updated_at<=m.confirmed_at as fresh from private.worker_ai_saves s join private.work_taxonomy_worker_bindings_v1 b on b.owner_account_id=s.account_id and b.source_review_id=s.review_id and b.request_key=s.client_request_id join private.taxonomy_confirmed_worker_modes_v1 m on m.worker_account_id=s.account_id and m.source_review_id=s.review_id and m.source_request_key=s.client_request_id join private.work_taxonomy_worker_capabilities c on c.worker_account_id=m.worker_account_id and c.category_id=m.category_id join private.worker_execution_mode_choices choice on choice.worker_profile_id=b.profile_id where s.account_id=$1 and s.review_id=$2",[owner2,review2])).rows;
  assert.deepEqual(bindingTimes,[{ordered:true,mode_equal:true,cap_equal:true,choice_equal:true,fresh:true}]);
  assert.deepEqual(await saveWorker(),saved2);
  // A completed receipt is read-only replay, not another admission or mutation.
  await db.query("update private.worker_ai_sessions set safety='CLARIFY' where conversation_id=$1",[conversation2]);
  assert.deepEqual(await saveWorker(),saved2);
  await db.query("update private.worker_ai_sessions set safety='ALLOW' where conversation_id=$1",[conversation2]);
  assert.equal(await rowCount('private.fixture_requeues','account_id',owner2),1);
  assert.equal(await rowCount('private.worker_ai_saves','review_id',review2),1);
  assert.equal(await rowCount('private.work_taxonomy_worker_bindings_v1','owner_account_id',owner2),1);
  assert.equal(await rowCount('private.provider_capacity_declarations_v1','account_id',owner2),1);
  assert.equal(await rowCount('private.work_taxonomy_review_outbox_v1','owner_account_id',owner2),0);
  assert.equal((await db.query("select private.worker_remote_only_activation_ready_v1($1,array[$2]) v",[owner2,freshService])).rows[0].v,true);
  assert.equal((await db.query("select catalog_version::int catalog_version from private.work_taxonomy_control where singleton")).rows[0].catalog_version,2);
  await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+worker+"'::uuid$$;");
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=false where worker_account_id=$1 and execution_scope='REMOTE'",[worker]);
  assert.equal(await remoteReady(),false);
 }finally{await db.close()}
});

test('AI-15.4 worker Save candidate refuses standalone execution and keeps existing transaction ordering',async()=>{
 const db=await setup();
 try{
  const sql=read('sql/ai15_worker_save_v2.candidate.sql');
  await assert.rejects(db.exec(sql),/AI15_SAVE_INTEGRAL_REVIEW_REQUIRED/);
  await db.exec('ROLLBACK');
  const save=sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION public.rpc_save_worker_ai_review'),sql.indexOf('CREATE OR REPLACE FUNCTION public.rpc_taxonomy_bind_ready_reviews_service'));
  const ordered=['private.taxonomy_validate_capture_v2(v_capture','v_checked:=private.worker_provider_capacity_review_v1','insert into public.app_profiles','insert into private.worker_ai_saves','v_batch:=private.taxonomy_commit_signed_capture_v2','v_binding:=private.worker_bind_confirmed_review_v1','WORKER_CAPACITY_BINDING_NOT_COMMITTED'];
  let prior=-1;for(const token of ordered){const i=save.indexOf(token);assert.ok(i>prior,token);prior=i;}
  assert.match(save,/BOUND_WORKER_SERVICES_V2/);
  // A later catalog cutover must never undo an earlier retired-field cleanup.
  const earlier=read('sql/ai12_retired_worker_profile_fields.candidate.sql');
  const post=earlier.match(/rpc_save_worker_ai_review\(uuid,text,uuid\)'::regprocedure\)\) IS DISTINCT FROM '([0-9a-f]{32})' THEN RAISE EXCEPTION 'AI12_POSTIMAGE_SAVE'/);
  assert.ok(post);assert.ok(sql.includes(post[1]));
  assert.doesNotMatch(save,/rpc_save_worker_availability\s*\(/);
  assert.match(save,/value->'availability' is distinct from private\.worker_ai_initial\(auth\.uid\(\)\)->'availability'/);
  assert.match(sql,/AI15_SAVE_PREIMAGE_MISMATCH/);
  assert.match(sql,/private\.validate_worker_areas_v1/);
  assert.match(sql,/BOUND_NEED_REVISION_V2/);
 }finally{await db.close()}
});


test('legacy direct application prepare is fenced at the existing owned server entry after typed cutover',async()=>{
 const db=await setup();
 try{
  const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
  const [worker,owner,profile,need,app,foreignApp,root]=[101,102,103,104,105,106,107].map(id);
  await db.exec("create schema auth; create function auth.uid() returns uuid language sql as $$select '"+worker+"'::uuid$$; create function private.closure_assert_open(uuid) returns void language sql as 'select null::void'; create function private.accounts_same_world(uuid,uuid) returns boolean language sql as 'select true'; create table public.marketplace_responses(id uuid primary key,worker_account_id uuid,worker_profile_id uuid,need_id uuid,current_version integer,response_kind text,status text,withdrawn_at timestamptz,submitted_at timestamptz,submitted_against_need_revision integer); create table public.needs(id uuid primary key,requester_account_id uuid,revision integer); create table public.app_profiles(id uuid primary key,account_id uuid,kind text,profile_status text); create table private.worker_ai_sessions(account_id uuid,open_request_id uuid,conversation_id uuid); create table private.worker_ai_reviews(id uuid); create table private.worker_ai_saves(review_id uuid)");
  await db.exec(candidate.replace(guard,''));
  const archive=JSON.parse(read('sql/ai12_ai16_integral_dev_preimage_20261207.json'));
  const sig4='public.rpc_worker_service_from_application(uuid,uuid,uuid,boolean)',sig5='public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean)';
  for(const sig of [sig4,sig5]){
   const row=archive.signatures.find(x=>x.signature===sig);assert.ok(row);
   await db.exec(row.definition);
   await db.exec("REVOKE ALL ON FUNCTION "+sig+" FROM PUBLIC,anon,authenticated,service_role");
   if(sig===sig5)await db.exec("GRANT EXECUTE ON FUNCTION "+sig+" TO authenticated");
  }
  const sql=read('sql/ai15_worker_save_v2.candidate.sql');
  const patch=sql.match(/DO \$legacy_application_prepare\$[\s\S]*?\$legacy_application_prepare\$;/);
  assert.ok(patch);await db.exec(patch[0]);
  await db.query("insert into public.app_profiles values($1,$2,'WORKER','ACTIVE')",[profile,worker]);
  await db.query("insert into public.needs values($1,$2,1)",[need,owner]);
  await db.query("insert into public.marketplace_responses(id,worker_account_id,worker_profile_id,need_id,current_version,response_kind,status,submitted_against_need_revision) values($1,$2,$3,$4,1,'QUESTION','SUBMITTED',1),($5,$6,$3,$4,1,'QUESTION','SUBMITTED',1)",[app,worker,profile,need,foreignApp,owner]);
  const four=async(prepare)=>(await db.query("select public.rpc_worker_service_from_application($1::uuid,$2::uuid,$3::uuid,$4::boolean) v",[worker,app,profile,prepare])).rows[0].v;
  const five=async(prepare,version=1,application=app)=>(await db.query("select public.rpc_worker_service_from_application($1::uuid,$2::uuid,$3::uuid,$4::integer,$5::boolean) v",[worker,application,profile,version,prepare])).rows[0].v;
  assert.equal((await four(false)).state,'NONE');
  await assert.rejects(four(true),/APPLICATION_SERVICE_TASK_CHANGED/);
  await assert.rejects(five(true),/APPLICATION_SERVICE_TASK_CHANGED/);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,null,'USKOČI','ESTABLISHED','ROOT')",[root]);
  await assert.rejects(four(true),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  await assert.rejects(five(true),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  await assert.rejects(five(true,2),/APPLICATION_SERVICE_TASK_CHANGED/);
  await assert.rejects(five(true,1,foreignApp),/APPLICATION_SERVICE_DENIED/);
  assert.equal((await four(false)).state,'NONE');
  await assert.rejects(five(false),/APPLICATION_SERVICE_TASK_CHANGED/);
  for(const table of ['private.worker_ai_sessions','private.worker_ai_reviews','private.worker_ai_saves']){
   assert.equal((await db.query("select count(*)::int n from "+table)).rows[0].n,0);
  }
  assert.equal((await db.query("select has_function_privilege('authenticated',$1,'EXECUTE') v",[sig4])).rows[0].v,false);
  assert.equal((await db.query("select has_function_privilege('authenticated',$1,'EXECUTE') v",[sig5])).rows[0].v,true);
 }finally{await db.close()}
});

test('integral owned NEED cutover is guarded and prevents legacy asynchronous re-admission',async()=>{
 const db=await setup();
 try{
  const sql=read('sql/ai16_need_acceptance_v2.candidate.sql');
  await assert.rejects(db.exec(sql),/AI16_INTEGRAL_REVIEW_REQUIRED/);
  await db.exec('ROLLBACK');
  const a=sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION public.rpc_accept_ai_task_review'),sql.indexOf('CREATE OR REPLACE FUNCTION public.rpc_publish_accepted_ai_task_review'));
  let previous=-1;
  for(const token of ['private.taxonomy_validate_capture_v2(v_capture','perform public.rpc_save_need_location_review','insert into private.ai_task_review_commands','v_batch:=private.taxonomy_commit_signed_capture_v2','v_binding:=public.rpc_taxonomy_bind_reviewed_need_service']){
   const next=a.indexOf(token);assert.ok(next>previous,token);previous=next;
  }
  assert.match(a,/fact\.fact_value=v_handoff/);
  assert.match(a,/executionScopes/);
  assert.match(sql,/NEW\.category_id:=NULL/);
  assert.match(sql,/w\.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'/);
  assert.match(sql,/t\.envelope->>'classificationCatalogSchema' IS DISTINCT FROM 'CATALOG_TREE_V2'/);
  assert.match(sql,/IF v_review->>'classificationCatalogSchema'='CATALOG_TREE_V2' THEN RETURN NEW/);
 }finally{await db.close()}
});

test('shared matcher cutover is source-only and keeps manual applications independent of matching',async()=>{
 const db=await setup();
 try{
  const sql=read('sql/ai16_shared_matching_v2.candidate.sql');
  await assert.rejects(db.exec(sql),/AI16_MATCH_INTEGRAL_REVIEW_REQUIRED/);
  await db.exec('ROLLBACK');
  assert.match(sql,/v_on_tier:=private\.taxonomy_scope_fit_v2/);
  assert.match(sql,/v_remote_tier:=private\.taxonomy_scope_fit_v2/);
  assert.match(sql,/'responseAllowed', cardinality\(hard\) = 0/);
  assert.match(sql,/'opp:'\|\|n\.id::text\|\|':'\|\|n\.revision::text\|\|':'\|\|c\.uid::text/);
  assert.match(sql,/'executionScopes',CASE WHEN s\.execution_location_mode/);
 }finally{await db.close()}
});

test('worker V2 active readback is tied to the same signed saved identity and frozen exact path',()=>{
 const sql=read('sql/ai15_worker_save_v2.candidate.sql');
 const part=sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION private.worker_ai_service_mode_context_v1'),sql.indexOf('CREATE OR REPLACE FUNCTION private.complete_worker_profile_v1'));
 assert.match(part,/THEN 'BOUND_WORKER_SERVICES_V2' ELSE 'BOUND_WORKER_SERVICES' END/);
 assert.match(part,/THEN 'COMMITTED_V2' ELSE 'COMMITTED' END/);
 assert.match(part,/item->'handoff' IS NOT DISTINCT FROM m.handoff/);
 assert.match(part,/path\.depth=0 AND path\.category_id=c\.id AND path\.mode_supported/);
 assert.match(part,/item->'scopeWitness' @>/);
 assert.match(part,/IS DISTINCT FROM 'CATALOG_TREE_V2' AND \(/);
 assert.match(part,/r\.created_at<=s\.created_at AND s\.created_at<=r\.expires_at/);
});

test('existing full/conditional snapshot RPC and actual shared Edge loader agree; no duplicate transport or stale fallback',async()=>{
 const db=await setup();
 const {loadFullCatalogTree,invalidateCatalogCache,restorePreparedCatalog,preparedCatalogEnvelope}=await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
 try{
  invalidateCatalogCache();
  await db.exec(candidate.replace(guard,''));
  const root='00000000-0000-4000-8000-000000000001',svc='00000000-0000-4000-8000-000000000002';
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Molerski radovi','ESTABLISHED','SERVICE')",[root,svc]);
  await db.query("insert into private.work_taxonomy_category_modes values($1,'ON_SITE')",[svc]);
  await db.exec("create schema auth; create function auth.jwt() returns jsonb language sql as $$select jsonb_build_object('role',current_setting('fixture.jwt',true))$$;");
  const src=read('sql/ai16_typed_catalog_transport.candidate.sql');
  await assert.rejects(db.exec(src),/TYPED_TRANSPORT_INTEGRAL_REVIEW_REQUIRED/);await db.exec('ROLLBACK');
  await db.exec(src.replace(/DO \$typed_transport_guard\$[\s\S]*?\$typed_transport_guard\$;/,'').replace(/DO \$typed_transport_preimage\$[\s\S]*?\$typed_transport_preimage\$;/,''));
  await db.exec("revoke execute on function public.rpc_taxonomy_query_catalog_service(jsonb),public.rpc_taxonomy_fetch_snapshot_v1(integer),public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text) from public,anon,authenticated; grant execute on function public.rpc_taxonomy_query_catalog_service(jsonb),public.rpc_taxonomy_fetch_snapshot_v1(integer),public.rpc_taxonomy_fetch_snapshot_if_changed_v1(text) to service_role; grant usage on schema private,auth to service_role; grant select on private.work_taxonomy_control,private.work_taxonomy_categories,private.work_taxonomy_category_modes to service_role; set fixture.jwt='service_role'; set role service_role;");
  const calls=[];
  const request=async(name,args)=>{calls.push({name,args});assert.equal(name,'rpc_taxonomy_fetch_snapshot_if_changed_v1');return {ok:true,data:(await db.query('select public.rpc_taxonomy_fetch_snapshot_if_changed_v1($1) v',[args.p_known_content_stamp])).rows[0].v};};
  const opts={conditionalSnapshot:true};
  const first=await loadFullCatalogTree(request,undefined,opts);assert.equal(first.typedEnvelope.snapshot.nodes.length,2);
  assert.equal(await loadFullCatalogTree(request,undefined,opts),first);
  assert.deepEqual(calls[1].args,{p_known_content_stamp:first.catalogFingerprint});
  assert.deepEqual(preparedCatalogEnvelope(restorePreparedCatalog(preparedCatalogEnvelope(first))),preparedCatalogEnvelope(first));
  await assert.rejects(db.query("select public.rpc_taxonomy_fetch_snapshot_if_changed_v1('invalid')"),/TAXONOMY_CONDITIONAL_SNAPSHOT_INVALID/);
  await db.exec("reset role; update private.work_taxonomy_categories set label='Molerski i farbarski radovi' where id='"+svc+"'; set role service_role;");
  const changed=await loadFullCatalogTree(request,undefined,opts);assert.equal(changed.catalogVersion,first.catalogVersion);assert.notEqual(changed.catalogFingerprint,first.catalogFingerprint);
  let failures=0;await assert.rejects(loadFullCatalogTree(async()=>{failures++;return {ok:false}},undefined,opts),/FULL_CATALOG_TYPED_UNAVAILABLE/);assert.equal(failures,1);
  const aborted=new AbortController();aborted.abort();await assert.rejects(loadFullCatalogTree(request,aborted.signal,opts),/FULL_CATALOG_ABORTED/);
  assert.deepEqual((await db.query("select public.rpc_taxonomy_fetch_snapshot_v1(1) v")).rows[0].v,changed.typedEnvelope);
  await assert.rejects(db.query("select public.rpc_taxonomy_query_catalog_service('{\"operation\":\"META\"}'::jsonb)"),/TAXONOMY_LEGACY_QUERY_RETIRED/);
  await db.exec("reset role; set fixture.jwt='authenticated';");
  await assert.rejects(request('rpc_taxonomy_fetch_snapshot_if_changed_v1',{p_known_content_stamp:null}),/TAXONOMY_CONDITIONAL_SNAPSHOT_DENIED/);
  assert.equal((await db.query("select has_function_privilege('authenticated','private.taxonomy_catalog_snapshot_v2()','EXECUTE') v")).rows[0].v,false);
 }finally{invalidateCatalogCache();await db.close()}
});

 test('both existing V2 Worker Prepare paths require ALLOW before signed review construction',()=>{
 const sql=read('sql/ai16_owned_review_prepare_v2.candidate.sql');
 for(const name of ['rpc_prepare_worker_ai_review_taxonomy','rpc_prepare_worker_ai_review_taxonomy_confirmed']){
  const start=sql.indexOf('CREATE OR REPLACE FUNCTION public.'+name+'(');
  assert.ok(start>=0,name);
  const body=sql.slice(start,sql.indexOf('end $function$;',start));
  const cutover=body.indexOf('v_typed:=EXISTS(');
  const guard=body.indexOf("if v_typed and s.safety is distinct from 'ALLOW'");
  const signed=body.indexOf('doc:=jsonb_build_object(');
  assert.ok(cutover>=0&&guard>cutover&&signed>guard,name);
 }
 });


test('AI-15.4 direct addition preserves locked profile and every confirmed unrelated slot',async()=>{
 const db=await setup();
 try{
  // Execute the exact production Save guard in a narrow fixture, not a JS reimplementation.
  const sql=read('sql/ai15_worker_save_v2.candidate.sql');
  const start=sql.indexOf(' -- Direct application consent adds exactly one missing service.');
  const end=sql.indexOf(' -- WPP01: legacy keys stay on the wire',start);
  assert.ok(start>=0&&end>start);
  const guard=sql.slice(start,end);
  await db.exec(`create schema auth; create function auth.uid() returns uuid language sql as $$select '00000000-0000-4000-8000-000000000001'::uuid$$;
   create table private.fixture_profile(id uuid,profile_status text); create table private.fixture_session(conversation_id uuid); create table private.fixture_review(envelope jsonb);
   create function private.worker_ai_initial(uuid) returns jsonb language sql as $$select current_setting('fixture.initial')::jsonb$$;
   create function private.worker_ai_service_mode_context_v1(uuid,uuid) returns jsonb language sql as $$select jsonb_build_object('savedServices',current_setting('fixture.slots')::jsonb)$$;
   create function private.provider_service_capacity_snapshot_v1(uuid,uuid) returns jsonb language sql as $$select '{"capacity":"PRIVATE"}'::jsonb$$;
   create function private.fixture_check(value jsonb,doc jsonb,status text) returns boolean language plpgsql as $fn$
   declare p private.fixture_profile; s private.fixture_session; r private.fixture_review; v_source jsonb:=doc->'applicationServiceSource'; v_initial_profile jsonb; v_existing_slots jsonb;
   begin p.id:=auth.uid(); p.profile_status:=status; s.conversation_id:=auth.uid(); r.envelope:=doc;
   ${guard}
   return true; end $fn$;`);
  const old={service:'Lektura',categoryId:'00000000-0000-4000-8000-000000000002',mode:'REMOTE',handoff:{method:'ONLINE'}};
  const added={service:'Krečenje',categoryId:'00000000-0000-4000-8000-000000000003',mode:'ON_SITE'};
  const initial={displayName:'Radnik',bio:'Opis',skills:[old.service],location:{city:'Novi Sad'},workAreas:[]};
  const value={...initial,skills:[old.service,added.service]};
  const capacities=[{service:old.service,categoryId:old.categoryId,capacity:'PRIVATE'},{service:added.service,categoryId:added.categoryId,capacity:'BUSINESS'}];
  const doc={applicationServiceSource:{service:added.service,categoryId:added.categoryId},classificationCandidates:[old,added],reviewedProviderCapacities:capacities};
  await db.query("select set_config('fixture.initial',$1,false),set_config('fixture.slots',$2,false)",[JSON.stringify(initial),JSON.stringify([old])]);
  const check=async(v=value,d=doc,status='ACTIVE')=>(await db.query('select private.fixture_check($1::jsonb,$2::jsonb,$3) v',[JSON.stringify(v),JSON.stringify(d),status])).rows[0].v;
  assert.equal(await check(),true);
  for(const v of [{...value,bio:'Drugi opis'},{...value,location:{city:'Beograd'}},{...value,skills:[added.service]},{...value,skills:[...value.skills,'Treća usluga']}]) await assert.rejects(check(v),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  for(const plans of [[added],[{...old,mode:'ON_SITE'},added],[{...old,handoff:{method:'OTHER'}},added],[old,{...old,mode:'ON_SITE'},added]]) await assert.rejects(check(value,{...doc,classificationCandidates:plans}),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  await assert.rejects(check(value,{...doc,reviewedProviderCapacities:[{...capacities[0],capacity:'BUSINESS'},capacities[1]]}),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  await assert.rejects(check(value,doc,'DRAFT'),/APPLICATION_SERVICE_PROFILE_REVIEW_REQUIRED/);
  assert.equal(await check(value,{...doc,applicationServiceSource:undefined}),true,'ordinary Worker review is outside the direct guard');
 }finally{await db.close()}
});


test('WI-23 typed direct producer is in the source-fenced Save candidate and uses the existing authorities',()=>{
 const sql=read('sql/ai15_worker_save_v2.candidate.sql');
 const start=sql.indexOf('CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id');
 assert.ok(start>sql.indexOf("RAISE EXCEPTION 'AI15_SAVE_INTEGRAL_REVIEW_REQUIRED'"));
 const direct=sql.slice(start);
 assert.match(direct,/APPLICATION_SERVICE_SOURCE_V2/);
 assert.match(direct,/CATALOG_PROPOSAL_V2/);
 assert.match(direct,/taxonomy_need_scope_admitted_v2/);
 assert.match(direct,/taxonomy_catalog_snapshot_v2/);
 assert.match(direct,/taxonomy_validate_capture_v2/);
 assert.match(direct,/worker_provider_capacity_review_v1/);
 assert.match(direct,/BOUND_WORKER_SERVICES_V2/);
 assert.match(direct,/taxonomy_service_path_witness_v2/);
 assert.match(direct,/COMMITTED_V2/);
 assert.match(direct,/savedServices/);
 assert.match(direct,/IF NOT p_prepare THEN[\s\S]*?RETURN result\|\|jsonb_build_object\('state','NONE'[\s\S]*?UPDATE private\.worker_ai_sessions/);
 assert.doesNotMatch(direct,/INSERT INTO (public\.app_profiles|private\.worker_ai_saves|private\.work_taxonomy_worker_capabilities)/i);
 assert.doesNotMatch(direct,/taxonomy_admission_fingerprint_v1|PRESERVE_CONFIRMED_SERVICE/);
 assert.match(direct,/REVOKE ALL ON FUNCTION public\.rpc_worker_service_from_application[\s\S]*?FROM PUBLIC,anon,authenticated,service_role/);
 assert.match(direct,/GRANT EXECUTE ON FUNCTION public\.rpc_worker_service_from_application[\s\S]*?TO authenticated/);
});


// Run the same actual writer/readback fixture for each immutable application scope.
for(const applicationScope of ['ON_SITE','REMOTE']) test('WI-23 actual typed Prepare, Save and passive readback preserve signed facts: '+applicationScope,async()=>{
 const db=await setup();
 try{
  const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
  const [worker,owner,profile,need,app,root,old,svc,needReview,needKey]=[301,302,303,304,305,306,307,308,309,310].map(id);
  const initial={displayName:'Radnik',bio:'Opis koji se ne menja',skills:['Lektura'],workAreas:[],
   location:{city:'Novi Sad',operatingCountryCode:'RS'}};
  const oldSlot={service:'Lektura',categoryId:old,mode:'REMOTE',handoff:{method:'ONLINE'}};
  const oldCapacity={service:'Lektura',categoryId:old,capacity:'PRIVATE',previousRevision:1};
  // Synthetic schema/owner/open/context rows; execute the actual producer,
  // actual shared Need scope, catalog, capture validator and capacity reviewer.
  await db.exec(`
   create schema auth; create schema extensions;
   create function auth.jwt() returns jsonb language sql as $fixture$select '{"role":"authenticated"}'::jsonb$fixture$;
   create function extensions.digest(bytea,text) returns bytea language sql immutable as $fixture$select sha256($1)$fixture$;
   create function private.taxonomy_risk_triage_v1(text) returns text language sql as $fixture$select 'LOW_RISK_CANDIDATE'::text$fixture$;
   alter table private.work_taxonomy_categories add column canonical_key text, add column source text, add column catalog_version bigint;
   alter table private.work_taxonomy_category_modes add column source_ref text;
   alter table private.work_taxonomy_control add column updated_at timestamptz;
   create table private.work_taxonomy_aliases(category_id uuid,normalized_key text);
   create table private.work_taxonomy_audit(action text,category_id uuid,normalized_key text,catalog_version bigint,source_ref text);
   create function auth.uid() returns uuid language sql as $$select '${worker}'::uuid$$;
   create function extensions.digest(text,text) returns bytea language sql immutable as $$select sha256(convert_to($1,'UTF8'))$$;
   create function extensions.gen_random_uuid() returns uuid language sql as $$select gen_random_uuid()$$;
   create function private.closure_assert_open(uuid) returns void language sql as $$select null::void$$;
   create function private.accounts_same_world(uuid,uuid) returns boolean language sql as $$select true$$;
   create function private.taxonomy_handoff_valid_v1(jsonb) returns boolean language sql as $$select jsonb_typeof($1)='object'$$;
   create function private.taxonomy_category_path_valid_v1(uuid) returns boolean language sql as $$select true$$;
   create function private.taxonomy_normalize_v1(text) returns text language sql as $$select lower(btrim($1))$$;
   create function private.validate_worker_areas_v1(jsonb) returns jsonb language sql as $$select $1$$;
   create function private.worker_ai_initial(uuid) returns jsonb language sql as $$select current_setting('fixture.initial')::jsonb$$;
   create function private.worker_ai_source_hash(uuid) returns text language sql as $$select 'base'::text$$;
   create function private.worker_ai_service_mode_context_v1(uuid,uuid) returns jsonb language sql as $$select jsonb_build_object('savedServices',current_setting('fixture.slots')::jsonb)$$;
   create function private.worker_provider_capacity_context_v1(uuid,uuid,jsonb) returns jsonb language sql as $$select jsonb_build_object('services',current_setting('fixture.capacities')::jsonb)$$;
   create function private.provider_service_capacity_snapshot_v1(uuid,uuid) returns jsonb language sql as $$select jsonb_build_object('capacity','PRIVATE')$$;
   create table public.app_profiles(id uuid primary key,account_id uuid,kind text,profile_status text,skills text[],updated_at timestamptz default statement_timestamp());
   create table public.needs(id uuid primary key,requester_account_id uuid,revision integer,category_id uuid,execution_location_mode text);
   create table public.need_requirement_details(need_id uuid primary key,handoff jsonb);
   create table public.marketplace_responses(id uuid primary key,worker_account_id uuid,worker_profile_id uuid,need_id uuid,current_version integer,response_kind text,status text,withdrawn_at timestamptz,submitted_at timestamptz,submitted_against_need_revision integer);
   create table private.response_application_snapshots(response_id uuid,response_version integer,worker_profile_id uuid,provider_capacity_category_id uuid,provider_capacity_revision integer,provider_capacity text,execution_scope text);
   create table public.ai_conversations(id uuid primary key default gen_random_uuid(),account_id uuid,purpose text,status text default 'OPEN');
   create table private.worker_ai_sessions(conversation_id uuid primary key,account_id uuid,open_request_id uuid,profile_id uuid,revision integer default 0,candidate jsonb,base_hash text,safety text default 'ALLOW');
   create table private.worker_ai_turns(conversation_id uuid);
   create table private.worker_ai_reviews(id uuid primary key,account_id uuid,conversation_id uuid,revision integer,base_hash text,envelope jsonb,expires_at timestamptz,created_at timestamptz default clock_timestamp());
   create table private.worker_ai_saves(review_id uuid primary key,account_id uuid,client_request_id uuid,created_at timestamptz,receipt jsonb);
   create table private.work_taxonomy_need_snapshots(need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,reviewed_by_requester boolean,classification_state text);
   create table private.work_taxonomy_need_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,need_id uuid,need_revision integer,category_id uuid,catalog_version bigint,result jsonb);
   create table private.ai_task_review_commands(review_id uuid,account_id uuid,client_request_id uuid,need_id uuid,need_revision integer,state text);
   create table private.work_taxonomy_worker_bindings_v1(owner_account_id uuid,request_key uuid,source_review_id uuid,profile_id uuid,catalog_version bigint,bound_at timestamptz default statement_timestamp(),result jsonb,primary key(owner_account_id,request_key));
   create table private.work_taxonomy_worker_capabilities(worker_account_id uuid,category_id uuid,confirmed_at timestamptz,excluded boolean,origin text,updated_at timestamptz default statement_timestamp(),allow_related_offers boolean,primary key(worker_account_id,category_id));
   create table private.taxonomy_confirmed_worker_modes_v1(worker_account_id uuid,category_id uuid,execution_scope text,source_review_id uuid,source_request_key uuid,confirmed_at timestamptz,active boolean,handoff jsonb,primary key(worker_account_id,category_id,execution_scope));
   create table private.worker_execution_mode_choices(worker_profile_id uuid primary key,worker_account_id uuid,modes text[],consent_source text,confirmed_at timestamptz,updated_at timestamptz);
   create table private.provider_capacity_declarations_v1(account_id uuid,category_id uuid,capacity text,revision integer);
   create function private.provider_service_categories_v1(uuid) returns table(category_id uuid) language sql as $$select cap.category_id from private.work_taxonomy_worker_capabilities cap where cap.worker_account_id=$1 and not cap.excluded$$;
   create function public.rpc_open_worker_ai(p_client_request_id uuid) returns jsonb language plpgsql as $f$ declare cid uuid;
    begin insert into public.ai_conversations(account_id,purpose) values(auth.uid(),'PROFILE') returning id into cid;
    insert into private.worker_ai_sessions(conversation_id,account_id,open_request_id,profile_id,base_hash,candidate)
     values(cid,auth.uid(),p_client_request_id,'${profile}','base',private.worker_ai_initial(auth.uid()));
    return jsonb_build_object('conversationId',cid); end $f$;
  `);
  await db.exec(candidate.replace(guard,''));
  const bindings=read('sql/ai15_owned_bindings_v2.candidate.sql'),i=bindings.indexOf('CREATE OR REPLACE FUNCTION private.worker_provider_capacity_review_v1(');
  assert.ok(i>=0);await db.exec(bindings.slice(i,bindings.indexOf('END $function$;',i)+'END $function$;'.length));
  const binderStart=bindings.indexOf('CREATE OR REPLACE FUNCTION private.worker_bind_confirmed_review_v1(');
  assert.ok(binderStart>=0);await db.exec(bindings.slice(binderStart,bindings.indexOf('END $function$;',binderStart)+'END $function$;'.length));
  const sql=read('sql/ai15_worker_save_v2.candidate.sql'),start=sql.indexOf('CREATE FUNCTION public.rpc_worker_service_from_application(p_expected_user_id');
  assert.ok(start>=0);await db.exec(sql.slice(start,sql.lastIndexOf('COMMIT;')));
  // This integration case must use the current lock and Worker composition,
  // not the historical AI13 global-generation rejection tested above. A new
  // unrelated catalog generation does not revoke a signed service identity.
  const integrated=read('sql/worker_last_service_signed_withdrawal_20261211.candidate.sql')+'\n'
    +read('sql/worker_v2_review_activation_integrated_20261211.candidate.sql');
  const currentDefinition=name=>{
   const body=integrated.match(new RegExp('CREATE OR REPLACE FUNCTION '+name.replaceAll('.','\\.')+'\\([\\s\\S]*?\\$function\\$;'))?.[0];
   assert.ok(body,name);return body;
  };
  await db.exec(read('../supabase/schema/current/private.taxonomy_lock_bound_catalog_v2__fc89824355d7528a.sql')+';');
  const currentCatalog=read('sql/taxonomy_risk_triage_semantic_cleanup_20261210.candidate.sql');
  for(const name of ['private.taxonomy_validate_capture_v2','private.taxonomy_apply_reviewed_capture_v2','private.taxonomy_catalog_snapshot_v2']){
   const body=currentCatalog.match(new RegExp('CREATE OR REPLACE FUNCTION '+name.replaceAll('.','\\.')+'\\([\\s\\S]*?\\$function\\$;'))?.[0];
   assert.ok(body,name);await db.exec(body);
  }
  const currentScope=read('sql/scope_dynamic_inheritance_20261209.sql');
  await db.exec(currentScope.slice(currentScope.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2'),currentScope.lastIndexOf('COMMIT;')));
  await db.exec(currentDefinition('private.worker_provider_capacity_review_v1'));
  await db.exec(currentDefinition('private.worker_bind_confirmed_review_v1'));
  await db.exec(currentDefinition('private.taxonomy_commit_signed_capture_v2'));
  await db.exec(currentDefinition('public.rpc_worker_service_from_application'));
  await db.query("select set_config('fixture.initial',$1,false),set_config('fixture.slots',$2,false),set_config('fixture.capacities',$3,false)",[JSON.stringify(initial),JSON.stringify([oldSlot]),JSON.stringify([oldCapacity])]);
  await db.query("insert into private.work_taxonomy_categories(id,parent_id,label,state,node_kind) values($1,null,'USKOČI','ESTABLISHED','ROOT'),($2,$1,'Lektura','ESTABLISHED','SERVICE'),($3,$1,'Časovi engleskog','ESTABLISHED','SERVICE')",[root,old,svc]);
  await db.query("update private.work_taxonomy_categories set canonical_key=lower(label)");
  await db.query("insert into private.work_taxonomy_category_modes(category_id,execution_scope) values($1,'REMOTE'),($2,'ON_SITE'),($2,'REMOTE')",[old,svc]);
  await db.query("insert into public.app_profiles(id,account_id,kind,profile_status,skills) values($1,$2,'WORKER','ACTIVE',array['Lektura'])",[profile,worker]);
  await db.query("insert into public.needs values($1,$2,1,$3,'STATIONARY')",[need,owner,svc]);
  const remoteHandoff={method:'ONLINE'};
  await db.query("insert into public.need_requirement_details values($1,$2::jsonb)",[need,JSON.stringify(remoteHandoff)]);
  await db.query("insert into private.work_taxonomy_need_snapshots values($1,1,$2,1,true,'CONFIRMED')",[need,svc]);
  await db.query("insert into private.work_taxonomy_need_bindings_v1 values($1,$2,$3,$4,1,$5,1,$6::jsonb)",[owner,needKey,needReview,need,svc,JSON.stringify({status:'BOUND_NEED_REVISION_V2',executionScopes:['ON_SITE','REMOTE']})]);
  await db.query("insert into private.work_taxonomy_review_batches_v1(owner_account_id,request_key,purpose,source_review_id,plans,catalog_version,result) values($1,$2,'NEED_SERVICE',$3,'[]',1,$4::jsonb)",[owner,needKey,needReview,JSON.stringify({schema:'CATALOG_REVIEW_BATCH_V2',status:'COMMITTED_V2',items:[{categoryId:svc,mode:'ON_SITE'},{categoryId:svc,mode:'REMOTE',handoff:remoteHandoff}]})]);
  await db.query("insert into private.ai_task_review_commands values($1,$2,$3,$4,1,'PUBLISHED')",[needReview,owner,needKey,need]);
  await db.query("insert into public.marketplace_responses values($1,$2,$3,$4,1,'OFFER','SUBMITTED',null,now(),1)",[app,worker,profile,need]);
  await db.query("insert into private.response_application_snapshots values($1,1,$2,$3,1,'BUSINESS',$4)",[app,profile,svc,applicationScope]);
  await db.query("insert into private.provider_capacity_declarations_v1 values($1,$2,'PRIVATE',1),($1,$3,'BUSINESS',1)",[worker,old,svc]);
  const call=async(prepare=false,modes=[],capacity=prepare?'BUSINESS':null,revision=prepare?1:null,category=prepare?svc:null,label=prepare?'Časovi engleskog':null,account=worker,appVersion=1)=>
   (await db.query("select public.rpc_worker_service_from_application($1::uuid,$2::uuid,$3::uuid,$4::integer,$5::boolean,$6::text[],$7::text,$8::integer,$9::uuid,$10::text) v",
    [account,app,profile,appVersion,prepare,modes,capacity,revision,category,label])).rows[0].v;
  const count=async table=>(await db.query("select count(*)::int n from "+table)).rows[0].n;
  assert.deepEqual((await call()).offer,{service:'Časovi engleskog',categoryId:svc,modes:['ON_SITE','REMOTE'],providerCapacity:'BUSINESS',capacityRevision:1});
  assert.equal(await count('private.worker_ai_sessions'),0);assert.equal(await count('private.worker_ai_reviews'),0);
  await assert.rejects(call(false,[],null,null,null,null,owner),/AUTH_ACCOUNT_CHANGED/);
  await assert.rejects(call(false,[],null,null,null,null,worker,2),/APPLICATION_SERVICE_TASK_CHANGED/);
  await assert.rejects(call(true,['ON_SITE','ON_SITE']),/APPLICATION_SERVICE_MODE_REQUIRED/);
  await assert.rejects(call(true,['ON_SITE'],'PRIVATE'),/PROVIDER_CAPACITY_STALE/);
  await assert.rejects(call(true,['ON_SITE'],'BUSINESS',0),/PROVIDER_CAPACITY_STALE/);
  await assert.rejects(call(true,['ON_SITE'],'BUSINESS',1,svc,'Druga usluga'),/APPLICATION_SERVICE_TASK_CHANGED/);
  await db.query("update private.response_application_snapshots set execution_scope=null");
  await assert.rejects(call(),/APPLICATION_SERVICE_MODE_REQUIRED/);
  await db.query("update public.need_requirement_details set handoff=null where need_id=$1",[need]);
  await assert.rejects(call(),/APPLICATION_SERVICE_MODE_REQUIRED/,'lost REMOTE admission must not reinterpret an unscoped mixed receipt');
  await db.query("update public.need_requirement_details set handoff=$2::jsonb where need_id=$1",[need,JSON.stringify(remoteHandoff)]);
  await db.query('update private.response_application_snapshots set execution_scope=$1',[applicationScope]);
  assert.equal(await count('private.worker_ai_sessions'),0,'all failed prepares rolled back');
  const ready=await call(true,['REMOTE','ON_SITE']);
  assert.equal(ready.state,'READY');assert.deepEqual(ready.selectedModes,['ON_SITE','REMOTE']);
  assert.deepEqual(ready.review.profile,{...initial,skills:[...initial.skills,'Časovi engleskog']});
  assert.equal(ready.review.classificationCatalogSchema,'CATALOG_TREE_V2');
  assert.deepEqual(ready.review.applicationServiceSource,{schema:'APPLICATION_SERVICE_SOURCE_V2',applicationId:app,applicationVersion:1,needId:need,needRevision:1,categoryId:svc,service:'Časovi engleskog',applicationScope,selectedModes:['ON_SITE','REMOTE'],capacity:'BUSINESS',previousRevision:1});
  assert.deepEqual(ready.review.classificationCandidates.find(p=>p.categoryId===old).handoff,oldSlot.handoff);
  const selectedSlots=ready.review.classificationCandidates.filter(p=>p.categoryId===svc);
  assert.deepEqual(selectedSlots.map(p=>p.mode),['ON_SITE','REMOTE']);
  assert.equal(Object.hasOwn(selectedSlots[0],'handoff'),false);
  if(applicationScope==='REMOTE')assert.deepEqual(selectedSlots[1].handoff,remoteHandoff);
  else assert.equal(Object.hasOwn(selectedSlots[1],'handoff'),false,'physical application does not invent remote handoff');
  assert.ok(ready.review.reviewedProviderCapacities.some(c=>c.service===oldCapacity.service&&c.capacity===oldCapacity.capacity));
  assert.equal(await count('private.worker_ai_sessions'),1);assert.equal(await count('private.worker_ai_reviews'),1);
  assert.deepEqual(await call(),ready);
  assert.deepEqual(await call(true,['ON_SITE','REMOTE']),ready);
  await assert.rejects(call(true,['ON_SITE']),/APPLICATION_SERVICE_DRAFT_CHANGED/);
  assert.equal(await count('private.worker_ai_reviews'),1);
  assert.equal(await count('private.worker_ai_saves'),0);
  assert.deepEqual((await db.query("select skills from public.app_profiles where id=$1",[profile])).rows[0].skills,['Lektura'],'Prepare never saves profile');
  await db.query("update private.worker_ai_reviews set expires_at=clock_timestamp()-interval '1 second'");
  assert.equal((await call()).state,'EXPIRED');
  const fresh=await call(true,['ON_SITE','REMOTE']);assert.notEqual(fresh.review.reviewId,ready.review.reviewId);
  assert.equal(await count('private.worker_ai_reviews'),2);assert.equal(await count('private.worker_ai_saves'),0);
  // A V1 saved row must not outrank the current typed source for this application.
  await db.exec('BEGIN');
  try {
   const legacy={...fresh.review,reviewId:id(399),classificationCatalogFingerprint:'a'.repeat(32),
    classificationCandidates:fresh.review.classificationCandidates.map(p=>({
     action:p.action,service:p.service,mode:p.mode,categoryId:p.categoryId,categoryLabel:p.service,categoryParentId:root,
     catalogVersion:fresh.review.classificationCatalogVersion,reason:p.categoryId===svc?`APPLICATION_SERVICE:${app}:1`:'PRESERVE_CONFIRMED_SERVICE',
     ...(p.handoff?{handoff:p.handoff}:{})}))};
   delete legacy.classificationCatalogSchema;delete legacy.applicationServiceSource;
   await db.query("insert into private.worker_ai_reviews values($1,$2,$3,$4,'base',$5::jsonb,clock_timestamp()+interval '1 hour',clock_timestamp()+interval '1 second')",
    [legacy.reviewId,worker,fresh.review.conversationId,fresh.review.revision,JSON.stringify(legacy)]);
   await db.query("insert into private.worker_ai_saves values($1,$2,$3,clock_timestamp(),$4::jsonb)",
    [legacy.reviewId,worker,id(398),JSON.stringify({profileId:profile,accountId:worker,reviewId:legacy.reviewId,saved:true,authoritative:true,profileStatus:'ACTIVE'})]);
   assert.deepEqual(await call(),fresh,'a legacy reason marker cannot shadow the owned V2 application source');
  } finally {await db.exec('ROLLBACK')}
  // Execute the actual public Save, binder and capacity trigger together on
  // the producer's signed review. Roll back this isolated fixture transaction
  // so the separate incomplete-receipt cases below remain independently valid.
  await db.exec('BEGIN');
  try {
   await db.exec(`alter table public.app_profiles add column display_name text default 'Radnik',add column bio text default 'Opis koji se ne menja',add column tools text[] default '{}',add column vehicles text[] default '{}',add column licenses text[] default '{}',add column team_capacity integer default 1;
    alter table private.worker_ai_turns add column state text;
    alter table private.worker_ai_saves alter column created_at set default clock_timestamp();
    alter table public.ai_conversations add column completed_at timestamptz;
    alter table private.provider_capacity_declarations_v1 add column previous_revision integer,add column client_request_id uuid,add column declared_at timestamptz,add column declaration_scope text default 'PROFILE';
    create function private.taxonomy_admission_fingerprint_v1() returns text language plpgsql as $f$begin raise exception 'UNEXPECTED_LEGACY_FINGERPRINT';end$f$;
    create function private.complete_worker_profile_v1(uuid,uuid,text) returns void language plpgsql as $f$begin raise exception 'UNEXPECTED_ACTIVATION';end$f$;
    create function private.worker_location_document(uuid) returns jsonb language sql as $f$select (current_setting('fixture.initial')::jsonb->'location')||jsonb_build_object('revision','fixture')$f$;
    create function public.rpc_save_worker_location(text,jsonb,boolean) returns void language plpgsql as $f$begin raise exception 'UNEXPECTED_LOCATION_WRITE';end$f$;
    create function private.taxonomy_handoff_compatible_v1(jsonb,jsonb) returns boolean language sql as $f$select $1=$2$f$;
    create table private.fixture_requeues(account_id uuid);
    create function private.requeue_open_needs_for_worker_v5(uuid) returns integer language plpgsql as $f$begin insert into private.fixture_requeues values($1);return 1;end$f$;`);
   // Same real PROFILE snapshot/category definitions as the existing public Save fixture.
   await db.exec('drop function private.provider_service_categories_v1(uuid)');
   await db.exec(`CREATE FUNCTION private.provider_service_categories_v1(a uuid) RETURNS TABLE(category_id uuid,label text) LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $f$
    SELECT DISTINCT c.id,c.label FROM private.work_taxonomy_worker_capabilities cap
    JOIN private.taxonomy_confirmed_worker_modes_v1 m ON m.worker_account_id=cap.worker_account_id AND m.category_id=cap.category_id AND m.active AND m.confirmed_at=cap.confirmed_at
    JOIN private.work_taxonomy_categories c ON c.id=cap.category_id AND c.state='ESTABLISHED'
    JOIN private.work_taxonomy_category_modes cm ON cm.category_id=c.id AND cm.execution_scope=m.execution_scope
    WHERE cap.worker_account_id=a AND cap.origin='WORKER_CONFIRMED' AND NOT cap.excluded AND cap.updated_at<=m.confirmed_at
    AND private.taxonomy_category_path_valid_v1(c.id) AND EXISTS(SELECT 1 FROM public.app_profiles p WHERE p.account_id=a AND p.kind='WORKER');$f$;`);
   const migration=read('../supabase/migrations/20261130085924_worker_provider_capacity_release_20261130.sql');
   const snapshotStart=migration.indexOf('CREATE OR REPLACE FUNCTION private.provider_service_capacity_snapshot_v1(');
   const snapshotEnd=migration.indexOf('$function$;',snapshotStart);
   assert.ok(snapshotStart>=0&&snapshotEnd>snapshotStart);
   await db.exec(migration.slice(snapshotStart,snapshotEnd+'$function$;'.length));
   await db.query("update private.provider_capacity_declarations_v1 set declaration_scope='APPLICATION' where category_id=$1",[svc]);
   await db.query("insert into private.work_taxonomy_worker_capabilities(worker_account_id,category_id,confirmed_at,excluded,origin,updated_at,allow_related_offers) values($1,$2,statement_timestamp(),false,'WORKER_CONFIRMED',statement_timestamp(),false)",[worker,old]);
   await db.query("insert into private.taxonomy_confirmed_worker_modes_v1 values($1,$2,'REMOTE',$3,$4,(select confirmed_at from private.work_taxonomy_worker_capabilities where worker_account_id=$1 and category_id=$2),true,$5::jsonb)",[worker,old,id(313),id(314),JSON.stringify(oldSlot.handoff)]);
   await db.exec(currentDefinition('private.worker_provider_capacity_bind_review_v1'));
   const requeueStart=bindings.indexOf('CREATE OR REPLACE FUNCTION private.taxonomy_signed_binding_requeue_v1()');
   await db.exec(bindings.slice(requeueStart,bindings.lastIndexOf('COMMIT;')));
   await db.exec('create trigger fixture_capacity before insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.worker_provider_capacity_bind_review_v1(); create trigger fixture_requeue after insert on private.work_taxonomy_worker_bindings_v1 for each row execute function private.taxonomy_signed_binding_requeue_v1();');
   await db.exec(currentDefinition('public.rpc_save_worker_ai_review'));
   const save=async(digest=fresh.review.displayedContentDigest)=>(await db.query('select public.rpc_save_worker_ai_review($1,$2,$3) v',[fresh.review.reviewId,digest,app])).rows[0].v;
   const fit=async(scope=applicationScope)=>(await db.query('select private.taxonomy_scope_fit_v2($1,$2,$3) v',[need,worker,scope])).rows[0].v;
   assert.equal(await fit('ON_SITE'),'NO_SAFE_MATCH');assert.equal(await fit('REMOTE'),'NO_SAFE_MATCH');
   await db.exec('SAVEPOINT invalid_digest');
   await assert.rejects(save('invalid'),/WORKER_AI_DENIED/);
   await db.exec('ROLLBACK TO SAVEPOINT invalid_digest');
   await db.exec('SAVEPOINT stale_need');
   await db.query('update public.needs set revision=2 where id=$1',[need]);
   await assert.rejects(save(),/APPLICATION_SERVICE_TASK_CHANGED/);
   await db.exec('ROLLBACK TO SAVEPOINT stale_need');
   assert.equal(await count('private.worker_ai_saves'),0);
   // Fault injection on this isolated fixture only. Roll back the failed
   // statement separately from the injected precondition so the atomicity
   // assertions observe the actual post-failure state, not an outer rollback.
   const transactionState=async()=>({
    profile:(await db.query('select to_jsonb(p) v from public.app_profiles p where id=$1',[profile])).rows[0].v,
    conversation:(await db.query('select to_jsonb(c) v from public.ai_conversations c where id=$1',[fresh.review.conversationId])).rows[0].v,
    session:(await db.query('select to_jsonb(s) v from private.worker_ai_sessions s where conversation_id=$1',[fresh.review.conversationId])).rows[0].v,
    tables:Object.fromEntries(await Promise.all(['worker_ai_saves','work_taxonomy_review_batches_v1','work_taxonomy_worker_bindings_v1','work_taxonomy_worker_capabilities','taxonomy_confirmed_worker_modes_v1','worker_execution_mode_choices','provider_capacity_declarations_v1','fixture_requeues'].map(async table=>[table,(await db.query("select coalesce(jsonb_agg(to_jsonb(t) order by to_jsonb(t)::text),'[]'::jsonb) v from private."+table+" t")).rows[0].v])))
   });
   const rejectedSave=async(label,inject,error)=>{
    await db.exec('SAVEPOINT injected_fault');
    try{
     await inject();
     const before=await transactionState();
     await db.exec('SAVEPOINT attempted_save');
     await assert.rejects(save(),error,label);
     await db.exec('ROLLBACK TO SAVEPOINT attempted_save');
     assert.deepEqual(await transactionState(),before,label+' must leave no partial profile, receipt, binding, declaration or queue writes');
     assert.equal(await fit(),'NO_SAFE_MATCH',label+' must not grant matching');
    }finally{await db.exec('ROLLBACK TO SAVEPOINT injected_fault; RELEASE SAVEPOINT injected_fault')}
   };
   await rejectedSave('stale application version',()=>db.query('update public.marketplace_responses set current_version=2 where id=$1',[app]),/APPLICATION_SERVICE_TASK_CHANGED/);
   await rejectedSave('withdrawn application',()=>db.query("update public.marketplace_responses set status='WITHDRAWN',withdrawn_at=clock_timestamp() where id=$1",[app]),/APPLICATION_SERVICE_TASK_CHANGED/);
   if(applicationScope==='REMOTE')await rejectedSave('lost REMOTE admission',()=>db.query('update public.need_requirement_details set handoff=null where need_id=$1',[need]),/APPLICATION_SERVICE_TASK_CHANGED/);
   await rejectedSave('expired review',()=>db.query("update private.worker_ai_reviews set expires_at=clock_timestamp()-interval '1 second' where id=$1",[fresh.review.reviewId]),/WORKER_AI_STALE/);
   await rejectedSave('retired referenced service',()=>db.query("update private.work_taxonomy_categories set state='RETIRED' where id=$1",[svc]),/APPLICATION_SERVICE_TASK_CHANGED/);
   await rejectedSave('newer declaration',()=>db.query("insert into private.provider_capacity_declarations_v1(account_id,category_id,capacity,revision,declaration_scope) values($1,$2,'PRIVATE',2,'APPLICATION')",[worker,svc]),/WORKER_CAPACITY_REVIEW_REQUIRED/);
   // Save must detect a missing required capacity binding even after its own
   // profile, receipt, batch and mode writes, and roll them all back.
   await rejectedSave('missing capacity trigger',()=>db.exec('alter table private.work_taxonomy_worker_bindings_v1 disable trigger fixture_capacity'),/WORKER_CAPACITY_BINDING_NOT_COMMITTED/);
   await db.exec('SAVEPOINT unrelated_catalog');
   try {
    await db.exec('update private.work_taxonomy_control set catalog_version=2');
    const changedGenerationSave=await save();
    assert.equal(changedGenerationSave.authoritative,true);
    assert.equal(await fit(),'EXACT','an unrelated catalog generation preserves the exact signed service');
    assert.deepEqual(await save(),changedGenerationSave,'the same successful Save remains replayable');
   } finally {await db.exec('ROLLBACK TO SAVEPOINT unrelated_catalog; RELEASE SAVEPOINT unrelated_catalog')}
   const saved=await save();assert.equal(saved.authoritative,true);assert.equal(saved.profileStatus,'ACTIVE');
   assert.deepEqual(await save(),saved);
   assert.equal((await call()).state,'CONFIRMED');
   assert.equal(await fit('ON_SITE'),'EXACT');
   assert.equal(await fit('REMOTE'),applicationScope==='REMOTE'?'EXACT':'NO_SAFE_MATCH');
   assert.deepEqual((await db.query('select display_name,bio,skills from public.app_profiles where id=$1',[profile])).rows[0],{display_name:initial.displayName,bio:initial.bio,skills:fresh.review.profile.skills});
   assert.deepEqual((await db.query('select category_id::text as category,capacity,declaration_scope as scope,revision from private.provider_capacity_declarations_v1 order by category_id,revision')).rows,[{category:old,capacity:'PRIVATE',scope:'PROFILE',revision:1},{category:svc,capacity:'BUSINESS',scope:'APPLICATION',revision:1},{category:svc,capacity:'BUSINESS',scope:'PROFILE',revision:2}]);
   assert.equal(await count('private.worker_ai_saves'),1);
   assert.equal(await count('private.work_taxonomy_worker_bindings_v1'),1);
   assert.equal(await count('private.fixture_requeues'),1);
   // A lost Save acknowledgement is historical evidence, not permission to
   // write again. Even a subsequent task revision/withdrawal cannot undo it.
   await db.exec('SAVEPOINT historical_replay');
   await db.query('update public.needs set revision=2 where id=$1',[need]);
   await db.query("update public.marketplace_responses set status='WITHDRAWN',withdrawn_at=clock_timestamp() where id=$1",[app]);
   await db.query("update private.worker_ai_reviews set expires_at=clock_timestamp()-interval '1 second' where id=$1",[fresh.review.reviewId]);
   const beforeReplay=await transactionState();
   assert.deepEqual(await save(),saved);assert.deepEqual(await transactionState(),beforeReplay);
   assert.equal(await fit('ON_SITE'),'NO_SAFE_MATCH');assert.equal(await fit('REMOTE'),'NO_SAFE_MATCH');
   await db.exec('ROLLBACK TO SAVEPOINT historical_replay; RELEASE SAVEPOINT historical_replay');
  }finally{await db.exec('ROLLBACK')}
  // Synthetic profile write and Save receipt at the shared Save boundary:
  // execute the real signed catalog commit and existing binder, not synthetic
  // matching rows. This does not execute the full public Save transaction.
  await db.query("update public.app_profiles set skills=$2::text[],updated_at=statement_timestamp() where id=$1",[profile,fresh.review.profile.skills]);
  const receipt={profileId:profile,accountId:worker,reviewId:fresh.review.reviewId,saved:true,authoritative:true,profileStatus:'ACTIVE'};
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,clock_timestamp(),$4::jsonb)",[fresh.review.reviewId,worker,app,JSON.stringify(receipt)]);
  assert.equal((await call()).state,'SAVED','Save without binding is not confirmation');
  const commit=async()=>(await db.query("select private.taxonomy_commit_signed_capture_v2($1,$2,'WORKER_CAPABILITY',$3) v",[worker,app,fresh.review.reviewId])).rows[0].v;
  const committed=await commit();assert.equal(committed.status,'COMMITTED_V2');
  assert.equal(committed.items.length,3);assert.deepEqual(await commit(),committed);
  assert.equal((await call()).state,'SAVED','catalog commit alone is not worker confirmation');
  const bind=async()=>(await db.query("select private.worker_bind_confirmed_review_v1($1,$2,$3,$4) v",[worker,app,fresh.review.reviewId,profile])).rows[0].v;
  const bound=await bind();assert.equal(bound.status,'BOUND_WORKER_SERVICES_V2');assert.deepEqual(await bind(),bound);
  assert.equal((await call()).state,'CONFIRMED');
  const confirmed=(await db.query("select category_id::text as category,execution_scope as mode,handoff from private.taxonomy_confirmed_worker_modes_v1 where active order by category_id,execution_scope")).rows;
  assert.deepEqual(confirmed,[{category:old,mode:'REMOTE',handoff:oldSlot.handoff},{category:svc,mode:'ON_SITE',handoff:null},{category:svc,mode:'REMOTE',handoff:applicationScope==='REMOTE'?remoteHandoff:null}]);
  await db.query("update private.taxonomy_confirmed_worker_modes_v1 set active=false where category_id=$1 and execution_scope='REMOTE'",[svc]);
  assert.equal((await call()).state,'SAVED','missing selected mode must not claim confirmation');
  await db.query("insert into private.worker_ai_saves values($1,$2,$3,clock_timestamp()+interval '1 second',$4::jsonb)",[id(311),worker,id(312),JSON.stringify({...receipt,reviewId:id(311)})]);
  assert.equal((await call()).state,'CHANGED');
  assert.equal(await count('private.worker_ai_reviews'),2);
  assert.equal((await db.query("select has_function_privilege('anon','public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)','EXECUTE') v")).rows[0].v,false);
  assert.equal((await db.query("select has_function_privilege('authenticated','public.rpc_worker_service_from_application(uuid,uuid,uuid,integer,boolean,text[],text,integer,uuid,text)','EXECUTE') v")).rows[0].v,true);
 }finally{await db.close()}
});
