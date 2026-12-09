'use strict';
// ROOT MASTER 09.12.2026 (Dopuna 3, tačke 4–5): MENI TREBA keeps one classification identity across turns.
// (1) private.ai_need_turn_context gives Gemini the last RESOLVED decision of THIS conversation from the existing hint table
//     (no new memory) without changing the hash that claim/dispatch/completion/R06 compare;
// (2) the classification digest no longer contains the task description, so rewording it keeps the classification.
// PGlite runs the byte-exact DEV bodies (from the rollback file), then the package with its preimage guard, then the rollback.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{randomUUID}=require('node:crypto');
const {PGlite}=require('@electric-sql/pglite');
const load=n=>fs.readFileSync(path.join(__dirname,'sql',n),'utf8');
const pkg=load('classification_continuity_20261209.sql'),rollback=load('rollback_classification_continuity_20261209.sql');
const A='11111111-1111-4111-8111-111111111111',ROOT='a1300000-0000-4000-8000-000000000001',
 PARENT='a1300000-0000-4000-8000-000000000289',SERVICE='a1300000-0000-4000-8000-000000000175';
const bodies=sql=>sql.slice(sql.indexOf('CREATE OR REPLACE FUNCTION'),sql.indexOf('DO $post$'));

async function fixture(){
 const db=new PGlite();
 const q=async(sql,args=[])=>(await db.query(sql,args)).rows;
 await db.exec(`create schema private; create schema extensions;
 create function extensions.digest(text,text) returns bytea language sql immutable as $$select sha256(convert_to($1,'UTF8'))$$;
 create function extensions.digest(bytea,text) returns bytea language sql immutable as $$select sha256($1)$$;
 create table public.ai_conversations(id uuid primary key, account_id uuid, status text default 'OPEN', bound_need_id uuid, purpose text,
   fact_schema_version text default 'NEED_FACT_V2', need_edit_base_fingerprint text);
 create table public.ai_messages(id uuid primary key default gen_random_uuid(), conversation_id uuid, role text, body text, safety text, sequence_no bigserial);
 create table public.ai_structured_facts(id uuid primary key default gen_random_uuid(), account_id uuid, conversation_id uuid,
   fact_key text, fact_value jsonb, value_type text default 'OBJECT', display_value text, fact_schema_version text default 'NEED_FACT_V2',
   status text default 'CONFIRMED', source text default 'AI', created_at timestamptz default clock_timestamp(), superseded_at timestamptz);
 create table private.need_fact_registry(fact_key text primary key);
 insert into private.need_fact_registry values ('need.category'),('need.description'),('need.task_geography'),('need.handoff'),('need.price_rsd');
 create table private.ai_task_reviews(conversation_id uuid, source_hash text, expires_at timestamptz);
 create function private.ai_task_review_source(uuid) returns jsonb language sql stable as $$select '{}'::jsonb$$;
 create function private.taxonomy_execution_scope_v1(text) returns text language sql immutable as
   $$select case when $1='REMOTE' then 'REMOTE' when $1 in ('STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED') then 'ON_SITE' end$$;
 create table private.work_taxonomy_categories(id uuid primary key, parent_id uuid, label text, state text default 'ESTABLISHED', node_kind text);
 create table private.work_taxonomy_gemini_turn_hints_v1(id uuid primary key default gen_random_uuid(), purpose text, account_id uuid,
   conversation_id uuid, proposals jsonb, catalog_resolution jsonb, created_at timestamptz default clock_timestamp());`);
 await q(`insert into private.work_taxonomy_categories(id,parent_id,label,node_kind) values($1,null,'USKOČI','ROOT'),($2,$1,'Kućni ljubimci','GROUP'),($3,$2,'Časovi gitare','SERVICE')`,[ROOT,PARENT,SERVICE]);
 // The byte-exact DEV bodies before this package are the rollback file's bodies.
 await db.exec(bodies(rollback));
 assert.equal((await q(`select md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) h`))[0].h,'4a3f7f465993122fa3e1bda1f8469aa0');
 assert.equal((await q(`select md5(pg_get_functiondef('private.taxonomy_need_classification_digest_v2(uuid,uuid)'::regprocedure)) h`))[0].h,'ada603008af7dfe44cadef58ac2f5c89');
 const ctx=async c=>(await q('select private.ai_need_turn_context($1) v',[c]))[0].v;
 const digest=async c=>(await q('select private.taxonomy_need_classification_digest_v2($1,$2) v',[A,c]))[0].v;
 const fact=async(c,k,v)=>{
  await q(`update public.ai_structured_facts set superseded_at=clock_timestamp() where conversation_id=$1 and fact_key=$2 and superseded_at is null`,[c,k]);
  await q(`insert into public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value) values($1,$2,$3,$4)`,[A,c,k,JSON.stringify(v)]);
 };
 const hint=async(c,proposals,state='RESOLVED')=>q(`insert into private.work_taxonomy_gemini_turn_hints_v1(purpose,account_id,conversation_id,proposals,catalog_resolution)
   values('NEED_SERVICE',$1,$2,$3,jsonb_build_object('state',$4::text,'classificationInputDigest',private.taxonomy_need_classification_digest_v2($1,$2)))`,[A,c,JSON.stringify(proposals),state]);
 const conversation=async()=>{const c=randomUUID();await q(`insert into public.ai_conversations(id,account_id,purpose) values($1,$2,'NEED_INTAKE')`,[c,A]);
  await fact(c,'need.category','Pčelarske usluge');await fact(c,'need.description','Pregled košnica u dvorištu.');
  await fact(c,'need.task_geography',{mode:'STATIONARY',start:{city:'Novi Sad'}});return c;};
 return {db,q,ctx,digest,fact,hint,conversation};
}
const reuse={schema:'CATALOG_PROPOSAL_V2',version:42,catalogFingerprint:'f'.repeat(64),service:'Časovi gitare uživo',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:SERVICE};
const create={schema:'CATALOG_PROPOSAL_V2',version:42,catalogFingerprint:'f'.repeat(64),service:'Pčelarske usluge',mode:'ON_SITE',action:'CREATE_CHILD',
 parentId:PARENT,path:[{kind:'SERVICE',label:'Pčelarske usluge',modes:['ON_SITE']}]};

test('the context carries the last RESOLVED decision of the conversation; the compared hash is unchanged', async()=>{
 const {db,ctx,hint,conversation}=await fixture(); const c=await conversation();
 await hint(c,[create]);
 const before=await ctx(c);
 assert.equal(before.context.classification,undefined,'the DEV body before the package has no classification');
 await db.exec(pkg);
 const after=await ctx(c);
 assert.equal(after.sha256,before.sha256,'claim/dispatch/complete/R06 compare the same material hash');
 assert.deepEqual(after.context.activeFacts,before.context.activeFacts);
 // Transition: a decision captured under the old digest (with the description) is shown, marked not current.
 assert.equal(after.context.classification.current,false);
 await hint(c,[create]);
 assert.deepEqual((await ctx(c)).context.classification,{current:true,decisions:[{mode:'ON_SITE',action:'CREATE_CHILD',parentId:PARENT,
  parentLabel:'Kućni ljubimci',path:create.path}]});
 // A newer non-RESOLVED hint does not replace the accepted decision; a newer RESOLVED one does.
 await hint(c,[reuse],'DEFERRED');
 assert.equal((await ctx(c)).context.classification.decisions[0].action,'CREATE_CHILD');
 await hint(c,[reuse,{...reuse,mode:'REMOTE'}]);
 assert.deepEqual((await ctx(c)).context.classification.decisions,[{mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:SERVICE,categoryLabel:'Časovi gitare'},
  {mode:'REMOTE',action:'REUSE_EXISTING',categoryId:SERVICE,categoryLabel:'Časovi gitare'}]);
 // A conversation without any decision: null, and another conversation's decision never leaks.
 const other=await conversation();
 assert.equal((await ctx(other)).context.classification,null);
});

test('rewording the description keeps the classification current; service, mode and handoff do not', async()=>{
 const {db,ctx,digest,fact,hint,conversation}=await fixture(); const c=await conversation();
 const oldDigest=await digest(c);
 await fact(c,'need.description','Treba pregledati košnice.');
 assert.notEqual(await digest(c),oldDigest,'before the package a reworded description is a new classification input');
 await db.exec(pkg);
 await hint(c,[create]);
 const d=await digest(c);
 await fact(c,'need.description','Potreban je pčelar da pogleda tri košnice.');
 await fact(c,'need.price_rsd',3000);
 assert.equal(await digest(c),d);
 assert.equal((await ctx(c)).context.classification.current,true);
 await fact(c,'need.task_geography',{mode:'REMOTE'});
 assert.notEqual(await digest(c),d,'execution mode is classification input');
 assert.equal((await ctx(c)).context.classification.current,false);
 await fact(c,'need.task_geography',{mode:'STATIONARY',start:{city:'Novi Sad'}});
 assert.equal(await digest(c),d);
 await fact(c,'need.category','Vađenje meda');
 assert.notEqual(await digest(c),d,'the service is classification input');
});

test('preimage guard refuses a different body; rollback restores the exact DEV bodies', async()=>{
 const {db,q}=await fixture();
 await db.exec(pkg);
 await assert.rejects(db.exec(pkg),/CLASSIFICATION_CONTINUITY_PREIMAGE_MISMATCH/);
 await db.exec('ROLLBACK');
 await db.exec(rollback);
 assert.equal((await q(`select md5(pg_get_functiondef('private.ai_need_turn_context(uuid)'::regprocedure)) h`))[0].h,'4a3f7f465993122fa3e1bda1f8469aa0');
 assert.equal((await q(`select md5(pg_get_functiondef('private.taxonomy_need_classification_digest_v2(uuid,uuid)'::regprocedure)) h`))[0].h,'ada603008af7dfe44cadef58ac2f5c89');
});
