'use strict';
// Generate complete, reviewable R10 definitions from exact read-only LAB
// preimages. The generated SQL performs no runtime textual function patching.
const fs=require('node:fs');
const path=require('node:path');
const root=__dirname;
const pre=JSON.parse(fs.readFileSync(path.join(root,'r10-preimages-20261212.json'),'utf8'));
if(pre.project_ref!=='fvyqqudqvizjrxaflhex'||pre.functions.length!==8)throw Error('M02_R10_PREIMAGE_SET_INVALID');
const bySig=new Map(pre.functions.map(x=>[x.signature,x]));
bySig.set('public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)',
 bySig.get('rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)'));
function source(sig){const x=bySig.get(sig);if(!x||!x.definition.includes('CREATE OR REPLACE FUNCTION'))throw Error('M02_R10_PREIMAGE_MISSING:'+sig);return x.definition;}
function once(value,from,to){const at=value.indexOf(from);if(at<0||value.indexOf(from,at+from.length)>=0)throw Error('M02_R10_TRANSFORM_NOT_UNIQUE:'+from.slice(0,80));return value.slice(0,at)+to+value.slice(at+from.length);}
const relations=['private.dispatch_publication_members_v1','private.dispatch_publications_v1','private.dispatch_match_facts_v1'];
const relationSql=relations.map(x=>"'"+x+"'").join(',');
let rel=source('private.closure_redaction_relations_v5()');
rel=once(rel,"'private.provider_capacity_declarations_v1']::text[];","'private.provider_capacity_declarations_v1',"+relationSql+"]::text[];");
let scope=source('private.closure_redaction_scope_v5(text)');
scope=once(scope,'begin\n if r=ANY(ARRAY[',`begin
 if r='private.dispatch_match_facts_v1' then return 't.owner_account_id=$1 or t.peer_account_id=$1';end if;
 if r='private.dispatch_publications_v1' then return 't.requester_account_id=$1';end if;
 if r='private.dispatch_publication_members_v1' then return 't.worker_account_id=$1';end if;
 if r=ANY(ARRAY[`);
let patch=source('private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)');
patch=once(patch," if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1'",` if r=ANY(ARRAY[${relationSql}]::text[]) then
  -- Only an original as-of fact or a row of this pending publication can
  -- still be needed. An unrelated pending task must not stall account closure.
  if exists(select 1 from private.dispatch_publications_v1 p
   where p.audience_completed_at is null and p.stopped_at is null
    and ((r in('private.dispatch_publications_v1','private.dispatch_publication_members_v1')
      and p.need_id=(t->>'need_id')::uuid)
     or (r='private.dispatch_match_facts_v1' and (t->>'revision')::bigint<p.fact_barrier
      and ((t->>'writer_xid')::xid8=p.publisher_xid
       or pg_visible_in_snapshot((t->>'writer_xid')::xid8,p.publication_snapshot)))))
  then raise exception 'ERASURE_PRODUCER_UNSETTLED';end if;
  if exists(select 1 from private.retention_holds h where h.active and h.account_id in(a,
     nullif(t->>'owner_account_id','')::uuid,nullif(t->>'peer_account_id','')::uuid))
  then return null;end if;
  if r='private.dispatch_publications_v1' and exists(
   select 1 from private.dispatch_publication_members_v1 m join private.retention_holds h
   on h.account_id=m.worker_account_id and h.active where m.need_id=(t->>'need_id')::uuid)
  then return null;end if;
  return jsonb_build_object('operation','DELETE','patch','{}'::jsonb);
 end if;
 if r=ANY(ARRAY['private.work_taxonomy_review_outbox_v1'`);
let rpc=source('public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)');
rpc=once(rpc," if found then\n  where_sql:=private.closure_redaction_scope_v5(s.relation_name);",` if found then
  if s.relation_name=ANY(ARRAY[${relationSql}]::text[]) then
   perform pg_advisory_xact_lock(hashtextextended('uskoci:dispatch-fact-gc:v1',0));
  end if;
  where_sql:=private.closure_redaction_scope_v5(s.relation_name);`);
const catalogRows=[
 {key:'dispatchMatchingFacts',fields:['revision','sourceKind','entityKey','recordedAt','deleted','payload'],dataClass:'NOTIFICATION_DELIVERY',ownershipFilter:'t.owner_account_id=REQUEST_ACCOUNT'},
 {key:'dispatchOwnPublications',fields:['needId','needRevision','publishedAt','audienceCompletedAt','distributionCompletedAt','stoppedAt','memberCount'],dataClass:'NOTIFICATION_DELIVERY',ownershipFilter:'t.requester_account_id=REQUEST_ACCOUNT'},
 {key:'dispatchOwnMemberships',fields:['needId','needRevision','recordedAt','checkedAt','outcome','reasonCodes'],dataClass:'NOTIFICATION_DELIVERY',ownershipFilter:'t.worker_account_id=REQUEST_ACCOUNT'}
];
let catalog=source('private.data_export_dataset_catalog()');
catalog=once(catalog,"'::jsonb $function$\n","'::jsonb || '"+JSON.stringify(catalogRows).replaceAll("'","''")+"'::jsonb $function$\n");
let snapshot=source('private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)');
snapshot=once(snapshot,"),\n projected as (select r.key,",`
 union all select 'dispatchMatchingFacts',jsonb_build_object('revision',t.revision,'sourceKind',t.source_kind,
  'entityKey',t.entity_key,'recordedAt',t.recorded_at,'deleted',t.deleted,'payload',t.payload)
  from private.dispatch_match_facts_v1 t where t.owner_account_id=p_account_id
 union all select 'dispatchOwnPublications',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'publishedAt',t.published_at,'audienceCompletedAt',t.audience_completed_at,
  'distributionCompletedAt',t.distribution_completed_at,'stoppedAt',t.stopped_at,'memberCount',t.member_count)
  from private.dispatch_publications_v1 t where t.requester_account_id=p_account_id
 union all select 'dispatchOwnMemberships',jsonb_build_object('needId',t.need_id,'needRevision',t.captured_revision,
  'recordedAt',t.recorded_at,'checkedAt',t.delivery_checked_at,
  'outcome',t.delivery_outcome,'reasonCodes',t.delivery_reason_codes)
  from private.dispatch_publication_members_v1 t where t.worker_account_id=p_account_id),
 projected as (select r.key,`);
snapshot=once(snapshot,'OWN_ACCOUNT_V5_19','OWN_ACCOUNT_V5_20');
let binding=source('private.data_export_policy_binding()');
binding=once(binding,'OWN_ACCOUNT_V5_19','OWN_ACCOUNT_V5_20');
const joinSql=defs=>defs.map(d=>d.trimEnd()+';').join('\n\n')+'\n';
const forward=joinSql([rel,scope,patch,rpc,catalog,snapshot,binding]);
const rollback=joinSql([...pre.functions.filter(x=>[
 'private.closure_redaction_relations_v5()','private.closure_redaction_scope_v5(text)',
 'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
 'rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)',
 'private.data_export_dataset_catalog()','private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
 'private.data_export_policy_binding()'].includes(x.signature)).map(x=>x.definition)]);
fs.writeFileSync(path.join(root,'r10-forward.sql'),forward);
fs.writeFileSync(path.join(root,'r10-rollback.sql'),rollback);
fs.writeFileSync(path.join(root,'r10-closure-forward.sql'),joinSql([rel,scope,patch,rpc]));
fs.writeFileSync(path.join(root,'r10-redaction-forward.sql'),joinSql([rel,scope,patch]));
const pins=pre.functions.map(x=>({signature:x.signature.startsWith('rpc_redact_')?'public.'+x.signature:x.signature,md5:x.body_md5}));
const preflight=`BEGIN READ ONLY;
DO $m02_r10_preflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_ALREADY_INSTALLED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${JSON.stringify(pins)}'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_R10_PREIMAGE_DRIFT'; END IF;
END $m02_r10_preflight$;
SELECT 'M02_R10_PREFLIGHT_PASS' status;
COMMIT;
`;
fs.writeFileSync(path.join(root,'r10-preflight.sql'),preflight);
const retention=fs.readFileSync(path.join(root,'asof-retention.sql'),'utf8');
const gc=retention.slice(0,retention.indexOf('CREATE FUNCTION private.dispatch_personal_export_v1'));
if(!gc.includes('REVOKE ALL ON FUNCTION private.dispatch_match_fact_gc_v1(integer)'))throw Error('M02_GC_SOURCE_DRIFT');
fs.writeFileSync(path.join(root,'asof-gc.sql'),gc.trimEnd()+'\n');
const asofFiles=['asof-sources.sql','asof-source-triggers.sql','asof-taxonomy.sql',
 'asof-context.sql','asof-publication.sql','asof-fit.sql','asof-orchestration.sql'];
const sourceSql=asofFiles.map(name=>fs.readFileSync(path.join(root,name),'utf8')).join('\n\n');
const replay=`BEGIN;
DO $m02_lab$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
 THEN RAISE EXCEPTION 'M02_WRONG_LAB_OR_ALREADY_INSTALLED';END IF;
END $m02_lab$;
${sourceSql}
${gc.trimEnd()}
${forward}
DO $m02_assert$ BEGIN
 IF to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR NOT (private.closure_redaction_relations_v5() @> ARRAY[
   'private.dispatch_match_facts_v1','private.dispatch_publications_v1',
   'private.dispatch_publication_members_v1'])
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x
   WHERE x->>'key'='dispatchMatchingFacts')
  OR private.closure_source_digest_v5() IS NULL
  OR private.data_export_projection_sha_v5() IS NULL
 THEN RAISE EXCEPTION 'M02_NATIVE_REPLAY_ASSERTION_FAILED';END IF;
END $m02_assert$;
SELECT 'M02_NATIVE_R10_ROLLBACK_PROBE_PASS' status;
${rollback}
DO $m02_rollback_assert$ BEGIN
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${JSON.stringify(pins)}'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_R10_ROLLBACK_BODY_MISMATCH';END IF;
END $m02_rollback_assert$;
SELECT 'M02_NATIVE_R10_DEFINITIONS_RESTORED' status;
ROLLBACK;
`;
fs.writeFileSync(path.join(root,'native-r10-replay.sql'),replay);
console.log('R10_M02_COMPOSITION_GENERATED',catalogRows.length,forward.length,rollback.length);
