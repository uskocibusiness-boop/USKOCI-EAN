'use strict';

// Public build requirements only. This does not attest a live backend release.
const DEV_URL = 'https://leqcwgzvjsxugfgzdmth.supabase.co';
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

// These independent application contracts are SOURCE candidates until their own
// hosted signature/readback and end-to-end qualification. A remote EAS env or
// OTA override cannot stand in for that evidence.
function assertCandidateContractsDisabled(environment) {
  for (const key of ['EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2']) {
    if (environment[key] === '1') throw new Error(`USKOCI_APPLICATION_CONTRACT_NOT_QUALIFIED:${key}`);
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

module.exports = { DEV_URL, PAGED_READ_ENV, REQUIRED_BUILD_ENV, assertProductionTarget, assertCandidateContractsDisabled, assertDevBuildContract };
if (require.main === module) {
  try {
    assertDevBuildContract(process.env);
    console.log('DEV build contract PASS: canonical target, signed AI review and bounded reader flags.');
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
