'use strict';

// Public build requirements only. This does not attest a live backend release.
const DEV_URL = 'https://leqcwgzvjsxugfgzdmth.supabase.co';
const LAB_URL = 'https://fvyqqudqvizjrxaflhex.supabase.co';
const LAB_PUBLIC_KEY = 'sb_publishable_Uy4WcXRTWYy9xzoqRrMgYQ_jtaMii-a';
const LAB_PROFILE = 'lab-preview';
const LAB_RUNTIME = 'uskoci-v2-lab-r1';
// EAS, CI and OTA must select the same bounded own-task/application/candidate readers.
const PAGED_READ_ENV = Object.freeze({
  EXPO_PUBLIC_EX04_OWN_TASKS_PAGED: '1',
  EXPO_PUBLIC_EX04_OWN_APPLICATIONS_PAGED: '1',
  EXPO_PUBLIC_EX04_CANDIDATES_PAGED: '1',
});
// Dopuna 10 t.28: the mixed (on site OR remote) application contract is qualified for DEV: the DEV signatures of
// rpc_submit_response_with_scope_v2 / rpc_get_application_provider_capacity_v1 / rpc_resolve_stale_response_with_scope_v2 were read
// back and the whole server flow passed in the lab (scripts/lab/scenarios/mixed_application.sql). A DEV build therefore carries it.
const REQUIRED_BUILD_ENV = Object.freeze({ ...PAGED_READ_ENV });
// DEV only until PROD carries the same functions (the production profile follows PROD; see Dopuna 10 t.45).
const DEV_REQUIRED_BUILD_ENV = Object.freeze({ ...REQUIRED_BUILD_ENV, EXPO_PUBLIC_APPLICATION_SCOPE_V2: '1' });

function assertProductionTarget(environment) {
  if (environment.EAS_BUILD_PROFILE === 'production' || environment.USKOCI_OTA_TARGET === 'production') {
    // A separate production project/client/readiness receipt has not been configured.
    // An environment override is not evidence that DEV is safe for a store app.
    throw new Error('USKOCI_PRODUCTION_NOT_CONFIGURED: configure and verify the separate production backend and release contract before a store build or production OTA.');
  }
}

// The signed direct offer has passed LAB HTTP Prepare/Save/readback and is
// available only in the explicitly targeted LAB phone preview. DEV and the
// unconfigured store profile must not inherit that qualification.
function assertCandidateContractsDisabled(environment) {
  if (environment.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2 === '1') {
    const labPhone = environment.EAS_BUILD_PROFILE === LAB_PROFILE
      && environment.USKOCI_OTA_TARGET === LAB_PROFILE
      && environment.USKOCI_LAB_PHONE_PREVIEW_BUILD === '1'
      && environment.EXPO_PUBLIC_SUPABASE_URL === LAB_URL;
    if (!labPhone) throw new Error('USKOCI_APPLICATION_CONTRACT_NOT_QUALIFIED:EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2');
  }
  // Source and hosted media contracts are insufficient without the matching
  // Edge/Storage privacy and R10 proof. A remote build variable cannot admit it.
  if (environment.EXPO_PUBLIC_GROUP_MEDIA === '1') {
    throw new Error('USKOCI_GROUP_MEDIA_NOT_QUALIFIED:EXPO_PUBLIC_GROUP_MEDIA');
  }
}

function assertDevBuildContract(environment) {
  assertProductionTarget(environment);
  assertCandidateContractsDisabled(environment);
  if (environment.EXPO_PUBLIC_SUPABASE_URL !== DEV_URL) {
    throw new Error('EXPO_PUBLIC_SUPABASE_URL must identify the confirmed canonical DEV project.');
  }
  for (const [key, value] of Object.entries(DEV_REQUIRED_BUILD_ENV)) {
    if (environment[key] !== value) throw new Error(`USKOCI_BUILD_CONTRACT_MISMATCH:${key}`);
  }
}

function assertLabBuildContract(environment) {
  assertProductionTarget(environment);
  assertCandidateContractsDisabled(environment);
  if (environment.EXPO_PUBLIC_SUPABASE_URL !== LAB_URL || environment.EXPO_PUBLIC_SUPABASE_ANON_KEY !== LAB_PUBLIC_KEY) {
    throw new Error('USKOCI_LAB_PUBLIC_TARGET_MISMATCH');
  }
  for (const [key, value] of Object.entries({ ...DEV_REQUIRED_BUILD_ENV,
    EAS_BUILD_PROFILE: LAB_PROFILE, USKOCI_OTA_TARGET: LAB_PROFILE,
    USKOCI_LAB_PHONE_PREVIEW_BUILD: '1', USKOCI_PHONE_PREVIEW_BUILD: '1', USKOCI_PUSH_PROOF_BUILD: '1',
    EXPO_PUBLIC_USE_FAKE_SOURCE: '0', EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2: '1',
  })) {
    if (environment[key] !== value) throw new Error(`USKOCI_LAB_BUILD_CONTRACT_MISMATCH:${key}`);
  }
}

function assertTestBuildContract(environment) {
  // A lab marker, profile or URL must never silently fall back to DEV admission.
  if (environment.EAS_BUILD_PROFILE === LAB_PROFILE || environment.USKOCI_OTA_TARGET === LAB_PROFILE
    || environment.USKOCI_LAB_PHONE_PREVIEW_BUILD === '1' || environment.EXPO_PUBLIC_SUPABASE_URL === LAB_URL) {
    assertLabBuildContract(environment);
  } else assertDevBuildContract(environment);
}

module.exports = { DEV_URL, LAB_URL, LAB_PUBLIC_KEY, LAB_PROFILE, LAB_RUNTIME, PAGED_READ_ENV, REQUIRED_BUILD_ENV,
  assertProductionTarget, assertCandidateContractsDisabled, assertDevBuildContract, assertLabBuildContract, assertTestBuildContract };
if (require.main === module) {
  try {
    assertTestBuildContract(process.env);
    console.log(`${process.env.EXPO_PUBLIC_SUPABASE_URL === LAB_URL ? 'LAB' : 'DEV'} build contract PASS: reviewed public target and required reader flags.`);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
