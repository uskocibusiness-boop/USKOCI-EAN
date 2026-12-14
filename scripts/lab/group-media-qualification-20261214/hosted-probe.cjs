'use strict';
// Bounded synthetic LAB PHOTO/VOICE qualification. Passwords stay in private
// scratch; real GoTrue tokens stay in memory. No service key or signing secret.
const fs = require('node:fs'), path = require('node:path'), crypto = require('node:crypto');
const { png } = require('../final-runtime-20261211/lifecycle/local-http-media.cjs');
const { LAB_URL, LAB_PUBLIC_KEY } = require('../../build-contract.cjs');
const ROOT = path.resolve(__dirname, '../../..'), PROJECT = 'fvyqqudqvizjrxaflhex';
const NAMES = ['requester', 'photo', 'voice', 'outsider'];
const id = n => `00000000-0000-4000-8000-00000000fe${String(n).padStart(2, '0')}`;
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const json = value => JSON.stringify(value, null, 2) + '\n';
const demand = (ok, code) => { if (!ok) throw Error(code); };
function directory(value) {
  demand(value && path.isAbsolute(value), 'PRIVATE_ABSOLUTE_DIRECTORY_REQUIRED');
  const target = path.resolve(value);
  demand(target !== ROOT && !target.startsWith(ROOT + path.sep), 'PRIVATE_FILES_MUST_BE_OUTSIDE_REPOSITORY');
  fs.mkdirSync(target, { recursive: true, mode: 0o700 }); return target;
}
const read = (base, name) => JSON.parse(fs.readFileSync(path.join(base, name), 'utf8'));
const save = (base, name, value) => fs.writeFileSync(path.join(base, name), typeof value === 'string' ? value : json(value), { mode: 0o600 });
function prepare(base) {
  // The one-time operator dependency lives outside the app lockfile; the
  // recorded run used bcryptjs 3.0.3 in an isolated private tooling directory.
  const bcrypt = require('bcryptjs');
  demand(!fs.existsSync(path.join(base, 'credentials.json')), 'EXISTING_FIXTURE_MUST_BE_RESUMED');
  const baseline = read(base, 'preflight.json');
  demand(baseline.project === PROJECT && baseline.sourceReady === true && baseline.closureReady === true
    && baseline.fixtureCollision === 0 && baseline.activeClosure === 0
    && /^[a-f0-9]{64}$/.test(baseline.sourceDigest) && /^[a-f0-9]{64}$/.test(baseline.erasureDigest), 'QUALIFIED_LAB_PREFLIGHT_REQUIRED');
  const actors = NAMES.map((name, index) => ({ name, id: id(index + 1),
    email: `lab-media-${name}-${crypto.randomBytes(6).toString('hex')}@uskoci.invalid`,
    password: crypto.randomBytes(32).toString('base64url'), mediaKey: crypto.randomUUID(),
    prepareKey: crypto.randomUUID(), closeKey: crypto.randomUUID() }));
  save(base, 'credentials.json', { project: PROJECT, actors });
  const auth = actors.map(actor => `INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
VALUES('00000000-0000-0000-0000-000000000000',${sql(actor.id)},'authenticated','authenticated',${sql(actor.email)},${sql(bcrypt.hashSync(actor.password, 12))},clock_timestamp(),clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}',jsonb_build_object('full_name',${sql('LAB Media ' + actor.name)},'adult_self_attested_v1',true),'','','','');
INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at)
VALUES(${sql(actor.id)},${sql(actor.id)},'email',jsonb_build_object('sub',${sql(actor.id)},'email',${sql(actor.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());`).join('\n');
  const fixture = fs.readFileSync(path.join(ROOT, 'scripts/lab/group-media-20261211/behavioral-probe.sql'), 'utf8');
  const start = fixture.indexOf('INSERT INTO public.needs('), end = fixture.indexOf("INSERT INTO group_media_probe VALUES('a1'");
  demand(start >= 0 && end > start, 'GROUP_FIXTURE_SOURCE_CHANGED');
  const business = fixture.slice(start, end).replaceAll('00000000-0000-4000-8000-00000000bb', '00000000-0000-4000-8000-00000000fe')
    .replace("'executionScope','REMOTE');", "'executionScope','REMOTE','scope_note','');");
  const seed = `-- PRIVATE: ephemeral password hashes. Never publish this file.
BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='120s';
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'MEDIA_QUALIFICATION_WRONG_TARGET';END IF;
 IF private.retention_ai_source_ready() IS DISTINCT FROM true OR private.closure_erasure_binding_v5() IS NULL
 OR private.closure_source_digest_v5()<>${sql(baseline.sourceDigest)} OR private.closure_erasure_program_digest_v5()<>${sql(baseline.erasureDigest)} THEN RAISE EXCEPTION 'MEDIA_QUALIFICATION_PRIVACY_DRIFT';END IF;
 IF EXISTS(SELECT 1 FROM auth.users WHERE id::text LIKE '00000000-0000-4000-8000-00000000fe%')
 OR EXISTS(SELECT 1 FROM public.needs WHERE id='${id(20)}') OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state<>'CLOSED') THEN RAISE EXCEPTION 'MEDIA_QUALIFICATION_SCOPE_NOT_FREE';END IF;
END $guard$;
CREATE TEMP TABLE media_existing_subjects AS SELECT id FROM auth.users;
SELECT set_config('request.jwt.claims','{}',true);
${auth}
${business}
CREATE TEMP TABLE media_qualification_context(name text PRIMARY KEY,id uuid NOT NULL);
INSERT INTO media_qualification_context VALUES('photoAgreementId',pg_temp.group_media_add_member('${id(2)}',2)),('voiceAgreementId',pg_temp.group_media_add_member('${id(3)}',1));
INSERT INTO media_qualification_context SELECT 'groupId',id FROM private.group_conversations_v5 WHERE need_id='${id(20)}';
SET CONSTRAINTS ALL IMMEDIATE;
DO $check$ BEGIN
 IF (SELECT count(*) FROM media_qualification_context)<>3 OR (SELECT count(*) FROM auth.users WHERE id IN('${id(1)}','${id(2)}','${id(3)}','${id(4)}'))<>4
 OR EXISTS(SELECT 1 FROM media_existing_subjects e LEFT JOIN auth.users u USING(id) WHERE u.id IS NULL)
 OR EXISTS(SELECT 1 FROM auth.sessions WHERE user_id IN('${id(1)}','${id(2)}','${id(3)}','${id(4)}')) THEN RAISE EXCEPTION 'MEDIA_QUALIFICATION_SEED_INCOMPLETE';END IF;
END $check$;
SELECT jsonb_build_object('project','${PROJECT}','needId','${id(20)}','actors',jsonb_build_object('requester','${id(1)}','photo','${id(2)}','voice','${id(3)}','outsider','${id(4)}')) || jsonb_object_agg(name,id) AS context FROM media_qualification_context;
COMMIT;
`;
  save(base, 'seed.sql', seed);
  save(base, 'evidence.json', { schema: 'USKOCI_HOSTED_GROUP_MEDIA_QUALIFICATION_V1', project: PROJECT,
    status: 'PREPARED_NO_REMOTE_MUTATION', createdAt: new Date().toISOString(), steps: [], assets: [], closures: {},
    baseline, boundaries: { realHostedAuth: false, realHostedStorage: false, physicalDevice: false,
      syntheticAudioContainer: true, serviceCredentialRead: false, emailSent: false, pushDeviceRegistered: false } });
  return { status: 'PREPARED_NO_REMOTE_MUTATION', project: PROJECT, actors: actors.length, seedSha256: sha(seed) };
}
async function run(base, action) {
  const credentials = read(base, 'credentials.json'), context = read(base, 'context.json'), evidence = read(base, 'evidence.json');
  demand(credentials.project === PROJECT && context.project === PROJECT && LAB_URL === `https://${PROJECT}.supabase.co`, 'MEDIA_QUALIFICATION_TARGET_MISMATCH');
  demand(credentials.actors.length === 4 && credentials.actors.every((a, i) => a.id === id(i + 1) && context.actors[a.name] === a.id), 'MEDIA_QUALIFICATION_ACTOR_MISMATCH');
  const sessions = new Map(), actor = name => credentials.actors.find(a => a.name === name);
  const persist = () => save(base, 'evidence.json', evidence);
  const record = (name, values = {}) => { evidence.steps.push({ name, ...values, status: 'PASS', at: new Date().toISOString() }); persist(); };
  async function request(name, endpoint, { body, headers = {}, binary = false, method = 'POST', statuses = [200] } = {}) {
    demand(endpoint.startsWith('/') && !endpoint.includes('..'), 'MEDIA_QUALIFICATION_ENDPOINT_INVALID');
    const init = { method, headers: { apikey: LAB_PUBLIC_KEY, ...(name ? { Authorization: 'Bearer ' + sessions.get(name) } : {}), ...headers },
      redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(60000) };
    if (body !== undefined) { init.body = binary ? body : JSON.stringify(body); if (!binary) init.headers['Content-Type'] = 'application/json'; }
    const response = await fetch(LAB_URL + endpoint, init);
    if (!statuses.includes(response.status)) {
      const raw = await response.json().catch(() => null), code = raw?.code;
      throw Error(`HOSTED_HTTP_${response.status}_${typeof code === 'string' && /^[A-Z0-9_]{1,80}$/.test(code) ? code : 'UNCONFIRMED'}`);
    }
    return response;
  }
  const rpc = async (name, procedure, body) => (await request(name, '/rest/v1/rpc/' + procedure, { body })).json();
  const media = (name, operation, body, options = {}) => request(name, '/functions/v1/uskoci-media', {
    ...options, body, headers: { 'x-media-operation': operation, ...options.headers } });
  try {
    if (action === 'verify-closed') {
      demand(Object.keys(evidence.closures).length === 4, 'HOSTED_CLOSURES_MUST_BE_STARTED');
      for (const a of credentials.actors) {
        const denied = await request(null, '/auth/v1/token?grant_type=password', {
          body: { email: a.email, password: a.password }, statuses: [400, 401] });
        const payload = await denied.json();
        demand(payload.error_code === 'invalid_credentials', 'HOSTED_CLOSED_AUTH_DENIAL_UNCONFIRMED');
        record('closedAccountPasswordSignInDenied', { actor: a.name, httpStatus: denied.status });
      }
      evidence.status = 'HOSTED_MEDIA_CLOSED_AUTH_DENIED_READBACK_REQUIRED'; persist();
      return { status: evidence.status, project: PROJECT, steps: evidence.steps.length, physicalDevice: false };
    }
    for (const a of credentials.actors) {
      if (action === 'close' && evidence.closures[a.name]) continue;
      const session = await (await request(null, '/auth/v1/token?grant_type=password', { body: { email: a.email, password: a.password } })).json();
      demand(session.user?.id === a.id && typeof session.access_token === 'string', 'HOSTED_AUTH_IDENTITY_MISMATCH');
      const claims = JSON.parse(Buffer.from(session.access_token.split('.')[1], 'base64url'));
      demand(claims.sub === a.id && claims.iss === LAB_URL + '/auth/v1' && typeof claims.session_id === 'string', 'HOSTED_AUTH_SESSION_INVALID');
      sessions.set(a.name, session.access_token);
      record('actualPasswordSignIn', { actor: a.name });
    }
    evidence.boundaries.realHostedAuth = true;
    if (action === 'qualify') {
      evidence.status = 'RUNNING_HOSTED_MEDIA'; persist();
      for (const kind of ['PHOTO', 'VOICE']) {
        const name = kind === 'PHOTO' ? 'photo' : 'voice', a = actor(name);
        const input = kind === 'PHOTO' ? png() : fs.readFileSync(path.join(ROOT, 'scripts/fixtures/voice-m4a/v5_android_mdta_synthetic.m4a'));
        const options = { binary: true, headers: { 'x-media-target': context.groupId, 'x-media-request-id': a.mediaKey,
          'x-media-scope': kind, 'Content-Type': kind === 'PHOTO' ? 'image/png' : 'audio/mp4' } };
        const receipt = await (await media(name, 'group-media-upload', input, options)).json();
        demand(receipt.state === 'READY' && receipt.kind === kind && receipt.groupId === context.groupId, 'HOSTED_MEDIA_UPLOAD_NOT_READY');
        record('groupUploadReady', { actor: name, kind, assetId: receipt.assetId, byteSize: receipt.media.byteSize });
        const replay = await (await media(name, 'group-media-upload', input, options)).json();
        demand(replay.state === 'READY' && replay.assetId === receipt.assetId, 'HOSTED_MEDIA_REPLAY_CHANGED');
        const sent = await rpc(name, 'rpc_send_group_media_message_v5', { p_expected_user_id: a.id, p_group_id: context.groupId,
          p_client_request_id: a.mediaKey, p_body: '', p_media_asset_id: receipt.assetId });
        demand(sent.authoritative === true && sent.groupId === context.groupId && sent.mediaAssetId === receipt.assetId, 'HOSTED_MEDIA_ATTACH_UNCONFIRMED');
        const target = { groupId: context.groupId, messageId: sent.messageId, assetId: receipt.assetId };
        const bytes = Buffer.from(await (await media(name, 'group-media-read', target)).arrayBuffer());
        const peer = Buffer.from(await (await media('requester', 'group-media-read', target)).arrayBuffer());
        demand(bytes.length === receipt.media.byteSize && sha(bytes) === sha(peer), 'HOSTED_MEDIA_PEER_BYTES_MISMATCH');
        if (kind === 'VOICE') demand(sha(input) === sha(bytes), 'HOSTED_VOICE_BYTES_CHANGED');
        else demand(receipt.media.contentType === 'image/jpeg' && bytes[0] === 255 && bytes[1] === 216, 'HOSTED_PHOTO_NOT_SANITIZED_JPEG');
        const denied = await media('outsider', 'group-media-read', target, { statuses: [403, 409] }); await denied.body?.cancel();
        evidence.assets = [...evidence.assets.filter(item => item.kind !== kind), { kind, ...target, sha256: sha(bytes), byteSize: bytes.length }];
        input.fill(0); bytes.fill(0); peer.fill(0);
        record('attachedOwnerPeerReadAndOutsiderDenial', { kind, replaySameAsset: true });
      }
      evidence.boundaries.realHostedStorage = true;
      evidence.status = 'HOSTED_MEDIA_PASS_CLEANUP_PENDING'; persist();
    } else if (action === 'close') {
      for (const name of ['photo', 'voice']) {
        if (evidence.steps.some(step => step.name === 'ownerCancelledAgreement' && step.actor === name)) continue;
        // This is the ordinary owner command; no status/guard mutation.
        const response = await request(name, '/rest/v1/rpc/rpc_cancel_agreement', { body: {
          p_agreement_id: context[name + 'AgreementId'], p_reason: 'Završetak sintetičke LAB provere grupnih priloga.',
          p_expected_terms_version: 1 }, statuses: [200, 204] }); await response.body?.cancel();
        record('ownerCancelledAgreement', { actor: name });
      }
      for (const name of ['photo', 'voice', 'outsider', 'requester']) {
        if (evidence.closures[name]) continue;
        const a = actor(name);
        await rpc(name, 'rpc_prepare_account_closure', { p_expected_user_id: a.id, p_expected_revision: 0, p_client_request_id: a.prepareKey });
        const review = await rpc(name, 'rpc_review_account_closure_execution', { p_expected_user_id: a.id });
        demand(review.ready === true, 'HOSTED_MEDIA_CLOSURE_NOT_READY_' + name.toUpperCase());
        const started = await rpc(name, 'rpc_start_account_closure_execution', { p_expected_user_id: a.id, p_request_id: review.requestId,
          p_expected_revision: review.revision, p_client_request_id: a.closeKey, p_policy_sha256: review.policySha256 });
        demand(started.state === 'EXECUTING' && typeof started.generation === 'string', 'HOSTED_MEDIA_CLOSURE_START_UNCONFIRMED');
        evidence.closures[name] = { accountId: a.id, generation: started.generation };
        record('ownedClosureStarted', { actor: name });
      }
      evidence.status = 'HOSTED_MEDIA_CLOSURE_STARTED_READBACK_REQUIRED'; persist();
    } else throw Error('UNKNOWN_HOSTED_PROBE_ACTION');
    return { status: evidence.status, project: PROJECT, steps: evidence.steps.length, physicalDevice: false };
  } catch (error) {
    evidence.failure = { action, code: /^[A-Z0-9_]+$/.test(error.message) ? error.message : 'HOSTED_MEDIA_TRANSPORT_UNCONFIRMED', at: new Date().toISOString() };
    evidence.status = 'HOSTED_MEDIA_INCOMPLETE_RESUME_OR_CLEANUP_REQUIRED'; persist(); throw Error(evidence.failure.code);
  } finally { sessions.clear(); credentials.actors.forEach(a => { a.password = ''; }); }
}
if (require.main === module) {
  (async () => { const base = directory(process.argv[3]), action = process.argv[2];
    const result = action === 'prepare' ? prepare(base) : await run(base, action); console.log(json(result));
  })().catch(error => { console.error(/^[A-Z0-9_]+$/.test(error.message) ? error.message : 'HOSTED_MEDIA_PROBE_FAILED'); process.exitCode = 1; });
}
module.exports = { prepare, directory };
