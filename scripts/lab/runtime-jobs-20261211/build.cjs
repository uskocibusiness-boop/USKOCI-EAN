'use strict';
// Offline generator: no connection, key values, HTTP call, deployment, or SQL execution.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const assert=require('node:assert/strict');
const capture=JSON.parse(fs.readFileSync(path.join(__dirname,'captured-reference.json'),'utf8'));
const external=JSON.parse(fs.readFileSync(path.join(__dirname,'external-inventory.json'),'utf8'));
const hash=x=>crypto.createHash('sha256').update(x).digest('hex');
const quote=x=>`'${String(x).replaceAll("'","''")}'`;
const json=x=>`${quote(JSON.stringify(x))}::jsonb`;
const sortRows=rows=>[...rows].sort((a,b)=>a.jobname<b.jobname?-1:a.jobname>b.jobname?1:0);
const strip=r=>Object.fromEntries(Object.entries(r).filter(([k])=>k!=='safe_command'));
const original=sortRows(capture.lab.jobs.map(strip));
const addedNames=['uskoci_dispatch_drain','uskoci_cron_log_cleanup'];
const added=capture.dev.jobs.filter(r=>addedNames.includes(r.jobname)).map(r=>({...strip(r),jobid:null}));
assert.equal(added.length,2);
assert.equal(original.length,3);
assert(original.every(r=>r.active===false));
assert.equal(capture.seal.worker_key_present,0);
assert.equal(capture.seal.worker_base_exact,true);
const database=sortRows([...original.map(r=>({...r,active:r.jobname==='uskoci_marketplace_tick'})),...added]);
const workers=sortRows(database.map(r=>({...r,active:r.jobname==='uskoci_edge_workers'?true:r.active})));
const scheduleCommands=Object.fromEntries(capture.dev.jobs.filter(r=>addedNames.includes(r.jobname)).map(r=>[r.jobname,r.safe_command]));
assert.equal(scheduleCommands.uskoci_dispatch_drain,'call private.dispatch_drain_v1()');
assert.equal(scheduleCommands.uskoci_cron_log_cleanup,"delete from cron.job_run_details where end_time < now() - interval '7 days'");
const phaseStates={original,database,workers};
const ids=capture.lab.jobs.map(r=>r.jobid);
const jobsQuery=`(SELECT coalesce(jsonb_agg(jsonb_build_object(
 'jobid',CASE WHEN jobname=ANY(ARRAY[${original.map(r=>quote(r.jobname)).join(',')}]) THEN jobid ELSE NULL END,
 'jobname',jobname,'schedule',schedule,'active',active,'username',username,'database',database,
 'nodename',nodename,'nodeport',nodeport,'command_md5',md5(command)) ORDER BY jobname COLLATE "C"),'[]'::jsonb) FROM cron.job)`;
const routineQuery=`(SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,'kind',p.prokind,
 'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),'owner',pg_get_userbyid(p.proowner),
 'acl',p.proacl::text,'security_definer',p.prosecdef,'volatility',p.provolatile,'settings',p.proconfig)
 ORDER BY p.oid::regprocedure::text COLLATE "C") FROM pg_proc p WHERE p.oid=ANY(ARRAY[
 ${capture.seal.routines.map(r=>`${quote(r.signature)}::regprocedure`).join(',')} ]::oid[]))`;
const triggerQuery=`(SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)))
 FROM pg_trigger WHERE tgrelid='public.notification_deliveries'::regclass AND tgname='trg_wake_push_on_delivery')`;
const guardsQuery=`jsonb_build_object('active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),'retention_rules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),'export_artifacts',(SELECT count(*) FROM private.data_export_artifacts),
 'pending_export_requests',(SELECT count(*) FROM public.data_export_requests WHERE status IN ('REQUESTED','PROCESSING')),
 'closure_executing',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='EXECUTING'))`;
const digestsQuery=`jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())`;
const networkFunctions=`(SELECT jsonb_agg(n.nspname||'.'||p.proname||'('||pg_get_function_identity_arguments(p.oid)||')' ORDER BY n.nspname,p.proname)
 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('private','public')
 AND p.prosrc ~ 'net\\.(http_post|http_get|http_delete|http_put)')`;
const common=`
 IF current_user<>'postgres' OR current_database()<>'postgres'
   OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
   OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
       AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WRONG_TARGET'; END IF;
 IF (SELECT jsonb_agg(jsonb_build_object('name',extname,'version',extversion) ORDER BY extname)
   FROM pg_extension WHERE extname IN ('pg_cron','pg_net')) IS DISTINCT FROM ${json(capture.lab.extensions)}
   OR current_setting('cron.timezone',true) IS DISTINCT FROM ${quote(capture.lab.cron_timezone)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_SCHEDULER_DRIFT'; END IF;
 IF ${routineQuery} IS DISTINCT FROM ${json(capture.seal.routines)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_ROUTINE_DRIFT'; END IF;
 IF ${networkFunctions} IS DISTINCT FROM ${json(external.network.network_routines)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_NETWORK_SURFACE_DRIFT'; END IF;
 IF (SELECT value FROM private.marketplace_config WHERE key='match_v1_dispatch') IS DISTINCT FROM ${json(capture.seal.matching_config)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_MATCHING_CONFIG_DRIFT'; END IF;
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_base_url')<>1
   OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_base_url'
       AND decrypted_secret='https://fvyqqudqvizjrxaflhex.supabase.co')<>1 THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WRONG_WORKER_BASE'; END IF;
`;
const closed=`
 IF ${guardsQuery} IS DISTINCT FROM ${json(capture.seal.guard_snapshot)}
   OR private.data_export_policy_binding() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_EXPORT_OR_CLOSURE_SCOPE_CHANGED'; END IF;
`;
const keyAbsent=`
 IF EXISTS(SELECT 1 FROM vault.secrets WHERE name='uskoci_edge_worker_key') THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_WORKER_KEY_MUST_BE_ABSENT'; END IF;
`;
const keyPresent=`
 -- Inspect only the shape in the server. Never return, log, or interpolate the key.
 -- This is not authentication: the actual service-auth probe below proves admission.
 IF (SELECT count(*) FROM vault.secrets WHERE name='uskoci_edge_worker_key')<>1
   OR (SELECT count(*) FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key'
     AND length(decrypted_secret) BETWEEN 16 AND 4096
     AND (decrypted_secret ~ '^sb_secret_[A-Za-z0-9_-]+$'
       OR decrypted_secret ~ '^[A-Za-z0-9_-]+[.][A-Za-z0-9_-]+[.][A-Za-z0-9_-]+$'))<>1 THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_SERVER_WORKER_KEY_REQUIRED'; END IF;
`;
const observed=`
 IF NOT EXISTS(SELECT 1 FROM private.push_runtime_readiness
   WHERE singleton AND sender_version='PRE_V3_PUSH_READINESS_V1'
     AND observation IN ('PROBE_ENABLED','TICK_OK')
     AND observed_at<=statement_timestamp() AND observed_at>statement_timestamp()-interval '300 seconds'
     AND (observation='PROBE_ENABLED' OR last_success_at=observed_at)) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_ACTUAL_ENABLED_PUSH_OBSERVATION_REQUIRED'; END IF;
`;
function state(phase){
 const trigger=capture.lab.push_trigger.map(t=>({...t,enabled:phase==='database'?'D':'O'}));
 return `IF ${jobsQuery} IS DISTINCT FROM ${json(phaseStates[phase])}
   OR ${triggerQuery} IS DISTINCT FROM ${json(trigger)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_${phase.toUpperCase()}_STATE_MISMATCH'; END IF;\n`;
}
const settings=`SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;`;
const header=`-- Generated offline: scripts/lab/runtime-jobs-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex. No DEV mutation. No inline credential.
-- Restores established DB jobs; separately enables an actually configured push transport.
-- No budget/reset, retired taxonomy worker, legal policy or R10-ready fabrication.
-- Trigger enabled-state changes erasure+source digests; schema digest must stay unchanged.
`;
const readModel=phase=>`SELECT jsonb_build_object('phase',${quote(phase)},'observed_at',statement_timestamp(),
 'jobs',${jobsQuery},'push_wake',${triggerQuery},'matching_config',
 (SELECT value FROM private.marketplace_config WHERE key='match_v1_dispatch'),
 'worker_key_present',(SELECT count(*)=1 FROM vault.secrets WHERE name='uskoci_edge_worker_key'),
 'push_observation',(SELECT jsonb_build_object('sender_version',sender_version,'observation',observation,
 'observed_at',observed_at,'last_success_at',last_success_at) FROM private.push_runtime_readiness WHERE singleton),
 'net_queue_count',(SELECT count(*) FROM net.http_request_queue),
 'export_binding_ready',private.data_export_policy_binding() IS NOT NULL,
 'closure_binding_ready',private.closure_erasure_binding_v5() IS NOT NULL,
 'closed_gates',${guardsQuery},'digests',${digestsQuery}) AS runtime_jobs;`;
const databaseForward=`ALTER TABLE public.notification_deliveries DISABLE TRIGGER trg_wake_push_on_delivery;
 PERFORM cron.alter_job(job_id=>${ids[0]},active=>true);
 ${added.map(r=>`PERFORM cron.schedule(${quote(r.jobname)},${quote(r.schedule)},${quote(scheduleCommands[r.jobname])});`).join('\n ')}
`;
const databaseRollback=`PERFORM cron.alter_job(job_id=>${ids[0]},active=>false);
 IF cron.unschedule('uskoci_dispatch_drain') IS DISTINCT FROM true
   OR cron.unschedule('uskoci_cron_log_cleanup') IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_UNSCHEDULE_FAILED'; END IF;
 ALTER TABLE public.notification_deliveries ENABLE TRIGGER trg_wake_push_on_delivery;
`;
const workersForward=`ALTER TABLE public.notification_deliveries ENABLE TRIGGER trg_wake_push_on_delivery;
 PERFORM cron.alter_job(job_id=>${ids[1]},active=>true);\n`;
const workersRollback=`PERFORM cron.alter_job(job_id=>${ids[1]},active=>false);
 ALTER TABLE public.notification_deliveries DISABLE TRIGGER trg_wake_push_on_delivery;\n`;
function mutation(name,before,after,body,extra){
 return `${header}BEGIN;\n${settings}
LOCK TABLE public.notification_deliveries IN SHARE ROW EXCLUSIVE MODE;
DO $jobs$ DECLARE before_digests jsonb; before_gates jsonb;
BEGIN
 IF NOT pg_try_advisory_xact_lock(hashtextextended('uskoci:lab-runtime-jobs:20261211',0)) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_DEPLOYMENT_BUSY'; END IF;
${common}${closed}${state(before)}${extra}
 before_digests:=${digestsQuery}; before_gates:=${guardsQuery};
 ${body}
 ${state(after)}
 IF (${digestsQuery}->>'schema') IS DISTINCT FROM before_digests->>'schema'
   OR (${digestsQuery}->>'erasure') IS NOT DISTINCT FROM before_digests->>'erasure'
   OR (${digestsQuery}->>'source') IS NOT DISTINCT FROM before_digests->>'source'
   OR ${guardsQuery} IS DISTINCT FROM before_gates THEN
   RAISE EXCEPTION 'LAB_RUNTIME_JOBS_DIGEST_OR_GATE_TRANSITION_INVALID'; END IF;
END $jobs$;
${readModel(after)}
COMMIT;\n`;
}
function preflight(phase,extra=''){
 return `${header}BEGIN READ ONLY;\n${settings}\nDO $jobs_preflight$ BEGIN\n${common}${closed}${state(phase)}${extra}\nEND $jobs_preflight$;\n${readModel(phase)}\nCOMMIT;\n`;
}
const out={
 'database-preflight.sql':preflight('original',keyAbsent),
 'database-forward.sql':mutation('database','original','database',databaseForward,keyAbsent),
 'database-rollback.sql':mutation('database-rollback','database','original',databaseRollback,keyAbsent),
 'database-readback.sql':preflight('database'),
 'workers-preflight.sql':preflight('database',keyPresent+observed),
 'workers-forward.sql':mutation('workers','database','workers',workersForward,keyPresent+observed),
 'workers-rollback.sql':mutation('workers-rollback','workers','database',workersRollback,''),
 'workers-readback.sql':preflight('workers',keyPresent),
 'push-probe.sql':`${header}-- EXPLICIT OUTBOUND STEP: root only, after real LAB worker/key/env configuration.
-- The existing 'probe' action records enabled state, claims no deliveries, calls no Expo endpoint.
BEGIN;\n${settings}\nDO $probe_guard$ BEGIN\n${common}${closed}${state('database')}${keyPresent}\nEND $probe_guard$;
SELECT net.http_post(url:='https://fvyqqudqvizjrxaflhex.supabase.co/functions/v1/uskoci-push-transport',
 headers:=jsonb_build_object('Content-Type','application/json','apikey',
   (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='uskoci_edge_worker_key')),
 body:='{"action":"probe"}'::jsonb,timeout_milliseconds:=60000) AS probe_request_id;
COMMIT;\n`,
 'export-closure-readiness.sql':`${header}-- Read only. No legal/retention/erasure activation or readiness record is written.
BEGIN READ ONLY;\n${settings}\n${readModel('export-closure-dependencies')}\nCOMMIT;\n`
};
out['database-native-rehearsal.sql']=out['database-forward.sql'].replace(/COMMIT;\n$/,'ROLLBACK;\n');
for(const [name,text] of Object.entries(out))fs.writeFileSync(path.join(__dirname,name),text);
const manifest={project_ref:capture.project_ref,source_project_ref:capture.source_project_ref,
 captured_at:capture.lab.observed_at,local_only:true,
 database:{enable_existing:'uskoci_marketplace_tick',add:addedNames,push_trigger:'D',network:false},
 workers:{enable_existing:'uskoci_edge_workers',push_trigger:'O',requires:['actual LAB base and server key','fresh actual enabled push observation'],
  export_and_closure:'existing SQL bindings remain closed; no invented policy or erasure certificate'},
 excluded:['uskoci_taxonomy_postsave_tick_prod','uskoci_ai_budget_reconcile_dev','cf-inject-qz3qzv'],
 inputs:Object.fromEntries(['captured-reference.json','external-inventory.json','build.cjs'].map(n=>[n,hash(fs.readFileSync(path.join(__dirname,n)))])),
 artifacts:Object.fromEntries(Object.keys(out).map(n=>[n,hash(fs.readFileSync(path.join(__dirname,n)))]))};
fs.writeFileSync(path.join(__dirname,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
console.log(JSON.stringify({artifacts:manifest.artifacts},null,2));
