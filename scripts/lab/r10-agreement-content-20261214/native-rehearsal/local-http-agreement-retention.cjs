'use strict';
// One additional scenario in the existing owned native HTTP driver. The caller
// supplies its already admitted local transports; this module selects no target,
// reads no credentials and never enables source readiness.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { absentEnvelope } = require('../../need-retention-20261213/native-rehearsal/local-http-need-retention.cjs');
const ROOT = path.resolve(__dirname, '../../../..');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const HASH = /^[0-9a-f]{64}$/;
const MARKER = 'Sadržaj uklonjen po isteku roka čuvanja.';
const CONTRACT = Object.freeze({
  schemaVersion: 1, adapterVersion: 'R53_AGREEMENT_MESSAGES_COMPLETED_V1', dataset: 'AGREEMENT_MESSAGES',
  dataClass: 'AGREEMENT_MESSAGES', action: 'REDACT_CONTENT_AND_DELETE_MEDIA',
  trigger: 'CANONICAL_COMPLETED_AGREEMENT', calendarYears: 1, calendarZone: 'UTC',
});
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const demand = (condition, code) => { if (!condition) throw new Error('R53_NATIVE_HTTP_' + code); };
function replaceExact(source, before, after, count = 1) {
  demand(source.split(before).length - 1 === count, 'GROUP_FIXTURE_BOUNDARY_CHANGED');
  return source.replaceAll(before, after);
}

async function qualifyAgreementRetention(context) {
  const { execute, request, rpc, media, record, targetSQL, actors, businessSQL, png, classification, protectedVoice } = context || {};
  demand([execute, request, rpc, media, record, businessSQL, png].every(fn => typeof fn === 'function')
    && typeof targetSQL === 'string' && targetSQL.trim().length > 0
    && ['requester', 'photo', 'voice'].every(name => UUID.test(actors?.[name]?.id))
    && new Set(['requester', 'photo', 'voice'].map(name => actors[name].id)).size === 3
    && UUID.test(classification?.categoryId) && typeof classification?.serviceLabel === 'string'
    && classification.serviceLabel.length > 0 && classification.serviceLabel.length <= 300
    && ['agreementId', 'messageId', 'assetId'].every(key => UUID.test(protectedVoice?.[key])),
  'CONTEXT_INVALID');
  const transaction = text => `BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL timezone='UTC'; SET LOCAL statement_timeout='120s';
DO $owned$ BEGIN ${targetSQL} END $owned$;
SELECT set_config('request.jwt.claims','{}',true);
${text}
SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`;
  const run = text => execute(transaction(text)).at(-1);
  const policyId = '00000000-0000-4000-8000-00000000fc02';
  const original = run(`SELECT jsonb_build_object('document',retention_execution,
    'rulesSha256',(SELECT encode(extensions.digest(coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.data_class),'[]'::jsonb)::text,'sha256'),'hex')
      FROM private.retention_policy_rules r WHERE r.policy_id=p.id),
    'sourceReady',private.retention_ai_source_ready()) FROM private.retention_policy_sets p WHERE id=${sql(policyId)};`);
  demand(original?.document && original.document.adapterVersion === 'P3_AI_ABANDONED_UNBOUND_V1'
    && !Object.hasOwn(original.document, 'agreementMessages') && HASH.test(original.rulesSha256)
    && original.sourceReady === true, 'SCOPED_POLICY_AND_SOURCE_ADMISSION_REQUIRED');
  const sourcePaths = [
    'scripts/lab/r10-agreement-content-20261214/native-rehearsal/local-http-agreement-retention.cjs',
    'scripts/lab/group-media-20261211/behavioral-probe.sql',
    'scripts/lab/need-retention-20261213/native-rehearsal/local-http-need-retention.cjs',
    'supabase/functions/uskoci-account-closure-worker/index.ts',
    'supabase/functions/uskoci-account-closure-worker/retention.ts',
    'supabase/functions/uskoci-media/index.ts',
  ];
  const sourceFiles = Object.fromEntries(sourcePaths.map(file => [file, sha(fs.readFileSync(path.join(ROOT, file)))]));
  const voice = fs.readFileSync(path.join(ROOT, 'scripts/fixtures/voice-m4a/v5_android_mdta_synthetic.m4a'));
  const photo = png(), items = [];
  let result;
  try {
    const admitted = run(`DO $policy$ DECLARE original jsonb:=${sql(JSON.stringify(original.document))}::jsonb; next jsonb; BEGIN
      IF (SELECT retention_execution FROM private.retention_policy_sets WHERE id=${sql(policyId)}) IS DISTINCT FROM original
        OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'R53_HTTP_ADMISSION_CHANGED'; END IF;
      next:=(original-'contentSha256')||jsonb_build_object('agreementMessages',${sql(JSON.stringify(CONTRACT))}::jsonb);
      UPDATE private.retention_policy_sets SET retention_execution=next||jsonb_build_object('contentSha256',
        encode(extensions.digest(next::text,'sha256'),'hex')) WHERE id=${sql(policyId)};
      IF private.retention_agreement_binding() IS NULL THEN RAISE EXCEPTION 'R53_HTTP_POLICY_BINDING_UNAVAILABLE'; END IF;
    END $policy$;
    SELECT jsonb_build_object('admitted',private.retention_agreement_binding() IS NOT NULL);`);
    demand(admitted?.admitted === true, 'POLICY_BINDING_UNAVAILABLE');

    async function liveVoice() {
      const metadata = run(`SELECT jsonb_build_object('owner',v.account_id,'path',v.storage_path,
        'sha256',v.validated_sha256,'byteSize',v.byte_size,'state',v.state,
        'attached',v.attached_message_id=${sql(protectedVoice.messageId)}::uuid,
        'active',a.status='CONFIRMED' AND x.state='CONFIRMED' AND x.agreement_version=a.current_version,
        'notEligible',private.retention_agreement_candidate(a.id,NULL,v.account_id) IS NULL,
        'stored',(SELECT count(*) FROM storage.objects WHERE bucket_id='agreement-voice' AND name=v.storage_path),
        'queued',(SELECT count(*) FROM private.retention_storage_actions WHERE asset_id=v.id))
       FROM private.agreement_voice_uploads_v1 v JOIN public.agreements a ON a.id=v.agreement_id
       JOIN public.agreement_execution x ON x.agreement_id=a.id
       WHERE v.id=${sql(protectedVoice.assetId)} AND v.agreement_id=${sql(protectedVoice.agreementId)};`);
      demand(metadata?.owner === actors.photo.id && metadata.state === 'READY' && metadata.attached === true
        && metadata.active === true && metadata.notEligible === true && metadata.stored === 1 && metadata.queued === 0
        && metadata.sha256 === sha(voice) && metadata.byteSize === voice.length
        && metadata.path === actors.photo.id + '/agreement-voice-v1/' + protectedVoice.assetId + '/' + metadata.sha256 + '.m4a',
      'LIVE_VOICE_METADATA_CHANGED');
      // Both calls authenticate an exact object: a message-scoped app read and
      // an authoritative service Storage GET. Neither uses a signed URL.
      for (const response of [
        await media('requester', 'agreement-voice-read', protectedVoice),
        await request(null, '/storage/v1/object/agreement-voice/' + metadata.path, { service: true, method: 'GET' }),
      ]) {
        const bytes = Buffer.from(await response.arrayBuffer());
        try { demand(bytes.length === voice.length && sha(bytes) === metadata.sha256, 'LIVE_VOICE_BYTES_CHANGED'); }
        finally { bytes.fill(0); }
      }
      return { sha256: metadata.sha256, byteLength: metadata.byteSize };
    }
    const liveBefore = await liveVoice();

    const needId = crypto.randomUUID();
    let source = businessSQL(actors, needId).source;
    // The original fixture has another live domain. Give this second domain
    // distinct command keys and exactly the three selected seats it completes.
    source = replaceExact(source, "'group-media-fixture:'", sql('r53-http:' + needId + ':'), 2);
    source = replaceExact(source, "'Tehničko crtanje',4,'REMOTE_ANYTIME'", sql(classification.serviceLabel) + ",3,'REMOTE_ANYTIME'");
    source = replaceExact(source, "'required_slots',4", "'required_slots',3");
    source = replaceExact(source, "SELECT set_config('request.jwt.claims','{}',true);",
      `DO $owned$ BEGIN ${targetSQL} END $owned$;\nSELECT set_config('request.jwt.claims','{}',true);`);
    const domain = execute(source).at(-1);
    demand(domain?.needId === needId && ['groupId', 'privateAgreementId', 'secondAgreementId'].every(key => UUID.test(domain[key]))
      && domain.privateAgreementId !== protectedVoice.agreementId, 'SECOND_DOMAIN_INVALID');

    // Reuse the already admitted WI-23 service, not a second taxonomy system.
    // These are explicit synthetic reviewed inputs. The actual V2 commit,
    // digest, binder and publication trigger must accept the new Need revision.
    const reviewId = crypto.randomUUID(), requestKey = crypto.randomUUID(), conversationId = crypto.randomUUID();
    const classified = run(`SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
    DO $classify$ DECLARE catalog jsonb;profile_id uuid;plans jsonb;envelope jsonb;committed jsonb;bound jsonb; BEGIN
      SELECT id INTO STRICT profile_id FROM public.app_profiles WHERE account_id=${sql(actors.requester.id)} AND kind='REQUESTER';
      catalog:=private.taxonomy_catalog_snapshot_v2();
      plans:=jsonb_build_array(jsonb_build_object('schema','CATALOG_PROPOSAL_V2','version',catalog#>'{snapshot,version}',
        'catalogFingerprint',catalog->'catalogFingerprint','action','REUSE_EXISTING','service',${sql(classification.serviceLabel)},
        'mode','REMOTE','categoryId',${sql(classification.categoryId)},'handoff','{"required":false}'::jsonb));
      envelope:=jsonb_build_object('reviewId',${sql(reviewId)},'accountId',${sql(actors.requester.id)},'profileId',profile_id,
        'canAccept',true,'classificationState','READY','classificationCatalogSchema','CATALOG_TREE_V2',
        'classificationCatalogVersion',catalog#>'{snapshot,version}','classificationCatalogFingerprint',catalog->'catalogFingerprint',
        'classificationCandidates',plans,'reviewedServiceModes',jsonb_build_array(jsonb_build_object('service',${sql(classification.serviceLabel)},'mode','REMOTE')),
        'publicProjection',jsonb_build_array(jsonb_build_object('key','need.category','status','CONFIRMED','value',${sql(classification.serviceLabel)}),
          jsonb_build_object('key','need.handoff','status','CONFIRMED','value','{"required":false}'::jsonb)),
        'location','{"geography":{"mode":"REMOTE"}}'::jsonb);
      INSERT INTO public.need_requirement_details(need_id,handoff) VALUES(${sql(needId)},'{"required":false}');
      INSERT INTO public.ai_conversations(id,account_id,purpose,status,fact_schema_version)
        VALUES(${sql(conversationId)},${sql(actors.requester.id)},'NEED_INTAKE','OPEN','NEED_FACT_V2');
      INSERT INTO private.ai_task_reviews(id,account_id,conversation_id,requester_profile_id,source_hash,policy_binding,envelope,expires_at)
        VALUES(${sql(reviewId)},${sql(actors.requester.id)},${sql(conversationId)},profile_id,
          encode(extensions.digest(envelope::text,'sha256'),'hex'),'{}',
          envelope||jsonb_build_object('displayedContentDigest',encode(extensions.digest(
            jsonb_build_object('envelope',envelope,'policy','{}'::jsonb)::text,'sha256'),'hex')),clock_timestamp()+interval '1 day');
      INSERT INTO private.ai_task_review_commands(review_id,account_id,client_request_id,need_id,need_revision,state)
        VALUES(${sql(reviewId)},${sql(actors.requester.id)},${sql(requestKey)},${sql(needId)},1,'ACCEPTED');
      committed:=private.taxonomy_commit_signed_capture_v2(${sql(actors.requester.id)},${sql(requestKey)},'NEED_SERVICE',${sql(reviewId)});
      bound:=public.rpc_taxonomy_bind_reviewed_need_service(${sql(actors.requester.id)},${sql(requestKey)},${sql(reviewId)},${sql(needId)},1);
      IF committed->>'status' IS DISTINCT FROM 'COMMITTED_V2' OR bound->>'status' IS DISTINCT FROM 'BOUND_NEED_REVISION_V2'
        OR NOT private.taxonomy_need_scope_admitted_v2(${sql(needId)},'REMOTE') THEN RAISE EXCEPTION 'R53_HTTP_CLASSIFICATION_NOT_ADMITTED'; END IF;
    END $classify$;
    UPDATE public.ai_conversations SET bound_need_id=${sql(needId)},status='COMPLETED',completed_at=clock_timestamp() WHERE id=${sql(conversationId)};
    SELECT set_config('uskoci.need_lifecycle','PUBLISH',true);
    UPDATE public.needs SET status='PUBLISHED',published_at=statement_timestamp() WHERE id=${sql(needId)};
    SELECT set_config('uskoci.need_lifecycle','SELECT',true);
    UPDATE public.needs SET status='ACTIVE' WHERE id=${sql(needId)};
    SELECT jsonb_build_object('active',(SELECT status='ACTIVE' FROM public.needs WHERE id=${sql(needId)}),
      'publications',(SELECT count(*) FROM private.dispatch_publications_v1 WHERE need_id=${sql(needId)}
        AND captured_revision=1 AND task_inputs#>'{scopeWitness,REMOTE,admitted}'='true'::jsonb));`);
    demand(classified?.active === true && classified.publications === 1, 'CANONICAL_PUBLICATION_MISSING');

    for (const [scope, kind, actor] of [['PRIVATE', 'PHOTO', 'photo'], ['PRIVATE', 'VOICE', 'photo'],
      ['GROUP', 'PHOTO', 'photo'], ['GROUP', 'VOICE', 'voice']]) {
      const grouped = scope === 'GROUP', key = crypto.randomUUID(), bytes = kind === 'PHOTO' ? photo : voice;
      const operation = grouped ? 'group-media-upload' : kind === 'PHOTO' ? 'agreement-upload' : 'agreement-voice-upload';
      const headers = { 'x-media-target': grouped ? domain.groupId : domain.privateAgreementId, 'x-media-request-id': key,
        'Content-Type': kind === 'PHOTO' ? 'image/png' : 'audio/mp4',
        ...(grouped ? { 'x-media-scope': kind } : { 'x-media-version': '1' }) };
      const receipt = await (await media(actor, operation, bytes, { binary: true, headers })).json();
      demand(receipt?.state === 'READY' && UUID.test(receipt.assetId)
        && receipt.accountId === actors[actor].id && receipt.authoritative === true
        && (grouped ? receipt.groupId === domain.groupId && receipt.kind === kind
          : receipt.agreementId === domain.privateAgreementId && receipt.agreementVersion === 1),
      'UPLOAD_NOT_READY');
      const sent = grouped
        ? await rpc(actor, 'rpc_send_group_media_message_v5', { p_expected_user_id: actors[actor].id,
          p_group_id: domain.groupId, p_client_request_id: key, p_body: '', p_media_asset_id: receipt.assetId })
        : kind === 'PHOTO'
          ? await rpc(actor, 'rpc_send_agreement_photo_message_v5', { p_expected_user_id: actors[actor].id,
            p_agreement_id: domain.privateAgreementId, p_expected_version: 1, p_client_message_id: key, p_body: '', p_asset_ids: [receipt.assetId] })
          : await rpc(actor, 'rpc_send_agreement_voice_message_v1', { p_expected_user_id: actors[actor].id,
            p_agreement_id: domain.privateAgreementId, p_expected_version: 1, p_client_message_id: key, p_asset_id: receipt.assetId });
      demand(UUID.test(sent?.messageId), 'MESSAGE_ATTACHMENT_MISSING');
      const table = grouped ? 'private.group_media_uploads_v5' : kind === 'PHOTO' ? 'private.agreement_photo_uploads_v5' : 'private.agreement_voice_uploads_v1';
      const digestColumn = !grouped && kind === 'VOICE' ? 'validated_sha256' : 'sanitized_sha256';
      const bucket = kind === 'PHOTO' ? 'profile-media' : 'agreement-voice';
      const namespace = grouped ? (kind === 'PHOTO' ? 'group-photo-v5' : 'group-voice-v5') : kind === 'PHOTO' ? 'agreement-v5' : 'agreement-voice-v1';
      const stored = run(`SELECT jsonb_build_object('owner',account_id,'path',storage_path,'sha256',${digestColumn},
        'byteSize',byte_size,'attached',attached_message_id=${sql(sent.messageId)}::uuid,
        'objects',(SELECT count(*) FROM storage.objects WHERE bucket_id=${sql(bucket)} AND name=m.storage_path))
        FROM ${table} m WHERE id=${sql(receipt.assetId)};`);
      demand(stored?.owner === actors[actor].id && stored.attached === true && stored.objects === 1
        && HASH.test(stored.sha256) && Number.isInteger(stored.byteSize) && stored.byteSize > 0
        && stored.path === actors[actor].id + '/' + namespace + '/' + receipt.assetId + '/' + stored.sha256 + (kind === 'PHOTO' ? '.jpg' : '.m4a'),
      'EXACT_STORAGE_OBJECT_MISSING');
      const response = await request(null, '/storage/v1/object/' + bucket + '/' + stored.path, { service: true, method: 'GET' });
      const read = Buffer.from(await response.arrayBuffer());
      try { demand(read.length === stored.byteSize && sha(read) === stored.sha256
        && (kind !== 'VOICE' || sha(read) === sha(voice)), 'UPLOADED_BYTES_NOT_CONFIRMED'); }
      finally { read.fill(0); }
      items.push({ scope, kind, actor, assetId: receipt.assetId, messageId: sent.messageId, table, bucket, ...stored });
    }
    demand(items.length === 4 && new Set(items.map(item => item.path)).size === 4, 'FOUR_DISTINCT_OBJECTS_REQUIRED');
    record('agreementRetentionFourRealHttpUploads', { forms: items.map(({ scope, kind, byteSize }) => ({ scope, kind, byteSize })),
      serviceObjectBytesConfirmed: true, syntheticParents: true, canonicalV2Publication: true, aiProviderCalled: false });

    for (const [actor, agreementId] of [['photo', domain.privateAgreementId], ['voice', domain.secondAgreementId]]) {
      await rpc(actor, 'rpc_mark_work_done', { p_agreement_id: agreementId });
      const completed = await rpc('requester', 'rpc_confirm_completion', { p_agreement_id: agreementId });
      demand(completed?.agreementId === agreementId && completed.state === 'COMPLETED' && completed.authoritative === true,
        'CANONICAL_COMPLETION_FAILED');
    }
    const due = run(`DO $clock$ BEGIN
      IF (SELECT status FROM public.needs WHERE id=${sql(needId)}) IS DISTINCT FROM 'COMPLETED'
        OR (SELECT count(*) FROM public.agreements a JOIN public.agreement_execution x ON x.agreement_id=a.id
          WHERE a.need_id=${sql(needId)} AND a.status='COMPLETED' AND x.state='COMPLETED'
            AND x.agreement_version=a.current_version AND x.completed_at IS NOT NULL)<>2
      THEN RAISE EXCEPTION 'R53_HTTP_REAL_TERMINAL_PARENT_REQUIRED'; END IF;
    END $clock$;
    -- Controlled local clock fixture only: both completion commands above were
    -- real HTTP. Never backdate a hosted row or manufacture a terminal state.
    UPDATE public.agreement_execution SET completed_at=statement_timestamp()-interval '1 year 1 day'
      WHERE agreement_id IN(${sql(domain.privateAgreementId)},${sql(domain.secondAgreementId)}) AND state='COMPLETED';
    SELECT jsonb_build_object('privateDue',private.retention_agreement_candidate(${sql(domain.privateAgreementId)},NULL,${sql(actors.photo.id)})->'due',
      'groupDue',private.retention_agreement_candidate(NULL,${sql(domain.groupId)},${sql(actors.voice.id)})->'due');`);
    demand(due?.privateDue === true && due.groupDue === true, 'UTC_CALENDAR_DUE_NOT_ADMITTED');

    const ownerPass = (finishing = false) => run(`SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
    ${finishing ? "UPDATE private.retention_jobs SET next_attempt_at=clock_timestamp()-interval '1 second' WHERE dataset='AGREEMENT_MESSAGES' AND (agreement_id=" + sql(domain.privateAgreementId) + " OR group_id=" + sql(domain.groupId) + ");" : ''}
    DO $jobs$ DECLARE owner uuid;claim jsonb;outcome jsonb;i integer; BEGIN
      FOREACH owner IN ARRAY ARRAY[${sql(actors.photo.id)}::uuid,${sql(actors.photo.id)}::uuid,${sql(actors.voice.id)}::uuid] LOOP
        claim:=private.claim_agreement_retention_job(owner);
        IF claim->>'kind' IS DISTINCT FROM 'CLAIMED' OR NOT EXISTS(SELECT 1 FROM private.retention_jobs j
          WHERE j.id=(claim->>'jobId')::uuid AND j.account_id=owner AND j.dataset='AGREEMENT_MESSAGES'
            AND (j.agreement_id=${sql(domain.privateAgreementId)} OR j.group_id=${sql(domain.groupId)}))
        THEN RAISE EXCEPTION 'R53_HTTP_EXACT_JOB_NOT_CLAIMED'; END IF;
        outcome:=public.rpc_execute_retention_job((claim->>'jobId')::uuid,(claim->>'attemptId')::uuid);
        IF outcome->>'status' IS DISTINCT FROM ${sql(finishing ? 'SUCCEEDED' : 'WAITING')}
          ${finishing ? "OR outcome->'storagePending' IS DISTINCT FROM 'false'::jsonb"
            : "OR outcome->>'code' IS DISTINCT FROM 'STORAGE_PENDING' OR outcome->'storagePending' IS DISTINCT FROM 'true'::jsonb"}
        THEN RAISE EXCEPTION 'R53_HTTP_EXECUTOR_OUTCOME_INVALID'; END IF;
      END LOOP;
    END $jobs$;
    SELECT jsonb_build_object('jobs',(SELECT count(*) FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES'),
      'actions',(SELECT coalesce(jsonb_agg(jsonb_build_object('id',a.id,'attemptId',a.attempt_id,'assetId',a.asset_id,
        'accountId',a.account_id,'bucket',a.bucket,'path',a.object_path,'state',a.state,'jobId',j.id,'agreementId',j.agreement_id,'groupId',j.group_id)
        ORDER BY a.asset_id),'[]'::jsonb) FROM private.retention_storage_actions a JOIN private.retention_jobs j ON j.id=a.job_id
        WHERE j.dataset='AGREEMENT_MESSAGES'));`);
    const queued = ownerPass();
    demand(queued?.jobs === 3 && queued.actions?.length === 4, 'EXACT_QUEUE_NOT_CREATED');
    for (const item of items) {
      const action = queued.actions.find(action => action.assetId === item.assetId);
      demand(action && UUID.test(action.id) && UUID.test(action.attemptId) && action.state === 'PENDING'
        && action.accountId === item.owner && action.bucket === item.bucket && action.path === item.path
        && (item.scope === 'GROUP' ? action.groupId === domain.groupId && action.agreementId === null
          : action.agreementId === domain.privateAgreementId && action.groupId === null), 'QUEUE_SCOPE_MISMATCH');
    }
    const maintenance = async maxSteps => {
      const response = await request(null, '/functions/v1/uskoci-account-closure-worker',
        { service: true, body: { action: 'maintenance', maxSteps } });
      const value = await response.json();
      demand(value?.kind === 'MAINTENANCE_CHECKED' && value.retention?.notReady === false
        && value.retention.blocked === 0 && value.retention.pending === 0, 'WORKER_NOT_ADMITTED');
      return value.retention;
    };
    const deleted = await maintenance(4);
    demand(deleted.checked === 4 && deleted.verified === 4, 'FOUR_STORAGE_ACTIONS_NOT_VERIFIED');
    for (const item of items) {
      const absent = await request(null, '/storage/v1/object/' + item.bucket + '/' + item.path,
        { service: true, method: 'GET', statuses: [400, 404] });
      demand(absentEnvelope(absent.status, await absent.json()), 'POSITIVE_STORAGE_ABSENCE_REQUIRED');
      const state = run(`SELECT jsonb_build_object(
        'objects',(SELECT count(*) FROM storage.objects WHERE bucket_id=${sql(item.bucket)} AND name=${sql(item.path)}),
        'action',(SELECT jsonb_build_object('id',id,'attemptId',attempt_id,'state',state,'verified',verified_at IS NOT NULL)
          FROM private.retention_storage_actions WHERE asset_id=${sql(item.assetId)} AND bucket=${sql(item.bucket)} AND object_path=${sql(item.path)}));`);
      const prior = queued.actions.find(action => action.assetId === item.assetId);
      demand(state?.objects === 0 && state.action?.id === prior.id && state.action.attemptId === prior.attemptId
        && state.action.state === 'VERIFIED' && state.action.verified === true, 'ABSENCE_RECEIPT_NOT_CONFIRMED');
    }
    const finished = ownerPass(true);
    demand(finished.jobs === 3 && finished.actions.length === 4 && finished.actions.every(action => action.state === 'VERIFIED'),
      'FINISHED_SCOPE_CHANGED');
    const clean = run(`SELECT jsonb_build_object(
      'privateMessages',(SELECT count(*) FROM public.agreement_messages WHERE id IN(${items.filter(i => i.scope === 'PRIVATE').map(i => sql(i.messageId)).join(',')})
        AND body=${sql(MARKER)} AND cardinality(photo_asset_ids)=0 AND voice_asset_id IS NULL),
      'groupMessages',(SELECT count(*) FROM private.group_messages_v5 WHERE id IN(${items.filter(i => i.scope === 'GROUP').map(i => sql(i.messageId)).join(',')})
        AND body=${sql(MARKER)} AND body_sha256=encode(extensions.digest(${sql(MARKER)},'sha256'),'hex') AND media_asset_id IS NULL),
      'mediaRecords',(SELECT count(*) FROM private.agreement_photo_uploads_v5 WHERE agreement_id=${sql(domain.privateAgreementId)})
        +(SELECT count(*) FROM private.agreement_voice_uploads_v1 WHERE agreement_id=${sql(domain.privateAgreementId)})
        +(SELECT count(*) FROM private.group_media_uploads_v5 WHERE group_id=${sql(domain.groupId)}),
      'succeededJobs',(SELECT count(*) FROM private.retention_jobs WHERE dataset='AGREEMENT_MESSAGES' AND status='SUCCEEDED'));`);
    demand(clean?.privateMessages === 2 && clean.groupMessages === 2 && clean.mediaRecords === 0 && clean.succeededJobs === 3,
      'CONTENT_AND_MEDIA_NOT_FINISHED');
    const replay = await maintenance(4);
    demand(replay.checked === 0 && replay.verified === 0, 'VERIFIED_ACTION_REDISPATCHED');
    const liveAfter = await liveVoice();
    demand(JSON.stringify(liveAfter) === JSON.stringify(liveBefore), 'LIVE_VOICE_CHANGED_AFTER_RETENTION');
    record('agreementRetentionRealWorkerAndPositiveAbsence', { forms: ['PRIVATE_PHOTO', 'PRIVATE_VOICE', 'GROUP_PHOTO', 'GROUP_VOICE'],
      verifiedActions: 4, exactAttemptReceipts: true, serviceHttpAbsenceConfirmed: true, storageMetadataAbsent: true,
      redactedMessages: 4, deletedMediaRecords: 4, completedJobs: 3, maintenanceReplayChecked: 0,
      protectedLiveVoice: { ...liveAfter, applicationAndServiceHttpReadBeforeAndAfter: true, stillActive: true },
      canonicalCompletionHttp: true, localCompletionClockBackdated: true, localRetryScheduleAdvanced: true });
    result = { status: 'PASS', realStorageObjectsDeleted: 4, protectedLiveVoiceUnchanged: true, sourceFiles };
  } finally {
    voice.fill(0); photo.fill(0);
    const restored = run(`UPDATE private.retention_policy_sets SET retention_execution=${sql(JSON.stringify(original.document))}::jsonb
      WHERE id=${sql(policyId)};
    SELECT jsonb_build_object('restored',retention_execution=${sql(JSON.stringify(original.document))}::jsonb,
      'rulesUnchanged',(SELECT encode(extensions.digest(coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.data_class),'[]'::jsonb)::text,'sha256'),'hex')
        FROM private.retention_policy_rules r WHERE r.policy_id=p.id)=${sql(original.rulesSha256)})
      FROM private.retention_policy_sets p WHERE id=${sql(policyId)};`);
    demand(restored?.restored === true && restored.rulesUnchanged === true, 'ORIGINAL_SYNTHETIC_POLICY_NOT_RESTORED');
    record('agreementRetentionExactSyntheticPolicyRestored', { approvedRulesChanged: false, sourceReadinessWrittenByHelper: false });
  }
  return result;
}
module.exports = { qualifyAgreementRetention };
