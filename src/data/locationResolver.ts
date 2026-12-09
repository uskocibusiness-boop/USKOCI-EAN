import type { CoarsePosition } from '../contracts/location';
import type { NeedTaskGeographyPoint } from '../contracts/needFactsV2';

type PublicQuery = Readonly<{ city: string; area?: string }>;
export type LocationSuggestion = Readonly<{ publicPlace: NeedTaskGeographyPoint; approximatePosition: CoarsePosition | null }>;
/** A deployment supplies an approved provider. There is deliberately no default provider or GPS dependency. */
export interface LocationResolverPort {
  search(query: PublicQuery, signal: AbortSignal): Promise<unknown>;
}
export type LocationResolution =
  | Readonly<{ status: 'PROPOSALS'; suggestions: readonly LocationSuggestion[]; requiresConfirmation: true }>
  | Readonly<{ status: 'PROVIDER_ACTIVATION_BLOCKED' | 'INVALID_QUERY' | 'UNAVAILABLE' | 'CANCELLED' }>;
