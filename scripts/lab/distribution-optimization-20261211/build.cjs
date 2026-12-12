'use strict';
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const historical=path.resolve(__dirname,'../distribution-integral-20261211');
const read=n=>fs.readFileSync(path.join(__dirname,n),'utf8');
const old=n=>fs.readFileSync(path.join(historical,n),'utf8');
const write=(n,v)=>fs.writeFileSync(path.join(__dirname,n),v);
const hash=v=>crypto.createHash('sha256').update(v).digest('hex');
const dependencies=JSON.parse(read('lab-dependencies.json'));
assert.equal(dependencies.project_ref,'fvyqqudqvizjrxaflhex');assert.equal(dependencies.read_only,true);
const find=name=>{const rows=dependencies.functions.filter(v=>v.name===name);assert.equal(rows.length,1,name);return rows[0].definition;};
const replace=(s,anchor,value)=>{assert.equal(s.split(anchor).length,2,`one exact anchor: ${anchor}`);return s.replace(anchor,value);};
let batch=old('batch-matcher.sql');
batch=replace(batch,'WITH need AS MATERIALIZED (SELECT n FROM public.needs n WHERE n.id=nid),',
`WITH need_row AS MATERIALIZED (SELECT n FROM public.needs n WHERE n.id=nid),
 need AS MATERIALIZED (
  SELECT nr.n,private.worker_need_time_context_v1(nr.n,statement_timestamp()) AS time_context,
   private.account_visibility_world((nr.n).requester_account_id) AS requester_world,
   point.exact_lat,point.exact_lng
  FROM need_row nr LEFT JOIN LATERAL (
   SELECT (point.value->>'latitudeE6')::numeric/1000000 AS exact_lat,
    (point.value->>'longitudeE6')::numeric/1000000 AS exact_lng
   FROM public.need_sensitive s
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(s.resolved_location#>'{value,points}','[]'::jsonb)) point(value)
   WHERE s.need_id=(nr.n).id AND (nr.n).execution_location_mode<>'REMOTE'
    AND point.value->>'slot'=CASE WHEN (nr.n).execution_location_mode='AREA_BASED'
     AND(s.resolved_location#>'{value,binding,geography}')?'serviceArea' THEN 'serviceArea' ELSE 'start' END
   LIMIT 1
  ) point ON true
 ),`);
batch=replace(batch,"private.accounts_same_world((n.n).requester_account_id,(p.p).account_id) same_world,",
 "n.requester_world=private.account_visibility_world((p.p).account_id) same_world,");
batch=replace(batch,'coalesce(pref.proactive_notifications,true) proactive',
`coalesce(pref.proactive_notifications,true) proactive,n.time_context,n.exact_lat,n.exact_lng,
   pref.approximate_lat AS pref_lat,pref.approximate_lng AS pref_lng,coalesce(saved.areas,'[]'::jsonb) saved_areas`);
batch=replace(batch,'LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=(p.p).id',
`LEFT JOIN public.worker_match_preferences pref ON pref.worker_profile_id=(p.p).id
  LEFT JOIN LATERAL (
   SELECT review.envelope#>'{profile,workAreas}' AS areas FROM private.worker_ai_saves saved
   JOIN private.worker_ai_reviews review ON review.id=saved.review_id AND review.account_id=saved.account_id
   WHERE saved.account_id=(p.p).account_id ORDER BY saved.created_at DESC,saved.review_id DESC LIMIT 1
  ) saved ON true`);
batch=replace(batch,'i.on_tier,i.remote_tier,i.early_hard,i.same_world,i.identity_ok,i.proactive,',
 'i.on_tier,i.remote_tier,i.early_hard,i.same_world,i.identity_ok,i.proactive,i.time_context,');
batch=replace(batch,'private.worker_need_geo_area_v1(i.n,i.p) g',
 'private.worker_need_geo_area_inputs_v1(i.n,i.p,i.saved_areas,i.pref_lat,i.pref_lng,i.exact_lat,i.exact_lng) g');
batch=replace(batch,'private.worker_need_time_tier_v1(nid,g.pid) time_tier',
 'private.worker_need_time_tier_inputs_v1(g.pid,g.profile_status,g.time_context) time_tier');
write('optimized-batch.sql',batch);
const compiled=read('definitions.sql')+'\n'+batch+'\n'+old('orchestration.sql');
write('compiled.sql',compiled);
const q=v=>"'"+v.replaceAll("'","''")+"'";
const pins=dependencies.functions.map(({signature,source_md5,owner,acl,security_definer,config})=>({
 signature:(signature.includes('.')?signature:'public.'+signature).replace(/\((needs),(app_profiles)\)/,'(public.needs,public.app_profiles)'),
 source_md5,owner,acl,security_definer,config}));
const pin=`DO $m02opt_dependencies$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements(${q(JSON.stringify(pins))}::jsonb) v
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
 OR p.proacl::text IS DISTINCT FROM v->>'acl' OR p.prosecdef IS DISTINCT FROM(v->>'security_definer')::boolean
 OR coalesce(to_jsonb(p.proconfig),'null'::jsonb) IS DISTINCT FROM v->'config') THEN RAISE EXCEPTION 'M02_OPT_DEPENDENCY_DRIFT'; END IF; END $m02opt_dependencies$;\n`;
const oldPreflight=old('preflight.sql').replace('BEGIN READ ONLY;\n','').replace(/SELECT 'M02_NATIVE_MEASUREMENT_ONLY' AS status;\nCOMMIT;\s*$/,'');
write('preflight.sql','BEGIN READ ONLY;\n'+oldPreflight+pin+"SELECT 'M02_OPT_MEASUREMENT_ONLY' AS status;\nCOMMIT;\n");
const original=JSON.parse(old('lab-preimages.json'));
const before=name=>original.functions.find(v=>v.name===name).definition;
const aliases=find('worker_need_geo_area_v1').replace('FUNCTION private.worker_need_geo_area_v1(', 'FUNCTION private.worker_need_geo_before_m02opt(')+';\n'+
 find('worker_need_time_tier_v1').replace('FUNCTION private.worker_need_time_tier_v1(', 'FUNCTION private.worker_need_time_before_m02opt(')+';\n'+
 before('taxonomy_scope_fit_v2').replace('FUNCTION private.taxonomy_scope_fit_v2(', 'FUNCTION private.taxonomy_scope_fit_before_m02(')+';\n'+
 before('worker_need_fit_v1').replace('FUNCTION private.worker_need_fit_v1(', 'FUNCTION private.worker_need_fit_before_m02(')
  .replaceAll('private.taxonomy_scope_fit_v2(', 'private.taxonomy_scope_fit_before_m02(')
  .replaceAll('private.worker_need_geo_area_v1(', 'private.worker_need_geo_before_m02opt(')
  .replaceAll('private.worker_need_time_tier_v1(', 'private.worker_need_time_before_m02opt(')+';\n';
write('parity-aliases.sql',aliases);
const originalFixture=old('measurement-fixture.sql');
const boundary=originalFixture.indexOf('CREATE TEMP TABLE m02_bench_result');assert(boundary>0);
const population=originalFixture.slice(0,boundary),parity=originalFixture.slice(boundary);
const prefix='BEGIN;\nSET LOCAL statement_timeout=\'110s\';\n'+oldPreflight+pin+
 "SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_LAB_M02_OPT_20261211',0));\n"+aliases+old('compiled.sql')+'\n';
// Historical orchestration is already present inside this rollback fixture.
// Replace only the shared owners; do not recreate its membership tables.
const measurement=prefix+population+read('component-measurement.sql')+'\n'+read('definitions.sql')+'\n'+batch+'\n'+parity+
 read('optimized-components.sql')+'\n'+read('whole-fit-explain.sql')+'\n'+
 `DO $m02opt_report$ DECLARE metric jsonb; BEGIN
  SELECT result||jsonb_build_object('componentTimings',(SELECT jsonb_agg(to_jsonb(c) ORDER BY ordinal) FROM m02_component_results c),
   'wholeFitPlan',(SELECT plan FROM m02_whole_fit_plan),'optimizationOnly',true,'deployed',false)
  INTO STRICT metric FROM m02_bench_result;
  RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='M02_OPT_MEASUREMENT_ROLLBACK:'||metric::text,
   DETAIL='Expected diagnostic rollback after assertions; no schema, fixture, provider or runtime configuration persists.';
 END $m02opt_report$;\n`;
write('native-component-measurement.sql',measurement);
write('native-component-measurement-12000.sql',measurement.replace(population,population.replaceAll('1001','12001'))
 .replace(parity,parity.replaceAll('1001','12001')));
const inputs=['lab-dependencies.json','definitions.sql','build.cjs','fixture.sql','component-measurement.sql','optimized-components.sql','whole-fit-explain.sql'];
const outputs=['optimized-batch.sql','compiled.sql','preflight.sql','parity-aliases.sql','native-component-measurement.sql','native-component-measurement-12000.sql'];
write('manifest.json',JSON.stringify({project_ref:dependencies.project_ref,status:'ROLLBACK_MEASUREMENT_ONLY_NOT_DEPLOYABLE',
 scope:'M02_CANONICAL_INPUT_PRECOMPUTATION_NO_PRODUCT_RULE_CHANGE',
 historical:Object.fromEntries(['batch-matcher.sql','orchestration.sql','measurement-fixture.sql','lab-preimages.json'].map(n=>[n,hash(old(n))])),
 inputs:Object.fromEntries(inputs.map(n=>[n,hash(read(n))])),outputs:Object.fromEntries(outputs.map(n=>[n,hash(read(n))])),
 test_sha256:hash(fs.readFileSync(path.resolve(__dirname,'../../distribution-optimization.test.cjs'),'utf8')),
 evidenceBoundary:'Source/local parity does not establish native latency, publication concurrency, privacy or release readiness.'},null,2)+'\n');
console.log('Generated M02 optimization measurement; no installable forward migration.');
