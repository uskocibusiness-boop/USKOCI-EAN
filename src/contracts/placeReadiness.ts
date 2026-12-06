import type { LocationSlot, NeedTaskGeography, NeedTaskGeographyPoint } from './needFactsV2.ts';

/**
 * ONE definition of how far a task's place is known, read by the app (the map in the conversation) and by the NEED Edge function
 * (what the AI is told about the place). Owner, 06.12.2026: the two had their own copies, the server took a city as enough for a route
 * while the app waited for a closer place, and the conversation ("Niš → Novi Sad") stood still with no map and no review.
 *
 * The stages are kept apart on purpose and none of them is a confirmation:
 *  - a slot is CITY ONLY when nothing closer than its city is known (a street, a part of the city, an object, a landmark, a village);
 *  - the map CAN OPEN once a closer place is known (see `mapCanOpen`), or, when everything else about the task is known, already with
 *    the city alone, centred on it as a camera hint; the city is never proposed or saved as the point;
 *  - a point is CONFIRMED only by the person on the map (`need.resolved_location`, manual only), never here and never by the AI;
 *  - the review is prepared by the app once the facts are complete and every point is confirmed (`taskReadyToPrepare`).
 *
 * Pure and import-free at run time (types only), so Deno and the app load the same file.
 */

const CYRILLIC: Record<string, string> = {
  а: 'a', б: 'b', в: 'v', г: 'g', д: 'd', ђ: 'đ', е: 'e', ж: 'ž', з: 'z', и: 'i', ј: 'j', к: 'k', л: 'l', љ: 'lj', м: 'm',
  н: 'n', њ: 'nj', о: 'o', п: 'p', р: 'r', с: 's', т: 't', ћ: 'ć', у: 'u', ф: 'f', х: 'h', ц: 'c', ч: 'č', џ: 'dž', ш: 'š',
};
/** Serbian Cyrillic to Latin. OSM / LocationIQ labels for Serbia are often Cyrillic while people type or speak Latin. */
export const toSerbianLatin = (value: string): string => value.replace(/[Ѐ-ӿ]/g, letter => {
  const lower = letter.toLowerCase(), latin = CYRILLIC[lower];
  if (latin === undefined) return letter;
  return letter === lower ? latin : latin.charAt(0).toUpperCase() + latin.slice(1);
});

export const normalizedPlaceText = (value: string): string => toSerbianLatin(value).normalize('NFKD').replace(/[̀-ͯ]/g, '')
  .toLocaleLowerCase('sr-Latn-RS').replace(/đ/g, 'd').replace(/[^a-z0-9]+/g, ' ').trim();

export type PlaceValue = Readonly<{ geography: NeedTaskGeography | null; exactAddress: string | null }>;

/** The points a geography asks for, in route order. REMOTE has none. */
export function placeSlots(geography: NeedTaskGeography): LocationSlot[] {
  if (geography.mode === 'REMOTE') return [];
  return [
    ...(geography.start ? ['start' as const] : []),
    ...(geography.waypoints ?? []).map((_, index) => `waypoints/${index}` as LocationSlot),
    ...(geography.end ? ['end' as const] : []),
    ...(geography.serviceArea ? ['serviceArea' as const] : []),
  ];
}

export const slotPlace = (slot: LocationSlot, geography: NeedTaskGeography | null): NeedTaskGeographyPoint | undefined =>
  slot === 'start' ? geography?.start
    : slot === 'end' ? geography?.end
      : slot === 'serviceArea' ? geography?.serviceArea
        : geography?.waypoints?.[Number(slot.slice('waypoints/'.length))];

export const exactAddressForSlot = (slot: LocationSlot, value: PlaceValue): string | null => {
  const geography = value.geography, exact = value.exactAddress?.trim();
  if (!geography || !exact) return null;
  if (geography.mode === 'STATIONARY' && slot === 'start') return exact;
  const place = slotPlace(slot, geography);
  if (!place) return null;
  // A route has one legacy private exact-address fact, so bind it only when the street/POI
  // text itself matches this slot. City is deliberately excluded: both ends often share it.
  const exactNormalized = normalizedPlaceText(exact);
  const identities = [place.label, place.area].filter((part): part is string => typeof part === 'string')
    .map(part => normalizedPlaceText(part)).filter(part => part.length >= 4);
  return identities.some(identity => exactNormalized.includes(identity)) ? exact : null;
};

const uniqueSeedParts = (parts: readonly (string | null | undefined)[]): string[] => {
  const result: string[] = [];
  for (const raw of parts) {
    if (typeof raw !== 'string') continue;
    for (const piece of raw.split(',').map(part => part.trim()).filter(Boolean)) {
      const normalized = normalizedPlaceText(piece);
      if (!normalized || result.some(existing => {
        const existingTokens = new Set(normalizedPlaceText(existing).split(' ').filter(Boolean));
        const candidateTokens = normalized.split(' ').filter(Boolean);
        return candidateTokens.length > 0 && candidateTokens.every(token => existingTokens.has(token));
      })) continue;
      result.push(piece);
    }
  }
  return result;
};

/** The most precise thing already known for this slot, used only as a search seed. */
export const slotSeed = (slot: LocationSlot, value: PlaceValue): string => {
  const place = slotPlace(slot, value.geography);
  // Use the private house/street string only when it can be bound to this slot by the slot's
  // own street/POI identity. That gives the geocoder the exact spoken address without ever
  // copying one endpoint's private address onto another endpoint.
  return uniqueSeedParts([exactAddressForSlot(slot, value), place?.label, place?.area, place?.city]).join(', ');
};

/** A known city may frame the map, but is not a street address or an automatic pin. */
export const slotIsCityOnly = (slot: LocationSlot, value: PlaceValue): boolean => {
  if (value.geography?.mode === 'AREA_BASED') return false;
  const city = normalizedPlaceText(slotPlace(slot, value.geography)?.city ?? '');
  return !!city && normalizedPlaceText(slotSeed(slot, value)) === city;
};

const HERE = ['ovde', 'moja lokacija', 'trenutna lokacija', 'ovde gde sam', 'gde se nalazim'];

/** A city is context, not an address; "ovde" is not a place either. Area-wide work intentionally needs an area rather than a street. */
export const slotNeedsCloserPlace = (slot: LocationSlot, value: PlaceValue): boolean => {
  if (value.geography?.mode === 'AREA_BASED') return false;
  const label = normalizedPlaceText(slotPlace(slot, value.geography)?.label ?? '');
  if (slotIsCityOnly(slot, value)) return true;
  return !exactAddressForSlot(slot, value) && HERE.includes(label);
};

/**
 * Whether the map in the conversation may be offered now. A closer place opens it as soon as it is said (R45b WI-14/16): a named place,
 * one closer end of a route, or a stationary place closer than its city; several stops and an area open it with what is known. When
 * everything else about the task is known (`restComplete`), the city alone opens it too, as a camera hint, so a person who only knows the
 * city is never stuck in the conversation (owner, 06.12.2026): they choose the point on the map themselves.
 */
export function mapCanOpen(value: PlaceValue, restComplete: boolean): boolean {
  const geography = value.geography;
  if (!geography || geography.mode === 'REMOTE' || !placeSlots(geography).length) return false;
  if (restComplete) return true;
  const named = typeof value.exactAddress === 'string' && !!value.exactAddress.trim();
  return named || geography.mode === 'POINT_TO_POINT'
    ? !slotNeedsCloserPlace('start', value) || !slotNeedsCloserPlace('end', value)
    : geography.mode !== 'STATIONARY' || !slotNeedsCloserPlace('start', value);
}

/** The slots the person has confirmed on the map, read from `need.resolved_location` without its coordinates. */
export function confirmedSlots(geography: NeedTaskGeography | null, resolved: unknown): LocationSlot[] {
  const slots = geography ? placeSlots(geography) : [];
  const record = resolved && typeof resolved === 'object' ? resolved as { points?: unknown } : null;
  const points = Array.isArray(record?.points) ? record.points : [];
  const confirmed = new Set(points.map(point => point && typeof point === 'object' ? (point as { slot?: unknown }).slot : null));
  return slots.filter(slot => confirmed.has(slot));
}

const SLOT_WORD = (slot: LocationSlot, geography: NeedTaskGeography): string =>
  slot === 'start' ? (geography.mode === 'STATIONARY' ? 'mesto zadatka' : 'polazište')
    : slot === 'end' ? 'odredište' : slot === 'serviceArea' ? 'područje rada' : `stanica ${Number(slot.slice('waypoints/'.length)) + 1}`;

/**
 * The place as the AI is told it: what each point is known as (its words, never coordinates), whether only the city is known, whether
 * the map can be offered, and the rule that only the person confirms a point. The AI phrases any question itself.
 */
export function placeStateForAi(value: PlaceValue, restComplete: boolean): string {
  const geography = value.geography;
  if (!geography) return 'Mesto: još nije poznato gde se zadatak obavlja (ili da je na daljinu).';
  if (geography.mode === 'REMOTE') return 'Mesto: zadatak je na daljinu; fizička lokacija nije potrebna.';
  const parts = placeSlots(geography).map(slot => {
    const seed = slotSeed(slot, { ...value, exactAddress: null }) || 'nepoznato';
    return `${SLOT_WORD(slot, geography)}: ${seed}${slotNeedsCloserPlace(slot, value) ? ' (poznat samo grad)' : ''}`;
  });
  const map = mapCanOpen(value, restComplete)
    ? 'mapa se može ponuditi; tačke na njoj označava i potvrđuje korisnik'
    : 'mapa se nudi kada bar jedno mesto bude bliže od grada (ulica, deo grada, objekat, orijentir, selo) ili kada svi ostali podaci budu poznati';
  return `Mesto: ${parts.join('; ')}. Stanje mape: ${map}.`;
}
