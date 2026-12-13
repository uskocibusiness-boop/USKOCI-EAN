'use strict';
/** Actual application email Auth clients against disposable local GoTrue/Mailpit.
 * Run after local-http-media.cjs. No hosted SMTP, admin-confirmed signup, Auth
 * row/session mutation, Google identity, or real legal approval is manufactured.
 */
const fs = require('node:fs'), path = require('node:path'), crypto = require('node:crypto'), vm = require('node:vm');
const ts = require('typescript');
const { createClient } = require('@supabase/supabase-js');
const { localURL, readRuntime, databaseClient, cohortProvenance, initialSQL, qualificationInputSQL, restorationSQL } = require('./local-http-media.cjs');
const ROOT = path.resolve(__dirname, '../../../..');
const SIGNUP = 'uskociapp://auth?form=login', RECOVERY = 'uskociapp://oporavak';
const UUID = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const json = value => JSON.stringify(value, null, 2) + '\n';
const sql = value => "'" + String(value).replaceAll("'", "''") + "'";
const sha = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const demand = (condition, code) => { if (!condition) throw new Error(code); };
const pause = ms => new Promise(resolve => setTimeout(resolve, ms));

function verificationLink(message, email, expectedType, origin) {
  demand(message && Array.isArray(message.To) && message.To.some(to => to.Address === email), 'LOCAL_MAIL_RECIPIENT_MISMATCH');
  const decode = value => value.replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#(?:39|x27);/gi, "'");
  const text = decode(String(message.HTML || '') + '\n' + String(message.Text || ''));
  const candidates = [...text.matchAll(/https?:\/\/[^\s<>"']+/g)].map(match => match[0]);
  const found = [];
  for (const raw of candidates) {
    if (!/^http:\/\/(?:127\.0\.0\.1|localhost|\[::1\])(?::[1-9][0-9]{0,4})?\/auth\/v1\/verify\?/.test(raw)) continue;
    let url; try { url = new URL(raw); } catch { continue; }
    if (url.origin !== origin || url.pathname !== '/auth/v1/verify' || url.username || url.password || url.hash
      || url.searchParams.get('type') !== expectedType || !url.searchParams.get('token')) continue;
    const names = [...url.searchParams.keys()];
    if (new Set(names).size !== names.length) continue;
    found.push(url.href);
  }
  const unique = [...new Set(found)];
  demand(unique.length === 1, 'LOCAL_MAIL_EXACT_VERIFICATION_LINK_REQUIRED');
  return unique[0];
}

function loadApplicationClients(client, scope, recoveryFactory) {
  const allowed = new Set(['src/data/authClientService.ts', 'src/data/authSignupRedirect.ts', 'src/data/authFailureClasses.ts',
    'src/data/signupConfirmationReturn.ts', 'src/data/signupConfirmationClientService.ts', 'src/data/passwordRecoveryClientService.ts',
    'src/data/passwordRecoveryLink.ts', 'src/data/passwordRecoveryErrors.ts', 'src/contracts/passwordRecovery.ts',
    'src/data/legalClientService.ts', 'src/data/serverReceipt.ts', 'src/lib/calendarTime.ts']);
  const nativeOnly = new Set(['src/data/pushDeviceClientService.ts', 'src/data/agreementOutbox.ts', 'src/data/groupConversationDraft.ts',
    'src/data/recentSearchesKey.ts', 'src/data/confirmedDiscoveryMapPlace.ts']);
  const cache = new Map();
  function load(relative) {
    if (relative === 'src/data/supabaseClient.ts') return { supabaseKlijent: () => client, createRecoveryTransport: recoveryFactory };
    if (relative === 'src/store/sesija.ts') return { sesijaSada: () => scope };
    // Native cache/push cleanup belongs to the phone qualification, and is not
    // invoked here. If a selected client starts depending on it, fail explicitly.
    if (nativeOnly.has(relative)) return new Proxy({}, { get() { throw new Error('LOCAL_AUTH_NATIVE_DEPENDENCY_NOT_QUALIFIED'); } });
    demand(allowed.has(relative), 'LOCAL_AUTH_UNREVIEWED_CLIENT_IMPORT');
    if (cache.has(relative)) return cache.get(relative);
    const filename = path.join(ROOT, relative), exports = {};
    cache.set(relative, exports);
    const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), { fileName: filename,
      compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS }, reportDiagnostics: true });
    demand(!compiled.diagnostics?.length, 'LOCAL_AUTH_CLIENT_TRANSPILE_FAILED');
    vm.runInNewContext(compiled.outputText, { exports, require: name => {
      if (name === 'react-native') return { Platform: { OS: 'android' } };
      demand(name.startsWith('.'), 'LOCAL_AUTH_UNREVIEWED_CLIENT_IMPORT');
      const next = path.relative(ROOT, path.resolve(path.dirname(filename), name + (path.extname(name) ? '' : '.ts'))).replaceAll(path.sep, '/');
      return load(next);
    }, Error, URL, URLSearchParams, AbortController, setTimeout, clearTimeout, queueMicrotask,
    process: { env: { EXPO_PUBLIC_AUTH_RECOVERY_REDIRECT_URL: RECOVERY } } }, { filename });
    return exports;
  }
  return { auth: load('src/data/authClientService.ts').authClientService,
    signup: load('src/data/signupConfirmationClientService.ts'), parser: load('src/data/signupConfirmationReturn.ts'),
    recovery: load('src/data/passwordRecoveryClientService.ts'), recoveryLink: load('src/data/passwordRecoveryLink.ts'),
    legal: load('src/data/legalClientService.ts').legalClientService, sourceFiles: [...allowed] };
}

function legalFixtureSQL() {
  return `BEGIN; SET LOCAL search_path=pg_catalog;
DO $local_legal$ BEGIN
 IF private.closure_erasure_binding_v5() IS NULL OR private.data_export_policy_binding() IS NULL
 OR NOT EXISTS(SELECT 1 FROM private.legal_document_versions WHERE id='00000000-0000-4000-8000-00000000fc01'
 AND document_kind='PRIVACY' AND version_label='SYNTHETIC-ROLLBACK-20261211' AND is_active)
 OR EXISTS(SELECT 1 FROM private.legal_document_versions WHERE document_kind='TERMS' AND is_active)
 OR EXISTS(SELECT 1 FROM auth.users WHERE deleted_at IS NULL) OR EXISTS(SELECT 1 FROM storage.objects)
 THEN RAISE EXCEPTION 'LOCAL_EMAIL_AUTH_REQUIRES_COMPLETED_MEDIA_FIXTURE';END IF;
END $local_legal$;
INSERT INTO private.legal_document_versions(id,document_kind,version_label,content_sha256,public_url,published_at,effective_at,is_active,created_at)
VALUES('00000000-0000-4000-8000-00000000fc03','TERMS','SYNTHETIC-LOCAL-EMAIL-AUTH-20261211',
 encode(extensions.digest(convert_to('SYNTHETIC LOCAL CLIENT CONSENT TEST; NOT OWNER LEGAL APPROVAL','UTF8'),'sha256'),'hex'),
 'https://qualification.invalid/terms',statement_timestamp()-interval '1 minute',statement_timestamp()-interval '1 minute',true,statement_timestamp());
SELECT jsonb_build_object('softDeletedSubjects',(SELECT count(*) FROM auth.users WHERE deleted_at IS NOT NULL),
 'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5());
COMMIT;`;
}

async function run() {
  const { runtime, proofDir } = readRuntime(), execute = databaseClient(runtime);
  const mailbox = localURL(runtime.mailboxUrl);
  const prerequisite = JSON.parse(fs.readFileSync(path.join(proofDir, 'local-http-lifecycle.json'), 'utf8'));
  demand(prerequisite.status === 'ISOLATED_LOCAL_AUTH_STORAGE_MEDIA_EXPORT_CLOSURE_PASS'
    && prerequisite.sourceSha === runtime.sourceSha && prerequisite.stackId === runtime.stackId
    && JSON.stringify(prerequisite.cohortLineage) === JSON.stringify(cohortProvenance())
    && prerequisite.boundaries?.applicationSourceRestoredAfterFixture === true
    && prerequisite.boundaries?.fixtureTechnicalSealMustNotBePromoted === true,
    'LOCAL_EMAIL_AUTH_MEDIA_PREREQUISITE_NOT_QUALIFIED');
  const evidence = { schemaVersion: 'USKOCI_LOCAL_EMAIL_AUTH_PROOF_V1', status: 'RUNNING', sourceSha: runtime.sourceSha,
    stackId: runtime.stackId, startedAt: new Date().toISOString(), steps: [], sourceFiles: {}, cohortLineage: cohortProvenance(),
    boundaries: { localMailpitOnly: true, externalSMTP: false, googleOAuth: false, physicalPhone: false,
      adminCreatedUsers: false, sqlAuthMutation: false, syntheticLegalDocuments: true, actualOwnerLegalApproval: false,
      applicationAuthClientExecuted: true, nativeCacheAndNavigationQualified: false,
      syntheticPolicyInput: true, syntheticSourceInput: true, applicationSourceRestoredAfterFixture: false,
      fixtureTechnicalSealMustNotBePromoted: true } };
  const save = () => fs.writeFileSync(path.join(proofDir, 'local-http-auth.json'), json(evidence));
  let phase = 'preflight', restorationInput = null, completed = false;
  const record = (name, detail = {}) => { evidence.steps.push({ name, status: 'PASS', ...detail, at: new Date().toISOString() }); save(); console.log(json({ localEmailAuthStep: name, status: 'PASS' }).trim()); };
  const calls = [];
  async function guardedFetch(input, init = {}) {
    const url = new URL(typeof input === 'string' || input instanceof URL ? String(input) : input.url);
    demand(url.origin === runtime.api.origin && !url.username && !url.password, 'LOCAL_AUTH_SDK_EXTERNAL_REQUEST_REFUSED');
    calls.push({ path: url.pathname, method: init.method || 'GET' });
    return fetch(input, { ...init, redirect: 'error', signal: init.signal || AbortSignal.timeout(20000) });
  }
  const makeClient = (signal, key) => createClient(runtime.api.origin, key || runtime.anonKey, { auth: {
    persistSession: false, autoRefreshToken: false, detectSessionInUrl: false, storageKey: 'local-auth-' + crypto.randomUUID(),
  }, global: { fetch: (input, options) => guardedFetch(input, signal ? { ...options, signal } : options) } });
  const main = makeClient(), scope = { isLoaded: true, user: null, accountRevision: 1 }, transient = [];
  const subscription = main.auth.onAuthStateChange((_event, session) => {
    if ((scope.user?.id || null) !== (session?.user.id || null)) scope.accountRevision++;
    scope.user = session?.user || null;
  });
  const clients = loadApplicationClients(main, scope, () => { const controller = new AbortController(), client = makeClient(controller.signal);
    transient.push(client); return { auth: client.auth, dispose: () => { controller.abort(); client.auth.stopAutoRefresh(); } }; });
  for (const file of [...clients.sourceFiles, 'scripts/lab/final-runtime-20261211/lifecycle/local-http-auth.cjs',
    'scripts/lab/final-runtime-20261211/lifecycle/local-http-media.cjs',
    'scripts/lab/fresh-install-20261211/source/runtime-http-cohort.json',
    'scripts/lab/final-runtime-20261211/lifecycle/technical-fixture.sql']) evidence.sourceFiles[file] = sha(fs.readFileSync(path.join(ROOT, file)));
  const people = ['a', 'b'].map(name => ({ name, email: `local-email-${name}-${crypto.randomUUID()}@uskoci.invalid`,
    password: crypto.randomBytes(30).toString('base64url'), firstName: 'Lokalna', lastName: name === 'a' ? 'ProveraA' : 'ProveraB', city: 'Novi Sad' }));
  const readMessages = new Set();
  async function mailboxRequest(endpoint, options = {}) {
    demand(endpoint.startsWith('/api/v1/') && !endpoint.includes('..'), 'LOCAL_MAIL_ENDPOINT_INVALID');
    const response = await fetch(mailbox.origin + endpoint, { ...options, redirect: 'error', cache: 'no-store', signal: AbortSignal.timeout(10000) });
    demand(response.ok, 'LOCAL_MAIL_API_UNAVAILABLE'); return response;
  }
  async function waitForMail(person, type) {
    const started = Date.now();
    while (Date.now() - started < 30000) {
      const listing = await (await mailboxRequest('/api/v1/search?query=' + encodeURIComponent('to:' + person.email) + '&limit=30')).json();
      demand(Array.isArray(listing.messages), 'LOCAL_MAIL_LIST_INVALID');
      for (const summary of listing.messages) {
        if (typeof summary.ID !== 'string' || !/^[A-Za-z0-9_-]+$/.test(summary.ID) || readMessages.has(summary.ID)) continue;
        const message = await (await mailboxRequest('/api/v1/message/' + summary.ID)).json();
        // Local notification mail can accompany a password change. It does not
        // authorize recovery and is skipped unless it carries the exact link.
        let link; try { link = verificationLink(message, person.email, type, runtime.api.origin); } catch { continue; }
        readMessages.add(summary.ID); return link;
      }
      await pause(400);
    }
    throw new Error('LOCAL_AUTH_REAL_EMAIL_NOT_OBSERVED');
  }
  async function consumeLink(link) {
    const url = new URL(link); demand(url.origin === runtime.api.origin && url.pathname === '/auth/v1/verify', 'LOCAL_AUTH_VERIFY_ORIGIN_INVALID');
    const response = await fetch(url, { method: 'GET', headers: { apikey: runtime.anonKey }, redirect: 'manual', signal: AbortSignal.timeout(20000) });
    demand([302, 303].includes(response.status), 'LOCAL_AUTH_VERIFY_REDIRECT_MISSING'); await response.body?.cancel();
    const location = response.headers.get('location'); demand(typeof location === 'string', 'LOCAL_AUTH_CALLBACK_MISSING'); return location;
  }
  async function rpc(name, args = {}) { const result = await main.rpc(name, args); demand(!result.error, 'LOCAL_AUTH_RPC_' + (String(result.error?.code || 'FAILED').replace(/[^A-Z0-9_]/g, ''))); return result.data; }
  async function rejectedToken(token) {
    const response = await fetch(runtime.api.origin + '/rest/v1/rpc/rpc_get_data_export_status', { method: 'POST',
      headers: { apikey: runtime.anonKey, Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' }, body: '{}', redirect: 'error', signal: AbortSignal.timeout(15000) });
    demand([401, 403].includes(response.status), 'LOCAL_AUTH_ENDED_SESSION_STILL_ADMITTED'); await response.body?.cancel();
  }
  async function logout() {
    const before = await main.auth.getSession(), token = before.data.session?.access_token;
    demand(token, 'LOCAL_AUTH_LOGOUT_REQUIRES_SESSION');
    const result = await main.auth.signOut({ scope: 'local' }); demand(!result.error, 'LOCAL_AUTH_LOGOUT_FAILED');
    demand((await main.auth.getSession()).data.session === null && scope.user === null, 'LOCAL_AUTH_LOGOUT_NOT_CLEARED');
    await rejectedToken(token);
    const refresh = await guardedFetch(runtime.api.origin + '/auth/v1/token?grant_type=refresh_token', { method: 'POST',
      headers: { apikey: runtime.anonKey, 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: before.data.session.refresh_token }) });
    demand([400, 401, 403].includes(refresh.status), 'LOCAL_AUTH_SIGNED_OUT_REFRESH_REUSED'); await refresh.body?.cancel(); return token;
  }
  async function expectSignInFailure(person, failureClass) {
    let failure; try { await clients.auth.signInWithPassword({ email: person.email, password: person.password }); } catch (e) { failure = e; }
    demand(failure?.failureClass === failureClass, 'LOCAL_AUTH_SIGN_IN_FAILURE_CLASS_MISMATCH');
  }
  save();
  try {
    await main.auth.getSession();
    const { originalReadinessDefinition, ...preflight } = execute(initialSQL(true)).at(-1) || {};
    restorationInput = { definition: originalReadinessDefinition,
      sourceSha256: preflight.sourceSha256, erasureSha256: preflight.erasureSha256 };
    restorationSQL(restorationInput);
    const input = execute(qualificationInputSQL(true)).at(-1);
    demand(input?.exportBinding === true && input?.erasureBinding === true,
      'LOCAL_EMAIL_AUTH_RETAINED_QUALIFICATION_INPUT_REJECTED');
    record('exactRetainedLocalSourceInputForEmailAuth', input);
    const baseline = execute(legalFixtureSQL()).at(-1);
    const settings = await (await guardedFetch(runtime.api.origin + '/auth/v1/settings', { headers: { apikey: runtime.anonKey } })).json();
    demand(settings.mailer_autoconfirm === false && settings.external?.email === true, 'LOCAL_AUTH_CONFIRMATION_CONFIGURATION_INVALID');
    record('actualEmailConfirmationConfigurationAndDisposableLegalFixture', { previousSoftDeletedSubjects: baseline.softDeletedSubjects });
    const bundle = await clients.legal.readBundle(); demand(bundle.ok && bundle.podatak.ready && !bundle.podatak.acceptedCurrentBundle, 'LOCAL_AUTH_PUBLIC_LEGAL_REVIEW_UNAVAILABLE');
    const docs = Object.fromEntries(bundle.podatak.documents.map(doc => [doc.kind, doc]));
    demand(docs.TERMS.version.startsWith('SYNTHETIC-') && docs.PRIVACY.version.startsWith('SYNTHETIC-'), 'LOCAL_AUTH_TEST_LEGAL_DOCUMENT_MISMATCH');

    phase = 'normal_signup_and_confirmation';
    const signupCalls = calls.length;
    let ageRefused = false; try { await clients.auth.signUp({ ...people[0], adultSelfAttested: false }); } catch { ageRefused = true; }
    demand(ageRefused && calls.length === signupCalls, 'LOCAL_AUTH_CLIENT_AGE_GATE_NOT_BEFORE_NETWORK');
    const refusedSignup = await guardedFetch(runtime.api.origin + '/auth/v1/signup', { method: 'POST', headers: { apikey: runtime.anonKey, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: `local-age-refusal-${crypto.randomUUID()}@uskoci.invalid`, password: crypto.randomBytes(30).toString('base64url'), data: { adult_self_attested_v1: false } }) });
    demand([400, 422, 500].includes(refusedSignup.status), 'LOCAL_AUTH_SERVER_ACCEPTED_UNATTESTED_SIGNUP'); await refusedSignup.body?.cancel();
    const ageReadback = execute("SELECT jsonb_build_object('activeUsers',count(*)) FROM auth.users WHERE deleted_at IS NULL;").at(-1);
    demand(ageReadback.activeUsers === 0, 'LOCAL_AUTH_UNATTESTED_SIGNUP_LEFT_USER');
    record('existingClientAndActualPublicSignupAdultGates');
    for (const person of people) {
      const signedUp = await clients.auth.signUp({ ...person, adultSelfAttested: true });
      demand(signedUp.hasSession === false && (await main.auth.getSession()).data.session === null, 'LOCAL_AUTH_SIGNUP_BYPASSED_EMAIL_CONFIRMATION');
      await expectSignInFailure(person, 'EMAIL_NOT_CONFIRMED');
      const row = execute(`SELECT jsonb_build_object('id',u.id,'declared',u.raw_user_meta_data->'adult_self_attested_v1',
        'fullNameMatches',a.full_name=${sql(person.firstName + ' ' + person.lastName)},'confirmed',u.email_confirmed_at IS NOT NULL,
        'acceptances',(SELECT count(*) FROM public.account_legal_acceptance_events WHERE account_id=u.id))
        FROM auth.users u JOIN public.app_accounts a ON a.id=u.id WHERE u.email=${sql(person.email)};`).at(-1);
      demand(UUID.test(row?.id) && row.declared === true && row.fullNameMatches === true && row.confirmed === false && row.acceptances === 0, 'LOCAL_AUTH_SIGNUP_METADATA_OR_FALSE_CONSENT');
      person.id = row.id;
      const firstMail = await waitForMail(person, 'signup');
      let confirmation = firstMail;
      if (person.name === 'a') {
        await pause(1200); await clients.auth.resendSignupConfirmation(person.email); confirmation = await waitForMail(person, 'signup');
      }
      person.callback = await consumeLink(confirmation);
      const parsed = clients.parser.parseSignupReturn(person.callback, SIGNUP);
      demand(parsed.kind === 'RETURNED' && parsed.tokens, 'LOCAL_AUTH_ACTUAL_SIGNUP_CALLBACK_REJECTED');
      if (person.name === 'a') {
        await clients.signup.completeSignupConfirmation(parsed.tokens, () => true);
        const session = await main.auth.getSession(); demand(session.data.session?.user.id === person.id && scope.user?.id === person.id, 'LOCAL_AUTH_CONFIRMATION_AUTO_LOGIN_FAILED');
        const repeated = clients.parser.parseSignupReturn(await consumeLink(confirmation), SIGNUP);
        demand(repeated.kind === 'LINK_UNAVAILABLE' && repeated.tokens === null, 'LOCAL_AUTH_CONSUMED_CONFIRMATION_REUSED');
        record('realSignupEmailResendConfirmationAndExistingClientAutoLogin', { actor: person.name, selfAttestationOnly: true, legalAcceptanceNotAutomatic: true });
        const key = crypto.randomUUID();
        const wrong = await clients.legal.acceptReviewedBundle(key, '0'.repeat(64), docs.PRIVACY.sha256);
        demand(!wrong.ok && wrong.kod === 'LEGAL_REVIEW_CHANGED', 'LOCAL_AUTH_STALE_REVIEW_ACCEPTED');
        const accepted = await clients.legal.acceptReviewedBundle(key, docs.TERMS.sha256, docs.PRIVACY.sha256);
        const replay = await clients.legal.acceptReviewedBundle(key, docs.TERMS.sha256, docs.PRIVACY.sha256);
        demand(accepted.ok && accepted.podatak.accepted && replay.ok && replay.podatak.idempotentReplay, 'LOCAL_AUTH_LEGAL_ACCEPTANCE_REPLAY_FAILED');
        const lookup = await clients.legal.readAcceptance(key); demand(lookup.ok && lookup.podatak.found, 'LOCAL_AUTH_LEGAL_RECEIPT_NOT_READABLE');
        person.acceptanceKey = key;
        const count = execute(`SELECT jsonb_build_object('events',count(*)) FROM public.account_legal_acceptance_events WHERE account_id=${sql(person.id)};`).at(-1);
        demand(count.events === 1, 'LOCAL_AUTH_DUPLICATE_LEGAL_LEDGER_EVENT');
        record('existingReviewedLegalClientAgainstRealLedger', { syntheticDocuments: true, idempotentEvents: 1, wrongHashDenied: true });
        const refresh = await main.auth.refreshSession(); demand(!refresh.error && refresh.data.session?.user.id === person.id && scope.user?.id === person.id, 'LOCAL_AUTH_REAL_REFRESH_FAILED');
        await logout(); record('actualSessionRefreshAndLocalLogout', { actor: person.name });
      } else {
        await clients.auth.signInWithPassword({ email: people[0].email, password: people[0].password });
        const before = calls.length; let changed = false;
        try { await clients.signup.completeSignupConfirmation(parsed.tokens, () => true); } catch (e) { changed = e.message === 'SIGNUP_CONFIRMATION_SCOPE_CHANGED'; }
        demand(changed && calls.length === before && (await main.auth.getSession()).data.session?.user.id === people[0].id,
          'LOCAL_AUTH_FOREIGN_CONFIRMATION_REPLACED_CURRENT_ACCOUNT');
        await logout();
        await clients.auth.signInWithPassword({ email: person.email, password: person.password });
        demand((await main.auth.getSession()).data.session?.user.id === person.id && scope.user?.id === person.id, 'LOCAL_AUTH_ACCOUNT_SWITCH_FAILED');
        const foreign = await clients.legal.readAcceptance(people[0].acceptanceKey);
        demand(foreign.ok && foreign.podatak.found === false && foreign.podatak.receipt === null, 'LOCAL_AUTH_FOREIGN_LEGAL_RECEIPT_LEAKED');
        const own = await clients.legal.readBundle(); demand(own.ok && own.podatak.acceptedCurrentBundle === false, 'LOCAL_AUTH_ACCOUNT_SWITCH_REUSED_CONSENT');
        record('actualAccountSwitchAndExistingCallbackFence', { foreignCallbackAdoptionDenied: true, foreignReceiptDenied: true });
        await logout();
      }
      person.callback = ''; // bearer fragments never enter proof or durable files
    }

    phase = 'real_password_recovery';
    const person = people[0];
    await clients.auth.requestPasswordRecovery(person.email);
    const recoveryEmail = await waitForMail(person, 'recovery'), callback = await consumeLink(recoveryEmail);
    clients.recoveryLink.parseRecoveryCallback(callback, RECOVERY);
    const recoverySession = clients.recovery.passwordRecoveryClientService.createSession();
    const recovered = await recoverySession.verify(callback);
    demand(recovered.email === person.email && (await main.auth.getSession()).data.session === null && scope.user === null, 'LOCAL_AUTH_RECOVERY_REPLACED_MARKETPLACE_SESSION');
    const beforeWeak = calls.length; let weak = false;
    try { await recoverySession.updatePassword('123'); } catch (e) { weak = e.code === 'WEAK_PASSWORD'; }
    demand(weak && calls.length === beforeWeak, 'LOCAL_AUTH_RECOVERY_WEAK_PASSWORD_DISPATCHED');
    const newPassword = crypto.randomBytes(30).toString('base64url');
    await recoverySession.updatePassword(newPassword);
    demand((await main.auth.getSession()).data.session === null && scope.user === null, 'LOCAL_AUTH_RECOVERY_AUTO_SIGNED_MARKETPLACE_IN');
    await expectSignInFailure(person, 'BAD_CREDENTIALS');
    person.password = newPassword;
    await clients.auth.signInWithPassword({ email: person.email, password: person.password });
    demand((await main.auth.getSession()).data.session?.user.id === person.id, 'LOCAL_AUTH_RECOVERED_PASSWORD_NOT_USABLE');
    const replayRecovery = await consumeLink(recoveryEmail); let replayDenied = false;
    try { clients.recoveryLink.parseRecoveryCallback(replayRecovery, RECOVERY); } catch { replayDenied = true; }
    demand(replayDenied, 'LOCAL_AUTH_CONSUMED_RECOVERY_REUSABLE');
    record('realMailRecoveryThroughExistingIsolatedRecoveryClient', { oldPasswordDenied: true, newPasswordAdmitted: true, consumedLinkDenied: true, marketplaceSessionStayedEmptyUntilSignIn: true });
    await logout();

    phase = 'real_closure_cleanup';
    const serviceHeaders = { apikey: runtime.serviceRoleKey, ...(runtime.serviceRoleKey.startsWith('sb_') ? {} : { Authorization: 'Bearer ' + runtime.serviceRoleKey }), 'Content-Type': 'application/json' };
    for (const person of people) {
      await clients.auth.signInWithPassword({ email: person.email, password: person.password });
      await rpc('rpc_prepare_account_closure', { p_expected_user_id: person.id, p_expected_revision: 0, p_client_request_id: crypto.randomUUID() });
      const review = await rpc('rpc_review_account_closure_execution', { p_expected_user_id: person.id }); demand(review.ready === true, 'LOCAL_AUTH_CLOSURE_NOT_READY');
      const started = await rpc('rpc_start_account_closure_execution', { p_expected_user_id: person.id, p_request_id: review.requestId, p_expected_revision: review.revision,
        p_client_request_id: crypto.randomUUID(), p_policy_sha256: review.policySha256 });
      let result, iterations = 0;
      for (; iterations < 700; iterations++) {
        const response = await fetch(runtime.api.origin + '/functions/v1/uskoci-account-closure-worker', { method: 'POST', headers: serviceHeaders,
          body: JSON.stringify({ accountId: person.id, generation: started.generation }), redirect: 'error', signal: AbortSignal.timeout(60000) });
        demand(response.ok, 'LOCAL_AUTH_CLOSURE_WORKER_FAILED'); result = await response.json();
        if (result.state === 'CLOSED') break;
        demand(['STEP_VERIFIED', 'RELATIONAL_PROGRESS'].includes(result.kind), 'LOCAL_AUTH_CLOSURE_NO_PROGRESS');
      }
      demand(result?.state === 'CLOSED' && result.authoritative === true && result.authOutcome === 'AUTH_IDENTITY_ERASED_SUBJECT_RETAINED', 'LOCAL_AUTH_CLOSURE_INCOMPLETE');
      const cleared = await main.auth.signOut({ scope: 'local' }); demand(!cleared.error && scope.user === null, 'LOCAL_AUTH_DELETED_SESSION_CACHE_NOT_CLEARED');
      record('realRegisteredAccountClosure', { actor: person.name, iterations: iterations + 1, retainedSubject: true });
    }
    phase = 'final_readback';
    const final = execute(`SELECT jsonb_build_object('activeUsers',(SELECT count(*) FROM auth.users WHERE deleted_at IS NULL),
      'softDeletedSubjects',(SELECT count(*) FROM auth.users WHERE deleted_at IS NOT NULL),'sessions',(SELECT count(*) FROM auth.sessions),
      'storageObjects',(SELECT count(*) FROM storage.objects),'closedExecutions',(SELECT count(*) FROM private.closure_executions_v5 WHERE state='CLOSED'),
      'sourceSha256',private.closure_source_digest_v5(),'erasureSha256',private.closure_erasure_program_digest_v5());`).at(-1);
    demand(final.activeUsers === 0 && final.sessions === 0 && final.storageObjects === 0 && final.softDeletedSubjects === baseline.softDeletedSubjects + 2
      && final.closedExecutions === baseline.softDeletedSubjects + 2 && final.sourceSha256 === baseline.sourceSha256 && final.erasureSha256 === baseline.erasureSha256,
    'LOCAL_AUTH_CLEANUP_READBACK_FAILED');
    // Delete only this driver's received messages by explicit IDs. Never invoke
    // Mailpit relay/send or a mailbox-wide delete; stack disposal is additional.
    const messageIDs = new Set(readMessages);
    for (const person of people) {
      const listing = await (await mailboxRequest('/api/v1/search?query=' + encodeURIComponent('to:' + person.email) + '&limit=50')).json();
      for (const message of listing.messages || []) if (typeof message.ID === 'string' && /^[A-Za-z0-9_-]+$/.test(message.ID)
        && Array.isArray(message.To) && message.To.some(to => to.Address === person.email)) messageIDs.add(message.ID);
    }
    demand(messageIDs.size >= 4, 'LOCAL_AUTH_EXPECTED_EMAILS_NOT_OBSERVED');
    await (await mailboxRequest('/api/v1/messages', { method: 'DELETE', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ IDs: [...messageIDs] }) })).body?.cancel();
    for (const person of people) { const after = await (await mailboxRequest('/api/v1/search?query=' + encodeURIComponent('to:' + person.email))).json(); demand(after.messages?.length === 0, 'LOCAL_AUTH_MAIL_CLEANUP_FAILED'); }
    record('finalAuthAndOwnedMailAbsenceReadback', { ...final, removedLocalMessages: messageIDs.size });
    completed = true;
  } catch (error) {
    const candidate = error.code || error.failureClass || error.message;
    evidence.status = 'ISOLATED_LOCAL_EMAIL_AUTH_FAILED'; evidence.failure = { phase, code: typeof candidate === 'string' && /^[A-Z0-9_]{1,160}$/.test(candidate) ? candidate : 'LOCAL_EMAIL_AUTH_TRANSPORT_OR_RESPONSE_FAILURE' };
    evidence.finishedAt = new Date().toISOString(); save(); throw new Error(evidence.failure.code);
  } finally {
    try {
      if (restorationInput) {
        const restored = execute(restorationSQL(restorationInput)).at(-1);
        demand(restored?.status === 'LOCAL_APPLICATION_SOURCE_RESTORED' && restored.retentionAiSourceReady === false,
          'LOCAL_ORIGINAL_SOURCE_NOT_RESTORED');
        evidence.boundaries.applicationSourceRestoredAfterFixture = true;
        evidence.boundaries.readinessPredicateStructuralAndEqualityChecksPreserved = true;
        record('exactOriginalReadinessAndCohortRestoredAfterEmailAuth', restored);
      }
      if (completed) {
        demand(evidence.boundaries.applicationSourceRestoredAfterFixture, 'LOCAL_ORIGINAL_SOURCE_NOT_RESTORED');
        evidence.status = 'ISOLATED_LOCAL_EMAIL_AUTH_CLIENT_LIFECYCLE_PASS'; evidence.finishedAt = new Date().toISOString(); save();
        console.log(json({ status: evidence.status, sourceSha: evidence.sourceSha, steps: evidence.steps.length }).trim());
      }
    } catch (error) {
      evidence.status = 'ISOLATED_LOCAL_EMAIL_AUTH_FAILED';
      evidence.failure = { phase: 'restore_application_source',
        code: typeof error.message === 'string' && /^[A-Z0-9_]{1,160}$/.test(error.message) ? error.message : 'LOCAL_SOURCE_RESTORE_FAILURE' };
      evidence.finishedAt = new Date().toISOString(); save(); throw new Error(evidence.failure.code);
    } finally {
      subscription.data.subscription.unsubscribe(); main.auth.stopAutoRefresh(); for (const client of transient) client.auth.stopAutoRefresh();
      for (const person of people) { person.password = ''; person.callback = ''; }
      runtime.serviceRoleKey = ''; runtime.anonKey = ''; runtime.databaseUrl = '';
    }
  }
}

if (require.main === module) run().catch(error => { console.error(error.message && /^[A-Z0-9_]{1,160}$/.test(error.message) ? error.message : 'LOCAL_EMAIL_AUTH_FAILED'); process.exitCode = 1; });
module.exports = { verificationLink, loadApplicationClients, legalFixtureSQL };
