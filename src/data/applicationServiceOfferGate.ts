/**
 * Independent release gates for two different server contracts.
 * Both default OFF. The mixed application scope is enabled in DEV and LAB;
 * the signed profile offer is enabled only in the LAB phone-preview build
 * after its authenticated HTTP qualification. The normal JA MOGU path remains.
 */
export function applicationServiceOfferV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2): boolean {
  return flag === '1';
}
export function applicationScopeV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SCOPE_V2): boolean {
  return flag === '1';
}
export const APPLICATION_SCOPE_V2_UNAVAILABLE = 'APPLICATION_EXECUTION_SCOPE_UNAVAILABLE';
export const APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE = 'Izbor načina izvršenja još nije dostupan. Osvežite zadatak.';
