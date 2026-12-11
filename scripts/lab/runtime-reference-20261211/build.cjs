'use strict';
// Offline generator. No Supabase connection, credentials, or remote writes.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const hash = value => crypto.createHash('sha256').update(value).digest('hex');
const quote = value => `'${String(value).replaceAll("'", "''")}'`;
const json = value => `${quote(JSON.stringify(value))}::jsonb`;
const read = name => JSON.parse(fs.readFileSync(path.join(__dirname, name), 'utf8'));
const capture = read('captured-reference.json');
const seal = read('target-seal.json');
const routinePins=[...seal.routines].sort((a,b)=>a.signature<b.signature?-1:a.signature>b.signature?1:0);
// Existing source defaults are already authoritative. Historical DEV profile
// visibility/payment/price settings are audited but are not copied to LAB.
const marketplaceKeys = [];
const facts = capture.dev.need_facts;
const additions = capture.dev_consumers.marketplace_rows.filter(r => marketplaceKeys.includes(r.key));
const beforeConfig = capture.lab_consumers.marketplace_rows;
const afterConfig = [...beforeConfig, ...additions].sort((a,b) => a.key.localeCompare(b.key, 'en'));
assert.equal(facts.length, 24);
assert.equal(additions.length, 0);
assert.equal(capture.lab.need_facts.length, 0);
assert.equal(capture.lab.taxonomy_control[0].catalog_version, 2);

const schemaQuery = `(SELECT jsonb_agg(jsonb_build_object(
 'table',c.oid::regclass::text,'owner',pg_get_userbyid(c.relowner),'acl',c.relacl::text,
 'rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,
 'columns',(SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),
   'notnull',a.attnotnull,'identity',a.attidentity,'generated',a.attgenerated,'default',pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum)
   FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
   WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),
 'constraints',(SELECT jsonb_agg(jsonb_build_object('name',conname,'definition',pg_get_constraintdef(oid,true)) ORDER BY conname)
   FROM pg_constraint WHERE conrelid=c.oid AND contype<>'n'),
 'triggers',(SELECT jsonb_agg(jsonb_build_object('name',tgname,'enabled',tgenabled,'definition',pg_get_triggerdef(oid,true)) ORDER BY tgname)
   FROM pg_trigger WHERE tgrelid=c.oid AND NOT tgisinternal),
 'policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.policyname) FROM pg_policies p
   WHERE p.schemaname=n.nspname AND p.tablename=c.relname)) ORDER BY c.relname)
 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 WHERE c.oid IN ('private.need_fact_registry'::regclass,'private.marketplace_config'::regclass))`;
const routineQuery = `(SELECT jsonb_agg(jsonb_build_object('signature',p.oid::regprocedure::text,
 'definition_md5',md5(pg_get_functiondef(p.oid)),'source_md5',md5(p.prosrc),'owner',pg_get_userbyid(p.proowner),
 'acl',p.proacl::text,'security_definer',p.prosecdef,'volatility',p.provolatile,'settings',p.proconfig)
 ORDER BY p.oid::regprocedure::text COLLATE "C") FROM pg_proc p
 WHERE p.oid=ANY(ARRAY[${seal.routines.map(r=>`${quote(r.signature)}::regprocedure`).join(',')}]::oid[]))`;
const rows = (table, order) => `(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY ${order}),'[]'::jsonb) FROM private.${table} r)`;
const state = `jsonb_build_object('facts',${rows('need_fact_registry','fact_key')},'config',${rows('marketplace_config','key')})`;
const gates = `jsonb_build_object('legal',(SELECT count(*) FROM private.legal_document_versions),
 'activeLegal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
 'retentionSets',(SELECT count(*) FROM private.retention_policy_sets),
 'retentionRules',(SELECT count(*) FROM private.retention_policy_rules),
 'erasureBindings',(SELECT count(*) FROM private.closure_erasure_source_v5))`;
const digests = `jsonb_build_object('source',private.closure_source_digest_v5(),
 'erasure',private.closure_erasure_program_digest_v5(),'schema',private.closure_schema_digest_v5_139())`;
const invariant = `
 IF current_user<>'postgres' OR current_database()<>'postgres'
   OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
   OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='fvyqqudqvizjrxaflhex'
      AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_WRONG_TARGET'; END IF;
 IF ${schemaQuery} IS DISTINCT FROM ${json(seal.schemas)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_TABLE_DRIFT'; END IF;
 IF ${routineQuery} IS DISTINCT FROM ${json(routinePins)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_ROUTINE_DRIFT'; END IF;
 IF ${rows('location_market_configs','country_code')} IS DISTINCT FROM ${json(capture.lab.markets)}
   OR ${rows('connection_policy_versions','policy_key,version')} IS DISTINCT FROM ${json(capture.lab.connection_policy)}
   OR ${rows('work_taxonomy_control','singleton')} IS DISTINCT FROM ${json(capture.lab.taxonomy_control)} THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_EXISTING_REFERENCE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM unnest(ARRAY['private.need_fact_registry','private.marketplace_config']) t(name)
   CROSS JOIN unnest(ARRAY['anon','authenticated']) r(name)
   WHERE has_table_privilege(r.name,t.name,'SELECT,INSERT,UPDATE,DELETE')) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_CLIENT_PRIVILEGE_DRIFT'; END IF;
`;
const quiet = `
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
   OR EXISTS(SELECT 1 FROM cron.job WHERE active) OR EXISTS(SELECT 1 FROM net.http_request_queue)
   OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_REQUIRES_EMPTY_QUIET_LAB'; END IF;
`;
function assertState(installed) {
 return `IF ${state} IS DISTINCT FROM ${json({facts:installed?facts:[],config:installed?afterConfig:beforeConfig})} THEN
 RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_${installed?'POSTIMAGE':'PREIMAGE'}_MISMATCH'; END IF;`;
}
const validate = `
 PERFORM private.validate_need_v2_fact('need.title','"LAB reference validation"');
 PERFORM private.validate_need_v2_fact('need.description','"Non-user reference validation"');
 PERFORM private.validate_need_v2_fact('need.category','"Tehničko crtanje"');
 PERFORM private.validate_need_v2_fact('need.price_mode','"MY_PRICE"');
 PERFORM private.validate_need_v2_fact('need.price_rsd','1000');
 PERFORM private.validate_need_v2_fact('need.price_basis','"TOTAL"');
 PERFORM private.validate_need_v2_fact('need.people_needed','1');
 PERFORM private.validate_need_v2_fact('need.schedule_kind','"REMOTE_ANYTIME"');
 PERFORM private.validate_need_v2_fact('need.task_country_code','"RS"');
 PERFORM private.validate_need_v2_fact('need.task_geography','{"mode":"REMOTE"}');
 PERFORM private.validate_need_v2_fact('need.handoff','{"required":false}');
 IF private.platform_payments_enabled() IS DISTINCT FROM false
   OR private.profile_trust_visibility_v1() IS DISTINCT FROM 'OWN_ONLY'
   OR private.received_reviews_detail_v1() IS DISTINCT FROM 'COMMENTED_ONLY' THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_CONSUMER_MISMATCH'; END IF;
 BEGIN
   PERFORM private.validate_need_v2_fact('need.price_mode','"FASTEST"');
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_RETIRED_MODE_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '22023' THEN
   IF SQLERRM<>'V2_PRICE_MODE_RETIRED' THEN RAISE; END IF;
 END;
 BEGIN
   PERFORM private.validate_need_v2_fact('need.application_deadline','"2026-12-12T12:00:00Z"');
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_RETIRED_KEY_ACCEPTED';
 EXCEPTION WHEN SQLSTATE '22023' THEN
   IF SQLERRM<>'V2_FACT_KEY_INVALID' THEN RAISE; END IF;
 END;
`;
const header = `-- Generated offline by runtime-reference-20261211/build.cjs.
-- LAB ONLY fvyqqudqvizjrxaflhex. Source DEV was read-only.
-- Only 24 typed Need fact definitions. Existing marketplace config stays exact.
-- No SQL routine/schema change, catalog overwrite, budget, legal, retention, erasure or worker activation.
-- Compatible before or after CORE; apply before user tests and before enabling runtime jobs.
`;
const settings = `SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;`;
function transaction(rollback) {
 const mutations = rollback
  ? `DELETE FROM private.need_fact_registry WHERE fact_key=ANY(ARRAY[${facts.map(r=>quote(r.fact_key)).join(',')}]);`
  : `INSERT INTO private.need_fact_registry SELECT * FROM jsonb_populate_recordset(NULL::private.need_fact_registry,${json(facts)});`;
 return `${header}BEGIN;\n${settings}
LOCK TABLE private.need_fact_registry,private.marketplace_config IN SHARE ROW EXCLUSIVE MODE;
DO $reference$ DECLARE original_digests jsonb; original_gates jsonb;
BEGIN\n${invariant}${quiet}${assertState(rollback)}
 original_digests:=${digests}; original_gates:=${gates};
 ${mutations}
 ${assertState(!rollback)}${rollback?'':validate}
 IF ${digests} IS DISTINCT FROM original_digests OR ${gates} IS DISTINCT FROM original_gates THEN
   RAISE EXCEPTION 'LAB_RUNTIME_REFERENCE_UNRELATED_GATE_DRIFT'; END IF;
END $reference$;
COMMIT;\n`;
}
const output = {
 'preflight.sql': `${header}BEGIN READ ONLY;\n${settings}\nDO $preflight$ BEGIN\n${invariant}${quiet}${assertState(false)}\nEND $preflight$;\nSELECT 'LAB_RUNTIME_REFERENCE_PREFLIGHT_OK' AS status;\nCOMMIT;\n`,
 'forward.sql': transaction(false),
 'rollback.sql': transaction(true),
 'readback.sql': `${header}BEGIN READ ONLY;\n${settings}\nDO $readback$ BEGIN\n${invariant}${assertState(true)}${validate}\nEND $readback$;\nSELECT jsonb_build_object('status','LAB_RUNTIME_REFERENCE_INSTALLED','fact_count',(SELECT count(*) FROM private.need_fact_registry), 'required_facts',(SELECT jsonb_agg(fact_key ORDER BY fact_key) FROM private.need_fact_registry WHERE required_for_draft),'marketplace_keys',(SELECT jsonb_agg(key ORDER BY key) FROM private.marketplace_config),'closed_gates',${gates},'digests',${digests}) AS result;\nCOMMIT;\n`
};
for(const [name,content] of Object.entries(output)) fs.writeFileSync(path.join(__dirname,name),content);
const manifest = {
 project:capture.target.project_ref, source_project:capture.source.project_ref,
 observed_at:seal.observed_at, source_access:'READ_ONLY', local_only:true,
 copied:{need_fact_registry:24, marketplace_config:marketplaceKeys},
 already_present:{location_market_configs:capture.lab.markets, connection_policy_versions:'same logical free policy',work_taxonomy_control:'preserve target V2 catalog_version=2'},
 excluded:['personal/user rows','budgets/resets','secrets','legal documents/policies','retention/erasure readiness','push readiness observations','DEV V1 taxonomy/aliases/coverage/legacy maps','all historical marketplace settings including profile privacy and the retired URGENT_BOOST price chain'],
 inputs:Object.fromEntries(['captured-reference.json','target-seal.json','build.cjs'].map(n=>[n,hash(fs.readFileSync(path.join(__dirname,n)))])),
 artifacts:Object.fromEntries(Object.keys(output).map(n=>[n,hash(fs.readFileSync(path.join(__dirname,n)))]))
};
fs.writeFileSync(path.join(__dirname,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
console.log(JSON.stringify({copied:manifest.copied,artifacts:manifest.artifacts},null,2));
