'use strict';

// Offline packaging only. This program has no database/network client.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');

const root = path.resolve(__dirname, '../../..');
const hash = (value, algorithm = 'sha256') => crypto.createHash(algorithm).update(value).digest('hex');
const quote = (value) => `'${String(value).replaceAll("'", "''")}'`;
const json = (value) => `${quote(JSON.stringify(value))}::jsonb`;
const signature = 'public.rpc_publish_need_canonical(uuid,integer,bigint,timestamp with time zone,text)';
const inputs = {
  'scripts/lab/runtime-publication-20261211/lab-preimage.json': 'b45d8f720c50108bb7f373cabedfd0dacb982cd1364601cf5653ee9cfd1feb16',
  'scripts/lab/runtime-publication-20261211/dependencies.json': '973d7b64bf2c6f666fc5886cf7cacab8b78d1e77ac8efa5355342093512a7f3f',
  'scripts/sql/canonical_publish_v2_binding_20261211.candidate.sql': '0a558cdc014c41d98adad23c54a3a38b42a8369de7007f84696aa88325938f38',
  'scripts/sql/canonical_publish_v2_binding_20261211.rollback.sql': 'c5cc18b8d55f1ed440fb44487584ba0302fb89b57b1020b627de4705e7db4727',
  'scripts/lab/runtime-reference-20261211/captured-reference.json': '8777071ac94c541ca49ceec68b72b98b9d7ddaae17589b26180d0352b2748f3d',
};

function build() {
  const read = (name) => fs.readFileSync(path.join(root, name), 'utf8');
  for (const [name, expected] of Object.entries(inputs)) {
    assert.equal(hash(read(name)), expected, `review and repin changed input: ${name}`);
  }
  const preimage = JSON.parse(read('scripts/lab/runtime-publication-20261211/lab-preimage.json'));
  const dependencies = JSON.parse(read('scripts/lab/runtime-publication-20261211/dependencies.json'));
  const candidate = read('scripts/sql/canonical_publish_v2_binding_20261211.candidate.sql');
  const historicalRollback = read('scripts/sql/canonical_publish_v2_binding_20261211.rollback.sql');
  const facts = JSON.parse(read('scripts/lab/runtime-reference-20261211/captured-reference.json')).dev.need_facts;
  assert.equal(facts.length, 24);
  assert.deepEqual(facts.map((f) => f.fact_key), facts.map((f) => f.fact_key).sort());
  const extract = (sql) => {
    const matches = [...sql.matchAll(/CREATE OR REPLACE FUNCTION[\s\S]+?\$function\$[\s\S]+?\$function\$/g)];
    assert.equal(matches.length, 1, 'one complete function definition required');
    return `${matches[0][0]}\n`;
  };
  const before = preimage.functions[0];
  const afterDefinition = extract(candidate);
  assert.equal(preimage.project_ref, 'fvyqqudqvizjrxaflhex');
  assert.equal(preimage.read_only, true);
  assert.equal(extract(historicalRollback), before.definition, 'rollback must restore exact native preimage');
  assert.equal(hash(before.definition, 'md5'), before.definition_md5);
  assert.equal(hash(afterDefinition, 'md5'), 'cc7ee2fe2ba623045fb2e5c93c6f50d5');
  const additionStart = afterDefinition.indexOf('  -- Acceptance and binding');
  const additionEnd = afterDefinition.indexOf('  v_fp :=', additionStart);
  assert(additionStart > 0 && additionEnd > additionStart);
  assert.equal(afterDefinition.slice(0, additionStart) + afterDefinition.slice(additionEnd), before.definition,
    'only the reviewed exact-revision signed binding gate may differ');
  assert(afterDefinition.indexOf('return v_existing.result') < additionStart, 'prior command replay stays ahead of the fresh gate');
  const after = { ...before, definition: afterDefinition,
    definition_md5: hash(afterDefinition, 'md5'),
    source_md5: hash(afterDefinition.split('$function$')[1], 'md5') };

  const coreManifestPath = 'scripts/lab/runtime-20261211/manifest.json';
  const core = JSON.parse(read(coreManifestPath));
  const coreNames = [
    'private.taxonomy_review_candidate_projection_v2(text, jsonb, jsonb, uuid, uuid)',
    'private.taxonomy_validate_capture_v2(jsonb, text, jsonb)',
    'private.taxonomy_commit_signed_capture_v2(uuid, uuid, text, uuid)',
    'public.rpc_save_need_location_review(uuid, text, jsonb, boolean)',
  ];
  const corePins = coreNames.map((name) => {
    const pin = core.functions.find((item) => item.signature === name);
    assert(pin && pin.definition_md5 && pin.source_md5, `missing qualified CORE prerequisite ${name}`);
    return pin;
  });
  // The native capture query qualified a regprocedure which was itself already
  // qualified for private routines. Preserve that raw evidence and normalize
  // only its lookup key; definitions and ACLs are never transformed.
  const dependencyPins = dependencies.functions.map(({ definition, ...pin }) => ({
    ...pin, signature: pin.signature.replace(/^private\.private\./, 'private.'),
  }));
  assert(!dependencies.functions.find((f) => f.signature.includes('closure_source_digest_v5'))
    .definition.includes('rpc_publish_need_canonical'), 'publisher entered R10 digest; requalify composition');

  const pins = (values, label) => `DO $publication_pins$ BEGIN
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(${json(values)}) e(pin)
    LEFT JOIN pg_proc p ON p.oid=to_regprocedure(e.pin->>'signature')
    WHERE p.oid IS NULL OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM e.pin->>'definition_md5'
      OR md5(p.prosrc) IS DISTINCT FROM e.pin->>'source_md5'
      OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e.pin->>'owner'
      OR p.proacl::text IS DISTINCT FROM e.pin->>'acl'
      OR (e.pin ? 'prosecdef' AND to_jsonb(p.prosecdef) IS DISTINCT FROM e.pin->'prosecdef')
      OR (e.pin ? 'proconfig' AND to_jsonb(p.proconfig) IS DISTINCT FROM e.pin->'proconfig')) THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_${label}_ROUTINE_DRIFT';
  END IF;
END $publication_pins$;\n`;
  const canonicalPin = (value, label) => pins([{ ...value, definition: undefined, signature }], label);
  const environment = `DO $publication_environment$ BEGIN
  IF current_user<>'postgres' OR current_database()<>'postgres'
    OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
    OR NOT EXISTS (SELECT 1 FROM uskoci_lab.environment_marker
      WHERE project_ref='fvyqqudqvizjrxaflhex'
        AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_WRONG_TARGET';
  END IF;
  IF EXISTS (SELECT 1 FROM auth.users) OR EXISTS (SELECT 1 FROM storage.objects)
    OR EXISTS (SELECT 1 FROM cron.job WHERE active)
    OR EXISTS (SELECT 1 FROM net.http_request_queue)
    OR EXISTS (SELECT 1 FROM public.needs)
    OR EXISTS (SELECT 1 FROM private.need_publish_commands) THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_REQUIRES_EMPTY_QUIET_LAB';
  END IF;
  IF private.closure_binding_v5() IS NOT NULL OR private.closure_erasure_binding_v5() IS NOT NULL
    OR private.data_export_policy_binding() IS NOT NULL THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_R10_ALREADY_BOUND';
  END IF;
END $publication_environment$;\n`;
  const prerequisites = `DO $publication_prerequisites$ DECLARE b uuid; BEGIN
  IF private.taxonomy_catalog_snapshot_v2()->>'catalogFingerprint'
    IS DISTINCT FROM 'cdd57193ec74a835a930af6ccb3237a6cde34478a172cede71405583bf2ff935' THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_CATALOG_DRIFT';
  END IF;
  IF (SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.fact_key),'[]'::jsonb) FROM private.need_fact_registry r)
    IS DISTINCT FROM ${json(facts)} THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_REFERENCE_REGISTRY_REQUIRED';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.work_taxonomy_binding_control_v1 WHERE singleton AND enabled)
    OR NOT EXISTS (SELECT 1 FROM private.work_taxonomy_review_outbox_control_v1 WHERE singleton AND enabled)
    OR NOT EXISTS (SELECT 1 FROM private.taxonomy_match_scope_control_v1 WHERE singleton AND enabled) THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_RUNTIME_CONFIG_REQUIRED';
  END IF;
  b:=private.current_publication_policy_bundle('RS_PUBLICATION_POLICY_MINIMUM','RS',statement_timestamp());
  IF b IS NULL OR private.publication_policy_bundle_ready(b,'RS',statement_timestamp()) IS DISTINCT FROM true
    OR encode(extensions.digest(convert_to(private.publication_policy_document(b)::text,'UTF8'),'sha256'),'hex')
       IS DISTINCT FROM '9644253ad938b319a2560b4b792a3fdc86c8ec9b3f4b25362c1c4e480a361213' THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_REVIEWED_POLICY_REQUIRED';
  END IF;
END $publication_prerequisites$;\n`;
  const shared = environment + pins(corePins, 'CORE') + pins(dependencyPins, 'DEPENDENCY') + prerequisites;
  const stateQuery = `jsonb_build_object(
    'source_digest',private.closure_source_digest_v5(),
    'erasure_digest',private.closure_erasure_program_digest_v5(),
    'schema_digest',private.closure_schema_digest_v5_139(),
    'other_routines',(SELECT md5(string_agg(n.nspname||'.'||p.oid::regprocedure::text||':'||
      md5(pg_get_functiondef(p.oid))||':'||coalesce(p.proacl::text,'NULL')||':'||pg_get_userbyid(p.proowner),
      E'\\n' ORDER BY p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname IN ('public','private') AND p.prokind IN ('f','p')
        AND p.oid<>${quote(signature)}::regprocedure),
    'fact_registry',(SELECT md5(coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.fact_key),'[]'::jsonb)::text)
      FROM private.need_fact_registry r),
    'policies',(SELECT md5(coalesce(jsonb_agg(to_jsonb(b) ORDER BY b.id),'[]'::jsonb)::text)
      FROM private.publication_policy_bundles b),
    'rules',(SELECT md5(coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.bundle_id,r.rule_id),'[]'::jsonb)::text)
      FROM private.publication_policy_rule_refs r))`;
  const snapshot = `CREATE TEMP TABLE lab_publication_preserved ON COMMIT DROP AS SELECT ${stateQuery} AS value;\n`;
  const preserved = `DO $publication_preserved$ BEGIN
  IF (SELECT value FROM pg_temp.lab_publication_preserved) IS DISTINCT FROM ${stateQuery} THEN
    RAISE EXCEPTION 'LAB_PUBLICATION_UNRELATED_STATE_CHANGED';
  END IF;
END $publication_preserved$;\n`;
  const header = `-- Generated by scripts/lab/runtime-publication-20261211/build.cjs.
-- Target: fvyqqudqvizjrxaflhex, isolated LAB only. DEV is read-only.
-- Installs only the reviewed canonical exact-revision V2 binding gate.
-- Preserves CORE/CONFIG/REFERENCE and current R10 digests; creates no GO binding.
`;
  const lock = `SELECT pg_advisory_xact_lock(hashtextextended('USKOCI_LAB_RUNTIME_PUBLICATION_20261211',0));
LOCK TABLE auth.users,storage.objects,public.needs,private.need_publish_commands,
  private.need_fact_registry,private.publication_policy_bundles,private.publication_policy_rule_refs,
  private.work_taxonomy_categories,private.work_taxonomy_category_modes IN SHARE MODE;\n`;
  const install = `${afterDefinition};\n${canonicalPin(after, 'POST')}${preserved}`;
  const restore = `${before.definition};\n${canonicalPin(before, 'RESTORED')}${preserved}`;
  const forwardBody = lock + shared + canonicalPin(before, 'PRE') + snapshot + install;
  const rollbackBody = lock + shared + canonicalPin(after, 'ROLLBACK_PRE') + snapshot + restore;
  const diagnostic = `SELECT jsonb_build_object('target','fvyqqudqvizjrxaflhex',
  'definition_md5',md5(pg_get_functiondef(${quote(signature)}::regprocedure)),
  'source_md5',(SELECT md5(prosrc) FROM pg_proc WHERE oid=${quote(signature)}::regprocedure),
  'acl',(SELECT proacl::text FROM pg_proc WHERE oid=${quote(signature)}::regprocedure),
  'preserved',${stateQuery},'r10_qualification','NOT_ACTIVATED') AS publication_readback;\n`;
  const behavioral = fs.readFileSync(path.join(__dirname, 'behavioral-probe.sql'), 'utf8');
  assert(!/\b(COMMIT|ROLLBACK)\s*;/i.test(behavioral), 'behavioral fixture must not control outer transaction');
  const files = {
    'preflight.sql': `${header}BEGIN READ ONLY;\n${shared}${canonicalPin(before, 'PRE')}${diagnostic}COMMIT;\n`,
    'forward.sql': `${header}BEGIN;\nSET LOCAL lock_timeout='10s';\n${forwardBody}${diagnostic}COMMIT;\n`,
    'rollback.sql': `${header}BEGIN;\nSET LOCAL lock_timeout='10s';\n${rollbackBody}${diagnostic}COMMIT;\n`,
    'readback.sql': `${header}BEGIN READ ONLY;\n${shared}${canonicalPin(after, 'POST')}${diagnostic}COMMIT;\n`,
    'native-rollback-probe.sql': `${header}-- Entire install, owned fixtures and exact restoration roll back.\nBEGIN;\nSET LOCAL lock_timeout='10s';\n${forwardBody}
SAVEPOINT publication_owned_fixture;
${behavioral}
ROLLBACK TO SAVEPOINT publication_owned_fixture;
${shared}${canonicalPin(after, 'PROBE_POST')}${preserved}
-- Exercise the exact supplied rollback after discarding every synthetic row.
${restore}
SELECT 'LAB_PUBLICATION_FORWARD_SIGNED_PUBLISH_UNSIGNED_REJECTION_REPLAY_EXACT_ROLLBACK_PASS' AS result;
ROLLBACK;\n`,
  };
  for (const [name, contents] of Object.entries(files)) fs.writeFileSync(path.join(__dirname, name), contents);
  const manifest = {
    scope: 'LAB_CANONICAL_PUBLICATION_SIGNED_V2_GATE_ONLY', target_project_ref: preimage.project_ref,
    captured_on: preimage.captured_on, r10_qualification: 'NOT_ACTIVATED',
    apply_order: ['runtime-20261211 CORE', 'runtime-config-20261211 CONFIG', 'runtime-reference-20261211 REFERENCE',
      'runtime-publication-20261211 forward.sql'],
    rollback_order: ['runtime-publication-20261211 rollback.sql', 'runtime-reference-20261211 rollback.sql',
      'runtime-config-20261211 rollback.sql', 'runtime-20261211 rollback.sql'],
    function: { signature, before_definition_md5: before.definition_md5, before_source_md5: before.source_md5,
      after_definition_md5: after.definition_md5, after_source_md5: after.source_md5, owner: before.owner, acl: before.acl },
    inputs: { ...inputs, [coreManifestPath]: hash(read(coreManifestPath)),
      'scripts/lab/runtime-publication-20261211/behavioral-probe.sql': hash(behavioral) },
    generator_sha256: hash(fs.readFileSync(__filename)),
    core_prerequisites: corePins,
    files: Object.fromEntries(Object.entries(files).map(([name, contents]) => [name,
      { sha256: hash(contents), bytes: Buffer.byteLength(contents) }])),
    proof_scope: 'Native real prepare/accept/draft/evaluator-record/publish/dispatch/replay; controlled model and decision fixtures; no provider/network call.',
    probe_transaction_limit: 'All fixture rows and definitions roll back. PostgreSQL sequence counters can advance during rolled-back native inserts.',
    native_qualification: 'NOT_RUN_BY_GENERATOR',
  };
  fs.writeFileSync(path.join(__dirname, 'manifest.json'), `${JSON.stringify(manifest, null, 2)}\n`);
  return manifest;
}

if (require.main === module) {
  const manifest = build();
  process.stdout.write(`${JSON.stringify({ target: manifest.target_project_ref, files: manifest.files }, null, 2)}\n`);
}
module.exports = { build };
