'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const read=n=>fs.readFileSync(path.join(__dirname,n),'utf8');
const write=(n,v)=>fs.writeFileSync(path.join(__dirname,n),v);
const hash=v=>crypto.createHash('sha256').update(v).digest('hex');
const preimage=JSON.parse(read('lab-preimages.json'));
assert.equal(preimage.project_ref,'fvyqqudqvizjrxaflhex');assert.equal(preimage.read_only,true);
const before=name=>preimage.functions.find(r=>r.name===name).definition;
const trigger=before('enqueue_on_need_change').replace(
 '      perform private.enqueue_dispatch(new.id, statement_timestamp());',
 '      perform private.capture_dispatch_publication_v1(new.id);\n      perform private.enqueue_dispatch(new.id, statement_timestamp());');
assert(trigger.includes('perform private.capture_dispatch_publication_v1(new.id);'));
const orchestration=read('core.sql')+'\n'+trigger+';\n';
const core=read('batch-matcher.sql')+'\n'+orchestration;
write('orchestration.sql',orchestration);
write('compiled.sql',core);
const environment=`DO $m02_target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
    AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue) OR EXISTS(SELECT 1 FROM cron.job WHERE active
  AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup')) THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
END $m02_target$;\n`;
const pins=preimage.functions.filter(v=>['dispatch_cheap_candidate_admitted','dispatch_candidates_v2','enqueue_on_need_change','taxonomy_scope_fit_v2','worker_need_fit_v1'].includes(v.name));
const q=v=>"'"+v.replaceAll("'","''")+"'";
const pin=`DO $m02_pin$ BEGIN IF EXISTS(SELECT 1 FROM jsonb_array_elements(${q(JSON.stringify(pins.map(({signature,source_md5,owner,acl,config})=>({signature,source_md5,owner,acl,config}))))}::jsonb) v
 LEFT JOIN pg_proc p ON p.oid=to_regprocedure(v->>'signature') WHERE p.oid IS NULL
 OR md5(p.prosrc) IS DISTINCT FROM v->>'source_md5' OR pg_get_userbyid(p.proowner) IS DISTINCT FROM v->>'owner'
 OR p.proacl::text IS DISTINCT FROM v->>'acl' OR to_jsonb(p.proconfig) IS DISTINCT FROM v->'config') THEN
 RAISE EXCEPTION 'M02_PREIMAGE_DRIFT'; END IF; END $m02_pin$;\n`;
write('preflight.sql','BEGIN READ ONLY;\n'+environment+pin+"SELECT 'M02_NATIVE_MEASUREMENT_ONLY' AS status;\nCOMMIT;\n");
// Deliberately no forward.sql: R13 forbids expensive publication matching.
// Measure the actual current-schema matcher before choosing an executable
// architecture. A fabricated qualification switch must never bypass that gate.
const oldScope=before('taxonomy_scope_fit_v2').replace('FUNCTION private.taxonomy_scope_fit_v2(', 'FUNCTION private.taxonomy_scope_fit_before_m02(');
const oldFit=before('worker_need_fit_v1').replace('FUNCTION private.worker_need_fit_v1(', 'FUNCTION private.worker_need_fit_before_m02(')
 .replaceAll('private.taxonomy_scope_fit_v2(', 'private.taxonomy_scope_fit_before_m02(');
const parityOwners=oldScope+';\n'+oldFit+';\n';
const taxonomyBody=read('batch-matcher.sql').split('AS $function$')[1].split('$function$;')[0]
 .replace(/^\s*BEGIN\s+RETURN QUERY\s*/,'').replace(/\s*END;\s*$/,'')
 .replace(/\bp_need_id\b/g,'$1').replace(/\bp_worker_account_ids\b/g,'$2').replace(/\bp_scope\b/g,'$3');
const explain='\nPREPARE m02_taxonomy_explain(uuid,uuid[],text) AS '+taxonomyBody+'\n'+read('explain-fixture.sql');
const measurement='BEGIN;\nSET LOCAL statement_timeout=\'110s\';\n'+environment+pin+
 'SELECT pg_advisory_xact_lock(hashtextextended(\'USKOCI_LAB_M02_20261211\',0));\n'+parityOwners+core+'\n'+read('measurement-fixture.sql')+
 explain+'\nROLLBACK;\n';
write('native-measurement.sql',measurement);
// The migration API suppresses ordinary SELECT output. This diagnostic variant
// deliberately throws AFTER every measurement/assertion, making the API return
// exact metric JSON while PostgreSQL rolls back schema and fixtures together.
// Only the exact M02_MEASUREMENT_ROLLBACK marker is an expected successful probe;
// any earlier/different SQL error is a real failed probe. There is no COMMIT.
write('native-measurement-report.sql',measurement.replace(/ROLLBACK;\s*$/,
 `DO $m02_report$ DECLARE metric jsonb; BEGIN
  SELECT result INTO STRICT metric FROM m02_bench_result;
  RAISE EXCEPTION USING ERRCODE='P0001',
   MESSAGE='M02_MEASUREMENT_ROLLBACK:'||metric::text,
   DETAIL='Expected diagnostic rollback after all probe assertions; no schema, fixture or runtime configuration change persists.';
 END $m02_report$;\n`));
// The large run preserves every native comparison (24,002 legacy/new JSON
// pairs), not merely a small sample. Only the fixture population changes.
const largeFixture=read('measurement-fixture.sql').replaceAll('1001','12001');
const large=measurement.replace(read('measurement-fixture.sql'),largeFixture);
write('native-measurement-12000.sql',large);
write('native-measurement-12000-report.sql',read('native-measurement-report.sql')
 .replace(read('measurement-fixture.sql'),largeFixture));
write('manifest.json',JSON.stringify({project_ref:preimage.project_ref,status:'ROLLBACK_MEASUREMENT_ONLY_NOT_DEPLOYABLE',
 scope:'SQL_M02_ORIGINAL_MEMBERSHIP_R13_LATENCY',inputs:Object.fromEntries(['lab-preimages.json','core.sql','batch-matcher.sql','build.cjs','measurement-fixture.sql','explain-fixture.sql'].map(n=>[n,hash(read(n))])),
 outputs:Object.fromEntries(['compiled.sql','orchestration.sql','preflight.sql','native-measurement.sql','native-measurement-report.sql','native-measurement-12000.sql','native-measurement-12000-report.sql'].map(n=>[n,hash(read(n))])),
 missing_before_deployment:['R13 real current-schema load qualification','Publication concurrent edit/revision tests','Integrated requester/worker export and account closure','New current R10 source/schema/erasure qualification']},null,2)+'\n');
console.log('SQL-M02 rollback-only measurement package generated; no forward migration.');
