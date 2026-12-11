import type { ConfirmedLocationPoint, LocationSlot, NeedTaskGeography, NeedTaskGeographyPoint } from '../../contracts/needFactsV2';

/**
 * WI-16 (FA-072). The public place of a task is text (naselje/mesto) without coordinates, so the app cannot prove that
 * a moved pin is still inside it, and it never guesses a place from a reverse-geocoder string. When a saved point is
 * first selected or moved, the person confirms that the public place still holds before the point is saved; otherwise the place is
 * corrected in the conversation (a new signed review). The private street and number never enter this text.
 */
export function publicPlaceText(geography: NeedTaskGeography | null | undefined, slot: LocationSlot): string | null {
  if (!geography || geography.mode === 'REMOTE') return null;
  const place = slot.startsWith('waypoints/') ? geography.waypoints?.[Number(slot.slice('waypoints/'.length))]
    : geography[slot as 'start' | 'end' | 'serviceArea'];
  if (!place) return null;
  const parts = [place.area, place.city].map(value => value?.trim()).filter((value): value is string => !!value);
  const text = parts.length ? [...new Set(parts)].join(', ') : place.label?.trim() || null;
  return text || null;
}

const fold = (value: string | undefined) => (value ?? '').trim().toLocaleLowerCase('sr-Latn-RS');

/**
 * WI-16/FA-072 (owner, 09.12.2026): a moved pin with a reliable provider locality (structured city/neighbourhood, never
 * parsed from the address) replaces the public place of THAT slot only; other slots of a route stay. Without a reliable
 * neighbourhood the old one is dropped, never kept beside a pin that is elsewhere. Returns null when nothing changes.
 */
export function geographyWithPinPlace(geography: NeedTaskGeography, slot: LocationSlot,
  place: Readonly<{ city: string; area?: string }>): NeedTaskGeography | null {
  if (geography.mode === 'REMOTE') return null;
  const next: NeedTaskGeographyPoint = place.area ? { city: place.city, area: place.area } : { city: place.city };
  const waypoint = slot.startsWith('waypoints/') ? Number(slot.slice('waypoints/'.length)) : null;
  const current = waypoint !== null ? geography.waypoints?.[waypoint] : geography[slot as 'start' | 'end' | 'serviceArea'];
  if (!current) return null;
  // A moved pin may stay in the same locality while its old free-text landmark is no longer true.
  // The reverse result certifies only city/area, so the label cannot follow the new point.
  if (fold(current.city) === fold(next.city) && fold(current.area) === fold(next.area) && !current.label) return null;
  if (waypoint !== null) {
    const waypoints = [...(geography.waypoints ?? [])];
    waypoints[waypoint] = next;
    return { ...geography, waypoints };
  }
  return { ...geography, [slot]: next };
}

const sameSpot = (a: ConfirmedLocationPoint, b: ConfirmedLocationPoint) => a.latitudeE6 === b.latitudeE6 && a.longitudeE6 === b.longitudeE6;
/** A confirmed worksite's private address follows its point, even when only the address text was corrected. */
export function confirmedAddressChanged(before: ConfirmedLocationPoint | undefined, after: ConfirmedLocationPoint | undefined): boolean {
  return !!after && (!before || !sameSpot(before, after) || (before.address?.trim() || null) !== (after.address?.trim() || null));
}

/** A first or moved point with a public place needs explicit confirmation; an unchanged saved coordinate does not. */
export function movedPointNeedsPlaceCheck(geography: NeedTaskGeography | null | undefined, saved: readonly ConfirmedLocationPoint[],
  point: ConfirmedLocationPoint): string | null {
  const before = saved.find(prior => prior.slot === point.slot);
  if (before && sameSpot(before, point)) return null;
  return publicPlaceText(geography, point.slot);
}

/**
 * "Ne, ispravite mesto" used to throw the marked pin away, so after the person corrected the public place in the
 * conversation they had to find the same spot again. The pin is kept here, in memory only (never storage: WI-15), for
 * this account, conversation and slot. It is not a saved or confirmed point: the reopened map shows it unconfirmed and
 * the person confirms it again against the corrected public place. Nothing is inferred from it.
 */
const heldPoints = new Map<string, ConfirmedLocationPoint>();
const heldKey = (scope: string, slot: LocationSlot) => `${scope}\u0000${slot}`;
export function holdDeclinedPoint(scope: string, point: ConfirmedLocationPoint): void {
  if (!scope) return;
  heldPoints.set(heldKey(scope, point.slot), point);
}
export function heldDeclinedPoint(scope: string, slot: LocationSlot): ConfirmedLocationPoint | undefined {
  return scope ? heldPoints.get(heldKey(scope, slot)) : undefined;
}
/** A save (or a different account/conversation) ends the hold; held pins of other scopes are untouched. */
export function releaseDeclinedPoints(scope: string): void {
  for (const key of [...heldPoints.keys()]) if (key.startsWith(`${scope}\u0000`)) heldPoints.delete(key);
}

type LocationShape = Readonly<{ taskCountryCode: string | null; geography: NeedTaskGeography; exactAddress: string | null;
  accessNotes: string | null; resolvedLocation?: Readonly<{ points: readonly ConfirmedLocationPoint[] }> | null }>;
const slotPlace = (geography: NeedTaskGeography, slot: LocationSlot) => slot.startsWith('waypoints/')
  ? geography.waypoints?.[Number(slot.slice('waypoints/'.length))] : geography[slot as 'start' | 'end' | 'serviceArea'];
/**
 * WI-16/FA-072 at the final review: the map may change only what a moved pin changes — the public place of a slot whose
 * point moved (to the provider's {city, area}) and, for one worksite, its private address. Mode, route shape, country and
 * access notes stay the conversation's. Anything else is not a pin change and is refused.
 */
export function pinOnlyLocationChange(base: LocationShape, next: LocationShape): boolean {
  const a = base.geography, b = next.geography;
  if (base.taskCountryCode !== next.taskCountryCode || base.accessNotes !== next.accessNotes || a.mode !== b.mode
    || a.mode === 'REMOTE' || a.acceptsRemote !== b.acceptsRemote || !!a.start !== !!b.start || !!a.end !== !!b.end
    || !!a.serviceArea !== !!b.serviceArea || (a.waypoints?.length ?? 0) !== (b.waypoints?.length ?? 0)) return false;
  const moved = (slot: LocationSlot) => {
    const before = base.resolvedLocation?.points.find(point => point.slot === slot);
    const after = next.resolvedLocation?.points.find(point => point.slot === slot);
    return !!after && (!before || !sameSpot(before, after));
  };
  const slots: LocationSlot[] = [...(a.start ? ['start' as const] : []), ...(a.end ? ['end' as const] : []),
    ...(a.serviceArea ? ['serviceArea' as const] : []), ...(a.waypoints ?? []).map((_, i) => `waypoints/${i}` as LocationSlot)];
  for (const slot of slots) {
    const before = slotPlace(a, slot), after = slotPlace(b, slot);
    if (JSON.stringify(before) === JSON.stringify(after)) continue;
    if (!moved(slot) || !after || typeof after.city !== 'string' || !after.city.trim() || after.label !== undefined
      || Object.keys(after).some(key => key !== 'city' && key !== 'area')) return false;
  }
  if (base.exactAddress !== next.exactAddress) {
    const before = base.resolvedLocation?.points.find(point => point.slot === 'start');
    const after = next.resolvedLocation?.points.find(point => point.slot === 'start');
    if (a.mode !== 'STATIONARY' || !confirmedAddressChanged(before, after)
      || next.exactAddress !== (after?.address?.trim() || null)) return false;
  }
  return true;
}
