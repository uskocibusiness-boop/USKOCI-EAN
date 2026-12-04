/**
 * WI-23 phase A. The 10-argument `rpc_worker_service_from_application` and the three `*_with_scope_v2` application
 * functions exist only in source candidates: the DEV SELECT of 04.12.2026 shows the 5-argument service function and
 * none of the scope_v2 functions. Until a server migration is approved, applied and verified, a build keeps this flag
 * off (the default) and the client never calls those signatures; it says so before any network call.
 */
export function applicationServiceOfferV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2): boolean {
  return flag === '1';
}
export const APPLICATION_SCOPE_V2_UNAVAILABLE = 'APPLICATION_EXECUTION_SCOPE_UNAVAILABLE';
export const APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE = 'Izbor načina izvršenja još nije dostupan. Osvežite zadatak.';
