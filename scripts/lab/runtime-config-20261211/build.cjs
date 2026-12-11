'use strict';

// Offline generator. This program never connects to Supabase.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');

const capturePath = path.join(__dirname, 'captured-reference.json');
const CAPTURE_SHA256 = '5ba18910b2d5b5e2f5a747feba3e25a0dacfb971d9935152689ec6c94edc57e0';
const digest = (value) => crypto.createHash('sha256').update(value).digest('hex');
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
function json(value) {
  const text = JSON.stringify(value);
  assert(!text.includes('$runtime_reference$'), 'unexpected SQL delimiter in reference');
  return `$runtime_reference$${text}$runtime_reference$::jsonb`;
}

function build() {
  const bytes = fs.readFileSync(capturePath);
  assert.equal(digest(bytes), CAPTURE_SHA256, 'reference changed: review and repin the capture');
  const reference = JSON.parse(bytes);
  assert.equal(reference.source_project_ref, 'leqcwgzvjsxugfgzdmth');
  assert.equal(reference.target_project_ref, 'fvyqqudqvizjrxaflhex');
  const config = reference.runtime_config;
  const tables = Object.keys(config);
  assert.deepEqual(tables, ['publication_policy_bundles', 'publication_policy_rule_refs',
    'taxonomy_match_scope_control_v1', 'work_taxonomy_binding_control_v1',
    'work_taxonomy_review_outbox_control_v1']);
  assert.deepEqual(config.publication_policy_bundles.map((row) => [row.policy_id, row.version]),
    [['PRESELECTION_QA_V1', 1], ['RS_PUBLICATION_POLICY_MINIMUM', 1]]);
  assert.equal(config.publication_policy_rule_refs.length, 21);
  for (const row of config.publication_policy_bundles) {
    assert(row.is_active && row.is_reviewed && row.is_complete && row.jurisdiction === 'RS');
    assert.equal(row.review_provenance.legal_certification, false);
    const readback = reference.policy_execution_readback.find((item) => item.policy_id === row.policy_id);
    assert(readback.ready && readback.executable_document_valid);
    assert.equal(readback.executable_sha256, row.review_provenance.evaluatorContentSha256);
  }
  for (const name of tables.slice(2)) assert.deepEqual(config[name], [{ enabled: true, singleton: true }]);

  const tableNames = tables.map((name) => `private.${name}`);
  const allTables = [...tableNames, 'public.agreement_invalidations_v1'];
  const routinePins = reference.target_surface.routines.map(({ definition, source_md5, ...pin }) => pin);
  const columnPins = Object.fromEntries(tables.map((name) => [name, Object.keys(config[name][0]).sort()]));
  const configQuery = `jsonb_build_object(\n${tables.map((name) => {
    const order = name === 'publication_policy_bundles' ? 'r.policy_id,r.version'
      : name === 'publication_policy_rule_refs' ? 'r.bundle_id,r.rule_id' : 'r.singleton';
    return `    '${name}',(SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY ${order}),'[]'::jsonb) FROM private.${name} r)`;
  }).join(',\n')}\n  )`;
  const emptyConfig = Object.fromEntries(tables.map((name) => [name, []]));
  // Pin the publication flags used by the PG17 target. Catalogs in fixture
  // engines may add unrelated fields; the exact two ordinary columns are also pinned.
  const publicationQuery = `(SELECT jsonb_build_object('pubname',p.pubname,'pubdelete',p.pubdelete,'pubinsert',p.pubinsert,'pubupdate',p.pubupdate,'pubviaroot',p.pubviaroot,'pubtruncate',p.pubtruncate,'puballtables',p.puballtables) FROM pg_publication p WHERE p.pubname='supabase_realtime')`;
  const publicationTablesQuery = `(SELECT coalesce(jsonb_agg(jsonb_build_object('schema',p.schemaname,'table',p.tablename,'columns',p.attnames,'filter',p.rowfilter) ORDER BY p.schemaname,p.tablename),'[]'::jsonb) FROM pg_publication_tables p WHERE p.pubname='supabase_realtime')`;
  const published = [{ schema: 'public', table: 'agreement_invalidations_v1', columns: ['agreement_id', 'revision'], filter: null }];
  const catalogQuery = `(SELECT (s.d-'snapshot')||jsonb_build_object('version',s.d->'snapshot'->'version','rootId',s.d->'snapshot'->'rootId','nodeCount',jsonb_array_length(s.d->'snapshot'->'nodes')) FROM (SELECT private.taxonomy_catalog_snapshot_v2() d) s)`;
  const closedGatesQuery = `jsonb_build_object(
    'legal_rows',(SELECT count(*) FROM private.legal_document_versions),
    'active_legal',(SELECT count(*) FROM private.legal_document_versions WHERE is_active),
    'erasure_bindings',(SELECT count(*) FROM private.closure_erasure_source_v5),
    'retention_sets',(SELECT count(*) FROM private.retention_policy_sets),
    'retention_rules',(SELECT count(*) FROM private.retention_policy_rules))`;

  const targetGuard = `
  IF (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
      WHERE project_ref='fvyqqudqvizjrxaflhex'
        AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_WRONG_TARGET';
  END IF;
`;
  const invariant = `${targetGuard}
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
    OR EXISTS (SELECT 1 FROM net.http_request_queue)
    OR EXISTS (SELECT 1 FROM public.agreement_invalidations_v1) THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_REQUIRES_EMPTY_QUIET_LAB';
  END IF;
  IF EXISTS (SELECT 1 FROM private.closure_erasure_source_v5) THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_ERASURE_ALREADY_BOUND';
  END IF;
  IF ${catalogQuery} IS DISTINCT FROM ${json(reference.target_surface.catalog)} THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_V2_CATALOG_DRIFT';
  END IF;
  IF ${publicationQuery} IS DISTINCT FROM ${json(reference.target_surface.publication)} THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_PUBLICATION_FLAGS_DRIFT';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_trigger t WHERE NOT t.tgisinternal
    AND t.tgrelid=ANY(ARRAY[${allTables.map((name) => `${quote(name)}::regclass`).join(',')}])) THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_UNEXPECTED_TRIGGER';
  END IF;
  IF EXISTS (SELECT 1 FROM jsonb_each(${json(columnPins)}) expected
    WHERE (SELECT jsonb_agg(a.attname ORDER BY a.attname)
      FROM pg_attribute a WHERE a.attrelid=to_regclass('private.'||expected.key)
        AND a.attnum>0 AND NOT a.attisdropped) IS DISTINCT FROM expected.value) THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_COLUMNS_DRIFT';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(ARRAY[${tableNames.map(quote).join(',')}]) AS t(name)
    CROSS JOIN unnest(ARRAY['anon','authenticated']) AS r(name)
    WHERE has_table_privilege(r.name,t.name,'SELECT,INSERT,UPDATE,DELETE')) THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_CLIENT_PRIVILEGE_DRIFT';
  END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(${json(routinePins)}) AS expected(pin)
    LEFT JOIN pg_proc p ON p.oid=to_regprocedure(expected.pin->>'signature')
    WHERE p.oid IS NULL
      OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM expected.pin->>'definition_md5'
      OR p.proacl::text IS DISTINCT FROM expected.pin->>'acl'
      OR pg_get_userbyid(p.proowner) IS DISTINCT FROM expected.pin->>'owner'
      OR to_jsonb(p.prosecdef) IS DISTINCT FROM expected.pin->'security_definer') THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_ROUTINE_DRIFT';
  END IF;
  IF (SELECT jsonb_build_object('owner',pg_get_userbyid(c.relowner),'rls',c.relrowsecurity,
      'force_rls',c.relforcerowsecurity,'replica_identity',c.relreplident,'acl',c.relacl::text)
    FROM pg_class c WHERE c.oid='public.agreement_invalidations_v1'::regclass)
      IS DISTINCT FROM ${json(reference.target_tables.invalidation_table)}
    OR (SELECT jsonb_agg(to_jsonb(p) ORDER BY p.policyname) FROM pg_policies p
        WHERE p.schemaname='public' AND p.tablename='agreement_invalidations_v1')
      IS DISTINCT FROM ${json(reference.target_tables.invalidation_policies)}
    OR (SELECT jsonb_agg(jsonb_build_object('name',a.attname,'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull) ORDER BY a.attnum)
        FROM pg_attribute a WHERE a.attrelid='public.agreement_invalidations_v1'::regclass AND a.attnum>0 AND NOT a.attisdropped)
      IS DISTINCT FROM ${json(reference.target_tables.invalidation_columns)} THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_INVALIDATION_SECURITY_DRIFT';
  END IF;
`;

  function assertState(installed, label) {
    return `
  IF ${configQuery} IS DISTINCT FROM ${json(installed ? config : emptyConfig)}
    OR ${publicationTablesQuery} IS DISTINCT FROM ${json(installed ? published : [])} THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_${label}_STATE_MISMATCH';
  END IF;
`;
  }
  const validatePolicies = `
  IF EXISTS (SELECT 1 FROM private.publication_policy_bundles b
    WHERE private.current_publication_policy_bundle(b.policy_id,'RS',statement_timestamp()) IS DISTINCT FROM b.id
      OR private.publication_policy_bundle_ready(b.id,'RS',statement_timestamp()) IS DISTINCT FROM true
      OR private.publication_policy_document(b.id) IS NULL
      OR encode(extensions.digest(convert_to(private.publication_policy_document(b.id)::text,'UTF8'),'sha256'),'hex')
        IS DISTINCT FROM b.review_provenance->>'evaluatorContentSha256') THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_EXECUTABLE_POLICY_INVALID';
  END IF;
`;
  const header = `-- Generated by scripts/lab/runtime-config-20261211/build.cjs.
-- Source capture SHA256: ${CAPTURE_SHA256}
-- LAB ONLY: fvyqqudqvizjrxaflhex. DEV is read-only. Apply CORE before CONFIG.
-- Only reference config + the minimal agreement revision publication; no message bodies.
-- Does not enable Cron, Edge, Auth, paid AI, legal, retention, export or erasure.
`;
  const settings = `SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='45s';
SET LOCAL timezone='UTC';
SET LOCAL search_path=pg_catalog,public;
`;

  function transaction(direction) {
    const installedBefore = direction === 'rollback';
    const mutations = installedBefore
      ? `  ALTER PUBLICATION supabase_realtime DROP TABLE public.agreement_invalidations_v1;
${[...tableNames].reverse().map((name) => `  DELETE FROM ${name};`).join('\n')}`
      : `${tableNames.map((name) => {
        const key = name.split('.')[1];
        const columns = Object.keys(config[key][0]).sort().join(',');
        return `  INSERT INTO ${name}(${columns})\n    SELECT ${columns} FROM jsonb_populate_recordset(NULL::${name},v_config->'${key}');`;
      }).join('\n')}
  ALTER PUBLICATION supabase_realtime ADD TABLE public.agreement_invalidations_v1;`;
    return `${header}BEGIN;
${settings}DO $runtime_config$
DECLARE
  v_config constant jsonb := ${json(config)};
  v_before_source text; v_before_erasure text; v_before_schema text;
  v_before_surface text; v_closed_gates jsonb;
BEGIN
  LOCK TABLE ${allTables.join(',')} IN SHARE ROW EXCLUSIVE MODE;
${invariant}${assertState(installedBefore, 'PREFLIGHT')}${installedBefore ? validatePolicies : ''}
  v_before_source:=private.closure_source_digest_v5();
  v_before_erasure:=private.closure_erasure_program_digest_v5();
  v_before_schema:=private.closure_schema_digest_v5_139();
  v_before_surface:=private.agreement_invalidation_surface_v1();
  v_closed_gates:=${closedGatesQuery};
  IF v_before_source IS NULL OR v_before_erasure IS NULL OR v_before_schema IS NULL OR v_before_surface IS NULL THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_DIGEST_UNAVAILABLE';
  END IF;
${mutations}
${invariant}${assertState(!installedBefore, 'POSTFLIGHT')}${installedBefore ? '' : validatePolicies}
  IF private.closure_erasure_program_digest_v5() IS DISTINCT FROM v_before_erasure
    OR private.closure_schema_digest_v5_139() IS DISTINCT FROM v_before_schema
    OR ${closedGatesQuery} IS DISTINCT FROM v_closed_gates
    OR private.closure_source_digest_v5() IS NULL
    OR private.closure_source_digest_v5() IS NOT DISTINCT FROM v_before_source
    OR private.agreement_invalidation_surface_v1() IS NULL
    OR private.agreement_invalidation_surface_v1() IS NOT DISTINCT FROM v_before_surface THEN
    RAISE EXCEPTION 'LAB_RUNTIME_CONFIG_POSTFLIGHT_DIGEST_OR_GATE_DRIFT';
  END IF;
END $runtime_config$;
COMMIT;
`;
  }

  const readback = `${header}BEGIN READ ONLY;
${settings}DO $runtime_config_target$ BEGIN
${targetGuard}
END $runtime_config_target$;
WITH observed AS (
  SELECT ${configQuery} AS config,
    ${publicationTablesQuery} AS published,
    ${catalogQuery} AS catalog,
    ${closedGatesQuery} AS closed_gates
)
SELECT jsonb_build_object(
  'scope','REFERENCE_RUNTIME_CONFIG_ONLY_NOT_END_TO_END_OR_R10_GO',
  'target',(SELECT jsonb_agg(to_jsonb(m)) FROM uskoci_lab.environment_marker m),
  'installed_config_exact',config=${json(config)},
  'publication_exact',published=${json(published)},
  'catalog_unchanged',catalog=${json(reference.target_surface.catalog)},
  'catalog',catalog,'published',published,
  'publication_policy_documents',(SELECT jsonb_agg(jsonb_build_object(
    'policy_id',b.policy_id,'ready',private.publication_policy_bundle_ready(b.id,'RS',statement_timestamp()),
    'executable_valid',private.publication_policy_document(b.id) IS NOT NULL,
    'executable_sha256',encode(extensions.digest(convert_to(private.publication_policy_document(b.id)::text,'UTF8'),'sha256'),'hex')) ORDER BY b.policy_id)
    FROM private.publication_policy_bundles b),
  'closed_gates',closed_gates,
  'closure_source_digest',private.closure_source_digest_v5(),
  'closure_erasure_digest',private.closure_erasure_program_digest_v5(),
  'closure_schema_digest',private.closure_schema_digest_v5_139(),
  'agreement_invalidation_surface',private.agreement_invalidation_surface_v1(),
  'auth_users',(SELECT count(*) FROM auth.users),
  'storage_objects',(SELECT count(*) FROM storage.objects),
  'active_cron',(SELECT count(*) FROM cron.job WHERE active),
  'net_queue',(SELECT count(*) FROM net.http_request_queue)
) AS runtime_config_readback FROM observed;
COMMIT;
`;
  const preflight = `${header}BEGIN READ ONLY;
${settings}DO $runtime_config_preflight$ BEGIN
${invariant}${assertState(false, 'PREFLIGHT')}
END $runtime_config_preflight$;
SELECT jsonb_build_object('config_preflight_pass',true,
  'closure_source_digest',private.closure_source_digest_v5(),
  'closure_erasure_digest',private.closure_erasure_program_digest_v5(),
  'closure_schema_digest',private.closure_schema_digest_v5_139(),
  'catalog',${catalogQuery},'closed_gates',${closedGatesQuery}) AS runtime_config_preflight;
COMMIT;
`;
  const outputs = { 'preflight.sql': preflight, 'forward.sql': transaction('forward'),
    'rollback.sql': transaction('rollback'), 'readback.sql': readback };
  for (const [name, value] of Object.entries(outputs)) fs.writeFileSync(path.join(__dirname, name), value);
  const manifest = {
    scope: 'LAB_REFERENCE_RUNTIME_CONFIG_ONLY', target_project_ref: reference.target_project_ref,
    source_project_read_only: reference.source_project_ref, capture_sha256: CAPTURE_SHA256,
    generator_sha256: digest(fs.readFileSync(__filename)),
    apply_order: ['runtime-20261211 core', 'runtime-config-20261211 forward.sql'],
    rollback_order: ['runtime-config-20261211 rollback.sql', 'runtime-20261211 core rollback'],
    catalog_fingerprint: reference.target_surface.catalog.catalogFingerprint,
    closure_note: 'Publication membership intentionally changes the source digest. Erasure/schema stay unchanged within this package. No new erasure binding or GO is written.',
    files: Object.fromEntries(Object.entries(outputs).map(([name, value]) => [name, { sha256: digest(value), bytes: Buffer.byteLength(value) }])),
  };
  fs.writeFileSync(path.join(__dirname, 'manifest.json'), JSON.stringify(manifest, null, 2)+'\n');
  return manifest;
}

if (require.main === module) console.log(JSON.stringify(build(), null, 2));
module.exports = { build };
