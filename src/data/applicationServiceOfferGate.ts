/**
 * Independent release gates for two different server contracts.
 * Both default OFF until their own DEV signatures and end-to-end behavior
 * are qualified. Enabling mixed application scope must not also enable the
 * older optional signed profile offer. The normal JA MOGU suggestion remains.
 */
export function applicationServiceOfferV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2): boolean {
  return flag === '1';
}
export function applicationScopeV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SCOPE_V2): boolean {
  return flag === '1';
}
export const APPLICATION_SCOPE_V2_UNAVAILABLE = 'APPLICATION_EXECUTION_SCOPE_UNAVAILABLE';
export const APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE = 'Izbor načina izvršenja još nije dostupan. Osvežite zadatak.';
