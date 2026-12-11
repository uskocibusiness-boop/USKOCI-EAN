'use strict';
// Offline deterministic packaging only; no database, credentials or network.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const hash=(v,algorithm='sha256')=>crypto.createHash(algorithm).update(v).digest('hex');
const quote=v=>`'${String(v).replaceAll("'","''")}'`;
const read=name=>fs.readFileSync(path.join(__dirname,name),'utf8');
const output=(name,value)=>fs.writeFileSync(path.join(__dirname,name),value);
const signature=definition=>definition.startsWith('CREATE OR REPLACE FUNCTION private.worker_area_fit_v1(')
 ? 'private.worker_area_fit_v1(jsonb,text,text,text,numeric,numeric)'
 : 'private.worker_need_geo_area_v1(public.needs,public.app_profiles)';
const definitions=sql=>[...sql.matchAll(/CREATE OR REPLACE FUNCTION[\s\S]*?\$function\$[\s\S]*?\$function\$/g)].map(m=>m[0]);
const pin=(rows,label)=>`DO $m01_pin$ BEGIN
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(${quote(JSON.stringify(rows))}::jsonb) v
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5'
   OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
   OR p.proacl::text IS DISTINCT FROM v->>'acl'
   OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
   RAISE EXCEPTION 'LAB_M01_${label}_DRIFT';
 END IF;
END $m01_pin$;\n`;
const environment=`DO $m01_environment$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
    WHERE project_ref='fvyqqudqvizjrxaflhex' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
  RAISE EXCEPTION 'LAB_M01_WRONG_TARGET'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job
   WHERE active AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN
  RAISE EXCEPTION 'LAB_M01_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'LAB_M01_R10_ALREADY_BOUND'; END IF;
END $m01_environment$;\n`;
const readiness=`DO $m01_ready$ BEGIN
 -- An upgrade cannot turn an existing valid CITY into an unresolvable empty
 -- area. Prepare public references and backfill exact OSM IDs before cutover.
 IF EXISTS (SELECT 1 FROM public.app_profiles p
  CROSS JOIN LATERAL jsonb_array_elements(private.worker_saved_areas_v1(p.account_id)) a
  WHERE p.kind='WORKER' AND a->>'kind'='CITY'
   AND NOT EXISTS(SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=a->>'sourceRef'))
 OR EXISTS (SELECT 1 FROM private.worker_ai_sessions s
  CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.candidate->'workAreas','[]'::jsonb)) a
  WHERE a->>'kind'='CITY' AND NOT EXISTS(SELECT 1 FROM private.locality_boundaries_v1 b WHERE b.source_ref=a->>'sourceRef'))
 OR EXISTS (SELECT 1 FROM public.app_profiles p LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=p.id
  WHERE p.kind='WORKER' AND p.profile_status='ACTIVE' AND cardinality(p.skills)>0
   AND btrim(coalesce(p.city,''))<>''
   AND jsonb_array_length(private.worker_saved_areas_v1(p.account_id))=0
   AND (pref.approximate_lat IS NULL OR pref.approximate_lng IS NULL)) THEN
  RAISE EXCEPTION 'LAB_M01_EXISTING_AREA_REQUIRES_RESOLUTION'; END IF;
 IF EXISTS(SELECT 1 FROM public.needs n LEFT JOIN public.need_sensitive s ON s.need_id=n.id
   LEFT JOIN public.need_geography g ON g.need_id=n.id
   WHERE n.status IN ('PUBLISHED','SELECTION','ACTIVE') AND n.execution_location_mode<>'REMOTE'
   AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point
    WHERE point->>'slot'=CASE WHEN n.execution_location_mode='AREA_BASED' AND g.public_topology ? 'serviceArea'
      THEN 'serviceArea' ELSE 'start' END)) THEN
  RAISE EXCEPTION 'LAB_M01_PUBLISHED_LOCATION_REQUIRES_CONFIRMATION'; END IF;
END $m01_ready$;\n`;
function build(){
 const preimage=JSON.parse(read('lab-preimages.json')); assert.equal(preimage.project_ref,'fvyqqudqvizjrxaflhex');assert(preimage.read_only);
 const before=preimage.functions.map(r=>{assert.equal(hash(r.definition,'md5'),r.md5);return {...r,signature:signature(r.definition)};});
 const defs=definitions(read('definitions.sql'));assert.equal(defs.length,2);
 const after=defs.map(d=>{const previous=before.find(r=>r.signature===signature(d));assert(previous);return {...previous,definition:d,source_md5:hash(d.split('$function$')[1],'md5')};});
 const pins=rows=>rows.map(({definition,md5,...rest})=>rest);
 const reference=read('reference.sql');
 const referenceRows=definitions(reference).map(d=>({
  signature:d.startsWith('CREATE OR REPLACE FUNCTION public.rpc_read_locality_boundaries_service(')
   ? 'public.rpc_read_locality_boundaries_service(text[])' : 'public.rpc_store_locality_boundary_service(text,text,text,jsonb)',
  source_md5:hash(d.split('$function$')[1],'md5'),owner:'postgres',acl:'{postgres=X/postgres,service_role=X/postgres}',config:['search_path=pg_catalog']}));
 assert.equal(referenceRows.length,2);
 const referenceGuard=pin(referenceRows,'REFERENCE')+`DO $m01_reference_security$ BEGIN
  IF NOT EXISTS(SELECT 1 FROM pg_class c WHERE c.oid=to_regclass('private.locality_boundaries_v1')
    AND c.relkind='r' AND c.relrowsecurity AND pg_get_userbyid(c.relowner)='postgres')
   OR EXISTS(SELECT 1 FROM (VALUES('anon'),('authenticated'),('service_role')) r(name)
    WHERE has_table_privilege(r.name,'private.locality_boundaries_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
   OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
    WHERE c.oid=to_regclass('private.locality_boundaries_v1') AND a.grantee=0) THEN
   RAISE EXCEPTION 'LAB_M01_REFERENCE_ACCESS_DRIFT'; END IF;
 END $m01_reference_security$;\n`;
 const start=`-- Generated by matching-integral-20261211/build.cjs. LAB only; no external calls.\nBEGIN;\nSET LOCAL lock_timeout='10s';\n${environment}SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_LAB_M01_20261211',0));\n`;
 const lock=`LOCK TABLE public.app_profiles,private.worker_ai_sessions,private.worker_ai_saves,public.need_sensitive IN SHARE MODE;\n`;
 const install=read('definitions.sql')+'\n'+pin(pins(after),'POST');
 // The captured native regprocedure renders public composite arguments without
 // qualification. Use an explicit local DDL path while preserving its body.
 const restore="SET LOCAL search_path='public','pg_catalog';\n"+before.map(r=>r.definition+';').join('\n')+'\n'+pin(pins(before),'RESTORED');
 const diagnostic=`SELECT jsonb_build_object('target','fvyqqudqvizjrxaflhex','reference_rows',(SELECT count(*) FROM private.locality_boundaries_v1),
 'r10_source',private.closure_source_digest_v5(),'r10_erasure',private.closure_erasure_program_digest_v5(),
 'r10_schema',private.closure_schema_digest_v5_139(),'r10_qualification','NOT_ACTIVATED') AS m01_readback;\n`;
 const dropReference=`DROP FUNCTION public.rpc_read_locality_boundaries_service(text[]);
DROP FUNCTION public.rpc_store_locality_boundary_service(text,text,text,jsonb);
DROP TABLE private.locality_boundaries_v1;\n`;
 const referenceAbsent=`DO $m01_reference$ BEGIN IF to_regclass('private.locality_boundaries_v1') IS NOT NULL THEN RAISE EXCEPTION 'LAB_M01_REFERENCE_ALREADY_EXISTS'; END IF; END $m01_reference$;\n`;
 const generated={
  'preflight.sql':`BEGIN READ ONLY;\n${environment}${pin(pins(before),'PRE')}SELECT 'LAB_M01_PREIMAGE_PASS' AS result;\nCOMMIT;\n`,
  'prepare-reference.sql':start+pin(pins(before),'PRE')+referenceAbsent+reference+'\n'+referenceGuard+'COMMIT;\n',
  'forward.sql':start+lock+pin(pins(before),'PRE')+referenceAbsent+reference+'\n'+referenceGuard+readiness+install+diagnostic+'COMMIT;\n',
  'activate-after-backfill.sql':start+lock+pin(pins(before),'PRE')+referenceGuard+readiness+install+diagnostic+'COMMIT;\n',
  'rollback.sql':start+lock+pin(pins(after),'ROLLBACK_PRE')+referenceGuard+`DO $m01_empty$ BEGIN
 IF EXISTS(SELECT 1 FROM private.locality_boundaries_v1) OR EXISTS(SELECT 1 FROM auth.users) THEN
  RAISE EXCEPTION 'LAB_M01_DATA_AWARE_ROLLBACK_REQUIRED'; END IF;
END $m01_empty$;\n`+restore+dropReference+'COMMIT;\n',
  'readback.sql':`BEGIN READ ONLY;\n${environment}${pin(pins(after),'POST')}${referenceGuard}${readiness}${diagnostic}COMMIT;\n`,
 };
 const behavioral=read('behavioral-probe.sql')+'\n'+read('owned-flow-probe.sql');assert(!/\b(COMMIT|ROLLBACK)\s*;/i.test(behavioral));
 generated['native-rollback-probe.sql']=start+lock+pin(pins(before),'PRE')+referenceAbsent+reference+'\n'+referenceGuard+readiness+install+
  '\nSAVEPOINT m01_fixtures;\n'+behavioral+'\nROLLBACK TO SAVEPOINT m01_fixtures;\n'+restore+dropReference+
  "SELECT 'LAB_M01_NATIVE_FORWARD_BEHAVIOR_ACL_ROLLBACK_PASS' AS result;\nROLLBACK;\n";
 for(const [name,content] of Object.entries(generated))output(name,content);
 const manifest={target_project_ref:preimage.project_ref,scope:'SQL_M01_CITY_OSM_BOUNDARY',
  readiness:'UPGRADE_REQUIRES_ALL_EXISTING_CITY_BOUNDARIES_BEFORE_MATCHER_CUTOVER',r10_qualification:'NOT_ACTIVATED',
  source_functions:after.map(r=>({signature:r.signature,source_md5:r.source_md5,owner:r.owner,acl:r.acl})),
  inputs:Object.fromEntries(['lab-preimages.json','reference.sql','definitions.sql','behavioral-probe.sql','owned-flow-probe.sql',
   'backfill-needed.sql','backfill-reference.mjs','export-reference.sql','build.cjs'].map(name=>[name,hash(read(name))])),
  files:Object.fromEntries(Object.entries(generated).map(([name,content])=>[name,{bytes:Buffer.byteLength(content),sha256:hash(content)}])),
  provider_reference:['https://docs.locationiq.com/reference/lookup-1','https://docs.locationiq.com/reference/search'],
  proof_scope:'Native PostGIS, provider/reference role admission, exact boundary vs homonymous label, existing scope semantics and rollback. Synthetic geometry is not a real provider or device proof.'};
 output('manifest.json',JSON.stringify(manifest,null,2)+'\n');return manifest;
}
if(require.main===module)process.stdout.write(JSON.stringify(build(),null,2)+'\n');
module.exports={build};
