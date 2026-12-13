'use strict';
// Extension of the existing owned native HTTP driver. No environment, secrets,
// network target selection or stack lifecycle is accepted here. The caller
// owns exact source/policy admission and restores both in its finally block.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HASH = /^[0-9a-f]{64}$/;
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const demand = (condition, code) => { if (!condition) throw new Error('O10_NATIVE_STORAGE_' + code); };
// Valid synthetic 1x1 JPEG (287 bytes). This qualifies Storage deletion, not
// the separate media sanitizer, photo UI or physical-device capture path.
const JPEG = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAABAAEDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAABAb/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCYAHQj/9k=';

function absentEnvelope(status, body) {
  if (![400, 404].includes(status) || !body || typeof body !== 'object' || Array.isArray(body)) return false;
  const code = body.code ?? body.error;
  if (!['NoSuchKey', 'not_found'].includes(code)
    || (body.error !== undefined && !['NoSuchKey', 'not_found'].includes(body.error))) return false;
  const statuses = [body.statusCode, body.httpStatusCode].filter(value => value !== undefined);
  return statuses.every(value => value === 404 || value === '404') && (status === 404 || statuses.length > 0);
}

async function qualifyNeedRetention(context) {
  demand(context && typeof context === 'object', 'CONTEXT_REQUIRED');
  const { execute, request, serviceRPC, record, targetSQL, accountId } = context;
  demand([execute, request, serviceRPC, record].every(fn => typeof fn === 'function')
    && typeof targetSQL === 'string' && targetSQL.trim().length > 0
    && typeof accountId === 'string' && UUID.test(accountId), 'CONTEXT_INVALID');
  const ids = Object.fromEntries(['needId', 'sharedNeedId', 'conversationId', 'assetId'].map(key => [key, context[key] ?? crypto.randomUUID()]));
  demand(Object.values(ids).every(value => typeof value === 'string' && UUID.test(value))
    && new Set([accountId, ...Object.values(ids)]).size === 5, 'FIXTURE_IDENTITIES_INVALID');
  const setup = fs.readFileSync(path.join(__dirname, '../fixtures/scenario-setup.sql'), 'utf8');
  const behavior = fs.readFileSync(path.join(__dirname, 'storage-behavior.sql'), 'utf8');
  const bytes = Buffer.from(JPEG, 'base64'), contentSha = sha(bytes);
  const objectPath = `${accountId}/v5/${ids.assetId}/${contentSha}.jpg`;
  const transaction = text => `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL statement_timeout='120s';
DO $o10_owned$ BEGIN ${targetSQL} END $o10_owned$;
SET LOCAL uskoci.r01.bootstrap='LOCAL_ONLY';
${setup}
${behavior}
${text}
SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`;
  const run = text => execute(transaction(text)).at(-1);
  const assertProof = (proof, phase) => {
    demand(proof?.status === 'PASS' && proof.phase === phase && proof.checks && Object.values(proof.checks).every(v => v === true)
      && ['sourceSha256', 'erasureSha256', 'schemaSha256'].every(k => HASH.test(proof[k])), 'SQL_PHASE_' + phase);
    return proof;
  };
  const maintenance = async () => {
    const response = await request(null, '/functions/v1/uskoci-account-closure-worker',
      { service: true, body: { action: 'maintenance', maxSteps: 1 } });
    const result = await response.json();
    demand(result?.kind === 'MAINTENANCE_CHECKED' && result.retention && result.retention.notReady === false
      && result.retention.blocked === 0, 'MAINTENANCE_NOT_ADMITTED');
    return result.retention;
  };
  run(`SELECT pg_temp.retention_storage_assert(private.retention_ai_source_ready()
 AND private.retention_need_binding() IS NOT NULL,'runner source and policy admission');
 SELECT pg_temp.retention_storage_assert(NOT EXISTS(SELECT 1 FROM public.needs WHERE id IN(${sql(ids.needId)},${sql(ids.sharedNeedId)}))
 AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-media' AND name=${sql(objectPath)}),'fresh owned identities');
 SELECT jsonb_build_object('status','PASS');`);
  const upload = await request(null, '/storage/v1/object/profile-media/' + objectPath, {
    service: true, binary: true, body: bytes, headers: { 'Content-Type': 'image/jpeg', 'x-upsert': 'false' }, statuses: [200, 201],
  });
  await upload.body?.cancel();
  const fixture = run(`SELECT pg_temp.o10_storage_fixture(${sql(accountId)},${sql(ids.needId)},${sql(ids.conversationId)},
 ${sql(ids.assetId)},${sql(objectPath)},${sql(contentSha)},${bytes.length});
 SELECT pg_temp.o10_terminal(${sql(ids.needId)},clock_timestamp()-interval '31 days');
 SELECT pg_temp.o10_auth(${sql(accountId)},'service_role');
 DO $queue$ DECLARE claim jsonb;result jsonb;BEGIN
  claim:=private.claim_need_retention_job(${sql(accountId)});
  PERFORM pg_temp.retention_storage_assert(claim->>'kind'='CLAIMED' AND claim->>'phase'='RETENTION_END','real thirty-day claim');
  result:=private.execute_need_retention_job((claim->>'jobId')::uuid,(claim->>'attemptId')::uuid);
  PERFORM pg_temp.retention_storage_assert(result->>'status'='WAITING' AND result->>'code'='STORAGE_PENDING'
   AND result->'storagePending'='true'::jsonb,'real executor queued Storage');
 END $queue$;
 SELECT jsonb_build_object('jobId',j.id,'actionId',a.id,'attemptId',a.attempt_id,'policySha256',j.policy_sha256,
  'actionCount',(SELECT count(*) FROM private.retention_storage_actions WHERE job_id=j.id),
  'state',a.state,'sourceCurrent',j.source_sha256=private.retention_need_candidate(j.need_id)->>'sha256')
 FROM private.retention_jobs j JOIN private.retention_storage_actions a ON a.job_id=j.id
 WHERE j.need_id=${sql(ids.needId)} AND a.asset_id=${sql(ids.assetId)};`);
  demand(fixture && ['jobId', 'actionId', 'attemptId'].every(k => UUID.test(fixture[k]))
    && fixture.actionCount === 1 && fixture.state === 'PENDING' && fixture.sourceCurrent === true, 'REAL_STORAGE_QUEUE_MISSING');
  const phase = name => assertProof(run(`SELECT pg_temp.retention_storage_behavior(${sql(name)},${sql(fixture.jobId)},${sql(fixture.actionId)},${sql(ids.sharedNeedId)});`), name);
  record('needRetentionNativeStorageNegativeControls', phase('PRE_HTTP'));
  const keys = { p_job_id: fixture.jobId, p_action_id: fixture.actionId, p_attempt_id: fixture.attemptId };
  const dispatched = await serviceRPC('rpc_dispatch_retention_storage_action_service', keys);
  demand(dispatched?.admitted === true && dispatched.action?.state === 'DISPATCHED'
    && dispatched.action.kind === 'STORAGE_DELETE' && dispatched.action.bucket === 'profile-media'
    && dispatched.action.jobId === fixture.jobId && dispatched.action.accountId === accountId
    && dispatched.action.actionId === fixture.actionId && dispatched.action.attemptId === fixture.attemptId
    && dispatched.action.objectPath === objectPath && dispatched.action.policySha256 === fixture.policySha256, 'INITIAL_DISPATCH_FAILED');
  // The caller stops after a real admitted dispatch and sends no DELETE. This
  // models delivery interruption; it is not described as physical packet loss.
  const unknown = await maintenance();
  demand(unknown.checked === 1 && unknown.verified === 0 && unknown.pending === 1, 'UNKNOWN_INCORRECTLY_SETTLED');
  const stillPresent = Buffer.from(await (await request(null, '/storage/v1/object/profile-media/' + objectPath,
    { service: true, method: 'GET' })).arrayBuffer());
  demand(stillPresent.length === bytes.length && sha(stillPresent) === contentSha, 'DISPATCH_REPLAY_DELETED_OBJECT');
  stillPresent.fill(0);
  record('needRetentionInterruptedDispatchKeepsActualObject', { unknownOutcome: true, verified: false,
    sameBytesReadByHTTP: true, byteLength: bytes.length, sha256: contentSha, simulatedDeliveryInterruption: true });
  record('needRetentionControlledPresentRetry', phase('RETRY_PRESENT'));
  const settled = await maintenance();
  demand(settled.checked === 1 && settled.verified === 1 && settled.pending === 0, 'STORAGE_NOT_VERIFIED');
  const absent = await request(null, '/storage/v1/object/profile-media/' + objectPath,
    { service: true, method: 'GET', statuses: [400, 404] });
  demand(absentEnvelope(absent.status, await absent.json()), 'HTTP_ABSENCE_NOT_PROVEN');
  record('needRetentionActualStorageObjectAbsent', { physicalHTTPAbsence: true, exactPath: true,
    actualEdgeWorker: true, verifiedActions: 1, policySeconds: 2592000 });
  record('needRetentionVerifiedStorageReplay', phase('VERIFIED'));
  const purged = run(`SELECT pg_temp.o10_auth(${sql(accountId)},'service_role');
 DO $purge$ DECLARE claim jsonb;result jsonb;BEGIN
  claim:=private.claim_need_retention_job(${sql(accountId)});
  PERFORM pg_temp.retention_storage_assert(claim->>'jobId'=${sql(fixture.jobId)} AND claim->>'kind'='CLAIMED','same real job resumes');
  result:=private.execute_need_retention_job((claim->>'jobId')::uuid,(claim->>'attemptId')::uuid);
  PERFORM pg_temp.retention_storage_assert(result->>'status'='SUCCEEDED' AND result->'deletedNeed'='true'::jsonb,'core removes expired task');
 END $purge$;
 SELECT pg_temp.retention_storage_behavior('AFTER_PURGE',${sql(fixture.jobId)},${sql(fixture.actionId)},${sql(ids.sharedNeedId)});`);
  record('needRetentionCorePurgeAndReceiptReplay', assertProof(purged, 'AFTER_PURGE'));
  const afterReplay = await maintenance();
  demand(afterReplay.checked === 0 && afterReplay.verified === 0 && afterReplay.pending === 0, 'VERIFIED_ACTION_REDISPATCHED');
  record('needRetentionMaintenanceHasNoSecondDispatch', { checked: 0, noDuplicateAction: true, sharedNegativeNeedRolledBack: true });
  bytes.fill(0);
  return { status: 'PASS', realStorageObjectsDeleted: 1, policySeconds: 2592000,
    sourceFiles: { 'storage-behavior.sql': sha(behavior), 'scenario-setup.sql': sha(setup),
      'local-http-need-retention.cjs': sha(fs.readFileSync(__filename)) } };
}

module.exports = { qualifyNeedRetention, absentEnvelope };
