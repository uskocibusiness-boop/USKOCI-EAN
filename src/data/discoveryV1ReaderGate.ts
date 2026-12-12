/** The only build-flag value that compiles the P6 server reader into a build. Anything else keeps the legacy readers. */
export const P6_DISCOVERY_READER_BUILT = '1';

export type DiscoveryReader = 'P6' | 'LEGACY';

/** The build profile selects the reader against a backend carrying P6. A route parameter cannot change it. */
export function discoveryV1ProductionReaderBuilt(buildFlag: unknown = process.env.EXPO_PUBLIC_P6_DISCOVERY_READER): boolean {
  return buildFlag === P6_DISCOVERY_READER_BUILT;
}

export function selectDiscoveryReader(buildFlag: unknown = process.env.EXPO_PUBLIC_P6_DISCOVERY_READER): DiscoveryReader {
  return discoveryV1ProductionReaderBuilt(buildFlag) ? 'P6' : 'LEGACY';
}
