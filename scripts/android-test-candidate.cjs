'use strict';
const { LAB_PROFILE, LAB_RUNTIME, assertLabBuildContract } = require('./build-contract.cjs');

// The phone target exists only to update an installed template-debug
// preview without losing its data. It is never EAS or Play signing.
const DEBUG_CERTIFICATE_SHA256 = 'fac61745dc0903786fb9ede62a962b399f7348f0bb6f899b8332667591033b9c';
const LAB_BUILD_REF = 'refs/heads/work/lab-runtime-apk-20261211';
const LAB_BUILD_MESSAGE = 'Build reviewed LAB phone-preview 20261211';
const INTEGRAL_LAB_BUILD_REF = 'refs/heads/work/lab-integral-resume-20261211';
const INTEGRAL_LAB_BUILD_MESSAGE = 'Build reviewed integral LAB phone-preview 20261211';
const CODEX_INTEGRAL_LAB_BUILD_REF = 'refs/heads/work/codex-integral-resume-20261212';
const CODEX_INTEGRAL_LAB_BUILD_MESSAGE = 'Build reviewed Codex integral LAB phone-preview 20261212';
const LAB_BUILD_MILESTONES = Object.freeze({
  [LAB_BUILD_REF]: LAB_BUILD_MESSAGE,
  [INTEGRAL_LAB_BUILD_REF]: INTEGRAL_LAB_BUILD_MESSAGE,
  [CODEX_INTEGRAL_LAB_BUILD_REF]: CODEX_INTEGRAL_LAB_BUILD_MESSAGE,
});

function selectTestCandidate({ target = 'isolated-qa', eventName, gitRef, commitMessage, previewEnvironment, labEnvironment }) {
  if (!['isolated-qa', 'phone-preview', 'emulator-qa', 'lab-phone-preview'].includes(target)) throw new Error('UNKNOWN_ANDROID_TEST_TARGET');
  const lab = target === 'lab-phone-preview';
  const phone = target === 'phone-preview' || lab;
  const approvedIntegrationPush = eventName === 'push' && gitRef === 'refs/heads/work/uskoci-integration-20261129';
  const reviewedLabRef = Object.prototype.hasOwnProperty.call(LAB_BUILD_MILESTONES, gitRef);
  const approvedLabPush = eventName === 'push' && reviewedLabRef && commitMessage === LAB_BUILD_MILESTONES[gitRef];
  if (lab && (!reviewedLabRef || (eventName !== 'workflow_dispatch' && !approvedLabPush))) {
    throw new Error('LAB_PHONE_PREVIEW_REQUIRES_REVIEWED_REF_AND_EXPLICIT_DISPATCH_OR_MILESTONE');
  }
  if (phone && !lab && eventName !== 'workflow_dispatch' && !approvedIntegrationPush) throw new Error('PHONE_PREVIEW_REQUIRES_EXPLICIT_MANUAL_DISPATCH_OR_APPROVED_INTEGRATION_PUSH');
  // The same isolated QA app for the x86_64 emulator on the owner's computer (24.11.2026): x86_64 only, so it stays
  // within the APK size budget; manual dispatch only.
  const emulator = target === 'emulator-qa';
  if (emulator && eventName !== 'workflow_dispatch') throw new Error('EMULATOR_QA_REQUIRES_EXPLICIT_MANUAL_DISPATCH');
  const profile = lab ? LAB_PROFILE : 'preview';
  const environment = { ...(lab ? labEnvironment : previewEnvironment),
    EAS_BUILD_PROFILE: profile, USKOCI_OTA_TARGET: profile, USKOCI_PUSH_PROOF_BUILD: phone ? '1' : '0',
    EXPO_PUBLIC_USKOCI_DEV_AUTO_PUSH_ENROLL: phone ? '1' : '0', USKOCI_PHONE_PREVIEW_BUILD: phone ? '1' : '0',
    USKOCI_LAB_PHONE_PREVIEW_BUILD: lab ? '1' : '0' };
  if (lab) assertLabBuildContract(environment);
  return {
    target,
    package: phone ? 'rs.uskoci.preview' : 'rs.uskoci.preview.qa',
    name: lab ? 'USKOČI • LAB' : phone ? 'USKOČI' : 'USKOČI • QA',
    filenamePrefix: lab ? 'USKOCI-LAB-PHONE-PREVIEW' : phone ? 'USKOCI-PHONE-PREVIEW' : emulator ? 'USKOCI-EMULATOR-QA' : 'USKOCI-QA',
    profile,
    backend: lab ? 'LAB' : 'DEV',
    backendTarget: lab ? 'lab' : 'canonical',
    runtimeVersion: lab ? LAB_RUNTIME : 'uskoci-v2-preview-r1',
    firebaseConfigured: phone,
    updatesEnabled: false,
    expectedCertificateSha256: DEBUG_CERTIFICATE_SHA256,
    environment,
  };
}

module.exports = { selectTestCandidate, DEBUG_CERTIFICATE_SHA256, LAB_BUILD_REF, LAB_BUILD_MESSAGE,
  INTEGRAL_LAB_BUILD_REF, INTEGRAL_LAB_BUILD_MESSAGE, CODEX_INTEGRAL_LAB_BUILD_REF,
  CODEX_INTEGRAL_LAB_BUILD_MESSAGE, LAB_BUILD_MILESTONES };
