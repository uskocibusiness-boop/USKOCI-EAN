'use strict';
// One semantic owner over typed input rows. Current and publication-as-of
// adapters differ only in data access; no client RPC or parallel classifier.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const here=__dirname;
const inventory=JSON.parse(fs.readFileSync(path.join(here,'async-input-inventory.json'),'utf8')).journal_relations;
const catalog=JSON.parse(fs.readFileSync(path.join(here,'../../../supabase/schema/current/r10-digest-structure-preimage-20261211.json'),'utf8')).schemaTables;
const names={1:'input_profiles',3:'input_saves',5:'input_modes',6:'input_capabilities',7:'input_batches',8:'input_bindings',9:'input_choices'};
const current=inventory.map((s,i)=>{
 const columns=[...new Set(s.projected_fields.map(f=>f.split('.')[0].split('[')[0]))];
 const where=`t.${s.export_owner}=ANY(p_accounts)`+(s.relation==='private.account_blocks'?' OR t.blocked_account_id=ANY(p_accounts)':'');
 const need=columns.includes('need_id')?' AND t.need_id=p_need_id':'';
 return ` WHEN ${i+1} THEN RETURN QUERY SELECT private.dispatch_match_fact_project_v1(${i+1}::smallint,to_jsonb(r))
  FROM (SELECT ${columns.map(c=>'t.'+c).join(',')} FROM ${s.relation} t WHERE (${where})${need}) r;`;
}).join('\n');
const ctes=Object.entries(names).map(([kind,name])=>{
 const spec=inventory[Number(kind)-1],table=catalog.find(t=>t.table===spec.relation);assert.ok(table);
 const wanted=new Set(spec.projected_fields.map(f=>f.split('.')[0].split('[')[0]));
 const columns=table.columns.filter(c=>wanted.has(c[0])).map(([name,type])=>name+' '+type);
 return `${name} AS MATERIALIZED(SELECT * FROM jsonb_to_recordset(coalesce(p_inputs->'${kind}','[]'::jsonb)) AS r(${columns.join(',')}))`;
}).join(',\n ');
const oldBatch=fs.readFileSync(path.join(here,'batch-matcher.sql'),'utf8');
let predicate=oldBatch.slice(oldBatch.indexOf(' SELECT m.worker_account_id,CASE WHEN min(w.depth)=0'),oldBatch.indexOf(' GROUP BY m.worker_account_id;')+' GROUP BY m.worker_account_id;'.length);
assert.ok(predicate.length>2500);predicate=predicate.replace('JOIN selected_modes m','JOIN input_modes m');
for(const [kind,name] of Object.entries(names))predicate=predicate.replaceAll(inventory[Number(kind)-1].relation,name);
predicate=predicate.replace('WHERE w.mode_supported AND m.worker_account_id<>n.requester_account_id',
 'WHERE w.mode_supported AND m.active AND m.execution_scope=p_scope AND m.worker_account_id<>n.requester_account_id');
const sql=`-- SQL-M02 shared taxonomy predicate and indexed current input adapter.
-- The immutable publication adapter supplies the exact same projected columns.
-- Source-only until full publisher/queue/privacy/native qualification.
CREATE FUNCTION private.dispatch_match_current_rows_v1(p_source smallint,p_accounts uuid[],p_need_id uuid DEFAULT NULL)
 RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 IF p_accounts IS NULL THEN RAISE EXCEPTION 'DISPATCH_CURRENT_INPUT_ACCOUNTS_REQUIRED'; END IF;
 CASE p_source
${current}
 ELSE RAISE EXCEPTION 'DISPATCH_FACT_SOURCE_NOT_ADMITTED'; END CASE;
END $fn$;
REVOKE ALL ON FUNCTION private.dispatch_match_current_rows_v1(smallint,uuid[],uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_need_inputs_v3(p_need_id uuid,p_scope text DEFAULT NULL) RETURNS jsonb
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $fn$
DECLARE n public.needs;handoff jsonb;scopes jsonb:='{}'::jsonb;scope text;admitted boolean;witness jsonb;
BEGIN
 SELECT * INTO n FROM public.needs WHERE id=p_need_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT d.handoff INTO handoff FROM public.need_requirement_details d WHERE d.need_id=n.id;
 FOREACH scope IN ARRAY CASE WHEN p_scope IS NULL THEN ARRAY['ON_SITE','REMOTE'] ELSE ARRAY[p_scope] END LOOP
  IF scope NOT IN('ON_SITE','REMOTE') THEN RAISE EXCEPTION 'DISPATCH_SCOPE_INVALID'; END IF;
  admitted:=private.taxonomy_need_scope_admitted_v2(n.id,scope) IS TRUE;
  witness:='[]'::jsonb;
  IF admitted THEN
   SELECT coalesce(jsonb_agg(jsonb_build_object('category_id',w.category_id,'depth',w.depth,'mode_supported',w.mode_supported) ORDER BY w.depth,w.category_id),'[]'::jsonb)
    INTO witness FROM private.taxonomy_service_path_witness_v2(n.category_id,scope) w;
  END IF;
  scopes:=scopes||jsonb_build_object(scope,jsonb_build_object('admitted',admitted,'path',witness));
 END LOOP;
 RETURN jsonb_build_object('need',jsonb_build_object('id',n.id,'category_id',n.category_id,'revision',n.revision,
  'requester_account_id',n.requester_account_id,'execution_location_mode',n.execution_location_mode),'handoff',handoff,'scopeWitness',scopes);
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_need_inputs_v3(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.taxonomy_scope_fit_facts_v3(p_task jsonb,p_inputs jsonb,p_scope text)
 RETURNS TABLE(worker_account_id uuid,tier text) LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
 SET plan_cache_mode TO 'force_generic_plan'
AS $fn$ BEGIN
 RETURN QUERY WITH ${ctes},
 need AS MATERIALIZED(
  SELECT n.*,p_task->'handoff' handoff FROM jsonb_to_record(p_task->'need') AS n(id uuid,category_id uuid,revision integer,requester_account_id uuid,execution_location_mode text)
  WHERE n.category_id IS NOT NULL AND n.revision IS NOT NULL AND n.requester_account_id IS NOT NULL
   AND p_scope IN('ON_SITE','REMOTE') AND n.execution_location_mode IN('REMOTE','STATIONARY','POINT_TO_POINT','MULTI_STOP','AREA_BASED')
   AND (p_scope<>'ON_SITE' OR n.execution_location_mode<>'REMOTE')
   AND (p_scope<>'REMOTE' OR private.taxonomy_handoff_valid_v1(p_task->'handoff') IS TRUE)
   AND p_task#>ARRAY['scopeWitness',p_scope,'admitted']='true'::jsonb
 ), path AS MATERIALIZED(
  SELECT w.* FROM need n CROSS JOIN LATERAL jsonb_to_recordset(coalesce(p_task#>ARRAY['scopeWitness',p_scope,'path'],'[]'::jsonb))
   AS w(category_id uuid,depth integer,mode_supported boolean)
 )
${predicate}
END $fn$;
REVOKE ALL ON FUNCTION private.taxonomy_scope_fit_facts_v3(jsonb,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.taxonomy_scope_fit_v2(p_need_id uuid,p_worker_account_id uuid,p_scope text)
 RETURNS text LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog'
AS $fn$
DECLARE task jsonb;inputs jsonb:='{}'::jsonb;kind smallint;source_rows jsonb;result text;
BEGIN
 IF p_need_id IS NULL OR p_worker_account_id IS NULL OR p_scope IS NULL OR p_scope NOT IN('ON_SITE','REMOTE') THEN RETURN 'NO_SAFE_MATCH'; END IF;
 task:=private.taxonomy_need_inputs_v3(p_need_id,p_scope);
 IF task IS NULL OR task#>ARRAY['scopeWitness',p_scope,'admitted'] IS DISTINCT FROM 'true'::jsonb
  OR task#>>'{need,requester_account_id}'=p_worker_account_id::text
  OR (p_scope='ON_SITE' AND task#>>'{need,execution_location_mode}'='REMOTE')
  OR (p_scope='REMOTE' AND private.taxonomy_handoff_valid_v1(task->'handoff') IS NOT TRUE) THEN RETURN 'NO_SAFE_MATCH'; END IF;
 FOREACH kind IN ARRAY ARRAY[1,3,5,6,7,8,9]::smallint[] LOOP
  SELECT coalesce(jsonb_agg(r),'[]'::jsonb) INTO source_rows FROM private.dispatch_match_current_rows_v1(kind,ARRAY[p_worker_account_id],p_need_id) r;
  inputs:=inputs||jsonb_build_object(kind::text,source_rows);
 END LOOP;
 SELECT f.tier INTO result FROM private.taxonomy_scope_fit_facts_v3(task,inputs,p_scope) f WHERE f.worker_account_id=p_worker_account_id;
 RETURN coalesce(result,'NO_SAFE_MATCH');
END $fn$;
`;
fs.writeFileSync(path.join(here,'asof-taxonomy.sql'),sql);
console.log('Generated shared typed-input taxonomy predicate and indexed current adapter; no installation.');
