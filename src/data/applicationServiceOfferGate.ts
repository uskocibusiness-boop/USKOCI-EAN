/**
 * The signed direct profile offer remains limited to the qualified LAB build.
 * Mixed application scope is part of the active DEV and LAB server contract.
 */
export function applicationServiceOfferV2Built(flag: unknown = process.env.EXPO_PUBLIC_APPLICATION_SERVICE_OFFER_V2): boolean {
  return flag === '1';
}
