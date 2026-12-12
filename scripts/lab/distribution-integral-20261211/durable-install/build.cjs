'use strict';
// Materialize one atomic M02/R10 LAB migration from pinned source and exact LAB
// preimages. No SQL is executed by this script.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const here = __dirname;
const m02 = path.dirname(here);
const read = name => fs.readFileSync(path.join(m02, name), 'utf8');
const json = name => JSON.parse(read(name));
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const fail = message => { throw Error(message); };
const LAB = 'fvyqqudqvizjrxaflhex';
const PURPOSE = 'ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION';
const checkpoint = json('asof-checkpoint.json');
const race = json('native-race/manifest.json');
const lab = json('lab-preimages.json');
const r10 = json('r10-preimages-20261212.json');
const extra = JSON.parse(fs.readFileSync(path.join(here, 'extra-preimages-20261212.json'), 'utf8'));
const fixedInputs = {
  'lab-preimages.json':'4798cd52301309941f6564c465a6588b7f3754ae89eba9edbc926336b6ec49a2',
  'r10-preimages-20261212.json':'fe82dfbed76d3bf3c5d0b569805320d6c01846676d12da2cf549985cc5f14d02',
  'r10-forward.sql':'65373a4eebdb0c90a1e57daea203da85434d9d37c4fc05d35ee3e08b25a870b3',
  'r10-rollback.sql':'859977435e9b3076da4a430f1022222b72e2f30246599205046e377da585f929'
};
for (const [name, expected] of Object.entries(fixedInputs))
  if (sha(read(name)) !== expected) fail('M02_FIXED_INPUT_DRIFT:' + name);
if (sha(fs.readFileSync(path.join(here,'extra-preimages-20261212.json')))
    !== '6a10c7511d9463d553568a61f668087b04c74927c0c11d64ff5c4413e8065fec')
  fail('M02_EXTRA_PREIMAGE_DRIFT');
if ([checkpoint, lab, r10, extra].some(x => x.project_ref && x.project_ref !== LAB)
    || race.scope !== 'TRANSIENT_LOCAL_POSTGRES_POSTGIS_ONLY'
    || race.hostedInstall !== false) fail('M02_PROJECT_OR_SCOPE_DRIFT');
if (checkpoint.source.length !== 7 || lab.functions.length !== 11
    || r10.functions.length !== 8 || extra.functions.length !== 3)
  fail('M02_PREIMAGE_SET_DRIFT');
for (const row of checkpoint.source) {
  if (sha(read(row.name)) !== row.sha256) fail('M02_SOURCE_HASH_DRIFT:' + row.name);
}
if (sha(read('asof-gc.sql')) !== race.companionSha256['asof-gc.sql'])
  fail('M02_GC_HASH_DRIFT');
const sourceNames = checkpoint.source.map(x => x.name);
const source = sourceNames.map(read).join('\n\n') + '\n\n' + read('asof-gc.sql');
const r10Forward = read('r10-forward.sql');
const r10Rollback = read('r10-rollback.sql');
const originalTrigger = 'CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status, revision ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change()';
const replaced = [
  'private.account_visibility_world(uuid)',
  'private.worker_calendar_conflict(uuid,timestamp with time zone,timestamp with time zone,uuid)',
  'private.worker_need_geo_area_v1(public.needs,public.app_profiles)',
  'private.worker_need_fit_v1(uuid,uuid,boolean)',
  'private.worker_need_time_tier_v1(uuid,uuid)',
  'private.taxonomy_scope_fit_v2(uuid,uuid,text)',
  'private.dispatch_cheap_candidate_admitted(uuid,uuid)',
  'private.enqueue_dispatch(uuid,timestamp with time zone)',
  'private.enqueue_on_need_change()',
  'private.dispatch_candidates_v2(uuid,integer)',
  'private.dispatch_next_wave(uuid)'
];
const originals = new Map([...lab.functions, ...extra.functions, ...r10.functions].map(x => [
  x.signature.startsWith('rpc_redact_') ? 'public.' + x.signature : x.signature,
  x
]));
for (const signature of replaced) if (!originals.has(signature)) fail('M02_ROLLBACK_PREIMAGE_MISSING:' + signature);
const r10Replaced = [
  'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)',
  'private.closure_redaction_relations_v5()',
  'private.closure_redaction_scope_v5(text)',
  'private.data_export_dataset_catalog()',
  'private.data_export_policy_binding()',
  'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
  'public.rpc_redact_account_closure_step_service(uuid,uuid,uuid,uuid)'
];
const pins = [...new Set([...replaced, ...r10.functions.map(x =>
  x.signature.startsWith('rpc_redact_') ? 'public.' + x.signature : x.signature)])]
  .map(signature => {
    const x = originals.get(signature);
    return {signature, md5: x.source_md5 || x.body_md5, owner: x.owner || null,
      acl: x.acl || null, config: x.config || null};
  });
const functionBodies = sql => {
  const result = new Map();
  const pattern = /CREATE(?: OR REPLACE)? FUNCTION\s+([a-z_][a-z_0-9.]*)\s*\(/gi;
  for (const match of sql.matchAll(pattern)) {
    const next = sql.indexOf('AS $', match.index);
    if (next < 0) fail('M02_FUNCTION_BODY_MISSING:' + match[1]);
    const tag = sql.slice(next + 3).match(/^(\$[a-z_0-9]*\$)/i)?.[1];
    if (!tag) fail('M02_FUNCTION_TAG_MISSING:' + match[1]);
    const start = next + 3 + tag.length;
    const end = sql.indexOf(tag, start);
    if (end < 0 || result.has(match[1])) fail('M02_FUNCTION_BODY_DUPLICATE:' + match[1]);
    result.set(match[1], md5(sql.slice(start, end)));
  }
  return result;
};
const bodies = functionBodies(source + '\n' + r10Forward);
if (bodies.size < 35) fail('M02_FORWARD_FUNCTION_SET_INCOMPLETE');
if (functionBodies(r10Forward).size !== 7 || functionBodies(r10Rollback).size !== 7)
  fail('M02_R10_DEFINITION_SET_DRIFT');
const newNames = [...functionBodies(source).keys()].filter(name =>
  !replaced.some(signature => signature.startsWith(name + '(')));
const sourcePins = JSON.stringify(pins).replaceAll("'", "''");
const quoted = value => "'" + value.replaceAll("'", "''") + "'";
const sourceTriggers = [
  'public.app_profiles','public.worker_match_preferences','private.worker_ai_saves',
  'private.worker_ai_reviews','private.taxonomy_confirmed_worker_modes_v1',
  'private.work_taxonomy_worker_capabilities','private.work_taxonomy_review_batches_v1',
  'private.work_taxonomy_worker_bindings_v1','private.worker_execution_mode_choices',
  'private.worker_calendar_events','private.account_lineage_v5','private.account_blocks',
  'public.marketplace_responses','public.opportunity_deliveries'
];
const lockRelations = ['auth.users','public.app_accounts','public.needs',...sourceTriggers];
const target = `DO $m02_exact_target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='${LAB}' AND purpose='${PURPOSE}')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
END $m02_exact_target$;`;
const lockSources = 'LOCK TABLE ' + lockRelations.join(',') + ' IN SHARE ROW EXCLUSIVE MODE;';
const guard = `
DO $m02_install_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR current_setting('server_version_num')::integer/10000<>17
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='${LAB}' AND purpose='${PURPOSE}')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM net.http_request_queue)
  OR EXISTS(SELECT 1 FROM cron.job WHERE active
   AND jobname NOT IN ('uskoci_marketplace_tick','uskoci_dispatch_drain','uskoci_cron_log_cleanup'))
 THEN RAISE EXCEPTION 'M02_EXTERNAL_EFFECT_NOT_ISOLATED'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM public.app_profiles)
  OR EXISTS(SELECT 1 FROM public.worker_match_preferences)
  OR EXISTS(SELECT 1 FROM private.worker_ai_saves)
  OR EXISTS(SELECT 1 FROM private.worker_ai_reviews)
  OR EXISTS(SELECT 1 FROM private.taxonomy_confirmed_worker_modes_v1)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_capabilities)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_review_batches_v1)
  OR EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1)
  OR EXISTS(SELECT 1 FROM private.worker_execution_mode_choices)
  OR EXISTS(SELECT 1 FROM private.worker_calendar_events)
  OR EXISTS(SELECT 1 FROM private.account_lineage_v5)
  OR EXISTS(SELECT 1 FROM private.account_blocks)
  OR EXISTS(SELECT 1 FROM public.marketplace_responses)
  OR EXISTS(SELECT 1 FROM public.opportunity_deliveries)
 THEN RAISE EXCEPTION 'M02_REQUIRES_EMPTY_LAB_SOURCE_ROWS'; END IF;
 IF to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
  OR to_regclass('private.dispatch_match_fact_order_v1') IS NOT NULL
  OR EXISTS(SELECT 1 FROM pg_attribute
   WHERE attrelid='private.locality_boundaries_v1'::regclass
    AND attname IN ('dispatch_reference_revision','dispatch_reference_writer')
    AND attnum>0 AND NOT attisdropped)
 THEN RAISE EXCEPTION 'M02_ALREADY_INSTALLED_OR_PARTIAL'; END IF;
 IF EXISTS(SELECT 1 FROM pg_trigger WHERE NOT tgisinternal
  AND tgname IN ('dispatch_matching_fact_v1','dispatch_locality_reference_immutable_v1',
   'dispatch_region_reference_pending_v1'))
  OR (SELECT pg_get_triggerdef(oid) FROM pg_trigger
    WHERE tgrelid='public.needs'::regclass AND tgname='needs_enqueue_dispatch'
     AND NOT tgisinternal) IS DISTINCT FROM ${quoted(originalTrigger)}
 THEN RAISE EXCEPTION 'M02_TRIGGER_PREIMAGE_DRIFT'; END IF;
 IF private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_ALREADY_BOUND'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${sourcePins}'::jsonb) x
  LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
  WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5'
   OR (x->>'owner' IS NOT NULL AND pg_get_userbyid(p.proowner) IS DISTINCT FROM x->>'owner')
   OR (x->>'acl' IS NOT NULL AND p.proacl::text IS DISTINCT FROM x->>'acl')
   OR (x->'config' <> 'null'::jsonb AND to_jsonb(p.proconfig) IS DISTINCT FROM x->'config'))
 THEN RAISE EXCEPTION 'M02_FUNCTION_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${JSON.stringify(newNames)}'::jsonb) x
  WHERE to_regproc(trim(both '"' from x::text)) IS NOT NULL)
 THEN RAISE EXCEPTION 'M02_NEW_FUNCTION_ALREADY_PRESENT'; END IF;
END $m02_install_guard$;`;
const expected = JSON.stringify([...bodies].map(([name, hash]) => ({name, md5:hash}))).replaceAll("'", "''");
const after = `
DO $m02_postflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='${LAB}' AND purpose='${PURPOSE}')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF to_regclass('private.dispatch_match_facts_v1') IS NULL
  OR to_regclass('private.dispatch_publications_v1') IS NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NULL
  OR EXISTS(SELECT 1 FROM jsonb_array_elements('${expected}'::jsonb) x
   LEFT JOIN pg_proc p ON p.oid=to_regproc(x->>'name')
   WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_FORWARD_DEFINITION_DRIFT'; END IF;
 IF NOT (private.closure_redaction_relations_v5() @> ARRAY[
   'private.dispatch_match_facts_v1','private.dispatch_publications_v1',
   'private.dispatch_publication_members_v1'])
  OR (SELECT count(*) FROM jsonb_array_elements(private.data_export_dataset_catalog()))<>79
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(private.data_export_dataset_catalog()) x
   WHERE x->>'key'='dispatchMatchingFacts')
  OR private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_R10_COMPOSITION_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES
  ('private.dispatch_match_facts_v1'::regclass),
  ('private.dispatch_publications_v1'::regclass),
  ('private.dispatch_publication_members_v1'::regclass)) v(rel)
  WHERE NOT (SELECT relrowsecurity FROM pg_class WHERE oid=v.rel))
 THEN RAISE EXCEPTION 'M02_RLS_DISABLED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES
  ('private.dispatch_match_facts_v1'::regclass),
  ('private.dispatch_publications_v1'::regclass),
  ('private.dispatch_publication_members_v1'::regclass)) v(rel)
  JOIN pg_class c ON c.oid=v.rel
  WHERE c.relacl::text LIKE '%anon=%'
   OR c.relacl::text LIKE '%authenticated=%'
   OR c.relacl::text LIKE '%service_role=%')
 THEN RAISE EXCEPTION 'M02_PRIVATE_RELATION_GRANT_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${JSON.stringify(newNames)}'::jsonb) x
  JOIN pg_proc p ON p.oid=to_regproc(trim(both '"' from x::text))
  WHERE has_function_privilege('anon',p.oid,'EXECUTE')
   OR has_function_privilege('authenticated',p.oid,'EXECUTE')
   OR has_function_privilege('service_role',p.oid,'EXECUTE'))
 THEN RAISE EXCEPTION 'M02_PRIVATE_FUNCTION_GRANT_DRIFT'; END IF;
 IF (SELECT pg_get_triggerdef(oid) FROM pg_trigger
   WHERE tgrelid='public.needs'::regclass AND tgname='needs_enqueue_dispatch'
    AND NOT tgisinternal)
  IS DISTINCT FROM 'CREATE TRIGGER needs_enqueue_dispatch AFTER INSERT OR UPDATE OF status, revision, remaining_search_closed_at ON public.needs FOR EACH ROW EXECUTE FUNCTION private.enqueue_on_need_change()'
 THEN RAISE EXCEPTION 'M02_PUBLICATION_TRIGGER_DRIFT'; END IF;
END $m02_postflight$;`;
const forward = `BEGIN;\n${target}\n${lockSources}\n${guard}\n${source}\n${r10Forward}\n${after}\nSELECT 'M02_DURABLE_FORWARD_PASS' AS status;\nCOMMIT;\n`;
const preflight = `BEGIN READ ONLY;\n${guard}\nSELECT 'M02_DURABLE_PREFLIGHT_PASS' AS status;\nCOMMIT;\n`;
const postflight = `BEGIN READ ONLY;\n${after}\nSELECT 'M02_DURABLE_POSTFLIGHT_PASS' AS status;\nCOMMIT;\n`;
const originalDefinitions = r10Rollback.trimEnd() + '\n\n' + replaced.map(signature =>
  originals.get(signature).definition.trimEnd() + ';').join('\n\n');
const dropNew = newNames.reverse().map(name => 'DROP FUNCTION ' + name + ';').join('\n');
const rollback = `BEGIN;\n${target}
${lockSources}
LOCK TABLE private.dispatch_match_facts_v1,private.dispatch_publications_v1,
 private.dispatch_publication_members_v1 IN SHARE ROW EXCLUSIVE MODE;
DO $m02_rollback_guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='${LAB}' AND purpose='${PURPOSE}')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.app_accounts)
  OR EXISTS(SELECT 1 FROM public.needs)
  OR EXISTS(SELECT 1 FROM private.dispatch_match_facts_v1)
  OR EXISTS(SELECT 1 FROM private.dispatch_publications_v1)
  OR EXISTS(SELECT 1 FROM private.dispatch_publication_members_v1)
 THEN RAISE EXCEPTION 'M02_ROLLBACK_REQUIRES_EMPTY_LAB'; END IF;
 IF private.closure_binding_v5() IS NOT NULL
  OR private.closure_erasure_binding_v5() IS NOT NULL
  OR private.data_export_policy_binding() IS NOT NULL
 THEN RAISE EXCEPTION 'M02_ROLLBACK_R10_BINDING_ACTIVE'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements('${expected}'::jsonb) x
   LEFT JOIN pg_proc p ON p.oid=to_regproc(x->>'name')
   WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_ROLLBACK_FORWARD_DRIFT'; END IF;
END $m02_rollback_guard$;
${sourceTriggers.map(rel => 'DROP TRIGGER dispatch_matching_fact_v1 ON ' + rel + ';').join('\n')}
DROP TRIGGER dispatch_locality_reference_immutable_v1 ON private.locality_boundaries_v1;
DROP TRIGGER dispatch_region_reference_pending_v1 ON private.rs_district_boundary;
DROP TRIGGER needs_enqueue_dispatch ON public.needs;
${originalTrigger};
${originalDefinitions}
${dropNew}
ALTER TABLE private.locality_boundaries_v1 DROP COLUMN dispatch_reference_revision,
 DROP COLUMN dispatch_reference_writer;
DROP TABLE private.dispatch_publication_members_v1;
DROP TABLE private.dispatch_publications_v1;
DROP TABLE private.dispatch_match_facts_v1;
DROP SEQUENCE private.dispatch_match_fact_order_v1;
DO $m02_rollback_assert$ BEGIN
 IF to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
  OR EXISTS(SELECT 1 FROM jsonb_array_elements('${sourcePins}'::jsonb) x
   LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
   WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
 THEN RAISE EXCEPTION 'M02_ROLLBACK_PREIMAGE_MISMATCH'; END IF;
END $m02_rollback_assert$;
SELECT 'M02_DURABLE_ROLLBACK_PASS' AS status;
COMMIT;
`;
const rollbackPostflight = `BEGIN READ ONLY;
DO $m02_rollback_postflight$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres'
  OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
  OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker
   WHERE project_ref='${LAB}' AND purpose='${PURPOSE}')
 THEN RAISE EXCEPTION 'M02_WRONG_LAB'; END IF;
 IF to_regclass('private.dispatch_match_facts_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publications_v1') IS NOT NULL
  OR to_regclass('private.dispatch_publication_members_v1') IS NOT NULL
  OR to_regclass('private.dispatch_match_fact_order_v1') IS NOT NULL
  OR EXISTS(SELECT 1 FROM jsonb_array_elements('${sourcePins}'::jsonb) x
   LEFT JOIN pg_proc p ON p.oid=to_regprocedure(x->>'signature')
   WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM x->>'md5')
  OR (SELECT pg_get_triggerdef(oid) FROM pg_trigger
   WHERE tgrelid='public.needs'::regclass AND tgname='needs_enqueue_dispatch'
    AND NOT tgisinternal) IS DISTINCT FROM ${quoted(originalTrigger)}
  OR (SELECT count(*) FROM jsonb_array_elements(private.data_export_dataset_catalog()))<>76
 THEN RAISE EXCEPTION 'M02_ROLLBACK_POSTFLIGHT_DRIFT'; END IF;
END $m02_rollback_postflight$;
SELECT 'M02_DURABLE_ROLLBACK_POSTFLIGHT_PASS' AS status;
COMMIT;
`;
for (const [name, sql] of Object.entries({'preflight.sql':preflight,'forward.sql':forward,
  'postflight.sql':postflight,'rollback.sql':rollback,
  'rollback-postflight.sql':rollbackPostflight}))
  fs.writeFileSync(path.join(here, name), sql);
const manifest = {
  project_ref:LAB, purpose:PURPOSE, source_sha:'1cfa6952b888d18d7231c9a8f3e0ecf1de093789',
  source:checkpoint.source, gc_sha256:sha(read('asof-gc.sql')),
  r10_forward_sha256:sha(r10Forward), r10_rollback_sha256:sha(r10Rollback),
  extra_preimages_sha256:sha(fs.readFileSync(path.join(here,'extra-preimages-20261212.json'))),
  outputs:Object.fromEntries(['preflight.sql','forward.sql','postflight.sql',
    'rollback.sql','rollback-postflight.sql']
    .map(name=>[name,sha(fs.readFileSync(path.join(here,name)))])),
  expected_function_bodies:bodies.size, replaced_functions:replaced.length,
  new_functions:newNames.length, r10_functions:r10Replaced.length,
  rollback_condition:'LAB accounts, needs, and all three M02 relations empty'
};
fs.writeFileSync(path.join(here,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
console.log('M02_DURABLE_PACKAGE_BUILT',JSON.stringify(manifest.outputs));
