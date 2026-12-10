import type { DiscoveryV1MapMarker } from './discoveryV1MarketplaceAdapter';
import { pointKey, publicPoint, type MarketplaceItem } from './marketplaceView';
import { novac } from '../lib/novac';
import { zadataka } from '../ui/system/plural';

/** The selected card is a separate, successful EXACT_PUBLIC read, never a MAP bucket fact. */
export type DiscoveryV1ExactSelectedTask = { key: string; item: MarketplaceItem };

export function discoveryV1SelectedTaskPrice(marker: DiscoveryV1MapMarker, selectedKey: string | null,
  selectedTask: DiscoveryV1ExactSelectedTask | null | undefined): string | null {
  if (marker.kind !== 'TASK' || marker.key !== selectedKey || marker.key !== `task:${marker.taskId}`
    || selectedTask?.key !== marker.key || selectedTask.item.id !== marker.taskId) return null;
  const item = selectedTask.item, point = publicPoint(item);
  if (!point || pointKey(point) !== pointKey(marker.point) || item.rezimCene !== 'MY_PRICE') return null;
  const price = item.ponudjenaCena, amount = price?.iznos;
  if (!price || price.valuta !== 'RSD' || typeof amount !== 'number' || !Number.isSafeInteger(amount) || amount < 1 || amount > 2_147_483_647
    || price.prikaz !== novac(amount)) return null;
  const basis = item.osnovaCene === 'HOURLY' ? '/sat po osobi' : item.osnovaCene === 'TOTAL' ? 'ukupno' : item.osnovaCene === 'PER_PERSON' ? 'po osobi' : null;
  return basis ? `${price.prikaz} ${basis}` : null;
}

/**
 * The short price beside an unchosen task pin (owner, 25.11.2026: „Dozvoli cenu na pinu“). The MAP bucket carries no price, so it comes from
 * the list item with the same task ID, and only when that item's public point is the pin's point. A price the person set says its amount
 * („3.000 RSD“ for the whole job, „800 RSD/sat“, „1.500 RSD/os.“ per person, FA-056); a task that waits for offers says „Ponude“. Anything else stays the plain mark.
 */
export function discoveryV1PinPrice(marker: DiscoveryV1MapMarker, item: MarketplaceItem | undefined): string | null {
  if (marker.kind !== 'TASK' || !item || item.id !== marker.taskId) return null;
  const point = publicPoint(item);
  if (!point || pointKey(point) !== pointKey(marker.point)) return null;
  if (item.rezimCene === 'OFFERS') return 'Ponude';
  if (item.rezimCene !== 'MY_PRICE') return null;
  const price = item.ponudjenaCena, amount = price?.iznos;
  if (!price || price.valuta !== 'RSD' || typeof amount !== 'number' || !Number.isSafeInteger(amount) || amount < 1 || amount > 2_147_483_647) return null;
  // FA-056 (owner, 05.12.2026): a price per person says so, or „5.000 RSD“ would read as the whole job.
  return item.osnovaCene === 'HOURLY' ? `${novac(amount)}/sat` : item.osnovaCene === 'PER_PERSON' ? `${novac(amount)}/os.` : novac(amount);
}

/** The sprite of a capsule: the mark alone for one task, the mark and room for 1 to 4 characters of count for several. */
export type DiscoveryV1PinImage = 'p6-pin-task' | 'p6-pin-count-1' | 'p6-pin-count-2' | 'p6-pin-count-3' | 'p6-pin-count-4';

export type DiscoveryV1ServerMarkerSpec = {
  id: string;
  marker: DiscoveryV1MapMarker;
  point: DiscoveryV1MapMarker['point'];
  label: string;
  content: { text: string; tone: 'count'; spoken: string };
  selected: boolean;
  /** What the capsule shows: its sprite and the count drawn on it ('' for one task, whose capsule is its mark). */
  pin: { image: DiscoveryV1PinImage; chosenImage: `${DiscoveryV1PinImage}-chosen`; count: string };
  /**
   * Draw order (MapLibre `symbol-sort-key`, higher drawn over lower): areas under places under single tasks, and within each kind the
   * northern capsule under the southern one, as a map stacks things that overlap. Unique per bucket, so one capsule's count is never drawn
   * over another capsule. The chosen bucket is drawn on its own layer above all of them.
   */
  order: number;
};

const labelFor = (marker: DiscoveryV1MapMarker) => marker.kind === 'TASK'
  ? 'Jedan zadatak na mapi'
  : marker.kind === 'PLACE' ? zadataka(marker.taskCount) + ' na ovom mestu'
    : zadataka(marker.taskCount) + ' u ovoj oblasti';

/** The count a capsule says: exact up to 999, then "999+" (more than 999, never an invented number). */
export const discoveryV1PinCount = (marker: DiscoveryV1MapMarker) =>
  marker.kind === 'TASK' ? '' : marker.taskCount > 999 ? '999+' : String(marker.taskCount);
const imageFor = (count: string): DiscoveryV1PinImage => count === '' ? 'p6-pin-task'
  : `p6-pin-count-${Math.min(4, Math.max(1, count.length)) as 1 | 2 | 3 | 4}`;
const KIND_ORDER = { CLUSTER: 0, PLACE: 1, TASK: 2 } as const;

export function discoveryV1ServerMarkerSpecs(markers: readonly DiscoveryV1MapMarker[], selectedKey: string | null)
  : DiscoveryV1ServerMarkerSpec[] {
  if (markers.length > 256) throw new Error('DISCOVERY_V1_SERVER_MARKER_BOUND');
  const keys = new Set<string>();
  for (const marker of markers) {
    if (keys.has(marker.key)) throw new Error('DISCOVERY_V1_SERVER_MARKER_DUPLICATE');
    keys.add(marker.key);
  }
  const ranked = [...markers].sort((a, b) => KIND_ORDER[a.kind] - KIND_ORDER[b.kind] || b.point.lat - a.point.lat
    || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0));
  const order = new Map(ranked.map((marker, index) => [marker.key, index] as const));
  return markers.map(marker => {
    const label = labelFor(marker), count = discoveryV1PinCount(marker), image = imageFor(count);
    return { id: 'p6:' + marker.key, marker, point: { ...marker.point }, label,
      content: { text: zadataka(marker.taskCount), tone: 'count', spoken: label }, selected: selectedKey === marker.key,
      pin: { image, chosenImage: `${image}-chosen`, count }, order: order.get(marker.key)! };
  });
}

/**
 * Owner, 06.12.2026: several tasks on one public point must each be reachable on the map. From this zoom on, a PLACE whose tasks the list
 * already holds is drawn as their own task pins, set side by side around the point; farther out it stays one capsule with its count, and a
 * tap on it still opens the list of that place. A place with more tasks than fit, or whose tasks the list does not hold, stays the capsule.
 */
export const DISCOVERY_V1_SPREAD_ZOOM = 15;
export const DISCOVERY_V1_SPREAD_MAX = 6;
/** Distance of each pin from the shared point, in dp: a pin is about 28 dp wide, so neighbours do not cover each other. */
export const DISCOVERY_V1_SPREAD_RADIUS = 24;

export type DiscoveryV1SpreadPin = {
  placeKey: string;
  marker: Extract<DiscoveryV1MapMarker, { kind: 'TASK' }>;
  /** Screen offset from the public point in dp, [right, down]. Presentation only: the point, the data and the selection stay the task's. */
  offset: [number, number];
};

/**
 * The pins of the places that can be spread. Stable by construction: the same tasks give the same positions on every refresh (ordered by task
 * ID), nothing is random, and nothing comes from a private location: the offsets are screen distances around the rounded public point.
 */
export function discoveryV1PlaceSpread(markers: readonly DiscoveryV1MapMarker[], items: readonly MarketplaceItem[]): DiscoveryV1SpreadPin[] {
  const taskMarkers = new Set(markers.filter(marker => marker.kind === 'TASK').map(marker => marker.key));
  const byPoint = new Map<string, Set<string>>();
  for (const item of items) {
    const point = publicPoint(item);
    if (!point) continue;
    const key = pointKey(point);
    byPoint.set(key, (byPoint.get(key) ?? new Set()).add(item.id));
  }
  const pins: DiscoveryV1SpreadPin[] = [];
  for (const marker of markers) {
    if (marker.kind !== 'PLACE' || marker.taskCount < 2 || marker.taskCount > DISCOVERY_V1_SPREAD_MAX) continue;
    const ids = [...(byPoint.get(pointKey(marker.point)) ?? [])].sort();
    // Only a place whose every task is known is spread; a partial set would hide the rest behind invented completeness.
    if (ids.length !== marker.taskCount || ids.some(id => taskMarkers.has(`task:${id}`))) continue;
    // Two side by side; three or more on a circle starting at the top, clockwise.
    ids.forEach((taskId, index) => {
      const angle = ids.length === 2 ? (index === 0 ? Math.PI : 0) : -Math.PI / 2 + index * 2 * Math.PI / ids.length;
      const round = (value: number) => Math.round(value * 10) / 10 || 0;
      pins.push({ placeKey: marker.key, marker: { kind: 'TASK', key: `task:${taskId}`, point: { ...marker.point }, taskId, taskCount: 1 },
        offset: [round(DISCOVERY_V1_SPREAD_RADIUS * Math.cos(angle)), round(DISCOVERY_V1_SPREAD_RADIUS * Math.sin(angle))] });
    });
  }
  return pins;
}
