'use strict';
// Extension of the existing owned local HTTP driver. The caller supplies the
// already admitted transport and real Auth sessions. This module accepts no
// environment, credentials, URL, hosted project or alternative Storage owner.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { absentEnvelope } = require('../../need-retention-20261213/native-rehearsal/local-http-need-retention.cjs');
const ROOT = path.resolve(__dirname, '../../../..');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HASH = /^[0-9a-f]{64}$/;
const MARKER = 'Sadržaj uklonjen po isteku roka čuvanja.';
const POLICY_ID = '00000000-0000-4000-8000-00000000fc02';
const CONTRACT = Object.freeze({ schemaVersion: 1, adapterVersion: 'R53_AGREEMENT_MESSAGES_COMPLETED_V1',
  dataset: 'AGREEMENT_MESSAGES', dataClass: 'AGREEMENT_MESSAGES', action: 'REDACT_CONTENT_AND_DELETE_MEDIA',
  trigger: 'CANONICAL_COMPLETED_AGREEMENT', calendarYears: 1, calendarZone: 'UTC' });
const PRIVATE_FIELDS = ['source_scope', 'mutation_certificate', 'result', 'updated_at'];
const METADATA_FIELDS = ['id', 'account_id', 'conversation_id', 'dataset', 'status', 'attempt_id', 'attempt_number',
  'lease_until', 'policy_id', 'policy_sha256', 'source_sha256', 'due_at', 'next_attempt_at', 'last_code', 'created_at',
  'need_id', 'phase', 'agreement_id', 'group_id'].sort();
const COLUMNS = [...METADATA_FIELDS, ...PRIVATE_FIELDS].sort();
const OPERATIONAL_METADATA_FIELDS = [...METADATA_FIELDS, 'media_relation', 'media_asset_id'].sort();
const OPERATIONAL_COLUMNS = [...OPERATIONAL_METADATA_FIELDS, ...PRIVATE_FIELDS].sort();
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const demand = (condition, code) => { if (!condition) throw new Error('AGREEMENT_NATIVE_HTTP_' + code); };
const metadataSQL = alias => `to_jsonb(${alias})-ARRAY[${PRIVATE_FIELDS.map(sql).join(',')}]`;

function admitReceipts(rows, operationalSchema = false) {
  demand(Array.isArray(rows) && rows.length === 2 && new Set(rows.map(row => row?.id)).size === 2, 'EXPECTED_TWO_RECEIPTS_REQUIRED');
  for (const row of rows) {
    demand(row && typeof row === 'object' && !Array.isArray(row)
      && JSON.stringify(Object.keys(row).sort()) === JSON.stringify(operationalSchema ? OPERATIONAL_METADATA_FIELDS : METADATA_FIELDS)
      && (!operationalSchema || (row.media_relation === null && row.media_asset_id === null))
      && ['id', 'account_id', 'attempt_id', 'policy_id'].every(key => typeof row[key] === 'string' && UUID.test(row[key]))
      && row.dataset === 'AGREEMENT_MESSAGES' && row.phase === 'RETENTION_END' && row.status === 'SUCCEEDED'
      && row.conversation_id === null && row.need_id === null
      && ((row.agreement_id === null && UUID.test(row.group_id)) || (row.group_id === null && UUID.test(row.agreement_id)))
      && Number.isInteger(row.attempt_number) && row.attempt_number > 0
      && ['policy_sha256', 'source_sha256'].every(key => typeof row[key] === 'string' && HASH.test(row[key]))
      && ['lease_until', 'due_at', 'created_at'].every(key => typeof row[key] === 'string' && Number.isFinite(Date.parse(row[key])))
      && row.next_attempt_at === null && row.last_code === null, 'EXPECTED_RECEIPT_INVALID');
  }
  demand(rows.filter(row => row.agreement_id !== null).length === 1 && rows.filter(row => row.group_id !== null).length === 1
    && rows[0].account_id === rows[1].account_id, 'EXPECTED_PRIVATE_AND_GROUP_RECEIPTS_REQUIRED');
  return Object.freeze(rows.map(row => Object.freeze({ ...row })));
}

function agreementContentClosureReadbackSQL(expectedReceipts, operationalSchema = false) {
  const rows = admitReceipts(expectedReceipts, operationalSchema);
  return `WITH expected AS (SELECT value metadata FROM jsonb_array_elements(${sql(JSON.stringify(rows))}::jsonb)),
    jobs AS (SELECT * FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES')
    SELECT jsonb_build_object('agreementContentJobs',(SELECT count(*) FROM jobs),
      'agreementContentStorageActions',(SELECT count(*) FROM private.retention_storage_actions),
      'agreementContentReceiptShape',jsonb_build_object(
        'knownColumns',(SELECT array_agg(attname::text ORDER BY attname)=ARRAY[${(operationalSchema ? OPERATIONAL_COLUMNS : COLUMNS).map(sql).join(',')}]
          FROM pg_attribute WHERE attrelid='private.retention_jobs'::regclass AND attnum>0 AND NOT attisdropped),
        'expectedMetadataMatches',(SELECT count(*) FROM jobs j JOIN expected e ON ${metadataSQL('j')}=e.metadata),
        'exactRedactedReceipts',(SELECT count(*) FROM jobs WHERE source_scope IS NULL AND mutation_certificate IS NULL
          AND result='{"erasedBy":"AF-D22"}'::jsonb),
        'canonicalPatchOffenders',(SELECT count(*) FROM jobs j LEFT JOIN private.closure_executions_v5 e
          ON e.account_id=j.account_id AND e.state='CLOSED' WHERE e.account_id IS NULL
          OR private.closure_redaction_patch_v5('private.retention_jobs',to_jsonb(j),j.account_id,e.generation) IS NOT NULL),
        'expectedClosedOwners',(SELECT count(*) FROM expected x JOIN private.closure_executions_v5 e
          ON e.account_id=(x.metadata->>'account_id')::uuid AND e.state='CLOSED')))`;
}

function assertAgreementContentClosureReadback(observed) {
  const shape = observed?.agreementContentReceiptShape;
  demand(observed?.agreementContentJobs === 2 && observed.agreementContentStorageActions === 0
    && shape && typeof shape === 'object' && !Array.isArray(shape) && shape.knownColumns === true
    && shape.expectedMetadataMatches === 2 && shape.exactRedactedReceipts === 2
    && shape.canonicalPatchOffenders === 0 && shape.expectedClosedOwners === 2, 'FINAL_CLOSURE_RESIDUE');
}

function transaction(targetSQL, text) {
  return `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL statement_timeout='120s';
    DO $owned$ BEGIN ${targetSQL} END $owned$;
    ${text}
    SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`;
}

function businessFixtureSQL(businessSQL, actorIds, needId, targetSQL) {
  const actors = Object.fromEntries(Object.entries(actorIds).map(([name, id]) => [name, { id }]));
  let source = businessSQL(actors, needId).source;
  const replacements = [
    ['group-media-fixture:', 'agreement-content:' + needId + ':', 2],
    ["'Tehničko crtanje',4,'REMOTE_ANYTIME'", "'Tehničko crtanje',3,'REMOTE_ANYTIME'", 1],
    ["'required_slots',4", "'required_slots',3", 1],
  ];
  for (const [from, to, count] of replacements) {
    demand(source.split(from).length - 1 === count, 'BUSINESS_FIXTURE_SOURCE_CHANGED');
    source = source.replaceAll(from, to);
  }
  const anchor = "SELECT set_config('request.jwt.claims','{}',true);";
  demand(source.split(anchor).length === 2, 'BUSINESS_FIXTURE_GUARD_BOUNDARY_CHANGED');
  return source.replace(anchor, `DO $owned$ BEGIN ${targetSQL} END $owned$; ${anchor}`);
}

// Same reviewed, synthetic classification input as the relational fixture:
// actual catalog snapshot, signed commit, binding and publication guards run.
// No model/geocoder is invoked and no application trigger is disabled.
function prepareParentSQL(needId, requesterId) {
  return `DO $parent$ DECLARE n uuid:=${sql(needId)}; owner uuid:=${sql(requesterId)};
    category record; catalog jsonb; profile uuid; review uuid:=gen_random_uuid(); request_key uuid:=gen_random_uuid();
    conversation uuid:=gen_random_uuid(); plans jsonb; envelope jsonb; result jsonb; handoff jsonb:='{"required":false}';
  BEGIN
    PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',owner,'role','authenticated')::text,true);
    SELECT id INTO STRICT profile FROM public.app_profiles WHERE account_id=owner AND kind='REQUESTER';
    SELECT c.id,c.label INTO STRICT category FROM private.work_taxonomy_categories c
      WHERE c.state='ESTABLISHED' AND c.node_kind='SERVICE' AND EXISTS(
        SELECT 1 FROM private.taxonomy_service_path_witness_v2(c.id,'REMOTE') w WHERE w.depth=0 AND w.mode_supported)
      ORDER BY c.id LIMIT 1;
    catalog:=private.taxonomy_catalog_snapshot_v2();
    UPDATE public.needs SET category=category.label WHERE id=n AND status='DRAFT' AND required_slots=3;
    IF NOT FOUND THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_PARENT_NOT_FRESH'; END IF;
    plans:=jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',catalog#>'{snapshot,version}',
      'catalogFingerprint',catalog->>'catalogFingerprint','action','REUSE_EXISTING','service',category.label,
      'mode','REMOTE','categoryId',category.id,'handoff',handoff));
    envelope:=jsonb_build_object('reviewId',review,'accountId',owner,'profileId',profile,'canAccept',true,
      'classificationState','READY','classificationCatalogSchema','CATALOG_TREE_V2',
      'classificationCatalogVersion',catalog#>'{snapshot,version}','classificationCatalogFingerprint',catalog->>'catalogFingerprint',
      'classificationCandidates',plans,'reviewedServiceModes',jsonb_build_array(jsonb_build_object('service',category.label,'mode','REMOTE')),
      'publicProjection',jsonb_build_array(jsonb_build_object('key','need.category','status','CONFIRMED','value',category.label),
        jsonb_build_object('key','need.handoff','status','CONFIRMED','value',handoff)),
      'location','{"geography":{"mode":"REMOTE"}}'::jsonb);
    INSERT INTO public.need_requirement_details(need_id,handoff) VALUES(n,handoff);
    INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
      VALUES(conversation,owner,'NEED_INTAKE','OPEN','NEED_FACT_V2');
    INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at)
      VALUES(review,owner,conversation,profile,encode(extensions.digest(envelope::text,'sha256'),'hex'),'{}',
        envelope||jsonb_build_object('displayedContentDigest',encode(extensions.digest(
          jsonb_build_object('envelope',envelope,'policy','{}'::jsonb)::text,'sha256'),'hex')),clock_timestamp()+interval '1 day');
    INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
      VALUES(review,owner,request_key,n,1,'ACCEPTED');
    result:=private.taxonomy_commit_signed_capture_v2(owner,request_key,'NEED_SERVICE',review);
    IF result->>'status'<>'COMMITTED_V2' OR result#>>'{items,0,categoryId}'<>category.id::text
      THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_CLASSIFICATION_NOT_COMMITTED'; END IF;
    result:=public.rpc_taxonomy_bind_reviewed_need_service(owner,request_key,review,n,1);
    IF result->>'status'<>'BOUND_NEED_REVISION_V2' OR result->'executionScopes'<>'["REMOTE"]'::jsonb
      OR private.taxonomy_need_scope_admitted_v2(n,'REMOTE') IS DISTINCT FROM true
      THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_PARENT_NOT_BOUND'; END IF;
    UPDATE public.ai_conversations SET bound_need_id=n,status='COMPLETED',completed_at=clock_timestamp() WHERE id=conversation;
    PERFORM set_config('uskoci.need_lifecycle','PUBLISH',true);
    UPDATE public.needs SET status='PUBLISHED',published_at=statement_timestamp() WHERE id=n;
    IF NOT EXISTS(SELECT 1 FROM private.dispatch_publications_v1 WHERE need_id=n AND captured_revision=1
      AND task_inputs#>'{scopeWitness,REMOTE,admitted}'='true'::jsonb)
      THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_PUBLICATION_NOT_BOUND'; END IF;
    PERFORM set_config('uskoci.need_lifecycle','SELECT',true);
    UPDATE public.needs SET status='ACTIVE' WHERE id=n;
  END $parent$; SELECT jsonb_build_object('parentReady',true);`;
}

async function qualifyAgreementContent(context) {
  demand(context && typeof context === 'object', 'CONTEXT_REQUIRED');
  const { execute, request, rpc, serviceRPC, media, denied, record, targetSQL, actorIds, businessSQL, png, operationalSchema = false } = context;
  demand(typeof operationalSchema === 'boolean', 'SCHEMA_SCOPE_REQUIRED');
  demand([execute, request, rpc, serviceRPC, media, denied, record, businessSQL, png].every(fn => typeof fn === 'function')
    && typeof targetSQL === 'string' && targetSQL.trim().length > 0
    && ['requester', 'photo', 'voice', 'outsider', 'retention'].every(name => UUID.test(actorIds?.[name]))
    && new Set(Object.values(actorIds)).size === 5, 'CONTEXT_INVALID');
  const run = async text => (await execute(transaction(targetSQL, text))).at(-1);
  const needId = crypto.randomUUID(), owner = actorIds.photo, assets = [];
  const original = await run(`SELECT jsonb_build_object('document',retention_execution,
      'sourceReady',private.retention_ai_source_ready(),
      'agreementJobs',(SELECT count(*) FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES'),
      'unverifiedActions',(SELECT count(*) FROM private.retention_storage_actions WHERE state<>'VERIFIED'))
    FROM private.retention_policy_sets WHERE id=${sql(POLICY_ID)};`);
  const originalPolicy = original?.document;
  demand(original?.sourceReady === true && original.agreementJobs === 0 && original.unverifiedActions === 0
    && originalPolicy && typeof originalPolicy === 'object' && !Array.isArray(originalPolicy)
    && originalPolicy.adapterVersion === 'P3_AI_ABANDONED_UNBOUND_V1' && !Object.hasOwn(originalPolicy, 'agreementMessages'),
  'ORIGINAL_POLICY_OR_SOURCE_NOT_ADMITTED');
  const voicePath = 'scripts/fixtures/voice-m4a/v5_android_mdta_synthetic.m4a';
  const voice = fs.readFileSync(path.join(ROOT, voicePath)), photo = png();
  demand(Buffer.isBuffer(photo) && photo.length > 0 && voice.length > 0, 'MEDIA_FIXTURE_MISSING');
  let expectedReceipts;
  try {
    const configured = await run(`DO $policy$ DECLARE original jsonb:=${sql(JSON.stringify(originalPolicy))}; next jsonb; BEGIN
      IF (SELECT retention_execution FROM private.retention_policy_sets WHERE id=${sql(POLICY_ID)}) IS DISTINCT FROM original
        OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_POLICY_CHANGED'; END IF;
      next:=(original-'contentSha256')||jsonb_build_object('agreementMessages',${sql(JSON.stringify(CONTRACT))}::jsonb);
      UPDATE private.retention_policy_sets SET retention_execution=next||jsonb_build_object('contentSha256',
        encode(extensions.digest(next::text,'sha256'),'hex')) WHERE id=${sql(POLICY_ID)};
      IF private.retention_agreement_binding() IS NULL THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_BINDING_NOT_READY'; END IF;
      END $policy$; SELECT jsonb_build_object('configured',true);`);
    demand(configured?.configured === true, 'POLICY_FIXTURE_NOT_CONFIGURED');
    const domain = (await execute(businessFixtureSQL(businessSQL, actorIds, needId, targetSQL))).at(-1);
    demand(domain?.needId === needId && ['groupId', 'privateAgreementId', 'secondAgreementId'].every(key => UUID.test(domain[key]))
      && new Set(Object.values(domain)).size === 4, 'BUSINESS_FIXTURE_INVALID');
    demand((await run(prepareParentSQL(needId, actorIds.requester)))?.parentReady === true, 'PARENT_NOT_READY');

    for (const grouped of [false, true]) for (const kind of ['PHOTO', 'VOICE']) {
      const key = crypto.randomUUID(), bytes = kind === 'PHOTO' ? photo : voice;
      const operation = grouped ? 'group-media-upload' : kind === 'PHOTO' ? 'agreement-upload' : 'agreement-voice-upload';
      const headers = { 'x-media-target': grouped ? domain.groupId : domain.privateAgreementId,
        'x-media-request-id': key, 'Content-Type': kind === 'PHOTO' ? 'image/png' : 'audio/mp4',
        ...(grouped ? { 'x-media-scope': kind } : { 'x-media-version': '1' }) };
      const receipt = await (await media('photo', operation, bytes, { binary: true, headers })).json();
      const replay = await (await media('photo', operation, bytes, { binary: true, headers })).json();
      demand(receipt?.state === 'READY' && UUID.test(receipt.assetId) && replay?.assetId === receipt.assetId && replay.state === 'READY'
        && (grouped ? receipt.kind === kind && receipt.groupId === domain.groupId : receipt.agreementId === domain.privateAgreementId), 'UPLOAD_OR_REPLAY_FAILED');
      const args = grouped ? { p_expected_user_id: owner, p_group_id: domain.groupId, p_client_request_id: key,
        p_body: '', p_media_asset_id: receipt.assetId } : { p_expected_user_id: owner, p_agreement_id: domain.privateAgreementId,
        p_expected_version: 1, p_client_message_id: key,
        ...(kind === 'PHOTO' ? { p_body: '', p_asset_ids: [receipt.assetId] } : { p_asset_id: receipt.assetId }) };
      const writer = grouped ? 'rpc_send_group_media_message_v5' : kind === 'PHOTO' ? 'rpc_send_agreement_photo_message_v5' : 'rpc_send_agreement_voice_message_v1';
      const sent = await rpc('photo', writer, args), sentAgain = await rpc('photo', writer, args);
      demand(UUID.test(sent?.messageId) && sentAgain?.messageId === sent.messageId, 'MESSAGE_REPLAY_FAILED');
      const target = { ...(grouped ? { groupId: domain.groupId } : { agreementId: domain.privateAgreementId }),
        messageId: sent.messageId, assetId: receipt.assetId };
      const readOperation = grouped ? 'group-media-read' : kind === 'PHOTO' ? 'agreement-read' : 'agreement-voice-read';
      const own = Buffer.from(await (await media('photo', readOperation, target)).arrayBuffer());
      const peer = Buffer.from(await (await media('requester', readOperation, target)).arrayBuffer());
      demand(own.length > 0 && own.length === peer.length && sha(own) === sha(peer)
        && (kind !== 'VOICE' || sha(own) === sha(voice)), 'SCOPED_BYTES_NOT_CONFIRMED');
      await denied('outsider', '/functions/v1/uskoci-media', { body: target, headers: { 'x-media-operation': readOperation } });
      const relation = grouped ? 'private.group_media_uploads_v5' : kind === 'PHOTO' ? 'private.agreement_photo_uploads_v5' : 'private.agreement_voice_uploads_v1';
      const hashColumn = !grouped && kind === 'VOICE' ? 'validated_sha256' : 'sanitized_sha256';
      const stored = await run(`SELECT jsonb_build_object('objectPath',storage_path,'sha256',${hashColumn},'byteLength',byte_size,
        'count',(SELECT count(*) FROM ${relation} WHERE account_id=${sql(owner)} AND client_request_id=${sql(key)}))
        FROM ${relation} WHERE id=${sql(receipt.assetId)} AND account_id=${sql(owner)};`);
      const namespace = grouped ? kind === 'PHOTO' ? 'group-photo-v5' : 'group-voice-v5' : kind === 'PHOTO' ? 'agreement-v5' : 'agreement-voice-v1';
      demand(stored?.count === 1 && HASH.test(stored.sha256) && stored.sha256 === sha(own) && stored.byteLength === own.length
        && stored.objectPath === `${owner}/${namespace}/${receipt.assetId}/${stored.sha256}.${kind === 'PHOTO' ? 'jpg' : 'm4a'}`, 'EXACT_OBJECT_NOT_CONFIRMED');
      assets.push({ ...stored, assetId: receipt.assetId, kind, grouped, readOperation, target,
        bucket: kind === 'PHOTO' ? 'profile-media' : 'agreement-voice' });
      own.fill(0); peer.fill(0);
    }
    demand(assets.length === 4 && new Set(assets.map(a => a.assetId)).size === 4, 'FOUR_MEDIA_REQUIRED');
    record('agreementContentFourActualMediaUploadedAndRead', { media: assets.map(({ kind, grouped, sha256, byteLength }) =>
      ({ kind, scope: grouped ? 'GROUP' : 'AGREEMENT', sha256, byteLength })), realUploads: 4,
      actualScopedReads: 8, outsiderDenied: 4, uploadAndMessageReplay: true, applicationTriggersEnabled: true });

    for (const [actor, agreementId] of [['photo', domain.privateAgreementId], ['voice', domain.secondAgreementId]]) {
      await rpc(actor, 'rpc_mark_work_done', { p_agreement_id: agreementId, p_expected_terms_version: 1 });
      const completed = await rpc('requester', 'rpc_confirm_completion', { p_agreement_id: agreementId, p_expected_terms_version: 1 });
      demand(completed?.state === 'COMPLETED' && completed.authoritative === true && completed.agreementId === agreementId
        && Number.isFinite(Date.parse(completed.completedAt)), 'REAL_COMPLETION_FAILED');
    }
    const terminal = await run(`DO $clock$ BEGIN
      IF NOT EXISTS(SELECT 1 FROM public.needs WHERE id=${sql(needId)} AND status='COMPLETED')
        OR (SELECT count(*) FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id
          WHERE a.need_id=${sql(needId)} AND a.status='COMPLETED' AND x.state='COMPLETED'
            AND x.agreement_version=a.current_version AND x.completed_at IS NOT NULL)<>2
        THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_COMPLETED_PARENTS_REQUIRED'; END IF;
      UPDATE public.agreement_execution SET completed_at=CASE agreement_id WHEN ${sql(domain.privateAgreementId)}::uuid
        THEN '2020-02-29T12:00:00Z'::timestamptz ELSE '2020-03-01T12:00:00Z'::timestamptz END
        WHERE agreement_id IN(${sql(domain.privateAgreementId)},${sql(domain.secondAgreementId)});
      END $clock$;
      SELECT jsonb_build_object('private',private.retention_agreement_candidate(${sql(domain.privateAgreementId)},NULL,${sql(owner)}),
        'group',private.retention_agreement_candidate(NULL,${sql(domain.groupId)},${sql(owner)}));`);
    demand(terminal?.private?.due === true && terminal.group?.due === true
      && Date.parse(terminal.private.dueAt) === Date.parse('2021-02-28T12:00:00Z')
      && Date.parse(terminal.group.dueAt) === Date.parse('2021-03-01T12:00:00Z'), 'CANONICAL_CALENDAR_CLOCK_FAILED');
    record('agreementContentCanonicalCompletionAndClock', { completedAgreementsByHTTP: 2, needCompletedByOwnerFlow: true,
      calendarYears: 1, calendarZone: 'UTC', latestGroupCompletionUsed: true, historicalCompletedAtFixtureOnly: true,
      syntheticReviewedClassificationInput: true, modelCalled: false });

    const jobs = [];
    for (let index = 0; index < 2; index++) {
      const job = await run(`SELECT private.claim_agreement_retention_job(${sql(owner)});`);
      demand(job?.kind === 'CLAIMED' && job.dataset === 'AGREEMENT_MESSAGES' && UUID.test(job.jobId) && UUID.test(job.attemptId), 'RETENTION_NOT_CLAIMED');
      const result = await serviceRPC('rpc_execute_retention_job', { p_job_id: job.jobId, p_attempt_id: job.attemptId });
      demand(result?.status === 'WAITING' && result.code === 'STORAGE_PENDING' && result.storagePending === true
        && result.redactedMessages === 2 && result.deletedMediaRecords === 0, 'REAL_STORAGE_NOT_QUEUED');
      jobs.push(job);
    }
    const queued = await run(`SELECT jsonb_build_object('actions',(SELECT jsonb_agg(jsonb_build_object('jobId',a.job_id,
        'actionId',a.id,'attemptId',a.attempt_id,'assetId',a.asset_id,'accountId',a.account_id,'bucket',a.bucket,
        'objectPath',a.object_path,'state',a.state,'policySha256',j.policy_sha256) ORDER BY a.id)
        FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
        WHERE j.dataset='AGREEMENT_MESSAGES'),
      'jobCount',(SELECT count(*) FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES'));`);
    const actions = queued?.actions;
    demand(queued?.jobCount === 2 && Array.isArray(actions) && actions.length === 4
      && new Set(actions.map(a => a.actionId)).size === 4 && new Set(actions.map(a => a.assetId)).size === 4
      && actions.every(a => ['jobId', 'actionId', 'attemptId', 'assetId'].every(key => UUID.test(a[key]))
        && jobs.some(j => j.jobId === a.jobId) && a.state === 'PENDING' && a.accountId === owner && HASH.test(a.policySha256)
        && assets.some(s => s.assetId === a.assetId && s.bucket === a.bucket && s.objectPath === a.objectPath)), 'EXACT_QUEUE_INVALID');
    record('agreementContentRealRetentionQueued', { jobs: 2, redactedMessages: 4, pendingStorageActions: 4, ownAccountOnly: true });

    for (const action of actions) {
      const result = await serviceRPC('rpc_dispatch_retention_storage_action_service', {
        p_job_id: action.jobId, p_action_id: action.actionId, p_attempt_id: action.attemptId });
      demand(result?.admitted === true && result.action?.state === 'DISPATCHED'
        && ['jobId', 'actionId', 'attemptId', 'accountId', 'bucket', 'objectPath', 'policySha256'].every(key => result.action[key] === action[key]), 'REAL_DISPATCH_NOT_ADMITTED');
    }
    const maintenance = async maxSteps => {
      const result = await (await request(null, '/functions/v1/uskoci-account-closure-worker', {
        service: true, body: { action: 'maintenance', maxSteps } })).json();
      demand(result?.kind === 'MAINTENANCE_CHECKED' && result.retention?.notReady === false
        && result.retention.blocked === 0, 'WORKER_MAINTENANCE_FAILED');
      return result.retention;
    };
    // Stop after real admission, before delivery. This is controlled delivery
    // interruption, not a claim that a real network response was lost.
    const unknown = await maintenance(1);
    demand(unknown.checked === 1 && unknown.verified === 0 && unknown.pending === 1, 'UNKNOWN_OUTCOME_INCORRECTLY_SETTLED');
    for (const asset of assets) {
      const bytes = Buffer.from(await (await request(null, `/storage/v1/object/${asset.bucket}/${asset.objectPath}`,
        { service: true, method: 'GET' })).arrayBuffer());
      demand(bytes.length === asset.byteLength && sha(bytes) === asset.sha256, 'UNKNOWN_OBJECT_NOT_PRESENT'); bytes.fill(0);
    }
    record('agreementContentInterruptedDispatchKeepsFourObjects', { simulatedDeliveryInterruption: true,
      realAdmissions: 4, workerPending: 1, allFourPhysicalObjectsPresent: true, syntheticAbsenceInserted: false });
    const retried = await run(`DO $retry$ BEGIN
      IF (SELECT count(*) FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
        JOIN storage.objects o ON o.bucket_id=a.bucket AND o.name=a.object_path
        WHERE j.dataset='AGREEMENT_MESSAGES' AND a.account_id=${sql(owner)} AND a.state='DISPATCHED')<>4
        THEN RAISE EXCEPTION 'AGREEMENT_NATIVE_HTTP_PRESENT_RETRY_REQUIRED'; END IF;
      UPDATE private.retention_storage_actions a SET dispatched_at=clock_timestamp()-interval '16 minutes'
        FROM private.retention_jobs j WHERE j.id=a.job_id AND j.dataset='AGREEMENT_MESSAGES' AND a.account_id=${sql(owner)};
      END $retry$; SELECT jsonb_build_object('controlledDispatchLeaseExpired',true);`);
    demand(retried?.controlledDispatchLeaseExpired === true, 'RETRY_FIXTURE_FAILED');
    const settled = await maintenance(4);
    demand(settled.checked === 4 && settled.verified === 4 && settled.pending === 0, 'FOUR_ACTUAL_DELETES_NOT_VERIFIED');
    for (const asset of assets) {
      const response = await request(null, `/storage/v1/object/${asset.bucket}/${asset.objectPath}`,
        { service: true, method: 'GET', statuses: [400, 404] });
      demand(absentEnvelope(response.status, await response.json()), 'PHYSICAL_ABSENCE_NOT_CONFIRMED');
    }
    const verified = await run(`SELECT jsonb_build_object('actions',jsonb_agg(jsonb_build_object('actionId',a.id,
      'attemptId',a.attempt_id,'state',a.state,'verified',a.verified_at IS NOT NULL) ORDER BY a.id))
      FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id WHERE j.dataset='AGREEMENT_MESSAGES';`);
    demand(verified?.actions?.length === 4 && verified.actions.every(a => a.state === 'VERIFIED' && a.verified === true
      && actions.some(old => old.actionId === a.actionId && old.attemptId !== a.attemptId)), 'NEW_ATTEMPTS_NOT_VERIFIED');
    const empty = await maintenance(4);
    demand(empty.checked === 0 && empty.verified === 0 && empty.pending === 0, 'VERIFIED_ACTION_REDISPATCHED');
    record('agreementContentActualWorkerDeletesFourObjects', { actualEdgeWorker: true, physicalHTTPAbsences: 4,
      verifiedActions: 4, newAttemptsAfterControlledLeaseExpiry: 4, replayDispatches: 0, calendarYears: 1, calendarZone: 'UTC' });

    for (let index = 0; index < 2; index++) {
      const job = await run(`SELECT private.claim_agreement_retention_job(${sql(owner)});`);
      demand(job?.kind === 'CLAIMED' && jobs.some(old => old.jobId === job.jobId && old.attemptId !== job.attemptId), 'SAME_JOB_DID_NOT_RESUME');
      const result = await serviceRPC('rpc_execute_retention_job', { p_job_id: job.jobId, p_attempt_id: job.attemptId });
      demand(result?.status === 'SUCCEEDED' && result.storagePending === false && result.deletedMediaRecords === 2, 'JOB_NOT_COMPLETED');
    }
    demand((await run(`SELECT private.claim_agreement_retention_job(${sql(owner)});`))?.kind === 'NONE', 'UNEXPECTED_EXTRA_JOB');
    for (const actor of ['photo', 'requester']) for (const grouped of [false, true]) {
      const page = await rpc(actor, grouped ? 'rpc_read_group_messages_v5' : 'rpc_read_agreement_messages_page_v2', {
        p_expected_user_id: actorIds[actor], ...(grouped ? { p_group_id: domain.groupId, p_after_sequence: null, p_before_sequence: null }
          : { p_agreement_id: domain.privateAgreementId, p_limit: 50, p_before_created_at: null, p_before_id: null }) });
      const expectedIds = assets.filter(a => a.grouped === grouped).map(a => a.target.messageId).sort();
      demand(Array.isArray(page?.messages) && page.messages.length === 2
        && JSON.stringify(page.messages.map(m => m.messageId).sort()) === JSON.stringify(expectedIds)
        && page.messages.every(m => m.body === MARKER && m.media === undefined && m.voice == null && (!m.photos || m.photos.length === 0)),
      'REDACTED_CLIENT_PROJECTION_FAILED');
    }
    const final = await run(`SELECT jsonb_build_object('receipts',(SELECT jsonb_agg(${metadataSQL('j')} ORDER BY j.id)
        FROM private.retention_jobs j WHERE dataset='AGREEMENT_MESSAGES'),
      'uploadRows',(SELECT count(*) FROM private.agreement_photo_uploads_v5 WHERE agreement_id=${sql(domain.privateAgreementId)})+
        (SELECT count(*) FROM private.agreement_voice_uploads_v1 WHERE agreement_id=${sql(domain.privateAgreementId)})+
        (SELECT count(*) FROM private.group_media_uploads_v5 WHERE group_id=${sql(domain.groupId)}),
      'coreVersions',(SELECT count(*) FROM public.agreement_versions WHERE agreement_id IN(${sql(domain.privateAgreementId)},${sql(domain.secondAgreementId)})),
      'coreAgreements',(SELECT count(*) FROM public.agreements WHERE need_id=${sql(needId)} AND status='COMPLETED'));`);
    demand(final?.uploadRows === 0 && final.coreVersions === 2 && final.coreAgreements === 2, 'CORE_OR_MEDIA_READBACK_FAILED');
    expectedReceipts = admitReceipts(final.receipts, operationalSchema);
    demand(expectedReceipts.every(j => j.account_id === owner && jobs.some(old => old.jobId === j.id))
      && expectedReceipts.some(j => j.agreement_id === domain.privateAgreementId)
      && expectedReceipts.some(j => j.group_id === domain.groupId), 'EXPECTED_SUBJECTS_CHANGED');
    record('agreementContentRedactedProjectionsAndReceipts', { actualHTTPProjections: 4, redactedMessages: 4,
      ordinaryUploadRows: 0, completedJobs: 2, antiReplayIdentityRetained: true, coreVersionsPreserved: 2,
      expectedMetadataFrozenBeforeClosure: true, metadataFields: (operationalSchema ? OPERATIONAL_METADATA_FIELDS : METADATA_FIELDS).length });
  } finally {
    photo.fill(0); voice.fill(0);
    const restored = await run(`UPDATE private.retention_policy_sets SET retention_execution=${sql(JSON.stringify(originalPolicy))}::jsonb
      WHERE id=${sql(POLICY_ID)};
      SELECT jsonb_build_object('restored',retention_execution=${sql(JSON.stringify(originalPolicy))}::jsonb,
        'bindingUnbound',private.retention_agreement_binding() IS NULL)
        FROM private.retention_policy_sets WHERE id=${sql(POLICY_ID)};`);
    demand(restored?.restored === true && restored.bindingUnbound === true, 'EXACT_ORIGINAL_POLICY_NOT_RESTORED');
    record('agreementContentOriginalPolicyRestored', { exactOriginalSyntheticPolicy: true, agreementBindingUnbound: true });
  }
  const files = ['scripts/lab/r10-agreement-content-20261214/native-rehearsal/http-content.cjs',
    'scripts/lab/group-media-20261211/behavioral-probe.sql', voicePath,
    'scripts/lab/need-retention-20261213/native-rehearsal/local-http-need-retention.cjs',
    'supabase/functions/uskoci-account-closure-worker/retention.ts'];
  return { status: 'PASS', realStorageObjectsDeleted: 4, completedJobs: 2, calendarYears: 1, calendarZone: 'UTC',
    expectedReceipts, sourceFiles: Object.fromEntries(files.map(file => [file, sha(fs.readFileSync(path.join(ROOT, file)))])) };
}

module.exports = { qualifyAgreementContent, agreementContentClosureReadbackSQL, assertAgreementContentClosureReadback };
