'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { PGlite } = require('@electric-sql/pglite');
const here=__dirname, root=path.resolve(here,'../../..');
const read=name=>fs.readFileSync(path.join(here,name),'utf8');
const source=fs.readFileSync(path.join(root,JSON.parse(read('preimage.json')).source),'utf8');
const definitions=[...read('definitions.sql').matchAll(/CREATE OR REPLACE FUNCTION ([\w.]+)\([\s\S]*?AS \$function\$[\s\S]*?\$function\$;/g)];
const inventory=JSON.parse(read('relation-inventory.json'));
const uid=n=>`00000000-0000-4000-8000-${String(n).padStart(12,'0')}`;
const A=uid(701), B=uid(702), PROFILE=uid(703), N=uid(710), C=uid(711), R=uid(712), POLICY=uid(730), PRIVACY=uid(731);
const functionSource=name=>source.match(new RegExp('CREATE OR REPLACE FUNCTION '+name.replaceAll('.','\\.')+'\\([\\s\\S]*?AS \\$function\\$[\\s\\S]*?\\$function\\$;'))[0];

async function fixture(t) {
 const db=new PGlite();t.after(()=>db.close());
 await db.exec(`create schema private;create schema auth;create schema extensions;create schema rls_private;
  create role anon;create role authenticated;create role service_role;
  create table auth.users(id uuid primary key);create table auth.sessions(id uuid primary key,user_id uuid);
  create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('test.uid',true),'')::uuid$$;
  create function auth.role() returns text language sql stable as $$select current_setting('test.role',true)$$;
  create function extensions.gen_random_uuid() returns uuid language sql volatile as $$select pg_catalog.gen_random_uuid()$$;
  create function extensions.uuid_generate_v4() returns uuid language sql volatile as $$select pg_catalog.gen_random_uuid()$$;
  create function extensions.digest(value bytea,algorithm text) returns bytea language sql immutable as $$select sha256(value)$$;
  create function extensions.digest(value text,algorithm text) returns bytea language sql immutable as $$select sha256(convert_to(value,'UTF8'))$$;
  create function private.taxonomy_normalize_v1(value text) returns text language sql immutable as $$select lower(value)$$;
  set check_function_bodies=off;`);
 // Exact columns/defaults and keys are copied from the qualified source. Geometry
 // is a declared fixture seam: this retention path never computes geographic values.
 for(const [sql] of source.matchAll(/CREATE SEQUENCE [^;]*;/g)) await db.exec(sql);
 const tables=[...source.matchAll(/CREATE TABLE "(private|public|rls_private)"\."([^\"]+)" \([\s\S]*?\n\);/g)];
 for(const [sql] of tables) {
  const ddl=sql.replace(/extensions\.(?:geometry|geography)\([^)]*\)/g,'text')
   .replace(/"(approx_geog|approximate_geog)" text GENERATED ALWAYS AS \([\s\S]*?\) STORED,/g,'"$1" text,');
  await db.exec(ddl);
 }
 for(const [sql] of source.matchAll(/ALTER TABLE "(?:private|public|rls_private)"\."[^"]+" ALTER COLUMN "[^"]+" SET DEFAULT [\s\S]*?;/g)) await db.exec(sql);
 for(const [sql] of source.matchAll(/ALTER TABLE "(?:private|public|rls_private)"\."[^"]+" ADD CONSTRAINT "[^"]+" (?:PRIMARY KEY|UNIQUE) [^;]*;/g)) await db.exec(sql);
 const deletedRelations=new Set(inventory.map(x=>x.relation));
 let incomingForeignKeys=0;
 for(const [sql,target] of source.matchAll(/ALTER TABLE "(?:private|public|rls_private)"\."[^"]+" ADD CONSTRAINT "[^"]+" FOREIGN KEY [^;]*?REFERENCES ([\w.]+)[^;]*;/g)) {
  if(deletedRelations.has(target)) {await db.exec(sql);incomingForeignKeys++;}
 }
 for(const [sql] of source.matchAll(/ALTER TABLE "private"\."retention_[^"]+" ADD CONSTRAINT "[^"]+" CHECK [^;]*;/g)) await db.exec(sql);
 await db.exec(`create table private.fixture_closed(account_id uuid primary key);
  create function private.closure_account_restricted(a uuid) returns boolean language sql stable as $$select exists(select 1 from private.fixture_closed where account_id=a)$$;
  create function private.closure_redaction_allowed_v5(oid,text,jsonb,jsonb) returns boolean language sql stable as $$select false$$;
  create function private.retention_ai_source_ready() returns boolean language sql stable as $$select current_setting('test.source_ready',true)='true'$$;
  create function private.require_location_country(jsonb) returns void language sql as $$select$$;`);
 await db.exec(functionSource('private.closure_account_key'));
 await db.exec(functionSource('private.audit_marketplace'));
 await db.exec(functionSource('private.retention_ai_candidate'));
 for(const name of ['private.closure_assert_open','private.closure_guard_owned_write','private.guard_retention_ai_child','private.dispatch_match_fact_sources_v1','private.dispatch_match_fact_key_v1','private.dispatch_match_fact_project_v1','private.dispatch_match_fact_capture_v1']) await db.exec(functionSource(name));
 await db.exec(read('schema.sql'));
 for(const [sql] of definitions) await db.exec(sql);
 await db.exec(read('definitions.sql').slice(read('definitions.sql').indexOf('ALTER FUNCTION private.retention_task_relations')));
 await db.exec(functionSource('public.rpc_claim_retention_job'));
 await db.exec(functionSource('public.rpc_execute_retention_job'));
 await db.exec(`revoke all on function public.rpc_claim_retention_job(uuid) from public,anon,authenticated;
  revoke all on function public.rpc_execute_retention_job(uuid,uuid) from public,anon,authenticated;
  grant execute on function public.rpc_claim_retention_job(uuid),public.rpc_execute_retention_job(uuid,uuid) to service_role;
  create trigger needs_guard_write before insert or update on public.needs for each row execute function private.guard_need_write();
  select set_config('test.role','service_role',false),set_config('test.uid','${A}',false),set_config('test.source_ready','true',false);`);
 let deleteTriggers=0;
 for(const [sql,table] of source.matchAll(/CREATE TRIGGER [^\n]*DELETE[^\n]* ON ([\w.]+)[^\n]*;/g)) {
  if(deletedRelations.has(table)) {await db.exec(sql);deleteTriggers++;}
 }
 let nextId=1000;
 const insert=async(table,provided={})=>{
  const {rows}=await db.query(`select a.attname name,format_type(a.atttypid,a.atttypmod) type,a.attnotnull required,
   pg_get_expr(d.adbin,d.adrelid) default_value,a.attgenerated generated,a.attidentity identity from pg_attribute a
   left join pg_attrdef d on d.adrelid=a.attrelid and d.adnum=a.attnum where a.attrelid=$1::regclass and a.attnum>0 and not a.attisdropped order by a.attnum`,[table]);
  const values={...provided};
  for(const col of rows) if(!(col.name in values)&&col.required&&!col.default_value&&!col.generated&&!col.identity) {
   const tp=col.type;values[col.name]=tp==='uuid'?uid(nextId++):tp.endsWith('[]')?[]:tp==='jsonb'?{}:tp==='boolean'?false:
    ['integer','bigint','smallint','numeric','xid8'].includes(tp)||tp.startsWith('numeric(')?1:tp==='pg_snapshot'?'1:1:':tp.startsWith('timestamp')?new Date().toISOString():'fixture_value';
  }
  const columns=Object.keys(values);const params=columns.map(key=>{
   const col=rows.find(x=>x.name===key);return col.type==='jsonb'?JSON.stringify(values[key]):values[key];
  });
  return (await db.query(`insert into ${table}(${columns.map(x=>`"${x}"`).join(',')}) values(${columns.map((_,i)=>'$'+(i+1)).join(',')}) returning *`,params)).rows[0];
 };
 await insert('auth.users',{id:A});await insert('auth.users',{id:B});
 await insert('public.app_accounts',{id:A});await insert('public.app_accounts',{id:B});
 await insert('public.app_profiles',{id:PROFILE,account_id:A,kind:'REQUESTER'});
 await insert('private.legal_document_versions',{id:PRIVACY,document_kind:'PRIVACY',is_active:true,version_label:'SYNTHETIC_ONLY',content_sha256:'a'.repeat(64),effective_at:'2020-01-01',published_at:'2020-01-01'});
 for(const code of ['AI_VOLATILE','NEED_PUBLIC']) await insert('private.retention_data_classes',{code,description:'Synthetic fixture data class',required:true,active:true});
 await insert('private.retention_policy_sets',{id:POLICY,policy_version:'SYNTHETIC_ONLY',counsel_reference:'SYNTHETIC_ONLY',effective_at:'2020-01-01'});
 for(const data_class of ['AI_VOLATILE','NEED_PUBLIC']) await insert('private.retention_policy_rules',{policy_id:POLICY,data_class,purpose:'Synthetic test purpose only',retention_period_text:'30 days',deletion_trigger:'observed terminal timestamp',exception_rule:'scoped hold',legal_basis_reference:'synthetic fixture only'});
 await db.exec(`do $$declare m jsonb;begin m:=jsonb_build_object('schemaVersion',1,'adapterVersion','P3_AI_ABANDONED_UNBOUND_V1',
  'dataClass','AI_VOLATILE','dataset','AI_ABANDONED_UNBOUND','action','DELETE','trigger','OBSERVED_ABANDONMENT',
  'retentionSeconds',2592000,'privacyDocumentId','${PRIVACY}','privacyContentSha256',repeat('a',64),
  'taskRetention','{"schemaVersion":1,"dataset":"NEED_TERMINAL_NO_AGREEMENT","action":"DELETE","trigger":"OBSERVED_TERMINAL_WITHOUT_AGREEMENT","retentionSeconds":2592000}'::jsonb);
  update private.retention_policy_sets set retention_execution=m||jsonb_build_object('contentSha256',encode(sha256(convert_to(m::text,'UTF8')),'hex')) where id='${POLICY}';end$$;`);
 const call=async(name,args=[])=> (await db.query(`select ${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) value`,args)).rows[0].value;
 const task=async(id=N,ageDays=31)=>{
  await insert('public.needs',{id,requester_account_id:A,requester_profile_id:PROFILE,status:'DRAFT',title:'Synthetic task',description:'Synthetic task',category:'Synthetic',public_photo_paths:[]});
  await db.exec(`select set_config('uskoci.need_lifecycle','CANCEL_NEED',false);update public.needs set status='CANCELLED' where id='${id}';`);
  // Clock control is explicitly fixture-only. The production function is restored
  // immediately; no source probe claims that actual 30 days elapsed in this runtime.
  await db.exec(`alter table public.needs disable trigger needs_guard_write;update public.needs set retention_terminal_at=clock_timestamp()-interval '${ageDays} days' where id='${id}';alter table public.needs enable trigger needs_guard_write;`);
  return id;
 };
 return {db,call,insert,task,incomingForeignKeys,deleteTriggers,claim:()=>call('public.rpc_claim_retention_job',[A]),execute:j=>call('public.rpc_execute_retention_job',[j.jobId,j.attemptId])};
}
module.exports={fixture,source,definitions,inventory,read,functionSource,uid,A,B,PROFILE,N,C,R,POLICY,PRIVACY};
