'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const yaml = require('js-yaml');
const root = path.resolve(__dirname, '..');
const eas = require('../eas.json');
const { LAB_URL, LAB_PUBLIC_KEY, LAB_PROFILE, LAB_RUNTIME, DEV_URL, assertLabBuildContract,
  assertDevBuildContract, assertTestBuildContract } = require('./build-contract.cjs');
const { selectTestCandidate, DEBUG_CERTIFICATE_SHA256, LAB_BUILD_REF, LAB_BUILD_MESSAGE,
  INTEGRAL_LAB_BUILD_REF, INTEGRAL_LAB_BUILD_MESSAGE, CODEX_INTEGRAL_LAB_BUILD_REF,
  CODEX_INTEGRAL_LAB_BUILD_MESSAGE, LAB_BUILD_MILESTONES } = require('./android-test-candidate.cjs');
const { validatePreview } = require('./check-eas-preview.cjs');
const lab = options => selectTestCandidate({ target: 'lab-phone-preview', eventName: 'workflow_dispatch', gitRef: LAB_BUILD_REF,
  previewEnvironment: eas.build.preview.env, labEnvironment: eas.build[LAB_PROFILE].env, ...options });
const environment = () => ({ ...lab().environment, EAS_BUILD_PLATFORM: 'android' });
function resolved(env, packageName = 'rs.uskoci.preview') {
  const result = spawnSync(process.execPath, ['-e', `
    const config = structuredClone(require('./app.json').expo);
    config.android.package = ${JSON.stringify(packageName)};
    process.stdout.write(JSON.stringify(require('./app.config.js')({config})));
  `], { cwd: root, env: { ...process.env, ...env }, encoding: 'utf8' });
  return { ...result, config: result.status === 0 ? JSON.parse(result.stdout) : null };
}

test('LAB phone target keeps the authentic native client and reviewed certificate', () => {
  const candidate = lab();
  assert.equal(candidate.package, 'rs.uskoci.preview');
  assert.equal(candidate.expectedCertificateSha256, DEBUG_CERTIFICATE_SHA256);
  assert.equal(candidate.firebaseConfigured, true);
  assert.equal(candidate.updatesEnabled, false);
  assert.equal(candidate.backend, 'LAB'); assert.equal(candidate.backendTarget, 'lab');
  assert.equal(candidate.runtimeVersion, LAB_RUNTIME);
  assert.equal(candidate.environment.EXPO_PUBLIC_SUPABASE_URL, LAB_URL);
  assert.equal(candidate.environment.EXPO_PUBLIC_SUPABASE_ANON_KEY, LAB_PUBLIC_KEY);
  assert.equal(candidate.environment.EXPO_PUBLIC_USKOCI_DEV_AUTO_PUSH_ENROLL, '1');
  assert.equal(candidate.environment.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2, '1');
  assert.equal(candidate.environment.EXPO_PUBLIC_GROUP_MEDIA, '1');
  assert.equal(eas.build.preview.env.EXPO_PUBLIC_SUPABASE_URL, DEV_URL, 'historical DEV profile remains explicit');
  assert.doesNotThrow(() => assertLabBuildContract(environment()));
  assert.throws(() => assertDevBuildContract(environment()), /canonical DEV/);
});

test('LAB automatic build admits only its reviewed ref and entire milestone message', () => {
  for (const [gitRef, commitMessage] of Object.entries(LAB_BUILD_MILESTONES)) {
    assert.equal(lab({ eventName: 'push', gitRef, commitMessage }).backend, 'LAB');
    assert.equal(lab({ eventName: 'workflow_dispatch', gitRef }).backend, 'LAB');
    for (const message of [undefined, 'ordinary follow-up', commitMessage + '\n', commitMessage.toLowerCase()]) {
      assert.throws(() => lab({ eventName: 'push', gitRef, commitMessage: message }), /LAB_PHONE_PREVIEW_REQUIRES/);
    }
  }
  for (const change of [{ gitRef: 'refs/heads/main' }, { gitRef: 'refs/heads/work/codex-integral-lab-handoff-20261211' },
    { gitRef: '__proto__' }, { gitRef: 'toString' },
    { gitRef: INTEGRAL_LAB_BUILD_REF, eventName: 'push', commitMessage: LAB_BUILD_MESSAGE },
    { gitRef: LAB_BUILD_REF, eventName: 'push', commitMessage: INTEGRAL_LAB_BUILD_MESSAGE },
    { gitRef: CODEX_INTEGRAL_LAB_BUILD_REF, eventName: 'push', commitMessage: INTEGRAL_LAB_BUILD_MESSAGE },
    { gitRef: INTEGRAL_LAB_BUILD_REF, eventName: 'push', commitMessage: CODEX_INTEGRAL_LAB_BUILD_MESSAGE },
    { eventName: 'push' }, { eventName: 'pull_request', commitMessage: LAB_BUILD_MESSAGE },
    { eventName: 'push', commitMessage: LAB_BUILD_MESSAGE + '\n' },
    { eventName: 'push', commitMessage: 'ordinary follow-up' }]) {
    assert.throws(() => lab(change), /LAB_PHONE_PREVIEW_REQUIRES_REVIEWED_REF_AND_EXPLICIT_DISPATCH_OR_MILESTONE/);
  }
});

test('LAB source refuses swapped public credentials, unknown profiles and diluted proof flags', () => {
  for (const change of [
    { EXPO_PUBLIC_SUPABASE_URL: DEV_URL }, { EXPO_PUBLIC_SUPABASE_URL: LAB_URL + '/' },
    { EXPO_PUBLIC_SUPABASE_ANON_KEY: eas.build.preview.env.EXPO_PUBLIC_SUPABASE_ANON_KEY },
    { EXPO_PUBLIC_SUPABASE_ANON_KEY: '' }, { EAS_BUILD_PROFILE: 'preview' },
    { USKOCI_OTA_TARGET: 'preview' }, { USKOCI_PHONE_PREVIEW_BUILD: '0' },
    { USKOCI_LAB_PHONE_PREVIEW_BUILD: '0' }, { USKOCI_PUSH_PROOF_BUILD: '0' },
    { EXPO_PUBLIC_USE_FAKE_SOURCE: '1' },
    { EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2: '0' },
    { EXPO_PUBLIC_GROUP_MEDIA: '0' }, { EXPO_PUBLIC_GROUP_MEDIA: undefined },
  ]) {
    const env = { ...environment(), ...change };
    assert.throws(() => assertTestBuildContract(env), /USKOCI_(LAB_|APPLICATION_CONTRACT_NOT_QUALIFIED)/);
    assert.notEqual(resolved(env).status, 0, Object.keys(change).join(','));
  }
  for (const flag of ['EAS_BUILD_PROFILE', 'USKOCI_OTA_TARGET']) {
    assert.throws(() => assertLabBuildContract({ ...environment(), [flag]: 'production', USKOCI_ALLOW_STORE_BUILD: 'true' }), /USKOCI_PRODUCTION_NOT_CONFIGURED/);
  }
  assert.doesNotThrow(() => assertLabBuildContract(environment()));
  assert.throws(() => assertDevBuildContract({ ...eas.build.preview.env,
    EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2: '1' }), /NOT_QUALIFIED/);
});

test('hosted group media qualification admits only the complete LAB phone profile', () => {
  const admitted = environment();
  assert.doesNotThrow(() => assertTestBuildContract(admitted));
  assert.equal(resolved(admitted).status, 0);
  const admittedHook = spawnSync(process.execPath, ['scripts/check-eas-preview.cjs'], { cwd: root,
    env: { ...process.env, ...admitted }, encoding: 'utf8' });
  assert.equal(admittedHook.status, 0, admittedHook.stderr);
  for (const env of [
    { ...eas.build.preview.env, EAS_BUILD_PROFILE: 'preview', EAS_BUILD_PLATFORM: 'android', EXPO_PUBLIC_GROUP_MEDIA: '1' },
    { EXPO_PUBLIC_GROUP_MEDIA: '1' },
    ...[{ EAS_BUILD_PROFILE: 'preview' }, { USKOCI_OTA_TARGET: 'preview' },
      { USKOCI_LAB_PHONE_PREVIEW_BUILD: '0' }, { EXPO_PUBLIC_SUPABASE_URL: DEV_URL }]
      .map(change => ({ ...admitted, EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2: '0', ...change })),
  ]) {
    assert.throws(() => assertTestBuildContract(env), /USKOCI_GROUP_MEDIA_NOT_QUALIFIED/);
    assert.notEqual(resolved(env).status, 0);
    const preinstall = spawnSync(process.execPath, ['scripts/check-eas-preview.cjs'], { cwd: root,
      env: { ...process.env, ...env }, encoding: 'utf8' });
    assert.equal(preinstall.status, 1);
    assert.match(preinstall.stderr, /USKOCI_GROUP_MEDIA_NOT_QUALIFIED/);
  }
  for (const profile of ['preview', 'production']) assert.notEqual(eas.build[profile].env.EXPO_PUBLIC_GROUP_MEDIA, '1');
  assert.equal(eas.build[LAB_PROFILE].env.EXPO_PUBLIC_GROUP_MEDIA, '1');
});

test('actual Expo config embeds the LAB identity with OTA off and existing Firebase bytes', () => {
  const output = resolved(environment());
  assert.equal(output.status, 0, output.stderr);
  const config = output.config;
  assert.equal(config.android.package, 'rs.uskoci.preview');
  assert.equal(config.android.googleServicesFile, './config/firebase/google-services.json');
  assert.equal(config.plugins.includes('./plugins/withFirebaseEnrollmentDisabled.js'), false);
  assert.equal(config.name, 'USKOČI • LAB');
  assert.equal(config.runtimeVersion, LAB_RUNTIME);
  assert.equal(config.extra.uskociBuild.backendTarget, 'lab');
  assert.equal(config.extra.uskociBuild.updateChannel, LAB_PROFILE);
  assert.equal(config.extra.uskociBuild.backendRelease, null, 'a build cannot attest the hosted release');
  assert.equal(config.extra.uskociBuild.groupMedia, true, 'records the admitted client capability');
  assert.equal(config.updates.enabled, false);
  assert.equal(config.updates.checkAutomatically, 'NEVER');
  assert.equal(config.updates.useEmbeddedUpdate, true);
  assert.equal(config.scheme, 'uskociapp', 'native Google/email/recovery callbacks need the installed custom scheme');
  const plugin = name => config.plugins.find(item => Array.isArray(item) && item[0] === name)?.[1];
  assert.equal(plugin('expo-audio').recordAudioAndroid, true);
  assert.equal(plugin('expo-audio').enableBackgroundRecording, false);
  assert.equal(plugin('expo-audio').enableBackgroundPlayback, false);
  assert.equal(plugin('expo-location').isAndroidBackgroundLocationEnabled, false);
  assert.equal(plugin('expo-location').isAndroidForegroundServiceEnabled, false);
  assert.ok(config.android.blockedPermissions.includes('android.permission.SYSTEM_ALERT_WINDOW'));
  assert.doesNotThrow(() => validatePreview({ app: { expo: config }, eas, env: environment(),
    firebase: require('../config/firebase/google-services.json') }));
  assert.notEqual(resolved(environment(), 'rs.uskoci.preview.qa').status, 0);
  const mixed = resolved({ ...eas.build.preview.env, EAS_BUILD_PROFILE: 'preview', EXPO_PUBLIC_SUPABASE_URL: LAB_URL });
  assert.notEqual(mixed.status, 0); assert.match(mixed.stderr, /USKOCI_LAB_PROFILE_REQUIRED/);
});

test('LAB EAS preflight rejects a DEV runtime, enabled updates or wrong backend identity', () => {
  const output = resolved(environment());
  assert.equal(output.status, 0, output.stderr);
  for (const mutate of [config => { config.runtimeVersion = 'uskoci-v2-preview-r1'; },
    config => { config.updates.enabled = true; },
    config => { config.updates.checkAutomatically = 'ON_LOAD'; },
    config => { config.extra.uskociBuild.backendTarget = 'canonical'; }]) {
    const config = structuredClone(output.config); mutate(config);
    assert.throws(() => validatePreview({ app: { expo: config }, eas, env: environment(),
      firebase: require('../config/firebase/google-services.json') }));
  }
});

const workflowText = fs.readFileSync(path.join(root, '.github/workflows/uskoci-qa-apk.yml'), 'utf8');
const workflow = yaml.load(workflowText);
const condition = (expression, github, inputs = {}) => new Function('github', 'inputs', `return (${expression});`)(github, inputs);
const expressionValue = (expression, github, inputs = {}) => condition(expression.replace(/^\$\{\{\s*|\s*\}\}$/g, ''), github, inputs);
const interpolated = (value, github, inputs = {}) => value.replace(/\$\{\{(.*?)\}\}/g,
  (_, expression) => String(condition(expression, github, inputs)));
test('real workflow starts LAB only for manual LAB dispatch or the bounded reviewed push', () => {
  assert.equal(workflow.on.push.branches.some(value => /[\*?]/.test(value)), false);
  assert.ok(workflow.on.workflow_dispatch.inputs.target.options.includes('lab-phone-preview'));
  const accepts = (ref, event, message, target) => condition(workflow.jobs['qa-apk'].if,
    { ref, event_name: event, event: { head_commit: { message } } }, { target });
  for (const [ref, message] of Object.entries(LAB_BUILD_MILESTONES)) {
    assert.ok(workflow.on.push.branches.includes(ref.slice('refs/heads/'.length)));
    assert.equal(accepts(ref, 'push', message), true);
    assert.equal(accepts(ref, 'workflow_dispatch', '', 'lab-phone-preview'), true);
    assert.equal(accepts(ref, 'push', 'ordinary follow-up'), false);
    assert.equal(accepts(ref, 'workflow_dispatch', '', 'phone-preview'), false);
    assert.equal(accepts(ref, 'push', message + '\n'), false);
    const github = { ref, event_name: 'push', event: { head_commit: { message } } };
    assert.equal(expressionValue(workflow.jobs['qa-apk'].env.USKOCI_ANDROID_TEST_TARGET, github), 'lab-phone-preview');
  }
  for (const [ref, event, message, target] of [[LAB_BUILD_REF, 'push', 'ordinary follow-up'],
    [LAB_BUILD_REF, 'push', LAB_BUILD_MESSAGE + '\n'], [LAB_BUILD_REF, 'pull_request', LAB_BUILD_MESSAGE],
    [LAB_BUILD_REF, 'workflow_dispatch', '', 'phone-preview'], ['refs/heads/main', 'push', LAB_BUILD_MESSAGE],
    ['refs/heads/work/codex-integral-lab-handoff-20261211', 'push', LAB_BUILD_MESSAGE],
    [INTEGRAL_LAB_BUILD_REF, 'push', LAB_BUILD_MESSAGE],
    [LAB_BUILD_REF, 'push', INTEGRAL_LAB_BUILD_MESSAGE],
    [CODEX_INTEGRAL_LAB_BUILD_REF, 'push', INTEGRAL_LAB_BUILD_MESSAGE],
    [INTEGRAL_LAB_BUILD_REF, 'push', CODEX_INTEGRAL_LAB_BUILD_MESSAGE]]) {
    assert.equal(accepts(ref, event, message, target), false);
  }
});

test('ordinary LAB checkpoint pushes cannot cancel or replace a running or pending admitted APK', () => {
  for (const [ref, message] of Object.entries(LAB_BUILD_MILESTONES)) {
    const admitted = { ref, sha: '1'.repeat(40), event_name: 'push', event: { head_commit: { message } } };
    const ordinary = { ...admitted, sha: '2'.repeat(40), event: { head_commit: { message: 'Save development checkpoint' } } };
    const manual = { ...admitted, event_name: 'workflow_dispatch', event: {} };
    const group = github => interpolated(workflow.concurrency.group, github, { target: 'lab-phone-preview' });
    assert.equal(group(admitted), group(manual), 'explicit LAB builds keep one serial build group');
    assert.notEqual(group(admitted), group(ordinary), 'a skipped push must never replace the admitted pending run');
    assert.notEqual(group(ordinary), group({ ...ordinary, sha: '3'.repeat(40) }));
    for (const github of [admitted, ordinary, manual]) {
      assert.equal(expressionValue(workflow.concurrency['cancel-in-progress'], github), false);
    }
  }
});

test('actual workflow receipt reports the selected LAB backend/runtime and never asserts device acceptance', () => {
  const blocks = [...workflowText.matchAll(/          node - <<'NODE'\n([\s\S]*?)          NODE/g)];
  const code = blocks.at(-1)[1].replace(/^          /gm, '');
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'uskoci-lab-receipt-'));
  try {
    fs.mkdirSync(path.join(temporary, 'scripts'));
    fs.mkdirSync(path.join(temporary, 'artifacts/qa-apk'), { recursive: true });
    for (const file of ['scripts/android-test-candidate.cjs', 'scripts/build-contract.cjs', 'eas.json']) {
      fs.copyFileSync(path.join(root, file), path.join(temporary, file));
    }
    const directory = path.join(temporary, 'artifacts/qa-apk');
    fs.writeFileSync(path.join(directory, 'synthetic.apk'), 'receipt unit fixture, not an APK');
    fs.writeFileSync(path.join(directory, 'native-receipt.json'), JSON.stringify({ abis: ['arm64-v8a'],
      embeddedBundle: true, otaEnabled: false, firebaseConfigured: true, certificateSha256: DEBUG_CERTIFICATE_SHA256 }));
    const result = spawnSync(process.execPath, ['-e', code], { cwd: temporary, encoding: 'utf8', env: { ...process.env,
      GITHUB_SHA: '1'.repeat(40), GITHUB_REF: CODEX_INTEGRAL_LAB_BUILD_REF, GITHUB_EVENT_NAME: 'push',
      USKOCI_HEAD_COMMIT_MESSAGE: CODEX_INTEGRAL_LAB_BUILD_MESSAGE, USKOCI_ANDROID_TEST_TARGET: 'lab-phone-preview' } });
    assert.equal(result.status, 0, result.stderr);
    const receipt = JSON.parse(fs.readFileSync(path.join(directory, 'build-receipt.json'), 'utf8'));
    assert.equal(receipt.backend, 'LAB'); assert.equal(receipt.backendProjectRef, 'fvyqqudqvizjrxaflhex');
    assert.equal(receipt.runtimeVersion, LAB_RUNTIME); assert.equal(receipt.package, 'rs.uskoci.preview');
    assert.equal(receipt.backendRelease, null);
    assert.equal(receipt.groupMedia, true);
    assert.equal(receipt.replacesExistingPreview, true); assert.equal(receipt.sourceCommit, '1'.repeat(40));
    assert.equal(receipt.status, 'BUILD_OUTPUT_NOT_NATIVE_E2E');
    assert.equal(receipt.push, 'NOT_PROVEN'); assert.equal(receipt.deviceInstall, 'NOT_PERFORMED');
    assert.equal(receipt.certificateSha256, DEBUG_CERTIFICATE_SHA256);
    assert.match(fs.readFileSync(path.join(directory, 'README.txt'), 'utf8'), /^LAB phone preview/);
  } finally { fs.rmSync(temporary, { recursive: true, force: true }); }
});
