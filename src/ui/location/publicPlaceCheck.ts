import type { ConfirmedLocationPoint, LocationSlot, NeedTaskGeography } from '../../contracts/needFactsV2';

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

const sameSpot = (a: ConfirmedLocationPoint, b: ConfirmedLocationPoint) => a.latitudeE6 === b.latitudeE6 && a.longitudeE6 === b.longitudeE6;

/** A first or moved point with a public place needs explicit confirmation; an unchanged saved coordinate does not. */
export function movedPointNeedsPlaceCheck(geography: NeedTaskGeography | null | undefined, saved: readonly ConfirmedLocationPoint[],
  point: ConfirmedLocationPoint): string | null {
  const before = saved.find(prior => prior.slot === point.slot);
  if (before && sameSpot(before, point)) return null;
  return publicPlaceText(geography, point.slot);
}
