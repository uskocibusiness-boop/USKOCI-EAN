'use strict';
// WI70 qualification helpers. No network, credential, source override or hosted
// mutation happens on import. The media driver owns the admitted local stack.
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const ROOT = path.resolve(__dirname, '../../../..');
const PACKAGE = path.join(ROOT, 'scripts/lab/export-parts-20261213');
const PART_BYTES = 8388608, LARGE_MESSAGE_COUNT = 2300;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HASH = /^[0-9a-f]{64}$/;
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const md5 = value => crypto.createHash('md5').update(value).digest('hex');
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const demand = (value, code) => { if (!value) throw new Error(code); };
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
const acl = value => value === null ? null : value.slice(1, -1).split(',').sort();
const signature = row => `${row.schema}.${row.name}(${row.identity_arguments.split(',').filter(Boolean).map(arg => arg.trim().split(' ').slice(1).join(' ')).join(',')})`;

function exportCohortRequirements(successor) {
  if (successor?.scenario === 'agreement-content-candidate') {
    demand(JSON.stringify(Object.keys(successor).sort()) === JSON.stringify([
      'deltaSha256', 'manifestSha256', 'profileManifestSha256', 'r10ManifestSha256', 'retentionManifestSha256', 'scenario'])
      && ['deltaSha256', 'manifestSha256', 'profileManifestSha256', 'r10ManifestSha256', 'retentionManifestSha256']
        .every(key => HASH.test(successor[key])), 'LOCAL_EXPORT_AGREEMENT_SUCCESSOR_INVALID');
    // Preserve every existing WI70 -> O10 -> SQL004 -> R10 requirement before
    // advancing only the exact reviewed797 ->812 source delta. Include all11
    // R10 and all42 agreement routines, including unchanged R10 prerequisites.
    const rows = exportCohortRequirements({ scenario: 'r10-followup-candidate',
      manifestSha256: successor.r10ManifestSha256, profileManifestSha256: successor.profileManifestSha256,
      retentionManifestSha256: successor.retentionManifestSha256 });
    const directory = path.join(ROOT, 'scripts/lab/r10-agreement-content-20261214/native-rehearsal');
    const { sourceInputs, REVIEW_SHA } = require(path.join(directory, 'source-inputs.cjs'));
    const { validateDelta, digest, canonical } = require(path.join(directory, 'catalog-projector.cjs'));
    const input = sourceInputs(), bytes = fs.readFileSync(path.join(directory, 'expected-catalog-delta.json'));
    demand(successor.manifestSha256 === REVIEW_SHA
      && successor.deltaSha256 === '202e31aa699bbf062b64757e3c68838e6732e2a9644a8dec554c2d1200752783'
      && sha(bytes) === successor.deltaSha256, 'LOCAL_EXPORT_AGREEMENT_SUCCESSOR_SOURCE_MISMATCH');
    const delta = JSON.parse(bytes); validateDelta(delta, input.review);
    demand(JSON.stringify(delta.sourceSha256) === JSON.stringify(Object.fromEntries(
      Object.entries(input.sources).map(([name, value]) => [name, value.sha256]))),
    'LOCAL_EXPORT_AGREEMENT_SQL_SOURCE_MISMATCH');
    const fromMetadata = row => ({ schema: row.schema, name: row.name, signature: signature(row),
      body_md5: row.body_md5, owner: row.owner, acl: row.acl, settings: row.settings,
      security_definer: row.security_definer, fullMetadataSha256: digest(row) });
    const sameContract = (actual, expected) => actual.signature === expected.signature
      && actual.body_md5 === expected.body_md5 && actual.owner === expected.owner
      && JSON.stringify(acl(actual.acl)) === JSON.stringify(acl(expected.acl))
      && canonical(actual.settings) === canonical(expected.settings)
      && actual.security_definer === expected.security_definer;
    const r10Bytes = fs.readFileSync(path.join(ROOT, 'scripts/lab/r10-retention-followup-20261213/expected-catalog-delta.json'));
    demand(sha(r10Bytes) === 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c',
      'LOCAL_EXPORT_AGREEMENT_R10_PREIMAGE_CHANGED');
    const r10 = JSON.parse(r10Bytes);
    demand(r10.functions.length === 11, 'LOCAL_EXPORT_AGREEMENT_R10_FOOTPRINT_MISMATCH');
    const nativePins = new Map(input.provenance.sections.function_inventory.objects.map(row => [row.identity, row.sha256]));
    for (const change of r10.functions) {
      const next = fromMetadata(change.after);
      demand(nativePins.get(change.identity) === next.fullMetadataSha256, 'LOCAL_EXPORT_AGREEMENT_R10_NATIVE_METADATA_MISMATCH');
      const at = rows.findIndex(row => row.signature === next.signature);
      if (at < 0) rows.push(next);
      else { demand(sameContract(rows[at], next), 'LOCAL_EXPORT_AGREEMENT_R10_CONTRACT_MISMATCH'); rows[at] = next; }
    }
    demand(rows.length === 37, 'LOCAL_EXPORT_AGREEMENT_R10_UNION_MISMATCH');
    const intersections = [];
    for (const change of delta.functions) {
      const next = fromMetadata(change.after), at = rows.findIndex(row => row.signature === next.signature);
      if (change.before) demand(nativePins.get(change.identity) === digest(change.before),
        'LOCAL_EXPORT_AGREEMENT_EXACT_NATIVE_PREIMAGE_REQUIRED');
      else demand(!nativePins.has(change.identity), 'LOCAL_EXPORT_AGREEMENT_NEW_ROUTINE_ALREADY_PRESENT');
      if (at < 0) rows.push(next);
      else {
        demand(change.before && sameContract(rows[at], fromMetadata(change.before)),
          'LOCAL_EXPORT_AGREEMENT_SUCCESSOR_PREIMAGE_MISMATCH');
        intersections.push(next.signature); rows[at] = next;
      }
    }
    demand(JSON.stringify(intersections.sort()) === JSON.stringify([
      'private.closure_erasure_program_digest_v5()', 'private.closure_source_digest_v5()',
      'private.data_export_dataset_catalog()', 'private.data_export_snapshot(uuid,uuid,jsonb,timestamp with time zone)',
      'private.retention_execution_binding()', 'private.retention_maintenance(integer)',
      'public.rpc_get_retention_execution_status()',
    ]) && rows.length === 72 && new Set(rows.map(row => row.signature)).size === rows.length,
    'LOCAL_EXPORT_AGREEMENT_SUCCESSOR_FOOTPRINT_MISMATCH');
    return rows.sort((a, b) => a.signature.localeCompare(b.signature));
  }
  if (successor?.scenario === 'r10-followup-candidate') {
    demand(HASH.test(successor.manifestSha256) && HASH.test(successor.profileManifestSha256)
      && HASH.test(successor.retentionManifestSha256)
      && JSON.stringify(Object.keys(successor).sort()) === JSON.stringify([
        'manifestSha256', 'profileManifestSha256', 'retentionManifestSha256', 'scenario']),
    'LOCAL_EXPORT_R10_SUCCESSOR_INVALID');
    // Keep all 29 WI70 contracts through their exact O10 -> SQL004 preimage.
    // R10 advances only the three intersecting digest/readiness bodies.
    const rows = exportCohortRequirements({ scenario: 'profile-retired-candidate',
      manifestSha256: successor.profileManifestSha256, retentionManifestSha256: successor.retentionManifestSha256 });
    const directory = path.join(ROOT, 'scripts/lab/r10-retention-followup-20261213');
    const raw = fs.readFileSync(path.join(directory, 'manifest.json')), next = JSON.parse(raw);
    demand(sha(raw) === successor.manifestSha256
      && sha(raw) === '5204a1dbee15fc65f16d0c229c0ddba3ee1b83f2f2de380dacda40c16e8e400a'
      && next.schemaVersion === 'USKOCI_R10_RETENTION_FOLLOWUP_V1'
      && next.beforeFunctionCount === 795 && next.afterFunctionCount === 797 && next.relationCount === 170
      && next.changed.length === 9 && next.added.length === 2 && next.noRelationalDdl === true
      && next.sourceAttestationWritten === false && next.policyWritten === false && next.readinessAdvanced === false
      && next.nativePreimage.runId === 49173065999
      && next.nativePreimage.sourceSha === '637d43b4fbb452f6b3ddffd0ad7b1c1881df7a98'
      && next.nativePreimage.applicationSha256 === '45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68'
      && next.files['definitions.sql'] === '556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a'
      && next.files['preimage.json'] === 'bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f'
      && next.files['expected-catalog-delta.json'] === 'fc965c44410edee673d8f8ba1d033f3bb68e7ee1f82f4f66ea098e7760da979c'
      && Object.entries(next.files).every(([name, expected]) => path.basename(name) === name && HASH.test(expected)
        && sha(fs.readFileSync(path.join(directory, name))) === expected), 'LOCAL_EXPORT_R10_SUCCESSOR_SOURCE_MISMATCH');
    const intersections = next.changed.filter(change => rows.some(row => row.signature === change.signature));
    demand(JSON.stringify(intersections.map(change => change.signature).sort()) === JSON.stringify([
      'private.closure_erasure_program_digest_v5()', 'private.closure_source_digest_v5()', 'private.retention_ai_source_ready()']),
    'LOCAL_EXPORT_R10_SUCCESSOR_FOOTPRINT_MISMATCH');
    for (const row of rows) {
      const change = intersections.find(value => value.signature === row.signature);
      if (!change) continue;
      demand(change.beforeBodyMd5 === row.body_md5 && /^[a-f0-9]{32}$/.test(change.afterBodyMd5)
        && change.owner === row.owner && JSON.stringify(acl(change.acl)) === JSON.stringify(acl(row.acl)),
      'LOCAL_EXPORT_R10_SUCCESSOR_PREIMAGE_MISMATCH');
      row.body_md5 = change.afterBodyMd5;
    }
    demand(rows.length === 29, 'LOCAL_EXPORT_CANDIDATE_COHORT_INVALID');
    return rows;
  }
  if (successor?.scenario === 'profile-retired-candidate') {
    demand(HASH.test(successor.manifestSha256) && HASH.test(successor.retentionManifestSha256)
      && JSON.stringify(Object.keys(successor).sort()) === JSON.stringify(['manifestSha256', 'retentionManifestSha256', 'scenario']),
    'LOCAL_EXPORT_PROFILE_SUCCESSOR_INVALID');
    // Preserve the reviewed WI70 -> O10 -> SQL004 chain. SQL004 may advance
    // only its three complete existing definitions, never an arbitrary body.
    const rows = exportCohortRequirements({ scenario: 'need-retention-candidate', manifestSha256: successor.retentionManifestSha256 });
    const directory = path.join(ROOT, 'scripts/lab/profile-retired-final-20261213');
    const raw = fs.readFileSync(path.join(directory, 'manifest.json')), next = JSON.parse(raw);
    demand(sha(raw) === successor.manifestSha256 && next.scope === 'SQL004_RETIRED_PROFILE_FOUR_COLUMNS'
      && next.beforeFunctionCount === 797 && next.afterFunctionCount === 795 && next.relationCount === 170
      && next.finalIntegrationAdmission === 'QUALIFIED_797_SQL_HTTP_AUTH_SOURCE'
      && next.nativeSourceCommit === 'c8e85d42f4def03667911eb7592825275b86f94b' && next.nativeRun === 49159911907
      && next.readinessActivated === false && next.bindingsWritten === false
      && next.added.length === 0 && next.changed.length === 3
      && JSON.stringify(next.changed.map(row => row.signature).sort()) === JSON.stringify([
        'private.closure_redaction_patch_v5(text,jsonb,uuid,uuid)', 'private.closure_taxonomy_reset_sections_v1()',
        'private.guard_worker_fact_authority()'])
      && !next.removedFunctions.some(signature => rows.some(row => row.signature === signature))
      && sha(fs.readFileSync(path.join(directory, 'preimage.json'))) === next.preimageSha256
      && Object.entries(next.files).every(([name, expected]) => path.basename(name) === name && HASH.test(expected)
        && sha(fs.readFileSync(path.join(directory, name))) === expected), 'LOCAL_EXPORT_PROFILE_SUCCESSOR_SOURCE_MISMATCH');
    for (const row of rows) {
      const change = next.changed.find(value => value.signature === row.signature);
      if (!change) continue;
      demand(change.beforeBodyMd5 === row.body_md5 && /^[a-f0-9]{32}$/.test(change.afterBodyMd5)
        && change.owner === row.owner && JSON.stringify(acl(change.acl)) === JSON.stringify(acl(row.acl)),
      'LOCAL_EXPORT_PROFILE_SUCCESSOR_PREIMAGE_MISMATCH');
      row.body_md5 = change.afterBodyMd5;
    }
    return rows;
  }
  const manifest = JSON.parse(fs.readFileSync(path.join(PACKAGE, 'manifest.json'), 'utf8'));
  const preimageBytes = fs.readFileSync(path.join(PACKAGE, 'preimage.json'));
  const definitions = fs.readFileSync(path.join(PACKAGE, 'definitions.sql'));
  demand(sha(preimageBytes) === manifest.files['preimage.json'] && sha(definitions) === manifest.files['definitions.sql'],
    'LOCAL_EXPORT_CANDIDATE_SOURCE_HASH_MISMATCH');
  const changed = new Map(manifest.changed.map(row => [row.signature, row.afterBodyMd5]));
  const rows = JSON.parse(preimageBytes).functions.map(row => ({ schema: row.schema, name: row.name,
    signature: signature(row), body_md5: changed.get(signature(row)) ?? row.body_md5,
    owner: row.owner, acl: row.acl, settings: row.settings ?? ['search_path=pg_catalog'], security_definer: row.security_definer }));
  for (const row of manifest.added) rows.push({ schema: row.signature.split('.')[0], name: row.signature.split('.')[1].split('(')[0],
    signature: row.signature, body_md5: row.bodyMd5, owner: 'postgres', security_definer: true,
    settings: ['search_path=pg_catalog'], acl: row.signature.startsWith('public.') ? '{postgres=X/postgres,service_role=X/postgres}' : '{postgres=X/postgres}' });
  demand(rows.length === 29 && new Set(rows.map(row => row.signature)).size === rows.length, 'LOCAL_EXPORT_CANDIDATE_COHORT_INVALID');
  if (successor !== undefined) {
    // Only the reviewed retention migration may advance an intersecting body
    // pin. Ownership, ACLs, settings, signatures and all other WI70 pins remain.
    demand(successor?.scenario === 'need-retention-candidate' && HASH.test(successor.manifestSha256)
      && JSON.stringify(Object.keys(successor).sort()) === JSON.stringify(['manifestSha256', 'scenario']),
    'LOCAL_EXPORT_RETENTION_SUCCESSOR_INVALID');
    const directory = path.join(ROOT, 'scripts/lab/need-retention-20261213');
    const raw = fs.readFileSync(path.join(directory, 'manifest.json'));
    demand(sha(raw) === successor.manifestSha256, 'LOCAL_EXPORT_RETENTION_SUCCESSOR_SOURCE_MISMATCH');
    const next = JSON.parse(raw);
    demand(next.scope === 'DERIVED_FROM_771_ISOLATED_NATIVE_PASS_NOT_CURRENT_HOSTED_LAB'
      && next.qualifiedPreimageSource === '94ed81c4868635859351848aff3795fa0bfbac73'
      && next.qualifiedApplicationSha256 === 'e7914e6b75a19fbb2d6007ea8f6266be2a134ee5f5993670f866b5d3fc1e181a'
      && next.beforeFunctionCount === 771 && next.readinessActivated === false && next.bindingsWritten === false
      && Object.entries(next.files).every(([name, expected]) => path.basename(name) === name && HASH.test(expected)
        && sha(fs.readFileSync(path.join(directory, name))) === expected), 'LOCAL_EXPORT_RETENTION_SUCCESSOR_SOURCE_MISMATCH');
    for (const row of rows) {
      const matches = next.changed.filter(value => value.signature === row.signature);
      demand(matches.length <= 1, 'LOCAL_EXPORT_RETENTION_SUCCESSOR_PIN_AMBIGUOUS');
      if (!matches.length) continue;
      const change = matches[0];
      demand(change.beforeBodyMd5 === row.body_md5 && /^[a-f0-9]{32}$/.test(change.afterBodyMd5)
        && change.owner === row.owner && JSON.stringify(acl(change.acl)) === JSON.stringify(acl(row.acl)),
      'LOCAL_EXPORT_RETENTION_SUCCESSOR_PREIMAGE_MISMATCH');
      row.body_md5 = change.afterBodyMd5;
    }
  }
  return rows.sort((a, b) => a.signature.localeCompare(b.signature));
}
function exportCohortNames() { return [...new Set(exportCohortRequirements().map(row => `${row.schema}.${row.name}`))].sort(); }
function admitExportPartsCohort(cohort, successor) {
  if (successor?.scenario === 'operational-retention-candidate') {
    return require('../../r10-operational-retention-20261214/native-rehearsal/cohort.cjs').admitOperationalCohort(cohort, successor);
  }
  demand(Array.isArray(cohort?.functions), 'LOCAL_EXPORT_POST_WI70_CAPTURE_REQUIRED');
  const actual = new Map(cohort.functions.map(row => [signature(row), row]));
  for (const expected of exportCohortRequirements(successor)) {
    const found = actual.get(expected.signature);
    demand(found && found.body_md5 === expected.body_md5 && found.owner === expected.owner
      && JSON.stringify(acl(found.acl)) === JSON.stringify(acl(expected.acl))
      && JSON.stringify(found.settings) === JSON.stringify(expected.settings)
      && found.security_definer === expected.security_definer, 'LOCAL_EXPORT_POST_WI70_CAPTURE_REQUIRED');
    if (expected.fullMetadataSha256) {
      const { digest } = require('../../r10-agreement-content-20261214/native-rehearsal/catalog-projector.cjs');
      demand(digest(found) === expected.fullMetadataSha256, 'LOCAL_EXPORT_AGREEMENT_FULL_METADATA_REQUIRED');
    }
  }
  return cohort;
}

function exportPartsPreflightSQL(targetSQL) {
  demand(typeof targetSQL === 'string' && targetSQL.includes('LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN'), 'LOCAL_EXPORT_LOCAL_TARGET_GUARD_REQUIRED');
  return `BEGIN READ ONLY; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $export_parts$ BEGIN
${targetSQL}
 IF private.retention_ai_source_ready() IS DISTINCT FROM false THEN RAISE EXCEPTION 'LOCAL_EXPORT_READINESS_NOT_CLOSED';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='private.data_export_artifacts'::regclass
  AND relrowsecurity AND relforcerowsecurity AND pg_get_userbyid(relowner)='postgres'
  AND relacl::text='{postgres=arwdDxtm/postgres}') THEN RAISE EXCEPTION 'LOCAL_EXPORT_TABLE_AUTHORITY_DRIFT';END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.data_export_artifacts'::regclass AND attname='part_sha256'
  AND NOT attisdropped AND attnotnull AND atttypid='text[]'::regtype)
 OR NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.data_export_artifacts'::regclass AND attname='uploaded_part_count'
  AND NOT attisdropped AND attnotnull AND atttypid='integer'::regtype)
 OR NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='private.data_export_artifacts'::regclass AND attname='worker_claim_id'
  AND NOT attisdropped AND NOT attnotnull AND atttypid='uuid'::regtype)
 OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='private.data_export_artifacts'::regclass AND conname='export_artifact_parts_shape' AND convalidated)
 OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='private.data_export_artifacts'::regclass AND conname='data_export_artifacts_byte_length_check'
  AND convalidated AND pg_get_constraintdef(oid,true)='CHECK (byte_length > 0)')
 THEN RAISE EXCEPTION 'LOCAL_EXPORT_PARTS_SCHEMA_REQUIRED';END IF;
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='data-export-artifacts' AND name=id AND NOT public
  AND file_size_limit=${PART_BYTES} AND allowed_mime_types=ARRAY['application/octet-stream'])
 THEN RAISE EXCEPTION 'LOCAL_EXPORT_PARTS_BUCKET_REQUIRED';END IF;
END $export_parts$;
SELECT jsonb_build_object('partBytes',${PART_BYTES},'candidateRoutines',29,'snapshotProjectionUnmodified',true,
 'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5());
ROLLBACK;`;
}

function largeExportFixtureSQL({ accountId, conversationId, foreignAccountId, foreignConversationId }, targetSQL) {
  demand([accountId, conversationId, foreignAccountId, foreignConversationId].every(value => UUID.test(value))
    && accountId !== foreignAccountId && conversationId !== foreignConversationId, 'LOCAL_EXPORT_FIXTURE_IDENTITIES_INVALID');
  demand(typeof targetSQL === 'string' && targetSQL.includes('LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN'), 'LOCAL_EXPORT_LOCAL_TARGET_GUARD_REQUIRED');
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $local_export_rows$ BEGIN ${targetSQL}
 IF NOT EXISTS(SELECT 1 FROM public.ai_conversations WHERE id=${sql(conversationId)} AND account_id=${sql(accountId)} AND status='OPEN')
 THEN RAISE EXCEPTION 'LOCAL_EXPORT_OWNED_CONVERSATION_REQUIRED';END IF;
END $local_export_rows$;
-- Natural authoritative aiMessages projection, with every native constraint
-- and trigger enabled. No snapshot/rights function is replaced or shortened.
INSERT INTO public.ai_messages(account_id,conversation_id,role,body)
 SELECT ${sql(accountId)},${sql(conversationId)},'USER','WI70 sintetička poruka '||n::text||': '||repeat('ž',1900)
 FROM generate_series(1,${LARGE_MESSAGE_COUNT}) n;
INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
 VALUES(${sql(foreignConversationId)},${sql(foreignAccountId)},'NEED_INTAKE','OPEN','NEED_FACT_V2');
INSERT INTO public.ai_messages(account_id,conversation_id,role,body)
 VALUES(${sql(foreignAccountId)},${sql(foreignConversationId)},'USER','WI70 foreign message must stay outside the other account export');
SELECT jsonb_build_object('messageCount',count(*),'bodyBytes',sum(octet_length(body)),
 'maximumCharacters',max(char_length(body)),'snapshotFunctionUnmodified',true)
 FROM public.ai_messages WHERE account_id=${sql(accountId)} AND conversation_id=${sql(conversationId)} AND body LIKE 'WI70 sintetička poruka %';
COMMIT;`;
}

function exportDescriptor(status, receiptId) {
  const value = status?.fulfillment;
  demand(status?.request?.receiptId === receiptId && status.request.status === 'READY' && status.downloadAvailable === true
    && value?.artifactAvailable === true && UUID.test(receiptId) && UUID.test(value.artifactGeneration)
    && Number.isSafeInteger(value.byteLength) && value.byteLength > 0 && HASH.test(value.sha256) && /^[0-9a-f]{32}$/.test(value.md5)
    && Number.isFinite(Date.parse(value.artifactExpiresAt)) && Date.parse(value.artifactExpiresAt) > Date.now(), 'LOCAL_EXPORT_READY_DESCRIPTOR_INVALID');
  return { receiptId, artifactGeneration: value.artifactGeneration, artifactExpiresAt: value.artifactExpiresAt,
    byteLength: value.byteLength, sha256: value.sha256, md5: value.md5 };
}
async function prepareExportReady({ request, rpc, actor, receiptId, wait = pause, now = Date.now }) {
  demand(UUID.test(receiptId), 'LOCAL_EXPORT_RECEIPT_INVALID');
  const deadline = now() + 180000; let attempts = 0;
  while (now() < deadline) {
    const prepared = await (await request(actor, '/functions/v1/uskoci-data-export-worker', { body: { action: 'prepare', receiptId } })).json(); attempts++;
    demand(prepared?.receiptId === receiptId && ['READY', 'PROCESSING', 'NOT_READY'].includes(prepared.kind)
      && Object.keys(prepared).every(key => ['receiptId', 'kind', 'code'].includes(key))
      && (prepared.kind === 'NOT_READY' ? ['POLICY_NOT_READY', 'BUSY', 'RETRY_REQUIRED', 'NOT_AVAILABLE'].includes(prepared.code) : prepared.code === undefined),
    'LOCAL_EXPORT_PREPARE_RESPONSE_INVALID');
    const status = await rpc(actor, 'rpc_get_data_export_status', {});
    if (status?.request?.receiptId === receiptId && status.request.status === 'READY') return { descriptor: exportDescriptor(status, receiptId), attempts };
    demand(status?.request?.receiptId === receiptId && ['REQUESTED', 'PROCESSING'].includes(status.request.status)
      && !(prepared.kind === 'NOT_READY' && ['POLICY_NOT_READY', 'NOT_AVAILABLE'].includes(prepared.code)), 'LOCAL_EXPORT_WORKER_NOT_READY');
    // A driver continuation after authoritative readback, not app polling.
    // This respects the existing prepare admission interval; part downloads do not need it.
    await wait(1100);
  }
  throw new Error('LOCAL_EXPORT_PREPARE_DEADLINE');
}

async function boundedBytes(response, length, exact = true) {
  demand(response.body && Number.isSafeInteger(length) && length > 0 && length <= PART_BYTES, 'LOCAL_EXPORT_PART_LENGTH_INVALID');
  const bytes = Buffer.alloc(length), reader = response.body.getReader(); let offset = 0, complete = false;
  try {
    while (true) {
      const chunk = await reader.read();
      try {
        if (chunk.done) break;
        demand(offset + chunk.value.length <= length, 'LOCAL_EXPORT_PART_LENGTH_INVALID');
        bytes.set(chunk.value, offset); offset += chunk.value.length;
      } finally { chunk.value?.fill(0); }
    }
    demand(!exact || offset === length, 'LOCAL_EXPORT_PART_LENGTH_INVALID'); complete = true; return exact ? bytes : bytes.subarray(0, offset);
  } finally { if (!complete) bytes.fill(0); await reader.cancel().catch(() => undefined); }
}
async function readExportPart(request, actor, descriptor, index) {
  const count = Math.ceil(descriptor.byteLength / PART_BYTES), length = Math.min(PART_BYTES, descriptor.byteLength - index * PART_BYTES);
  demand(Number.isSafeInteger(index) && index >= 0 && index < count, 'LOCAL_EXPORT_PART_INDEX_INVALID');
  const response = await request(actor, '/functions/v1/uskoci-data-export-download', {
    body: { receiptId: descriptor.receiptId, artifactGeneration: descriptor.artifactGeneration, partIndex: index } });
  let bytes;
  try {
    const get = name => response.headers.get(name), expiry = Date.parse(get('x-uskoci-export-expires-at'));
    demand(response.status === 200 && get('content-type')?.split(';')[0] === 'application/octet-stream'
      && get('content-length') === String(length) && get('x-uskoci-export-byte-length') === String(descriptor.byteLength)
      && get('x-uskoci-export-receipt') === descriptor.receiptId && get('x-uskoci-export-generation') === descriptor.artifactGeneration
      && get('x-uskoci-export-part-index') === String(index) && get('x-uskoci-export-part-count') === String(count)
      && get('x-uskoci-export-sha256') === descriptor.sha256 && get('x-uskoci-export-md5') === descriptor.md5
      && HASH.test(get('x-uskoci-export-part-sha256')) && expiry > Date.now() && expiry <= Date.parse(descriptor.artifactExpiresAt)
      && Date.parse(get('x-uskoci-export-artifact-expires-at')) === Date.parse(descriptor.artifactExpiresAt), 'LOCAL_EXPORT_PART_HEADER_INVALID');
    bytes = await boundedBytes(response, length);
    demand(sha(bytes) === get('x-uskoci-export-part-sha256') && expiry > Date.now(), 'LOCAL_EXPORT_PART_DIGEST_OR_EXPIRY_INVALID');
    return bytes;
  } catch (error) { bytes?.fill(0); await response.body?.cancel().catch(() => undefined); throw error; }
}

async function collectExportDocument(request, actor, descriptor, tempRoot = os.tmpdir()) {
  const directory = fs.mkdtempSync(path.join(tempRoot, 'uskoci-native-export-'));
  const output = path.join(directory, 'export.json'); let handle, whole;
  const sha256 = crypto.createHash('sha256'), md5sum = crypto.createHash('md5'); let written = 0;
  try {
    handle = await fs.promises.open(output, 'wx', 0o600);
    const partCount = Math.ceil(descriptor.byteLength / PART_BYTES);
    for (let index = 0; index < partCount; index++) {
      const bytes = await readExportPart(request, actor, descriptor, index);
      try {
        await handle.writeFile(bytes); sha256.update(bytes); md5sum.update(bytes); written += bytes.length;
      } finally { bytes.fill(0); }
    }
    await handle.sync(); await handle.close(); handle = null;
    demand(written === descriptor.byteLength && fs.statSync(output).size === written
      && sha256.digest('hex') === descriptor.sha256 && md5sum.digest('hex') === descriptor.md5, 'LOCAL_EXPORT_WHOLE_FILE_INVALID');
    // Deliberate bounded-size synthetic fixture inspection in this Node test
    // driver. Production native/web adapters never parse individual raw parts.
    whole = await fs.promises.readFile(output);
    demand(sha(whole) === descriptor.sha256 && md5(whole) === descriptor.md5, 'LOCAL_EXPORT_PHYSICAL_FILE_INVALID');
    const document = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(whole));
    demand(document?.schemaVersion === 'USKOCI_DATA_EXPORT_V2' && document.receiptId === descriptor.receiptId, 'LOCAL_EXPORT_FINAL_JSON_INVALID');
    return { document, proof: { sha256: descriptor.sha256, md5: descriptor.md5, byteLength: written, partCount, finalJsonFiles: 1 } };
  } finally {
    whole?.fill(0);
    try { if (handle) await handle.close(); }
    finally { fs.rmSync(directory, { recursive: true, force: true }); }
  }
}

async function assertExportDenied(response) {
  demand([401, 403, 409].includes(response.status) && !response.headers.has('x-uskoci-export-sha256')
    && response.headers.get('content-type')?.split(';')[0] === 'application/json', 'LOCAL_EXPORT_DENIAL_INVALID');
  const bytes = await boundedBytes(response, 4096, false);
  try { const row = JSON.parse(bytes.toString('utf8'));
    demand(row && Object.keys(row).length === 1 && ['AUTH_REQUIRED', 'EXPORT_NOT_AVAILABLE'].includes(row.code), 'LOCAL_EXPORT_DENIAL_INVALID');
  } finally { bytes.fill(0); }
}

function assertExpiredExportGrant(error) {
  demand(error?.code === '55000' && error.message === 'EXPORT_GRANT_EXPIRED', 'LOCAL_EXPORT_EXPIRED_GRANT_RESOLVED');
}

async function readExpiredExportGrant(response) {
  // Observed native PostgREST maps SQLSTATE 55000 to HTTP 500. Accept that
  // transport only for this deliberate negative probe and its exact SQL error;
  // an unrelated 500 or a different authority failure remains a failure.
  demand(response?.status === 500, 'LOCAL_EXPORT_EXPIRED_GRANT_HTTP_STATUS');
  const bytes = await boundedBytes(response, 4096, false);
  try {
    const error = JSON.parse(bytes.toString('utf8')); assertExpiredExportGrant(error);
    return { code: error.code, message: error.message };
  } finally { bytes.fill(0); }
}

async function storageObjectAbsent(response) {
  if (![400, 404].includes(response.status)) { await response.body?.cancel(); return false; }
  let bytes;
  try {
    bytes = await boundedBytes(response, 4096, false);
    const row = JSON.parse(bytes.toString('utf8')), code = row?.code ?? row?.error;
    const statuses = [row?.statusCode, row?.httpStatusCode].filter(value => value !== undefined);
    return ['NoSuchKey', 'not_found'].includes(code) && (row.error === undefined || ['NoSuchKey', 'not_found'].includes(row.error))
      && statuses.every(value => String(value) === '404') && (response.status === 404 || statuses.length > 0);
  } catch { return false; } finally { bytes?.fill(0); }
}

function shortenGrantFixtureSQL({ receiptId, artifactGeneration, downloadGrantId }, targetSQL) {
  demand([receiptId, artifactGeneration, downloadGrantId].every(value => UUID.test(value)), 'LOCAL_EXPORT_GRANT_FIXTURE_INVALID');
  demand(typeof targetSQL === 'string' && targetSQL.includes('LOCAL_QUALIFICATION_HOSTED_MARKER_FORBIDDEN'), 'LOCAL_EXPORT_LOCAL_TARGET_GUARD_REQUIRED');
  return `BEGIN;SET LOCAL search_path=pg_catalog;
DO $local_grant$ BEGIN ${targetSQL} END $local_grant$;
UPDATE private.data_export_artifacts SET download_grant_expires_at=least(clock_timestamp()+interval '200 milliseconds',artifact_expires_at)
 WHERE id=${sql(artifactGeneration)} AND receipt_id=${sql(receiptId)} AND download_grant_id=${sql(downloadGrantId)}
 AND verified_at IS NOT NULL AND deleted_at IS NULL;
SELECT jsonb_build_object('shortFutureGrant',download_grant_expires_at>clock_timestamp()) FROM private.data_export_artifacts
 WHERE id=${sql(artifactGeneration)} AND receipt_id=${sql(receiptId)} AND download_grant_id=${sql(downloadGrantId)};
COMMIT;`;
}

module.exports = { PART_BYTES, LARGE_MESSAGE_COUNT, exportCohortRequirements, exportCohortNames, admitExportPartsCohort,
  exportPartsPreflightSQL, largeExportFixtureSQL, exportDescriptor, prepareExportReady, boundedBytes, readExportPart,
  collectExportDocument, assertExportDenied, assertExpiredExportGrant, readExpiredExportGrant, storageObjectAbsent, shortenGrantFixtureSQL };
