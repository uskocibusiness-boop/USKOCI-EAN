'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { verificationLink, loadApplicationClients, legalFixtureSQL } = require('./lab/final-runtime-20261211/lifecycle/local-http-auth.cjs');
const origin = 'http://127.0.0.1:54321';
const email = 'local-mailbox-unit@uskoci.invalid';
const link = origin + '/auth/v1/verify?token=unit-test-not-a-real-token&type=signup&redirect_to=uskociapp%3A%2F%2Fauth%3Fform%3Dlogin';
const message = value => ({ To: [{ Address: email }], HTML: `<a href="${value.replaceAll('&', '&amp;')}">Confirm</a>`, Text: value });

test('only the observed recipient and one exact local Auth verification URL can leave the mailbox parser', () => {
  assert.equal(verificationLink(message(link), email, 'signup', origin), link);
  for (const bad of [link.replace(origin, 'https://fvyqqudqvizjrxaflhex.supabase.co'),
    link.replace(origin, 'http://127.0.0.1:54321.evil.invalid'), link.replace(origin, 'http://2130706433:54321'),
    link.replace('/verify?', '/other?'), link + '&type=signup', link + '#extra']) {
    assert.throws(() => verificationLink(message(bad), email, 'signup', origin), /EXACT_VERIFICATION_LINK_REQUIRED/);
  }
  assert.throws(() => verificationLink(message(link), 'another@uskoci.invalid', 'signup', origin), /RECIPIENT_MISMATCH/);
  assert.throws(() => verificationLink(message(link), email, 'recovery', origin), /EXACT_VERIFICATION_LINK_REQUIRED/);
  assert.throws(() => verificationLink({ ...message(link), Text: link.replace('token=unit-', 'token=other-') }, email, 'signup', origin), /EXACT_VERIFICATION_LINK_REQUIRED/);
});

test('actual selected application clients load with native-only dependencies fenced and retain callback/recovery separation', async () => {
  const scope = { isLoaded: true, user: null, accountRevision: 1 };
  let network = 0;
  const client = { auth: new Proxy({}, { get() { network++; throw new Error('NETWORK_NOT_AVAILABLE_IN_UNIT_CHECK'); } }) };
  const loaded = loadApplicationClients(client, scope, () => { throw new Error('NO_RECOVERY_TRANSPORT_FOR_UNIT_CHECK'); });
  await assert.rejects(loaded.auth.signUp({ email, password: 'unsubmitted', firstName: 'Test', lastName: 'Test', adultSelfAttested: false }), /najmanje 18/);
  assert.equal(network, 0);
  const callback = 'uskociapp://auth?form=login#access_token=unit&refresh_token=unit&token_type=bearer&type=signup';
  assert.equal(loaded.parser.parseSignupReturn(callback, 'uskociapp://auth?form=login').kind, 'RETURNED');
  assert.throws(() => loaded.recoveryLink.parseRecoveryCallback(callback, 'uskociapp://oporavak'));
  scope.user = { id: '00000000-0000-4000-8000-000000000001' };
  await assert.rejects(loaded.signup.completeSignupConfirmation({ access_token: 'unit', refresh_token: 'unit' }, () => true), /SCOPE_CHANGED/);
  assert.equal(network, 0);
});

test('legal fixture is visibly synthetic and cannot create consent, identities, sessions or a source certificate', () => {
  const source = legalFixtureSQL();
  assert.match(source, /SYNTHETIC LOCAL CLIENT CONSENT TEST; NOT OWNER LEGAL APPROVAL/);
  assert.match(source, /LOCAL_EMAIL_AUTH_REQUIRES_COMPLETED_MEDIA_FIXTURE/);
  assert.doesNotMatch(source, /(?:INSERT\s+INTO|UPDATE|DELETE\s+FROM)\s+(?:auth\.|storage\.|public\.account_legal_acceptance_events|private\.closure_erasure_source_v5)/i);
});

test('actual restored-media CI artifact keeps its successful seal restoration and failed Auth prerequisite', () => {
  const directory = path.join(__dirname, 'lab/fresh-install-20261211/ci/run-49130748786');
  const read = name => JSON.parse(fs.readFileSync(path.join(directory, name), 'utf8'));
  const before = read('current-runtime-readback.json'), after = read('current-runtime-readback-after-http.json');
  for (const key of ['sourceDigest', 'erasureDigest', 'schemaDigest']) assert.equal(after[key], before[key]);
  assert.equal(after.retentionAiSourceReady, false);
  assert.equal(after.qualification, 'ORIGINAL_SOURCE_RESTORED_RETAINED_SYNTHETIC_POLICY_LOCAL_ONLY');
  assert.equal(read('application-parity-after-http.json').status, 'PASS');
  assert.equal(read('http/local-http-auth.json').failure.code, 'LOCAL_SQL_FAILED_P0001_LOCAL_EMAIL_AUTH_REQUIRES_COMPLETED_MEDIA_FIXTURE');
  assert.equal(read('outcome.json').status, 'FAILED');
  const sql = legalFixtureSQL();
  assert.match(sql, /private\.closure_erasure_binding_v5\(\) IS NULL OR private\.data_export_policy_binding\(\) IS NULL/);
});
