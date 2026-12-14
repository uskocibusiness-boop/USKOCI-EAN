'use strict';
/**
 * Real Auth, PostgREST, Storage and Edge qualification on a disposable local
 * Supabase stack. This file cannot target a hosted project. The workflow owns
 * stack creation/status verification/disposal; credentials stay outside Git and
 * artifacts. Explicit test policies/source input below are not legal approval
 * or a hosted source certificate. Every external deletion uses the real worker.
 */
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const { spawnSync } = require('node:child_process');
const { PART_BYTES, LARGE_MESSAGE_COUNT, admitExportPartsCohort, exportPartsPreflightSQL, largeExportFixtureSQL,
  prepareExportReady, exportDescriptor, collectExportDocument, readExportPart, assertExportDenied, readExpiredExportGrant, storageObjectAbsent,
  shortenGrantFixtureSQL } = require('./local-http-export.cjs');
const ROOT = path.resolve(__dirname, '../../../..');
const ACTORS = ['requester', 'photo', 'voice', 'outsider', 'retention'];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HASH = /^[0-9a-f]{64}$/;
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const json = value => JSON.stringify(value, null, 2) + '\n';
const demand = (condition, code) => { if (!condition) throw new Error(code); };
const within = (child, parent) => child === parent || child.startsWith(parent + path.sep);
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
let activeRehearsal = null;

// R10 retains an opaque command receipt after erasing its private copies.
// Freeze the one fixture job before closure; do not turn an unexpected leftover
// into an allowed receipt merely because its count is nonzero afterward.
const RETENTION_RECEIPT_PRIVATE_FIELDS = ['source_scope', 'mutation_certificate', 'result', 'updated_at'];
const RETENTION_RECEIPT_METADATA_FIELDS = ['id', 'account_id', 'conversation_id', 'dataset', 'status', 'attempt_id',
  'attempt_number', 'lease_until', 'policy_id', 'policy_sha256', 'source_sha256', 'due_at', 'next_attempt_at',
  'last_code', 'created_at', 'need_id', 'phase'].sort();
const RETENTION_RECEIPT_COLUMNS = [...RETENTION_RECEIPT_METADATA_FIELDS, ...RETENTION_RECEIPT_PRIVATE_FIELDS].sort();
// Only the independently admitted Agreement successor adds these nullable
// references. Unknown columns and predecessor shapes remain fail-closed.
const agreementRetentionScenario = () => activeRehearsal?.exportSuccessor?.scenario === 'r10-agreement-content-candidate';
const retentionReceiptMetadataFields = () => agreementRetentionScenario()
  ? [...RETENTION_RECEIPT_METADATA_FIELDS, 'agreement_id', 'group_id'].sort() : RETENTION_RECEIPT_METADATA_FIELDS;
const retentionReceiptColumns = () => agreementRetentionScenario()
  ? [...RETENTION_RECEIPT_COLUMNS, 'agreement_id', 'group_id'].sort() : RETENTION_RECEIPT_COLUMNS;

function retentionReceiptBaselineSQL(accountId) {
  demand(typeof accountId === 'string' && UUID.test(accountId), 'LOCAL_RETENTION_RECEIPT_ACCOUNT_INVALID');
  return `SELECT jsonb_build_object(
    'jobCount',(SELECT count(*) FROM private.retention_jobs WHERE dataset='NEED_TERMINAL_UNAGREED'),
    'ownedJobCount',(SELECT count(*) FROM private.retention_jobs WHERE dataset='NEED_TERMINAL_UNAGREED' AND account_id=${sql(accountId)}),
    'metadata',(SELECT to_jsonb(j)-ARRAY[${RETENTION_RECEIPT_PRIVATE_FIELDS.map(sql).join(',')}]
      FROM private.retention_jobs j WHERE dataset='NEED_TERMINAL_UNAGREED' AND account_id=${sql(accountId)}));`;
}

function admitRetentionReceiptBaseline(observed, accountId) {
  const row = observed?.metadata;
  demand(observed?.jobCount === 1 && observed.ownedJobCount === 1 && row && typeof row === 'object' && !Array.isArray(row)
    && JSON.stringify(Object.keys(row).sort()) === JSON.stringify(retentionReceiptMetadataFields())
    && ['id', 'account_id', 'need_id', 'attempt_id', 'policy_id'].every(k => typeof row[k] === 'string' && UUID.test(row[k]))
    && row.account_id === accountId && row.conversation_id === null && row.dataset === 'NEED_TERMINAL_UNAGREED'
    && (!agreementRetentionScenario() || (row.agreement_id === null && row.group_id === null))
    && row.status === 'SUCCEEDED' && row.phase === 'RETENTION_END'
    && Number.isInteger(row.attempt_number) && row.attempt_number > 0
    && ['policy_sha256', 'source_sha256'].every(k => typeof row[k] === 'string' && HASH.test(row[k]))
    && ['lease_until', 'due_at', 'created_at'].every(k => typeof row[k] === 'string' && Number.isFinite(Date.parse(row[k])))
    && row.next_attempt_at === null && row.last_code === null,
  'LOCAL_RETENTION_EXPECTED_RECEIPT_NOT_CONFIRMED');
  return Object.freeze({ ...row });
}

function terminalRetentionClosureReadbackSQL(expected) {
  admitRetentionReceiptBaseline({ jobCount: 1, ownedJobCount: 1, metadata: expected }, expected?.account_id);
  return `WITH expected AS (SELECT ${sql(JSON.stringify(expected))}::jsonb AS metadata),
    jobs AS (SELECT * FROM private.retention_jobs WHERE dataset='NEED_TERMINAL_UNAGREED')
    SELECT jsonb_build_object(
      'retentionStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
      'terminalTaskRetentionJobs',(SELECT count(*) FROM jobs),
      'terminalTaskRetentionReceiptShape',jsonb_build_object(
        'knownColumns',(SELECT array_agg(attname::text ORDER BY attname)=ARRAY[${retentionReceiptColumns().map(sql).join(',')}]
          FROM pg_attribute WHERE attrelid='private.retention_jobs'::regclass AND attnum>0 AND NOT attisdropped),
        'expectedMetadataMatches',(SELECT count(*) FROM jobs j,expected e
          WHERE to_jsonb(j)-ARRAY[${RETENTION_RECEIPT_PRIVATE_FIELDS.map(sql).join(',')}]=e.metadata),
        'exactRedactedReceipts',(SELECT count(*) FROM jobs WHERE source_scope IS NULL AND mutation_certificate IS NULL
          AND result='{"erasedBy":"AF-D22"}'::jsonb),
        'canonicalPatchOffenders',(SELECT count(*) FROM jobs j LEFT JOIN private.closure_executions_v5 e
          ON e.account_id=j.account_id AND e.state='CLOSED' WHERE e.account_id IS NULL
          OR private.closure_redaction_patch_v5('private.retention_jobs',to_jsonb(j),j.account_id,e.generation) IS NOT NULL),
        'expectedOwnerClosed',EXISTS(SELECT 1 FROM private.closure_executions_v5 e,expected x
          WHERE e.account_id=(x.metadata->>'account_id')::uuid AND e.state='CLOSED'),
        'expectedNeedAbsent',NOT EXISTS(SELECT 1 FROM public.needs n,expected x WHERE n.id=(x.metadata->>'need_id')::uuid)))`;
}

function assertTerminalRetentionClosureReadback(observed) {
  const shape = observed?.terminalTaskRetentionReceiptShape;
  demand(observed?.retentionStorageActions === 0 && observed.terminalTaskRetentionJobs === 1
    && observed.storageObjects === 0 && shape && typeof shape === 'object' && !Array.isArray(shape)
    && shape.knownColumns === true && shape.expectedMetadataMatches === 1 && shape.exactRedactedReceipts === 1
    && shape.canonicalPatchOffenders === 0 && shape.expectedOwnerClosed === true && shape.expectedNeedAbsent === true,
  'LOCAL_TERMINAL_RETENTION_CLOSURE_RESIDUE');
}


function admitAgreementRetentionReceiptBaseline(observed, photoOwnerId, voiceOwnerId) {
  const rows = observed?.metadata;
  demand(agreementRetentionScenario() && UUID.test(photoOwnerId) && UUID.test(voiceOwnerId) && photoOwnerId !== voiceOwnerId
    && observed?.jobCount === 3 && Array.isArray(rows) && rows.length === 3
    && new Set(rows.map(row => row?.id)).size === 3, 'LOCAL_AGREEMENT_RETENTION_EXPECTED_RECEIPTS_MISSING');
  for (const row of rows) {
    demand(row && typeof row === 'object' && !Array.isArray(row)
      && JSON.stringify(Object.keys(row).sort()) === JSON.stringify(retentionReceiptMetadataFields())
      && ['id', 'account_id', 'attempt_id', 'policy_id'].every(key => typeof row[key] === 'string' && UUID.test(row[key]))
      && row.policy_id === '00000000-0000-4000-8000-00000000fc02'
      && row.conversation_id === null && row.need_id === null && row.dataset === 'AGREEMENT_MESSAGES'
      && row.status === 'SUCCEEDED' && row.phase === 'RETENTION_END'
      && Number.isInteger(row.attempt_number) && row.attempt_number > 0
      && ((UUID.test(row.agreement_id) && row.group_id === null) || (row.agreement_id === null && UUID.test(row.group_id)))
      && ['policy_sha256', 'source_sha256'].every(key => typeof row[key] === 'string' && HASH.test(row[key]))
      && ['lease_until', 'due_at', 'created_at'].every(key => typeof row[key] === 'string' && Number.isFinite(Date.parse(row[key])))
      && row.next_attempt_at === null && row.last_code === null, 'LOCAL_AGREEMENT_RETENTION_EXPECTED_METADATA_INVALID');
  }
  const privateRows = rows.filter(row => row.agreement_id !== null), groupRows = rows.filter(row => row.group_id !== null);
  demand(privateRows.length === 1 && privateRows[0].account_id === photoOwnerId && groupRows.length === 2
    && groupRows[0].group_id === groupRows[1].group_id
    && groupRows.filter(row => row.account_id === photoOwnerId).length === 1
    && groupRows.filter(row => row.account_id === voiceOwnerId).length === 1
    && new Set(rows.map(row => row.policy_sha256)).size === 1, 'LOCAL_AGREEMENT_RETENTION_EXPECTED_OWNERS_INVALID');
  return Object.freeze({ photoOwnerId, voiceOwnerId, metadata: Object.freeze(rows.map(row => Object.freeze({ ...row }))) });
}

function agreementRetentionClosureReadbackSQL(expected) {
  const admitted = admitAgreementRetentionReceiptBaseline({ jobCount: 3, metadata: expected?.metadata },
    expected?.photoOwnerId, expected?.voiceOwnerId);
  return `WITH expected AS (SELECT value AS metadata FROM jsonb_array_elements(${sql(JSON.stringify(admitted.metadata))}::jsonb)),
    jobs AS (SELECT * FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES')
    SELECT jsonb_build_object(
      'agreementContentRetentionJobs',(SELECT count(*) FROM jobs),
      'agreementContentRetentionReceiptShape',jsonb_build_object(
        'expectedMetadataMatches',(SELECT count(*) FROM jobs j,expected e
          WHERE to_jsonb(j)-ARRAY[${RETENTION_RECEIPT_PRIVATE_FIELDS.map(sql).join(',')}]=e.metadata),
        'exactRedactedReceipts',(SELECT count(*) FROM jobs WHERE source_scope IS NULL AND mutation_certificate IS NULL
          AND result='{"erasedBy":"AF-D22"}'::jsonb),
        'canonicalPatchOffenders',(SELECT count(*) FROM jobs j LEFT JOIN private.closure_executions_v5 e
          ON e.account_id=j.account_id AND e.state='CLOSED' WHERE e.account_id IS NULL
          OR private.closure_redaction_patch_v5('private.retention_jobs',to_jsonb(j),j.account_id,e.generation) IS NOT NULL),
        'allExpectedOwnersClosed',NOT EXISTS(SELECT 1 FROM expected x WHERE NOT EXISTS(
          SELECT 1 FROM private.closure_executions_v5 e WHERE e.account_id=(x.metadata->>'account_id')::uuid AND e.state='CLOSED'))))`;
}

function assertAgreementRetentionClosureReadback(observed) {
  const shape = observed?.agreementContentRetentionReceiptShape;
  demand(observed?.retentionStorageActions === 0 && observed.storageObjects === 0
    && observed.agreementContentRetentionJobs === 3 && shape && typeof shape === 'object' && !Array.isArray(shape)
    && shape.expectedMetadataMatches === 3 && shape.exactRedactedReceipts === 3
    && shape.canonicalPatchOffenders === 0 && shape.allExpectedOwnersClosed === true,
  'LOCAL_AGREEMENT_RETENTION_CLOSURE_RESIDUE');
}

function localURL(value, database = false) {
  demand(typeof value === 'string', 'LOCAL_RUNTIME_URL_MISSING');
  // Inspect the original authority too: URL normalizes decimal/hex IP aliases.
  const match = value.match(database
    ? /^(?:postgres|postgresql):\/\/([^/?#]+)\/postgres$/
    : /^http:\/\/([^/?#]+)\/?$/);
  demand(match, 'LOCAL_RUNTIME_LITERAL_LOOPBACK_REQUIRED');
  const authority = database ? match[1].slice(match[1].lastIndexOf('@') + 1) : match[1];
  demand(/^(?:127\.0\.0\.1|localhost|\[::1\])(?::[1-9][0-9]{0,4})?$/.test(authority), 'LOCAL_RUNTIME_LITERAL_LOOPBACK_REQUIRED');
  let url; try { url = new URL(value); } catch { throw new Error('LOCAL_RUNTIME_URL_INVALID'); }
  demand(!url.search && !url.hash && (!url.port || Number(url.port) <= 65535), 'LOCAL_RUNTIME_URL_INVALID');
  if (database) demand(decodeURIComponent(url.username) === 'postgres' && url.pathname === '/postgres' && url.password, 'LOCAL_RUNTIME_POSTGRES_REQUIRED');
  else demand(!url.username && !url.password && url.pathname === '/', 'LOCAL_RUNTIME_API_ORIGIN_REQUIRED');
  return url;
}

function validateRuntime(value, sourceSha) {
  demand(value && value.schemaVersion === 'USKOCI_ISOLATED_LOCAL_RUNTIME_V1', 'LOCAL_RUNTIME_SCHEMA_INVALID');
  demand(typeof value.stackId === 'string' && /^[A-Za-z0-9_-]{1,100}$/.test(value.stackId), 'LOCAL_RUNTIME_STACK_INVALID');
  demand(/^[0-9a-f]{40}$/.test(value.sourceSha) && value.sourceSha === sourceSha, 'LOCAL_RUNTIME_SOURCE_SHA_MISMATCH');
  const api = localURL(value.apiUrl), database = localURL(value.databaseUrl, true);
  for (const [name, role] of [['anonKey', 'anon'], ['serviceRoleKey', 'service_role']]) {
    const key = value[name];
    demand(typeof key === 'string' && key.length >= 32 && key.length <= 4096 && !/\s/.test(key), 'LOCAL_RUNTIME_KEY_INVALID');
    if (key.split('.').length === 3) {
      let claims; try { claims = JSON.parse(Buffer.from(key.split('.')[1], 'base64url')); } catch { throw new Error('LOCAL_RUNTIME_KEY_INVALID'); }
      demand(claims.role === role && !['fvyqqudqvizjrxaflhex', 'leqcwgzvjsxugfgzdmth'].includes(claims.ref), 'LOCAL_RUNTIME_HOSTED_OR_WRONG_ROLE_KEY');
    } else demand(key.startsWith(role === 'anon' ? 'sb_publishable_' : 'sb_secret_'), 'LOCAL_RUNTIME_KEY_KIND_INVALID');
  }
  return { ...value, api, database };
}

function readRuntime(env = process.env) {
  activeRehearsal = null;
  const file = env.USKOCI_LOCAL_RUNTIME_FILE, proof = env.USKOCI_LOCAL_PROOF_DIR;
  demand(file && proof && path.isAbsolute(file) && path.isAbsolute(proof), 'LOCAL_RUNTIME_ABSOLUTE_PATHS_REQUIRED');
  const actual = fs.realpathSync(file), info = fs.statSync(actual);
  demand(info.isFile() && (info.mode & 0o077) === 0 && !within(actual, ROOT), 'LOCAL_RUNTIME_PRIVATE_FILE_REQUIRED');
  fs.mkdirSync(proof, { recursive: true });
  const proofDir = fs.realpathSync(proof);
  demand(!within(actual, proofDir) && !within(proofDir, ROOT), 'LOCAL_RUNTIME_SECRET_ARTIFACT_SEPARATION_REQUIRED');
  const revision = spawnSync('git', ['rev-parse', 'HEAD'], { cwd: ROOT, encoding: 'utf8' });
  demand(revision.status === 0, 'LOCAL_RUNTIME_GIT_SOURCE_UNAVAILABLE');
  const runtime = validateRuntime(JSON.parse(fs.readFileSync(actual, 'utf8')), revision.stdout.trim());
  if (Object.hasOwn(runtime, 'rehearsal')) {
    const { readRehearsalCohort } = require('../../fresh-install-20261211/rehearsal-cohort.cjs');
    activeRehearsal = readRehearsalCohort(runtime, actual, env);
  }
  return { runtime, proofDir };
}

function databaseClient(runtime) {
  const u = runtime.database;
  // Never put a DSN/password/token in argv or a proof. Ignore ambient PG
  // routing/service settings; the validated literal address is authoritative.
  const env = { PATH: process.env.PATH, LANG: 'C.UTF-8', PGHOST: u.hostname.replace(/^\[|\]$/g, ''),
    PGPORT: u.port || '5432', PGDATABASE: 'postgres', PGUSER: 'postgres', PGPASSWORD: decodeURIComponent(u.password),
    PGSSLMODE: 'disable', PGCONNECT_TIMEOUT: '10', PSQL_HISTORY: '/dev/null' };
  return function execute(source) {
    const result = spawnSync(process.env.USKOCI_LOCAL_PSQL || 'psql', ['-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-v', 'VERBOSITY=verbose'],
      { input: source, env, encoding: 'utf8', maxBuffer: 4 * 1024 * 1024, timeout: 180000 });
    if (result.status !== 0 || result.error) {
      const state = (result.stderr || '').match(/ERROR:\s+([A-Z0-9]{5}):/)?.[1];
      const code = (result.stderr || '').match(/ERROR:\s+[A-Z0-9]{5}:\s+([A-Z][A-Z0-9_]{2,100})(?:\s|$)/)?.[1];
      throw new Error('LOCAL_SQL_FAILED' + (state ? '_' + state : '') + (code ? '_' + code : ''));
    }
    return result.stdout.split('\n').filter(line => line.startsWith('{')).map(line => JSON.parse(line));
  };
}

function canonical(value) {
  if (Array.isArray(value)) return value.map(canonical);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key])]));
  return value;
}

function admitCohort(bytes, review, manifest) {
  demand(review?.schemaVersion === 'USKOCI_FRESH_SOURCE_REVIEW_V2'
    && sha(bytes) === review.files?.['runtime-http-cohort.json'], 'LOCAL_QUALIFICATION_COHORT_SOURCE_HASH_MISMATCH');
  const cohort = JSON.parse(bytes.toString('utf8'));
  demand(cohort.schemaVersion === 'USKOCI_FRESH_HTTP_COHORT_V1'
    && cohort.captureSha256 === review.captureSha256 && manifest.input_capture_sha256 === review.captureSha256
    && Array.isArray(cohort.functions) && cohort.functions.length > 0, 'LOCAL_QUALIFICATION_COHORT_PROVENANCE_MISMATCH');
  const objects = new Map(manifest.sections.function_inventory.objects.map(row => [row.identity, row.sha256]));
  const identities = cohort.functions.map(row => `${row.schema}.${row.name}(${row.identity_arguments})`);
  demand(new Set(identities).size === identities.length && cohort.functions.every((row, i) =>
    objects.get(identities[i]) === sha(JSON.stringify(canonical(row)))), 'LOCAL_QUALIFICATION_COHORT_OBJECT_MISMATCH');
  demand(/^OWN_ACCOUNT_V5_[0-9]+$/.test(cohort.syntheticFixture?.projectionVersion)
    && HASH.test(cohort.syntheticFixture.expectedSourceSha256), 'LOCAL_QUALIFICATION_FIXTURE_CONTRACT_INVALID');
  return cohort;
}

function reviewedCohort() {
  if (activeRehearsal) return activeRehearsal.cohort;
  const directory = path.join(ROOT, 'scripts/lab/fresh-install-20261211/source');
  return admitCohort(fs.readFileSync(path.join(directory, 'runtime-http-cohort.json')),
    JSON.parse(fs.readFileSync(path.join(directory, 'reviewed-source.json'), 'utf8')),
    JSON.parse(fs.readFileSync(path.join(directory, 'current-generation-manifest.json'), 'utf8')));
}

function cohortProvenance() {
  return activeRehearsal ? { scope: activeRehearsal.review.scope, captureSha256: activeRehearsal.review.captureSha256,
    cohortSha256: activeRehearsal.review.files['cohort.json'], manifestSha256: activeRehearsal.review.files['manifest.json'],
    baselineQualification: activeRehearsal.review.baselineQualification, hostedApplication: false }
    : { scope: 'CURRENT_LAB_CAPTURE', captureSha256: reviewedCohort().captureSha256 };
}

function cohortAssertionSQL() {
  return `IF EXISTS(SELECT 1 FROM jsonb_array_elements(${sql(JSON.stringify(reviewedCohort().functions))}::jsonb) e
 LEFT JOIN pg_namespace n ON n.nspname=e->>'schema'
 LEFT JOIN pg_proc p ON p.pronamespace=n.oid AND p.proname=e->>'name'
  AND pg_get_function_identity_arguments(p.oid)=e->>'identity_arguments'
 WHERE p.oid IS NULL OR md5(p.prosrc) IS DISTINCT FROM e->>'body_md5'
 OR md5(pg_get_functiondef(p.oid)) IS DISTINCT FROM e->>'pinned_definition_md5'
 OR pg_get_userbyid(p.proowner) IS DISTINCT FROM e->>'owner'
 OR (p.proacl IS NULL) IS DISTINCT FROM (e->>'acl' IS NULL)
 OR ARRAY(SELECT a::text FROM unnest(p.proacl) a ORDER BY a::text)
  IS DISTINCT FROM ARRAY(SELECT a::text FROM unnest((e->>'acl')::aclitem[]) a ORDER BY a::text)
 OR to_jsonb(p.proconfig) IS DISTINCT FROM nullif(e->'settings','null'::jsonb)
 OR p.prosecdef IS DISTINCT FROM (e->>'security_definer')::boolean
 OR p.proisstrict IS DISTINCT FROM (e->>'strict')::boolean
 OR p.provolatile::text IS DISTINCT FROM e->>'volatility')
 THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_COHORT_DRIFT';END IF;`;
}

function localTargetSQL() {
  return `IF current_user<>'postgres' OR current_database()<>'postgres' OR current_setting('server_version_num')::int/10000<>17
 OR inet_server_addr() IS NULL OR inet_server_addr() NOT IN('127.0.0.1'::inet,'::1'::inet)
 THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_WRONG_DATABASE'; END IF;
 IF to_regnamespace('uskoci_lab') IS NOT NULL THEN
  RAISE EXCEPTION 'LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN';
 END IF;`;
}

function initialSQL(retained = false) {
  demand(typeof retained === 'boolean', 'LOCAL_QUALIFICATION_FIXTURE_MODE_INVALID');
  const stateGuard = retained ? `IF EXISTS(SELECT 1 FROM auth.users WHERE deleted_at IS NULL) OR EXISTS(SELECT 1 FROM storage.objects)
 OR (SELECT count(*) FROM auth.users WHERE deleted_at IS NOT NULL)<>${ACTORS.length}
 OR (SELECT count(*) FROM private.closure_executions_v5 WHERE state='CLOSED')<>${ACTORS.length}
 OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED')
 OR NOT EXISTS(SELECT 1 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'
 AND document_kind='PRIVACY' AND version_label='SYNTHETIC-ROLLBACK-20261211' AND is_active)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE document_kind='TERMS' AND is_active)
 OR private.retention_ai_source_ready() IS DISTINCT FROM false
 OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1
 OR NOT EXISTS(SELECT 1 FROM private.closure_erasure_source_v5 WHERE singleton AND sha256=private.closure_source_digest_v5())
 THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_RETAINED_COMPLETED_FIXTURE_REQUIRED';END IF;`
    : `IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects)
 OR EXISTS(SELECT 1 FROM private.retention_policy_sets) OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE is_active)
 OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5) OR private.retention_ai_source_ready() IS DISTINCT FROM false
 THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_EMPTY_UNBOUND_STACK_REQUIRED';END IF;`;
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $local_target$ BEGIN
 ${localTargetSQL()}
 ${stateGuard}
 IF (SELECT count(*) FROM private.closure_dataset_catalog_v5)<>15
 OR NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='MEDIA_OBJECTS' AND 'private.group_media_uploads_v5'=ANY(relations))
 OR NOT EXISTS(SELECT 1 FROM private.closure_dataset_catalog_v5 WHERE data_class='AI_VOLATILE'
 AND ARRAY['private.ai_confirmed_pin_pending','private.ai_confirmed_pin_results']::text[] <@ relations)
 THEN RAISE EXCEPTION 'LOCAL_QUALIFICATION_CURRENT_REFERENCE_SEED_REQUIRED';END IF;
 ${cohortAssertionSQL()}
END $local_target$;
SELECT jsonb_build_object('sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5(),
 'originalReadinessDefinition',pg_get_functiondef('private.retention_ai_source_ready()'::regprocedure),
 'catalogDatasets',jsonb_array_length(private.data_export_dataset_catalog()),'postgresVersion',current_setting('server_version'));
ROLLBACK;`;
}

function replaceExactly(source, previous, current, count, code) {
  demand(source.split(previous).length - 1 === count, code);
  return source.replaceAll(previous, current);
}

function qualificationInputSQL(retained = false) {
  demand(typeof retained === 'boolean', 'LOCAL_QUALIFICATION_FIXTURE_MODE_INVALID');
  const contract = reviewedCohort().syntheticFixture;
  let policy = fs.readFileSync(path.join(__dirname, '../policy-probe.sql'), 'utf8');
  let original = fs.readFileSync(path.join(__dirname, 'technical-fixture.sql'), 'utf8');
  demand(sha(policy) === contract.policyTemplateSha256 && sha(original) === contract.technicalTemplateSha256,
    'LOCAL_QUALIFICATION_FIXTURE_TEMPLATE_DRIFT');
  // These historical rollback templates stay immutable. Only their obsolete
  // projection label and exact historical digest operand are adapted to the
  // independently captured current source; all validation and negative controls
  // are retained. The resulting input is admitted only on the owned local stack.
  policy = replaceExactly(policy, 'OWN_ACCOUNT_V5_19', contract.projectionVersion, 1, 'LOCAL_POLICY_PROJECTION_TEMPLATE_CHANGED');
  original = replaceExactly(original, '0201a7ccf74a3a5d0ed397d714392881af6ea1056b42f549097f9d3ecd9a4acb',
    contract.expectedSourceSha256, 2, 'LOCAL_TECHNICAL_SOURCE_TEMPLATE_CHANGED');
  if (retained) {
    // The preceding media lifecycle already committed these explicitly
    // synthetic policies/source rows. Reopen the same exact-source predicate
    // for a new local behavior scope without rewriting any retained binding.
    policy = '';
    original = replaceExactly(original, 'OR EXISTS(SELECT 1 FROM private.closure_erasure_source_v5)',
      'OR (SELECT count(*) FROM private.closure_erasure_source_v5)<>1\n OR NOT EXISTS(SELECT 1 FROM private.closure_erasure_source_v5 WHERE singleton AND sha256=s)',
      1, 'LOCAL_RETAINED_SOURCE_PRECONDITION_TEMPLATE_CHANGED');
    original = replaceExactly(original, 'INSERT INTO private.closure_erasure_source_v5(singleton,sha256) VALUES(true,s);',
      '-- Retain the already checked synthetic source row without modification.',
      1, 'LOCAL_RETAINED_SOURCE_INSERT_TEMPLATE_CHANGED');
  }
  const split = original.indexOf('-- Prepared by real AI pin RPCs.');
  demand(split > 0, 'LOCAL_QUALIFICATION_TECHNICAL_FIXTURE_BOUNDARY_MISSING');
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $local_fixture$ BEGIN ${localTargetSQL()} ${cohortAssertionSQL()} END $local_fixture$;
${policy}\n${original.slice(0, split)}
SELECT jsonb_build_object('qualificationInput',true,'hostedActivation',false,'legalApproval',false,
 'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5(),
 'exportBinding',private.data_export_policy_binding() IS NOT NULL,'erasureBinding',private.closure_erasure_binding_v5() IS NOT NULL);
COMMIT;`;
}

function restorationSQL(input) {
  const cohort = reviewedCohort();
  const readiness = cohort.functions.find(row => row.schema === 'private' && row.name === 'retention_ai_source_ready' && row.identity_arguments === '');
  demand(readiness && typeof input?.definition === 'string'
    && crypto.createHash('md5').update(input.definition).digest('hex') === readiness.pinned_definition_md5
    && HASH.test(input.sourceSha256) && HASH.test(input.erasureSha256), 'LOCAL_RESTORE_ORIGINAL_DEFINITION_MISMATCH');
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $restore_source$ BEGIN
 ${localTargetSQL()}
 EXECUTE ${sql(input.definition)};
 ${cohortAssertionSQL()}
 IF private.retention_ai_source_ready() IS DISTINCT FROM false
 OR private.closure_source_digest_v5() IS DISTINCT FROM ${sql(input.sourceSha256)}
 OR private.closure_erasure_program_digest_v5() IS DISTINCT FROM ${sql(input.erasureSha256)}
 THEN RAISE EXCEPTION 'LOCAL_ORIGINAL_SOURCE_NOT_RESTORED';END IF;
END $restore_source$;
SELECT jsonb_build_object('status','LOCAL_APPLICATION_SOURCE_RESTORED',
 'cohortFunctions',${cohort.functions.length},'retentionAiSourceReady',private.retention_ai_source_ready(),
 'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5());
COMMIT;`;
}

function businessSQL(actors, needId) {
  const source = fs.readFileSync(path.join(ROOT, 'scripts/lab/group-media-20261211/behavioral-probe.sql'), 'utf8');
  const start = source.indexOf('INSERT INTO public.needs('), end = source.indexOf("INSERT INTO group_media_probe VALUES('a1'");
  demand(start >= 0 && end > start, 'LOCAL_GROUP_FIXTURE_SOURCE_MISSING');
  let fragment = source.slice(start, end).replace("'executionScope','REMOTE');", "'executionScope','REMOTE','scope_note','');");
  for (let i = 0; i < ACTORS.length; i++) fragment = fragment.replaceAll(`00000000-0000-4000-8000-00000000bb0${i + 1}`, actors[ACTORS[i]].id);
  fragment = fragment.replaceAll('00000000-0000-4000-8000-00000000bb20', needId);
  const helper = fragment.slice(fragment.indexOf('CREATE FUNCTION pg_temp.group_media_add_member'));
  return { helper, source: `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
SELECT set_config('request.jwt.claims','{}',true);
${fragment}
CREATE TEMP TABLE local_media_context(name text PRIMARY KEY,id uuid NOT NULL);
INSERT INTO local_media_context VALUES('privateAgreement',pg_temp.group_media_add_member(${sql(actors.photo.id)},2)),
 ('secondAgreement',pg_temp.group_media_add_member(${sql(actors.voice.id)},1));
SET CONSTRAINTS ALL IMMEDIATE;
SELECT jsonb_build_object('needId',${sql(needId)},'groupId',(SELECT id FROM private.group_conversations_v5 WHERE need_id=${sql(needId)}),
 'privateAgreementId',(SELECT id FROM local_media_context WHERE name='privateAgreement'),
 'secondAgreementId',(SELECT id FROM local_media_context WHERE name='secondAgreement'));
COMMIT;` };
}

function wi23SQL(actors) {
  demand(UUID.test(actors?.requester?.id) && UUID.test(actors?.photo?.id), 'LOCAL_WI23_ACTOR_IDS_INVALID');
  const source = fs.readFileSync(path.join(ROOT, 'scripts/lab/scenarios/wi23_direct_service_rollback.sql'), 'utf8');
  const categoryStart = source.indexOf('CREATE TEMP TABLE wi23_category AS');
  const accountsStart = source.indexOf('INSERT INTO auth.users(', categoryStart);
  const needStart = source.indexOf('INSERT INTO public.needs(', accountsStart);
  const seedEnd = source.indexOf('SET LOCAL session_replication_role = origin;', needStart);
  demand(categoryStart >= 0 && accountsStart > categoryStart && needStart > accountsStart && seedEnd > needStart,
    'LOCAL_WI23_CANONICAL_FIXTURE_BOUNDARY_MISSING');
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
SET LOCAL session_replication_role=replica;
CREATE TEMP TABLE wi23_ids(k text PRIMARY KEY, v uuid NOT NULL);
INSERT INTO wi23_ids VALUES ('requester',${sql(actors.requester.id)}),('worker',${sql(actors.photo.id)}),
 ('requester_profile',(SELECT id FROM public.app_profiles WHERE account_id=${sql(actors.requester.id)} AND kind='REQUESTER')),
 ('worker_profile',(SELECT id FROM public.app_profiles WHERE account_id=${sql(actors.photo.id)} AND kind='WORKER'));
INSERT INTO wi23_ids SELECT k,gen_random_uuid() FROM unnest(ARRAY['need','application','need_review','need_key']) k;
CREATE FUNCTION pg_temp.wi23_id(k text) RETURNS uuid LANGUAGE sql AS $$
 SELECT v FROM wi23_ids WHERE wi23_ids.k=$1 $$;
-- The canonical WI-23 application fixture has an ACTIVE worker. Real Auth
-- registration starts its worker profile in DRAFT; this isolated SQL seed
-- supplies the already-submitted application state without replaying the
-- entire application admission flow.
UPDATE public.app_profiles SET profile_status='ACTIVE'
 WHERE id=pg_temp.wi23_id('worker_profile') AND account_id=pg_temp.wi23_id('worker')
  AND kind='WORKER' AND profile_status='DRAFT';
${source.slice(categoryStart, accountsStart)}
${source.slice(needStart, seedEnd)}
SET LOCAL session_replication_role=origin;
SELECT jsonb_build_object('needId',pg_temp.wi23_id('need'),'applicationId',pg_temp.wi23_id('application'),
 'workerProfileId',pg_temp.wi23_id('worker_profile'),'categoryId',c.id,'serviceLabel',c.label,
 'workerActive',(SELECT profile_status='ACTIVE' FROM public.app_profiles WHERE id=pg_temp.wi23_id('worker_profile')),
 'scopeAdmitted',private.taxonomy_need_scope_admitted_v2(pg_temp.wi23_id('need'),'REMOTE')) FROM wi23_category c;
COMMIT;`;
}

function png() {
  const crc = bytes => { let c = 0xffffffff; for (const x of bytes) { c ^= x; for (let n = 0; n < 8; n++) c = (c >>> 1) ^ ((c & 1) ? 0xedb88320 : 0); } return (c ^ 0xffffffff) >>> 0; };
  const chunk = (name, data) => { const type = Buffer.from(name), head = Buffer.alloc(4), tail = Buffer.alloc(4); head.writeUInt32BE(data.length); tail.writeUInt32BE(crc(Buffer.concat([type, data]))); return Buffer.concat([head, type, data, tail]); };
  const header = Buffer.alloc(13); header.writeUInt32BE(24, 0); header.writeUInt32BE(24, 4); header[8] = 8; header[9] = 2;
  const rows = Buffer.alloc(24 * 73); for (let y = 0; y < 24; y++) for (let x = 0; x < 24; x++) { const k = y * 73 + 1 + x * 3; rows[k] = 26; rows[k + 1] = 138; rows[k + 2] = 86; }
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', header), chunk('IDAT', zlib.deflateSync(rows)), chunk('IEND', Buffer.alloc(0))]);
}

async function run() {
  const { runtime, proofDir } = readRuntime();
  const execute = databaseClient(runtime), actors = {}, sessions = new Map();
  const evidence = { schemaVersion: 'USKOCI_LOCAL_HTTP_LIFECYCLE_PROOF_V1', status: 'RUNNING', sourceSha: runtime.sourceSha,
    stackId: runtime.stackId, startedAt: new Date().toISOString(), steps: [], sourceFiles: {}, cohortLineage: cohortProvenance(),
    boundaries: { isolatedLocalRuntime: true, hostedMutation: false, physicalPhone: false, externalProviderCalls: false,
      syntheticPolicyInput: true, syntheticSourceInput: true, legalApproval: false, hostedR10Certificate: false,
      authRowsCreatedByAdminHTTP: true, storageObjectsCreatedAndDeletedByHTTP: true,
      applicationSourceUnmodifiedByFixture: false, applicationSourceRestoredAfterFixture: false } };
  for (const file of ['supabase/functions/uskoci-media/index.ts', 'supabase/functions/uskoci-account-closure-worker/closure.ts',
    'supabase/functions/uskoci-data-export-worker/index.ts', 'supabase/functions/uskoci-data-export-download/index.ts',
    'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs', 'scripts/lab/fresh-install-20261211/local-config-probe/index.ts',
    'scripts/lab/final-runtime-20261211/lifecycle/local-http-export.cjs',
    'scripts/lab/fresh-install-20261211/rehearsal-cohort.cjs',
    'scripts/lab/export-parts-20261213/manifest.json', 'scripts/lab/export-parts-20261213/definitions.sql',
    'scripts/lab/export-parts-20261213/preimage.json',
    'scripts/lab/fresh-install-20261211/source/runtime-http-cohort.json',
    'scripts/lab/final-runtime-20261211/policy-probe.sql',
    'scripts/lab/final-runtime-20261211/lifecycle/technical-fixture.sql',
    'scripts/lab/scenarios/wi23_direct_service_rollback.sql',
    ...(agreementRetentionScenario() ? [
      'scripts/lab/r10-agreement-content-20261214/native-rehearsal/local-http-agreement-retention.cjs',
      'supabase/functions/uskoci-account-closure-worker/index.ts',
      'supabase/functions/uskoci-account-closure-worker/retention.ts',
    ] : [])]) evidence.sourceFiles[file] = sha(fs.readFileSync(path.join(ROOT, file)));
  const save = () => fs.writeFileSync(path.join(proofDir, 'local-http-lifecycle.json'), json(evidence));
  let phase = 'preflight', restorationInput = null, terminalRetentionExpected = null, agreementRetentionExpected = null, completed = false;
  const record = (name, detail = {}) => { evidence.steps.push({ name, status: 'PASS', ...detail, at: new Date().toISOString() }); save(); console.log(json({ localQualificationStep: name, status: 'PASS' }).trim()); };
  async function request(actor, endpoint, { body, binary = false, method = 'POST', headers = {}, statuses = [200], service = false } = {}) {
    demand(endpoint.startsWith('/') && !endpoint.startsWith('//') && !endpoint.includes('..'), 'LOCAL_HTTP_ENDPOINT_INVALID');
    const key = service ? runtime.serviceRoleKey : runtime.anonKey;
    const auth = service ? (key.startsWith('sb_') ? {} : { Authorization: 'Bearer ' + key })
      : actor ? { Authorization: 'Bearer ' + sessions.get(actor).accessToken } : {};
    const init = { method, headers: { apikey: key, ...auth, ...headers }, redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(60000) };
    if (body !== undefined) { init.body = binary ? body : JSON.stringify(body); if (!binary) init.headers['Content-Type'] = 'application/json'; }
    const response = await fetch(runtime.api.origin + endpoint, init);
    if (!statuses.includes(response.status)) {
      // Only a finite code is saved. Error descriptions may contain input data.
      let code; try { const r = await response.json(); code = typeof r.code === 'string' && /^[A-Z0-9_]{1,80}$/.test(r.code) ? r.code : undefined; } catch { /* no raw payload */ }
      throw new Error('LOCAL_HTTP_STATUS_' + response.status + (code ? '_' + code : ''));
    }
    return response;
  }
  const rpc = async (actor, name, args, options = {}) => {
    const response = await request(actor, '/rest/v1/rpc/' + name, { body: args, statuses: [200, 204], ...options });
    return response.status === 204 ? null : response.json();
  };
  const media = (actor, operation, body, options = {}) => request(actor, '/functions/v1/uskoci-media', { body, ...options, headers: { 'x-media-operation': operation, ...options.headers } });
  const serviceRPC = (name, args) => rpc(null, name, args, { service: true });
  async function denied(actor, endpoint, options = {}) {
    const r = await request(actor, endpoint, { ...options, statuses: [400, 401, 403, 404, 409] });
    demand(!r.ok, 'LOCAL_HTTP_FOREIGN_AUTHORITY_ACCEPTED'); await r.body?.cancel(); return r.status;
  }
  save();
  try {
    // Refuse before any Edge/fixture request when the reviewed capture still
    // describes the old single-object contract. Never project metadata into it.
    admitExportPartsCohort(reviewedCohort(), activeRehearsal?.exportSuccessor);
    const configuration = await (await request(null, '/functions/v1/uskoci-local-config-probe', { service: true, body: {} })).json();
    const readback = { urlKind: ['kong8000', 'stackGateway', 'loopback', 'https'].includes(configuration?.urlKind) ? configuration.urlKind : 'invalid',
      urlShape: configuration?.urlShape && typeof configuration.urlShape === 'object' ? {
        scheme: ['http', 'https', 'other', 'missing'].includes(configuration.urlShape.scheme) ? configuration.urlShape.scheme : 'other',
        hostClass: ['kong', 'loopback', 'other', 'missing'].includes(configuration.urlShape.hostClass) ? configuration.urlShape.hostClass : 'other',
        host: typeof configuration.urlShape.host === 'string' && /^[A-Za-z0-9_.-]{1,120}$/.test(configuration.urlShape.host) ? configuration.urlShape.host : 'nonliteral',
        portClass: ['8000', 'default', 'other', 'missing'].includes(configuration.urlShape.portClass) ? configuration.urlShape.portClass : 'other',
        port: typeof configuration.urlShape.port === 'string' && /^(?:[0-9]{1,5}|default)$/.test(configuration.urlShape.port) ? configuration.urlShape.port : 'other',
        rootPath: configuration.urlShape.rootPath === true, noCredentials: configuration.urlShape.noCredentials === true,
        noQuery: configuration.urlShape.noQuery === true } : null,
      publishableUsable: configuration?.publishableUsable === true, serviceUsable: configuration?.serviceUsable === true,
      modernPublishablePresent: configuration?.modernPublishablePresent === true, modernServicePresent: configuration?.modernServicePresent === true,
      legacyEnabled: ['unset', 'true', 'false'].includes(configuration?.legacyEnabled) ? configuration.legacyEnabled : 'other' };
    record('isolatedEdgeConfigReadback', readback);
    demand(configuration && ['kong8000', 'stackGateway', 'loopback', 'https'].includes(configuration.urlKind)
      && typeof configuration.publishableUsable === 'boolean' && typeof configuration.serviceUsable === 'boolean',
    'LOCAL_EDGE_CONFIG_PROBE_INVALID');
    record('isolatedEdgeConfigReadback', configuration);
    const { originalReadinessDefinition, ...preflight } = execute(initialSQL()).at(-1) || {};
    demand(preflight && HASH.test(preflight.sourceSha256) && HASH.test(preflight.erasureSha256), 'LOCAL_SOURCE_DIGEST_UNAVAILABLE');
    restorationInput = { definition: originalReadinessDefinition,
      sourceSha256: preflight.sourceSha256, erasureSha256: preflight.erasureSha256 };
    // Validate the exact original definition before the cross-request fixture
    // can change it. The definition stays in memory, outside proof artifacts.
    restorationSQL(restorationInput);
    record('nativeCurrentCohortAndEmptyLocalStack', preflight);
    const partsPreflight = execute(exportPartsPreflightSQL(localTargetSQL())).at(-1);
    demand(partsPreflight?.partBytes === PART_BYTES && partsPreflight.candidateRoutines === 29,
      'LOCAL_EXPORT_PARTS_PREFLIGHT_MISSING');
    record('nativeCapturedMultipartExportContract', partsPreflight);
    phase = 'explicit_isolated_qualification_input';
    const input = execute(qualificationInputSQL()).at(-1);
    demand(input?.exportBinding === true && input?.erasureBinding === true, 'LOCAL_QUALIFICATION_INPUT_REJECTED');
    record('explicitDisposablePolicyAndExactSourceInput', input);

    phase = 'real_auth';
    // A missing 18+ statement must fail before any application identity exists.
    const noAdult = await request(null, '/auth/v1/admin/users', { service: true, statuses: [400, 422, 500],
      body: { email: `local-unattested-${crypto.randomUUID()}@uskoci.invalid`, password: crypto.randomBytes(32).toString('base64url'), email_confirm: true, user_metadata: { full_name: 'Local denied registration' } } });
    await noAdult.body?.cancel();
    const rejected = execute("SELECT jsonb_build_object('users',(SELECT count(*) FROM auth.users),'accounts',(SELECT count(*) FROM public.app_accounts));").at(-1);
    demand(rejected.users === 0 && rejected.accounts === 0, 'LOCAL_AGE_REJECTION_LEFT_IDENTITY');
    record('realAuthRejectsMissingAdultDeclaration');
    for (const name of ACTORS) {
      const actor = { email: `local-${name}-${crypto.randomUUID()}@uskoci.invalid`, password: crypto.randomBytes(32).toString('base64url') };
      const created = await (await request(null, '/auth/v1/admin/users', { service: true, statuses: [200, 201],
        body: { email: actor.email, password: actor.password, email_confirm: true, user_metadata: { full_name: 'Local qualification ' + name, adult_self_attested_v1: true } } })).json();
      demand(UUID.test(created.id), 'LOCAL_AUTH_CREATED_ID_INVALID'); actor.id = created.id; actors[name] = actor;
      const signed = await (await request(null, '/auth/v1/token?grant_type=password', { body: { email: actor.email, password: actor.password } })).json();
      demand(signed.user?.id === actor.id && typeof signed.access_token === 'string' && typeof signed.refresh_token === 'string', 'LOCAL_AUTH_PASSWORD_SIGN_IN_FAILED');
      const claims = JSON.parse(Buffer.from(signed.access_token.split('.')[1], 'base64url'));
      demand(claims.sub === actor.id && claims.role === 'authenticated' && UUID.test(claims.session_id), 'LOCAL_AUTH_SESSION_CONTEXT_INVALID');
      sessions.set(name, { accessToken: signed.access_token, refreshToken: signed.refresh_token, sessionId: claims.session_id });
      const user = await (await request(name, '/auth/v1/user', { method: 'GET' })).json(); demand(user.id === actor.id, 'LOCAL_AUTH_LIVE_USER_MISMATCH');
      record('realConfirmedPasswordSignIn', { actor: name });
    }
    const beforeSignOut = await rpc('outsider', 'rpc_get_data_export_status', {});
    demand(beforeSignOut.hasRequest === false, 'LOCAL_SESSION_GUARD_BASELINE_UNAVAILABLE');
    const signOut = await request('outsider', '/auth/v1/logout?scope=local', { statuses: [200, 204] }); await signOut.body?.cancel();
    const endedSession = await request('outsider', '/rest/v1/rpc/rpc_get_data_export_status', { body: {}, statuses: [401, 403] }); await endedSession.body?.cancel();
    const signedAgain = await (await request(null, '/auth/v1/token?grant_type=password', { body: { email: actors.outsider.email, password: actors.outsider.password } })).json();
    const againClaims = JSON.parse(Buffer.from(signedAgain.access_token.split('.')[1], 'base64url'));
    demand(signedAgain.user?.id === actors.outsider.id && UUID.test(againClaims.session_id)
      && againClaims.session_id !== sessions.get('outsider').sessionId, 'LOCAL_AUTH_RELOGIN_SESSION_INVALID');
    sessions.set('outsider', { accessToken: signedAgain.access_token, refreshToken: signedAgain.refresh_token, sessionId: againClaims.session_id });
    demand((await rpc('outsider', 'rpc_get_data_export_status', {})).hasRequest === false, 'LOCAL_AUTH_RELOGIN_NOT_ADMITTED');
    record('realSignOutRevokesPostgrestSessionAndReloginRestoresIt');
    // WI-23 transport preflight: these are real authenticated PostgREST calls
    // with the current exact 10-argument signature. This fixture has no
    // submitted OFFER/signed application snapshot yet, so this first check
    // can claim only the denied transport boundary.
    phase = 'wi23_http_transport';
    const directAddApplicationId = crypto.randomUUID();
    const directAddProfile = execute(`SELECT jsonb_build_object('id',id) FROM public.app_profiles
      WHERE account_id=${sql(actors.photo.id)} AND kind='WORKER';`).at(-1);
    demand(UUID.test(directAddProfile?.id), 'LOCAL_WI23_WORKER_PROFILE_MISSING');
    const beforeDirectAdd = execute(`SELECT jsonb_build_object('sessions',(SELECT count(*) FROM private.worker_ai_sessions),
      'reviews',(SELECT count(*) FROM private.worker_ai_reviews),'saves',(SELECT count(*) FROM private.worker_ai_saves));`).at(-1);
    const prepareDenied = await (await request('photo', '/rest/v1/rpc/rpc_worker_service_from_application', {
      body: { p_expected_user_id: actors.photo.id, p_application_id: directAddApplicationId,
        p_worker_profile_id: directAddProfile.id, p_expected_application_version: 1, p_prepare: true,
        p_execution_modes: ['REMOTE'], p_provider_capacity: 'PRIVATE', p_expected_capacity_revision: 0,
        p_expected_category_id: crypto.randomUUID(), p_expected_service_label: 'Sintetička usluga' }, statuses: [403] })).json();
    demand(prepareDenied.code === '42501' && prepareDenied.message === 'APPLICATION_SERVICE_DENIED',
      'LOCAL_WI23_TEN_ARG_HTTP_ROUTE_OR_OWNERSHIP_INVALID');
    const saveDenied = await (await request('photo', '/rest/v1/rpc/rpc_save_worker_ai_review', {
      body: { p_review_id: crypto.randomUUID(), p_displayed_digest: '0'.repeat(64),
        p_client_request_id: directAddApplicationId }, statuses: [403] })).json();
    demand(saveDenied.code === '42501' && saveDenied.message === 'WORKER_AI_DENIED',
      'LOCAL_WI23_SAVE_HTTP_ROUTE_OR_REVIEW_OWNERSHIP_INVALID');
    const afterDirectAdd = execute(`SELECT jsonb_build_object('sessions',(SELECT count(*) FROM private.worker_ai_sessions),
      'reviews',(SELECT count(*) FROM private.worker_ai_reviews),'saves',(SELECT count(*) FROM private.worker_ai_saves));`).at(-1);
    demand(JSON.stringify(afterDirectAdd) === JSON.stringify(beforeDirectAdd), 'LOCAL_WI23_DENIED_HTTP_MUTATED_REVIEW_STATE');
    record('wi23AuthenticatedTenArgPrepareAndSaveDenialTransport', {
      prepareSqlstate: prepareDenied.code, saveSqlstate: saveDenied.code,
      reviewStateUnchanged: true, positivePrepareSaveQualified: false });
    phase = 'wi23_http_prepare_save';
    const direct = execute(wi23SQL(actors)).at(-1);
    const directShape = [UUID.test(direct?.needId), UUID.test(direct?.applicationId),
      UUID.test(direct?.workerProfileId), UUID.test(direct?.categoryId),
      typeof direct?.serviceLabel === 'string', direct?.workerActive === true,
      direct?.scopeAdmitted === true];
    demand(directShape.every(Boolean), 'LOCAL_WI23_SYNTHETIC_APPLICATION_INVALID_'
      + directShape.map(value => value ? '1' : '0').join(''));
    const forMeRequest = { mode: 'PAGE', filter: { text: '', price: 'all', where: 'any', places: 1,
      when: 'any', dates: null, place: null, forMe: true }, anchor: null, scope: { kind: 'ALL' }, limit: 50, after: null };
    const forMeBefore = await rpc('photo', 'rpc_discovery_v1', { p_request: forMeRequest });
    demand(forMeBefore?.mode === 'PAGE' && Array.isArray(forMeBefore.items)
      && !forMeBefore.items.some(item => item.id === direct.needId), 'LOCAL_WI23_FOR_ME_PRE_SAVE_UNEXPECTED');
    const directPrepared = await rpc('photo', 'rpc_worker_service_from_application', {
      p_expected_user_id: actors.photo.id, p_application_id: direct.applicationId,
      p_worker_profile_id: direct.workerProfileId, p_expected_application_version: 1, p_prepare: true,
      p_execution_modes: ['REMOTE'], p_provider_capacity: 'PRIVATE', p_expected_capacity_revision: 1,
      p_expected_category_id: direct.categoryId, p_expected_service_label: direct.serviceLabel });
    demand(directPrepared?.state === 'READY' && UUID.test(directPrepared.review?.reviewId)
      && HASH.test(directPrepared.review?.displayedContentDigest)
      && directPrepared.review?.applicationServiceSource?.applicationId === direct.applicationId
      && directPrepared.review?.classificationCatalogSchema === 'CATALOG_TREE_V2', 'LOCAL_WI23_PREPARE_HTTP_INVALID');
    const directSaved = await rpc('photo', 'rpc_save_worker_ai_review', {
      p_review_id: directPrepared.review.reviewId, p_displayed_digest: directPrepared.review.displayedContentDigest,
      p_client_request_id: direct.applicationId });
    demand(directSaved?.saved === true && directSaved?.authoritative === true, 'LOCAL_WI23_SIGNED_SAVE_HTTP_INVALID');
    const observed = await rpc('photo', 'rpc_worker_service_from_application', {
      p_expected_user_id: actors.photo.id, p_application_id: direct.applicationId,
      p_worker_profile_id: direct.workerProfileId, p_expected_application_version: 1, p_prepare: false,
      p_execution_modes: [], p_provider_capacity: null, p_expected_capacity_revision: null,
      p_expected_category_id: null, p_expected_service_label: null });
    demand(observed?.state === 'CONFIRMED' && observed.review?.reviewId === directPrepared.review.reviewId,
      'LOCAL_WI23_CONFIRMED_READBACK_HTTP_INVALID');
    const profileRows = await (await request('photo', '/rest/v1/app_profiles?account_id=eq.' + actors.photo.id
      + '&kind=eq.WORKER&select=id,skills,profile_status', { method: 'GET' })).json();
    demand(Array.isArray(profileRows) && profileRows.length === 1 && profileRows[0].id === direct.workerProfileId
      && profileRows[0].profile_status === 'ACTIVE' && Array.isArray(profileRows[0].skills)
      && profileRows[0].skills.includes(direct.serviceLabel),
    'LOCAL_WI23_PROFILE_HTTP_READBACK_INVALID');
    const forMeAfter = await rpc('photo', 'rpc_discovery_v1', { p_request: forMeRequest });
    demand(forMeAfter?.mode === 'PAGE' && Array.isArray(forMeAfter.items)
      && forMeAfter.items.some(item => item.id === direct.needId), 'LOCAL_WI23_FOR_ME_HTTP_READBACK_INVALID');
    const binding = execute(`SELECT jsonb_build_object('boundV2',EXISTS(SELECT 1 FROM private.work_taxonomy_worker_bindings_v1
      WHERE owner_account_id=${sql(actors.photo.id)} AND profile_id=${sql(direct.workerProfileId)}
      AND source_review_id=${sql(directPrepared.review.reviewId)} AND result->>'status'='BOUND_WORKER_SERVICES_V2'));`).at(-1);
    demand(binding?.boundV2 === true, 'LOCAL_WI23_V2_BINDING_MISSING');
    record('wi23AuthenticatedPrepareSignedSaveProfileAndForMeReadback', {
      prepareState: directPrepared.state, saveAuthoritative: true, readbackState: observed.state,
      profileSkillAdded: true, boundV2: true, forMeBefore: false, forMeAfter: true });
    phase = 'business_fixture';
    const business = businessSQL(actors, crypto.randomUUID()), context = execute(business.source).at(-1);
    demand(context && ['needId', 'groupId', 'privateAgreementId', 'secondAgreementId'].every(k => UUID.test(context[k])), 'LOCAL_GROUP_CONTEXT_INVALID');
    record('nativeBoundAgreementFixture', { workerAccounts: 2, declaredSlots: 3, activationUnitsMatchSlots: true });

    phase = 'media_http';
    const voice = fs.readFileSync(path.join(ROOT, 'scripts/fixtures/voice-m4a/v5_android_mdta_synthetic.m4a')), photo = png(), assets = [];
    for (const kind of ['PHOTO', 'VOICE']) {
      const name = kind === 'PHOTO' ? 'photo' : 'voice', bytes = kind === 'PHOTO' ? photo : voice, key = crypto.randomUUID();
      const headers = { 'x-media-target': context.groupId, 'x-media-request-id': key, 'x-media-scope': kind, 'Content-Type': kind === 'PHOTO' ? 'image/png' : 'audio/mp4' };
      // Deliberately discard the first committed HTTP response. Reconciliation
      // uses the same command; this is not described as a physical network loss.
      const first = await media(name, 'group-media-upload', bytes, { binary: true, headers }); await first.body?.cancel();
      const receipt = await (await media(name, 'group-media-upload', bytes, { binary: true, headers })).json();
      demand(receipt.state === 'READY' && receipt.kind === kind && receipt.groupId === context.groupId, 'LOCAL_GROUP_UPLOAD_REPLAY_NOT_READY');
      const sent = await rpc(name, 'rpc_send_group_media_message_v5', { p_expected_user_id: actors[name].id, p_group_id: context.groupId, p_client_request_id: key, p_body: '', p_media_asset_id: receipt.assetId });
      const repeated = await rpc(name, 'rpc_send_group_media_message_v5', { p_expected_user_id: actors[name].id, p_group_id: context.groupId, p_client_request_id: key, p_body: '', p_media_asset_id: receipt.assetId });
      demand(sent.authoritative === true && sent.mediaAssetId === receipt.assetId && UUID.test(sent.messageId) && repeated.messageId === sent.messageId && repeated.idempotentReplay === true, 'LOCAL_GROUP_SEND_REPLAY_FAILED');
      const target = { groupId: context.groupId, messageId: sent.messageId, assetId: receipt.assetId };
      const own = Buffer.from(await (await media(name, 'group-media-read', target)).arrayBuffer());
      const peer = Buffer.from(await (await media('requester', 'group-media-read', target)).arrayBuffer());
      demand(own.length === receipt.media.byteSize && sha(own) === sha(peer) && (kind !== 'VOICE' || sha(own) === sha(voice)), 'LOCAL_GROUP_BINARY_ROUNDTRIP_FAILED');
      await denied('outsider', '/functions/v1/uskoci-media', { headers: { 'x-media-operation': 'group-media-read' }, body: target });
      const stored = execute(`SELECT jsonb_build_object('path',storage_path,'bucket',CASE kind WHEN 'PHOTO' THEN 'profile-media' ELSE 'agreement-voice' END,
        'matchingRows',(SELECT count(*) FROM private.group_media_uploads_v5 WHERE account_id=${sql(actors[name].id)} AND client_request_id=${sql(key)}))
        FROM private.group_media_uploads_v5 WHERE id=${sql(receipt.assetId)};`).at(-1);
      demand(stored.matchingRows === 1 && typeof stored.path === 'string', 'LOCAL_GROUP_REPLAY_DUPLICATED_UPLOAD');
      await denied(name, `/storage/v1/object/${stored.bucket}/${stored.path}`, { method: 'GET' });
      await denied(name, `/storage/v1/object/sign/${stored.bucket}/${stored.path}`, { body: { expiresIn: 60 } });
      assets.push({ ...target, kind, sha256: sha(own), byteLength: own.length }); own.fill(0); peer.fill(0);
      record('realGroupMediaUploadAndMessageScopedRead', { kind, bytes: receipt.media.byteSize, responseDiscardReplay: true, foreignDenied: true, directStorageDenied: true });
    }
    await denied('requester', '/functions/v1/uskoci-media', { headers: { 'x-media-operation': 'group-media-read' },
      body: { groupId: context.groupId, messageId: assets[1].messageId, assetId: assets[0].assetId } });
    record('concreteGroupMessageAssetMismatchDenied');

    const privateKey = crypto.randomUUID();
    const privateReceipt = await (await media('photo', 'agreement-voice-upload', voice, { binary: true,
      headers: { 'x-media-target': context.privateAgreementId, 'x-media-version': '1', 'x-media-request-id': privateKey, 'Content-Type': 'audio/mp4' } })).json();
    demand(privateReceipt.state === 'READY', 'LOCAL_PRIVATE_VOICE_UPLOAD_NOT_READY');
    const privateSent = await rpc('photo', 'rpc_send_agreement_voice_message_v1', { p_expected_user_id: actors.photo.id, p_agreement_id: context.privateAgreementId, p_expected_version: 1, p_client_message_id: privateKey, p_asset_id: privateReceipt.assetId });
    const privateTarget = { agreementId: context.privateAgreementId, messageId: privateSent.messageId, assetId: privateReceipt.assetId };
    const privateBytes = Buffer.from(await (await media('requester', 'agreement-voice-read', privateTarget)).arrayBuffer());
    demand(sha(privateBytes) === sha(voice), 'LOCAL_PRIVATE_ANDROID_VOICE_ROUNDTRIP_FAILED'); privateBytes.fill(0);
    await denied('voice', '/functions/v1/uskoci-media', { headers: { 'x-media-operation': 'agreement-voice-read' }, body: privateTarget });
    record('realPrivateAndroidLayoutVoiceRoundtrip', { byteLength: voice.length, sha256: sha(voice), physicalPhoneRecording: false, foreignGroupPeerDenied: true });
    voice.fill(0); photo.fill(0);

    // The real membership writer grants the old concrete messages to a later
    // participant; leaving retains that history but creates no arbitrary grant.
    const late = execute(`BEGIN; SET LOCAL search_path=pg_catalog; ${business.helper}
      SELECT jsonb_build_object('agreementId',pg_temp.group_media_add_member(${sql(actors.outsider.id)},1)); SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`).at(-1);
    demand(UUID.test(late?.agreementId), 'LOCAL_LATE_MEMBERSHIP_FAILED');
    for (const a of assets) { const r = await media('outsider', 'group-media-read', { groupId: a.groupId, messageId: a.messageId, assetId: a.assetId }); demand(sha(Buffer.from(await r.arrayBuffer())) === a.sha256, 'LOCAL_LATE_MEMBER_HISTORY_FAILED'); }
    await rpc('outsider', 'rpc_cancel_agreement', { p_agreement_id: late.agreementId, p_reason: 'Lokalna provera završetka probnog učešća.', p_expected_terms_version: 1 });
    const historical = await media('outsider', 'group-media-read', { groupId: assets[0].groupId, messageId: assets[0].messageId, assetId: assets[0].assetId }); await historical.body?.cancel();
    record('realLaterMembershipAndFormerMemberHistory');

    phase = 'pin_and_export';
    const conversationId = crypto.randomUUID();
    execute(`BEGIN; SET LOCAL search_path=pg_catalog;
      INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version) VALUES(${sql(conversationId)},${sql(actors.photo.id)},'NEED_INTAKE','OPEN','NEED_FACT_V2');
      INSERT INTO public.ai_structured_facts(account_id,conversation_id,fact_key,fact_value,status,source,scope,confidence,confirmed_by_user_id,confirmed_at,fact_schema_version,value_type,display_value)
      VALUES(${sql(actors.photo.id)},${sql(conversationId)},'need.title','"Lokalni privatni pin"','CONFIRMED','EXPLICIT_USER_ANSWER','NEED_DRAFT',1,${sql(actors.photo.id)},statement_timestamp(),'NEED_FACT_V2','TEXT','Lokalni privatni pin'); COMMIT;`);
    const review = await rpc('photo', 'rpc_get_need_location_review', { p_conversation_id: conversationId });
    const location = { taskCountryCode: 'RS', geography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } }, exactAddress: null, accessNotes: 'Local private access only',
      resolvedLocation: { version: 1, binding: { taskCountryCode: 'RS', geography: { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Detelinara' } }, exactAddress: null }, points: [{ slot: 'start', latitudeE6: 45260000, longitudeE6: 19810000, origin: { kind: 'MANUAL_PIN' } }] } };
    const saved = await rpc('photo', 'rpc_save_need_location_review', { p_conversation_id: conversationId, p_expected_revision: review.revision, p_value: location, p_confirmed: true });
    demand(saved.saved === true && typeof saved.review?.revision === 'string', 'LOCAL_PIN_SAVE_FAILED');
    const pin = await serviceRPC('rpc_ai_confirmed_pin_context_service', { p_account_id: actors.photo.id, p_conversation_id: conversationId, p_location_revision: saved.review.revision });
    demand(pin.state === 'READY', 'LOCAL_PIN_PREPARED_CONTEXT_FAILED');
    await serviceRPC('rpc_ai_store_confirmed_pin_result_service', { p_account_id: actors.photo.id, p_conversation_id: conversationId, p_location_revision: saved.review.revision,
      p_context_hash: pin.contextHash, p_assistant_message: 'Izričito sintetički odgovor za lokalnu proveru privatnosti.', p_title_depends: false, p_title: null, p_description_depends: false, p_description: null });
    record('actualPinReviewAndExplicitSyntheticPreparedResult', { geminiCalled: false, geocoderCalled: false });
    const foreignConversationId = crypto.randomUUID();
    const largeFixture = execute(largeExportFixtureSQL({ accountId: actors.photo.id, conversationId,
      foreignAccountId: actors.voice.id, foreignConversationId }, localTargetSQL())).at(-1);
    demand(largeFixture?.messageCount === LARGE_MESSAGE_COUNT && largeFixture.bodyBytes > PART_BYTES
      && largeFixture.maximumCharacters <= 4000, 'LOCAL_EXPORT_NATURAL_LARGE_FIXTURE_INVALID');
    record('nativeLargeExportFromUnmodifiedAuthoritativeProjection', { ...largeFixture,
      aiProviderCalled: false, messageTriggersAndChecksEnabled: true });
    const exportKey = 'local_' + crypto.randomUUID();
    const requested = await rpc('photo', 'rpc_request_data_export', { p_client_request_id: exportKey });
    const requestReplay = await rpc('photo', 'rpc_request_data_export', { p_client_request_id: exportKey });
    demand(UUID.test(requested.receiptId) && requestReplay.receiptId === requested.receiptId && requestReplay.idempotentReplay === true, 'LOCAL_EXPORT_REQUEST_REPLAY_FAILED');
    const prepared = await prepareExportReady({ request, rpc, actor: 'photo', receiptId: requested.receiptId });
    const descriptor = prepared.descriptor, generation = descriptor.artifactGeneration;
    demand(descriptor.byteLength > PART_BYTES, 'LOCAL_EXPORT_NATURAL_PROJECTION_NOT_MULTIPART');
    const exportState = execute(`SELECT jsonb_build_object('partCount',cardinality(part_sha256),'uploadedParts',uploaded_part_count,
      'snapshotPurged',snapshot_text IS NULL,'objectPath',object_path) FROM private.data_export_artifacts
      WHERE id=${sql(generation)} AND receipt_id=${sql(requested.receiptId)} AND account_id=${sql(actors.photo.id)};`).at(-1);
    const exportPartCount = Math.ceil(descriptor.byteLength / PART_BYTES);
    const exportBasePath = actors.photo.id + '/' + requested.receiptId + '/' + generation + '.json';
    demand(exportState?.partCount === exportPartCount && exportState.uploadedParts === exportPartCount
      && exportState.snapshotPurged === true && exportState.objectPath === exportBasePath, 'LOCAL_EXPORT_FROZEN_MANIFEST_NOT_READY');
    const exportPaths = Array.from({ length: exportPartCount }, (_, index) => exportBasePath + (index ? '.' + index + '.part' : ''));
    // A later legitimate row edit must not change the already frozen generation.
    execute(`UPDATE public.ai_messages SET body='WI70 live revision after the frozen export'
      WHERE id=(SELECT id FROM public.ai_messages WHERE account_id=${sql(actors.photo.id)} AND conversation_id=${sql(conversationId)}
      AND body LIKE 'WI70 sintetička poruka %' ORDER BY sequence_no LIMIT 1);`);
    await assertExportDenied(await request('voice', '/functions/v1/uskoci-data-export-download', {
      body: { receiptId: requested.receiptId, artifactGeneration: generation, partIndex: 0 }, statuses: [403, 409] }));
    const { document, proof: exportProof } = await collectExportDocument(request, 'photo', descriptor);
    demand(document.accountId === actors.photo.id && document.datasetCounts?.ownGroupMedia === 1
      && document.datasets.ownGroupMedia[0].kind === 'PHOTO' && document.datasetCounts.aiPinPending === 1 && document.datasetCounts.aiPinResults === 1,
    'LOCAL_EXPORT_BINARY_OR_OWNERSHIP_FAILED');
    demand(document.datasets.aiMessages.filter(row => row.conversationId === conversationId
      && typeof row.content === 'string' && row.content.startsWith('WI70 sintetička poruka ')).length === LARGE_MESSAGE_COUNT
      && !document.datasets.aiMessages.some(row => row.conversationId === foreignConversationId
        || row.content === 'WI70 live revision after the frozen export'), 'LOCAL_EXPORT_FROZEN_OR_FOREIGN_ROWS_INVALID');
    demand(!JSON.stringify(document.datasets.ownGroupMedia).match(/storage_path|group-photo-v5|group-voice-v5|sanitized_sha256/)
      && !JSON.stringify(document.datasets.aiPinResults).includes('contextHash'), 'LOCAL_EXPORT_PRIVATE_INTERNAL_FIELDS_LEAKED');
    record('realExportStorageWorkerDownload', { ...exportProof, prepareRequests: prepared.attempts, foreignDenied: true,
      ownGroupMedia: 1, ownPinSidecars: 2, authoritativeAiMessageRows: LARGE_MESSAGE_COUNT,
      snapshotPurgedAtReady: true, laterLiveRowNotMixedIntoCopy: true });
    const grant = await rpc('photo', 'rpc_authorize_data_export_download', { p_receipt_id: requested.receiptId, p_artifact_generation: generation });
    demand(grant?.receiptId === requested.receiptId && grant.artifactGeneration === generation && UUID.test(grant.downloadGrantId)
      && await rpc('photo', 'rpc_confirm_data_export_download', { p_receipt_id: requested.receiptId, p_download_grant_id: grant.downloadGrantId }) === true,
    'LOCAL_EXPORT_LIVE_GRANT_NOT_CONFIRMED');
    const future = execute(shortenGrantFixtureSQL({ receiptId: requested.receiptId, artifactGeneration: generation,
      downloadGrantId: grant.downloadGrantId }, localTargetSQL())).at(-1);
    demand(future?.shortFutureGrant === true, 'LOCAL_EXPORT_SHORT_FUTURE_GRANT_NOT_INSTALLED');
    await pause(250);
    demand(await rpc('photo', 'rpc_confirm_data_export_download', { p_receipt_id: requested.receiptId,
      p_download_grant_id: grant.downloadGrantId }) === false, 'LOCAL_EXPORT_EXPIRED_GRANT_CONFIRMED');
    const expiredResolve = await readExpiredExportGrant(await request(null, '/rest/v1/rpc/rpc_resolve_data_export_download', { service: true,
      body: { p_receipt_id: requested.receiptId, p_download_grant_id: grant.downloadGrantId, p_account_id: actors.photo.id }, statuses: [500] }));
    const afterGrantExpiry = exportDescriptor(await rpc('photo', 'rpc_get_data_export_status', {}), requested.receiptId);
    demand(JSON.stringify(afterGrantExpiry) === JSON.stringify(descriptor), 'LOCAL_EXPORT_GRANT_EXPIRY_CHANGED_ARTIFACT');
    record('realExpiredExportGrantRejectsResolveAndConfirm', { confirmedBeforeExpiry: true, futureGrantFixtureMs: 200,
      expiredAfterRealClock: true, artifactStayedReady: true, httpStatus: 500, sqlstate: expiredResolve.code,
      code: expiredResolve.message, responseTransportDelaySimulated: false });
    const startedAgain = await readExportPart(request, 'photo', descriptor, 0); startedAgain.fill(0);
    const revoked = await rpc('photo', 'rpc_revoke_data_export_download', { p_receipt_id: requested.receiptId });
    demand(revoked && typeof revoked === 'object', 'LOCAL_EXPORT_REVOCATION_FAILED');
    await assertExportDenied(await request('photo', '/functions/v1/uskoci-data-export-download', {
      body: { receiptId: requested.receiptId, artifactGeneration: generation, partIndex: 1 }, statuses: [403, 409] }));
    record('realExportRevocationPreventsRedelivery', { laterPartDenied: true, firstPartPreviouslyDelivered: true });

    phase = 'retention';
    const retentionSource = fs.readFileSync(path.join(__dirname, 'retention-probe.sql'), 'utf8');
    let retentionFixture = retentionSource.replaceAll('00000000-0000-4000-8000-00000000bb05', actors.retention.id)
      .replaceAll('00000000-0000-4000-8000-00000000fc21', crypto.randomUUID()).replaceAll('00000000-0000-4000-8000-00000000fc22', crypto.randomUUID());
    // Reuse all already qualified native hold/stale-attempt/policy-race controls;
    // these are actual database calls, not an HTTP claim about a retention job.
    execute(`BEGIN; SET LOCAL search_path=pg_catalog; CREATE TEMP TABLE lifecycle_observations(name text PRIMARY KEY,document jsonb NOT NULL);
      GRANT SELECT,INSERT,UPDATE ON lifecycle_observations TO authenticated,service_role;
      ${retentionFixture} COMMIT;`);
    record('nativeObservedRetentionHoldRaceAndReplay', { syntheticRetentionSeconds: 1, abandonedTimestampBackdated: false, serviceHTTPClaimed: false });

    if (['need-retention-candidate', 'profile-retired-candidate', 'r10-followup-candidate', 'r10-agreement-content-candidate'].includes(activeRehearsal?.exportSuccessor?.scenario)) {
      phase = 'terminal_task_retention_http';
      const fixtureId = '00000000-0000-4000-8000-00000000fc02';
      const originalPolicy = execute(`BEGIN READ ONLY; SET LOCAL search_path=pg_catalog;
        DO $target$ BEGIN ${localTargetSQL()} END $target$;
        SELECT jsonb_build_object('document',retention_execution) FROM private.retention_policy_sets WHERE id=${sql(fixtureId)};
        ROLLBACK;`).at(-1)?.document;
      demand(originalPolicy && typeof originalPolicy === 'object' && !Array.isArray(originalPolicy)
        && originalPolicy.adapterVersion === 'P3_AI_ABANDONED_UNBOUND_V1'
        && !Object.hasOwn(originalPolicy, 'needTerminal'), 'LOCAL_RETENTION_ORIGINAL_FIXTURE_POLICY_REQUIRED');
      try {
        execute(`BEGIN; SET LOCAL search_path=pg_catalog;
          DO $target$ BEGIN ${localTargetSQL()} END $target$;
          DO $fixture$ DECLARE original jsonb:=${sql(JSON.stringify(originalPolicy))}::jsonb; next jsonb; BEGIN
            IF (SELECT retention_execution FROM private.retention_policy_sets WHERE id=${sql(fixtureId)}) IS DISTINCT FROM original
              OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'LOCAL_RETENTION_FIXTURE_STATE_CHANGED'; END IF;
            next:=(original-'contentSha256')||jsonb_build_object('needTerminal',jsonb_build_object('schemaVersion',1,
              'adapterVersion','O10_NEED_TERMINAL_UNAGREED_V1','dataset','NEED_TERMINAL_UNAGREED','dataClass','NEED_PUBLIC',
              'action','DELETE','trigger','SERVER_TERMINAL_TRANSITION','retentionSeconds',2592000,
              'preciseLocationAction','PURPOSE_END','subject','NEVER_AGREED'));
            UPDATE private.retention_policy_sets SET retention_execution=next||jsonb_build_object('contentSha256',
              encode(extensions.digest(next::text,'sha256'),'hex')) WHERE id=${sql(fixtureId)};
            IF private.retention_need_binding() IS NULL THEN RAISE EXCEPTION 'LOCAL_RETENTION_NEED_BINDING_NOT_READY'; END IF;
          END $fixture$; COMMIT;`);
        const helper = require('../../need-retention-20261213/native-rehearsal/local-http-need-retention.cjs');
        const retained = await helper.qualifyNeedRetention({ execute, request, serviceRPC, record,
          targetSQL: localTargetSQL(), accountId: actors.retention.id });
        demand(retained.status === 'PASS' && retained.realStorageObjectsDeleted === 1 && retained.policySeconds === 2592000,
          'LOCAL_RETENTION_HTTP_BEHAVIOR_NOT_CONFIRMED');
        terminalRetentionExpected = admitRetentionReceiptBaseline(
          execute(retentionReceiptBaselineSQL(actors.retention.id)).at(-1), actors.retention.id);
        record('terminalTaskRetentionExpectedCommandReceipt', { expectedJobs: 1, expectedActor: 'retention',
          statusBeforeClosure: 'SUCCEEDED', phaseBeforeClosure: 'RETENTION_END', metadataColumns: retentionReceiptMetadataFields().length });
        for (const [file, digest] of Object.entries(retained.sourceFiles)) {
          demand(HASH.test(digest), 'LOCAL_RETENTION_SOURCE_HASH_INVALID');
          evidence.sourceFiles['scripts/lab/need-retention-20261213/' +
            (file === 'scenario-setup.sql' ? 'fixtures/' : 'native-rehearsal/') + file] = digest;
        }
        record('terminalTaskRetentionSqlEdgeStorageIntegrated', { policySeconds: 2592000,
          actualStorageDeleted: 1, unknownDispatchRecovered: true, sourceReadinessPermanentlyEnabled: false });
      } finally {
        const restoredPolicy = execute(`BEGIN; SET LOCAL search_path=pg_catalog;
          DO $target$ BEGIN ${localTargetSQL()} END $target$;
          UPDATE private.retention_policy_sets SET retention_execution=${sql(JSON.stringify(originalPolicy))}::jsonb WHERE id=${sql(fixtureId)};
          SELECT jsonb_build_object('restored',retention_execution=${sql(JSON.stringify(originalPolicy))}::jsonb)
            FROM private.retention_policy_sets WHERE id=${sql(fixtureId)}; COMMIT;`).at(-1);
        demand(restoredPolicy?.restored === true, 'LOCAL_RETENTION_ORIGINAL_POLICY_NOT_RESTORED');
        record('exactOriginalSyntheticRetentionPolicyRestored');
      }
    }

    if (agreementRetentionScenario()) {
      phase = 'agreement_content_retention_http';
      const helper = require('../../r10-agreement-content-20261214/native-rehearsal/local-http-agreement-retention.cjs');
      const retained = await helper.qualifyAgreementRetention({ execute, request, rpc, media, record,
        targetSQL: localTargetSQL(), actors, businessSQL, png, classification: direct, protectedVoice: privateTarget });
      demand(retained.status === 'PASS' && retained.realStorageObjectsDeleted === 4
        && retained.protectedLiveVoiceUnchanged === true, 'LOCAL_AGREEMENT_RETENTION_HTTP_BEHAVIOR_NOT_CONFIRMED');
      // Freeze the three exact successful commands before closure. Final
      // readback must never turn an unexpected leftover into an allowed receipt.
      agreementRetentionExpected = admitAgreementRetentionReceiptBaseline(
        execute(`SELECT jsonb_build_object('jobCount',count(*),
          'metadata',coalesce(jsonb_agg(to_jsonb(j)-ARRAY[${RETENTION_RECEIPT_PRIVATE_FIELDS.map(sql).join(',')}] ORDER BY j.id),'[]'::jsonb))
          FROM private.retention_jobs j WHERE dataset='AGREEMENT_MESSAGES';`).at(-1),
        actors.photo.id, actors.voice.id);
      for (const [file, digest] of Object.entries(retained.sourceFiles)) {
        demand(HASH.test(digest), 'LOCAL_AGREEMENT_RETENTION_SOURCE_HASH_INVALID');
        evidence.sourceFiles[file] = digest;
      }
      record('agreementRetentionSqlEdgeStorageIntegrated', { actualStorageDeleted: 4,
        protectedLiveVoiceUnchanged: true, expectedCommandReceipts: 3, sourceReadinessPermanentlyEnabled: false });
    }

    phase = 'closure_http';
    for (const [name, agreementId] of [['photo', context.privateAgreementId], ['voice', context.secondAgreementId]]) {
      await rpc(name, 'rpc_cancel_agreement', { p_agreement_id: agreementId, p_reason: 'Lokalna provera zatvaranja probnog naloga.', p_expected_terms_version: 1 });
    }
    // The positive WI-23 scenario deliberately publishes a need and submits an
    // application. Close that synthetic business state through the same owner
    // command as the app before testing account closure; closure must still
    // refuse an open task or application.
    const wi23BeforeClosure = execute(`SELECT jsonb_build_object(
      'status',(SELECT status FROM public.needs WHERE id=${sql(direct.needId)}),
      'revision',(SELECT revision FROM public.needs WHERE id=${sql(direct.needId)}),
      'responseStatus',(SELECT status FROM public.marketplace_responses WHERE id=${sql(direct.applicationId)}));`).at(-1);
    demand(wi23BeforeClosure.status === 'PUBLISHED' && Number.isInteger(wi23BeforeClosure.revision)
      && wi23BeforeClosure.responseStatus === 'SUBMITTED', 'LOCAL_WI23_PRE_CLOSURE_STATE_CHANGED');
    const wi23Cancelled = await rpc('requester', 'rpc_cancel_need', {
      p_need_id: direct.needId, p_need_revision: wi23BeforeClosure.revision,
      p_reason: 'Završetak izolovane provere direktnog dodavanja usluge.' });
    const wi23AfterClosure = execute(`SELECT jsonb_build_object(
      'status',(SELECT status FROM public.needs WHERE id=${sql(direct.needId)}),
      'responseStatus',(SELECT status FROM public.marketplace_responses WHERE id=${sql(direct.applicationId)}));`).at(-1);
    demand(wi23Cancelled.authoritative === true && wi23Cancelled.status === 'CANCELLED'
      && wi23Cancelled.affectedResponses === 1 && wi23AfterClosure.status === 'CANCELLED'
      && wi23AfterClosure.responseStatus === 'EXPIRED', 'LOCAL_WI23_OWNER_CANCELLATION_FAILED');
    record('wi23OwnerCancellationExpiresApplicationBeforeAccountClosure', { ownerCommand: true, affectedResponses: 1 });
    const beforeCleanup = execute("SELECT jsonb_build_object('objects',(SELECT count(*) FROM storage.objects),'activeUsers',(SELECT count(*) FROM auth.users WHERE deleted_at IS NULL));").at(-1);
    demand(beforeCleanup.objects === 3 + exportPartCount && beforeCleanup.activeUsers === ACTORS.length, 'LOCAL_HTTP_FIXTURE_OBJECT_COUNT_MISMATCH');
    record('realStorageObjectsBeforeCleanup', { ...beforeCleanup, exportParts: exportPartCount });
    for (const name of ['photo', 'voice', 'outsider', 'retention', 'requester']) {
      await rpc(name, 'rpc_prepare_account_closure', { p_expected_user_id: actors[name].id, p_expected_revision: 0, p_client_request_id: crypto.randomUUID() });
      const reviewed = await rpc(name, 'rpc_review_account_closure_execution', { p_expected_user_id: actors[name].id });
      demand(reviewed.ready === true, 'LOCAL_CLOSURE_REVIEW_NOT_READY_' + name.toUpperCase()
        + '_' + (Array.isArray(reviewed.blockers) ? reviewed.blockers.join('_') : 'NO_BLOCKER_LIST'));
      const command = { p_expected_user_id: actors[name].id, p_request_id: reviewed.requestId, p_expected_revision: reviewed.revision,
        p_client_request_id: crypto.randomUUID(), p_policy_sha256: reviewed.policySha256 };
      const started = await rpc(name, 'rpc_start_account_closure_execution', command);
      const replayed = await rpc(name, 'rpc_start_account_closure_execution', command);
      demand(started.state === 'EXECUTING' && UUID.test(started.generation) && replayed.generation === started.generation && replayed.idempotentReplay === true, 'LOCAL_CLOSURE_START_REPLAY_FAILED');
      let result, iterations = 0;
      for (; iterations < 700; iterations++) {
        result = await (await request(null, '/functions/v1/uskoci-account-closure-worker', { service: true, body: { accountId: actors[name].id, generation: started.generation } })).json();
        if (result.state === 'CLOSED') break;
        demand(['STEP_VERIFIED', 'RELATIONAL_PROGRESS'].includes(result.kind), 'LOCAL_CLOSURE_NO_AUTHORITATIVE_PROGRESS_' + String(result.kind).replace(/[^A-Z_]/g, ''));
      }
      demand(result?.state === 'CLOSED' && result.authoritative === true && result.mediaOutcome === 'OWNED_OBJECTS_DELETED'
        && result.authOutcome === 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED' && result.relationalOutcome === 'ORDINARY_PERSONAL_CONTENT_ERASED', 'LOCAL_CLOSURE_NOT_COMPLETED');
      const closedReplay = await (await request(null, '/functions/v1/uskoci-account-closure-worker', { service: true, body: { accountId: actors[name].id, generation: started.generation } })).json();
      demand(JSON.stringify(closedReplay) === JSON.stringify(result), 'LOCAL_CLOSURE_COMPLETION_REPLAY_CHANGED');
      await denied(name, '/auth/v1/user', { method: 'GET' });
      await denied(null, '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: sessions.get(name).refreshToken } });
      record('realStorageAndAuthClosure', { actor: name, iterations: iterations + 1, subjectRetained: true, liveSessionRevoked: true, refreshTokenRejected: true });
      if (name === 'photo') {
        for (const objectPath of exportPaths) {
          const response = await request(null, '/storage/v1/object/data-export-artifacts/' + objectPath,
            { service: true, method: 'GET', statuses: [200, 400, 404] });
          demand(await storageObjectAbsent(response), 'LOCAL_EXPORT_CLOSURE_PART_NOT_PROVEN_ABSENT');
        }
        record('realMultipartExportClosureCleanup', { exactPaths: exportPaths.length,
          eachStorageAbsenceConfirmed: true, syntheticAbsenceInserted: false });
      }
    }
    phase = 'final_readback';
    const final = execute(`SELECT jsonb_build_object('storageObjects',(SELECT count(*) FROM storage.objects),
      'activeAuthUsers',(SELECT count(*) FROM auth.users WHERE deleted_at IS NULL),'softDeletedSubjects',(SELECT count(*) FROM auth.users WHERE deleted_at IS NOT NULL),
      'sessions',(SELECT count(*) FROM auth.sessions),'groupMediaUploads',(SELECT count(*) FROM private.group_media_uploads_v5),
      'privateVoiceUploads',(SELECT count(*) FROM private.agreement_voice_uploads_v1),'pinPending',(SELECT count(*) FROM private.ai_confirmed_pin_pending),
      'pinResults',(SELECT count(*) FROM private.ai_confirmed_pin_results),'aiMessages',(SELECT count(*) FROM public.ai_messages),
      'redactionCertificateResidue',(SELECT count(*) FROM private.closure_redaction_certificate_v5),
      'closedExecutions',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='CLOSED'),
      'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5())
      ${activeRehearsal?.exportSuccessor ? '||(' + terminalRetentionClosureReadbackSQL(terminalRetentionExpected) + ')' : ''}
      ${agreementRetentionScenario() ? '||(' + agreementRetentionClosureReadbackSQL(agreementRetentionExpected) + ')' : ''};`).at(-1);
    // Save counts and strict shape booleans before any assertion. No job IDs,
    // result JSON, scope, certificate or Storage paths enter the artifact.
    evidence.steps.push({ name: 'finalNativeClosureReadbackObserved', status: 'OBSERVED', ...final, at: new Date().toISOString() });
    save(); console.log(json({ localQualificationStep: 'finalNativeClosureReadbackObserved', status: 'OBSERVED' }).trim());
    if (activeRehearsal?.exportSuccessor) assertTerminalRetentionClosureReadback(final);
    if (agreementRetentionScenario()) assertAgreementRetentionClosureReadback(final);
    demand(['storageObjects', 'activeAuthUsers', 'sessions', 'groupMediaUploads', 'privateVoiceUploads', 'pinPending', 'pinResults', 'aiMessages', 'redactionCertificateResidue'].every(k => final[k] === 0)
      && final.softDeletedSubjects === ACTORS.length && final.closedExecutions === ACTORS.length, 'LOCAL_FINAL_PERSONAL_CONTENT_OR_AUTH_RESIDUE');
    demand(final.sourceSha256 === preflight.sourceSha256 && final.erasureSha256 === preflight.erasureSha256, 'LOCAL_SOURCE_CHANGED_DURING_QUALIFICATION');
    record('finalNativeAbsenceAndPseudonymousSubjectReadback', final);
    evidence.boundaries.applicationSourceUnmodifiedByFixture = false; // exact readiness digest test input only
    evidence.boundaries.readinessPredicateStructuralAndEqualityChecksPreserved = true;
    evidence.boundaries.fixtureTechnicalSealMustNotBePromoted = true;
    completed = true;
  } catch (error) {
    evidence.status = 'ISOLATED_LOCAL_QUALIFICATION_FAILED';
    evidence.failure = { phase, code: typeof error.message === 'string' && /^[A-Z0-9_]{1,160}$/.test(error.message) ? error.message : 'LOCAL_TRANSPORT_OR_RESPONSE_FAILURE' };
    evidence.finishedAt = new Date().toISOString(); save(); throw new Error(evidence.failure.code);
  } finally {
    try {
      if (restorationInput) {
        const restored = execute(restorationSQL(restorationInput)).at(-1);
        demand(restored?.status === 'LOCAL_APPLICATION_SOURCE_RESTORED' && restored.retentionAiSourceReady === false,
          'LOCAL_ORIGINAL_SOURCE_NOT_RESTORED');
        evidence.boundaries.applicationSourceRestoredAfterFixture = true;
        record('exactOriginalReadinessAndCohortRestored', restored);
      }
      if (completed) {
        demand(evidence.boundaries.applicationSourceRestoredAfterFixture, 'LOCAL_ORIGINAL_SOURCE_NOT_RESTORED');
        evidence.status = 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS';
        evidence.finishedAt = new Date().toISOString(); save();
        console.log(json({ status: evidence.status, sourceSha: evidence.sourceSha, steps: evidence.steps.length }).trim());
      }
    } catch (error) {
      evidence.status = 'ISOLATED_LOCAL_QUALIFICATION_FAILED';
      evidence.failure = { phase: 'restore_application_source',
        code: typeof error.message === 'string' && /^[A-Z0-9_]{1,160}$/.test(error.message) ? error.message : 'LOCAL_SOURCE_RESTORE_FAILURE' };
      evidence.finishedAt = new Date().toISOString(); save(); throw new Error(evidence.failure.code);
    } finally {
      sessions.clear(); for (const actor of Object.values(actors)) actor.password = '';
      runtime.serviceRoleKey = ''; runtime.anonKey = ''; runtime.databaseUrl = '';
    }
  }
}

if (require.main === module) run().catch(error => { console.error(error.message && /^[A-Z0-9_]{1,160}$/.test(error.message) ? error.message : 'LOCAL_QUALIFICATION_FAILED'); process.exitCode = 1; });
module.exports = { localURL, validateRuntime, readRuntime, databaseClient, admitCohort, reviewedCohort, cohortProvenance,
  initialSQL, qualificationInputSQL, restorationSQL, businessSQL, wi23SQL, png,
  retentionReceiptBaselineSQL, admitRetentionReceiptBaseline, terminalRetentionClosureReadbackSQL,
  assertTerminalRetentionClosureReadback };
