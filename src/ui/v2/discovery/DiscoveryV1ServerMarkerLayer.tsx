import { memo, useEffect, useMemo, type ComponentProps } from 'react';
import { GeoJSONSource, Layer } from '@maplibre/maplibre-react-native';
import type { DiscoveryV1MapMarker } from '../../../data/discoveryV1MarketplaceAdapter';
import type { MarketplaceItem } from '../../../data/marketplaceView';
import { DISCOVERY_V1_SPREAD_ZOOM, discoveryV1PinPrice, discoveryV1PlaceSpread, discoveryV1SelectedTaskPrice, discoveryV1ServerMarkerSpecs,
  type DiscoveryV1ExactSelectedTask } from '../../../data/discoveryV1ServerMarkerPresentation';
import { traceDiscoveryV1 } from '../../../data/discoveryV1Trace';
import { sys } from '../../system/tokens';

export type DiscoveryV1ServerMarkerLayerProps = {
  markers: readonly DiscoveryV1MapMarker[];
  selectedKey: string | null;
  /** The public selected bucket retained by the session when the refreshed MAP has moved past it. */
  selectedMarker?: DiscoveryV1MapMarker | null;
  selectedTask?: DiscoveryV1ExactSelectedTask | null;
  /** The tasks the list already holds; a task pin shows its price from here. */
  items?: readonly MarketplaceItem[];
  onSelect: (marker: DiscoveryV1MapMarker) => void;
};

type LayerProps = ComponentProps<typeof Layer>;

export const SERVER_MARKER_SOURCE_ID = 'p6-buckets';
export const SERVER_PRICE_SOURCE_ID = 'p6-prices';
export const SERVER_SELECTED_SOURCE_ID = 'p6-selected';
const EMPTY_SELECTED_SOURCE = '{"type":"FeatureCollection","features":[]}';

/** Original owner V17 artwork. Task sprites and the cluster raster are 3 px per dp; provenance is beside the assets. */
export const DISCOVERY_V1_PIN_IMAGES = {
  'v17-task': require('../../../../assets/discovery/v17/task.png'),
  'v17-task-selected': require('../../../../assets/discovery/v17/task-selected.png'),
  'v17-cluster': require('../../../../assets/discovery/v17/cluster.png'),
  'v17-location': require('../../../../assets/discovery/v17/location.png'),
} as const;
/** 120 × 168 and 138 × 192 originals become 40 × 56 and 46 × 64 dp. Selection is already larger in the artwork. */
export const PIN_ICON_SIZE = 1 / 3;
/** Keep four-character 999+ counts legible inside the same cluster ring. */
const COUNT_SIZE: ['case', ['>=', ['length', ['get', string]], number], number, ['>=', ['length', ['get', string]], number], number, number]
  = ['case', ['>=', ['length', ['get', 'label']], 4], 13, ['>=', ['length', ['get', 'label']], 3], 15, 17];
/** A task's tip marks its public point; the cluster count sits in the center of its ring. */
const COUNT_OFFSET: [number, number] = [0, 0];
const ANCHOR: ['case', ['==', ['get', string], string], 'bottom', 'center'] = ['case', ['==', ['get', 'kind'], 'TASK'], 'bottom', 'center'];
// MLRNStyleValue reads a string-first array as an expression, also for text-font.
// The same-color halo gives the native regular font the visual weight of the V17 cluster count.

const PIN_LAYOUT = { 'symbol-sort-key': ['get', 'order'], 'icon-image': ['get', 'image'], 'icon-size': PIN_ICON_SIZE, 'icon-anchor': ANCHOR,
  'icon-offset': ['get', 'iconOffset'], 'icon-allow-overlap': true, 'icon-ignore-placement': false,
  'text-field': ['get', 'label'], 'text-font': ['literal', ['Noto Sans Regular']], 'text-size': COUNT_SIZE, 'text-offset': COUNT_OFFSET,
  'text-allow-overlap': true, 'text-ignore-placement': true } satisfies LayerProps['layout'];
const PIN_PAINT = { 'text-color': '#246FB4', 'text-halo-color': '#246FB4', 'text-halo-width': 0.4 } satisfies LayerProps['paint'];

/**
 * The server's MAP buckets as native map layers: one GeoJSON point per bucket, drawn on the GL surface. A bucket is at most 256 points, and a
 * view annotation (a bitmap of a React view) is the wrong tool for that many: it needs its child laid out inside an offscreen container and
 * snapshot again on every change, and on the emulator none was ever drawn. A layer has no such dependency, survives a style swap (the source
 * is added to the new style), and needs no accessibility node of its own: the list beside the map stays the readable path to every task.
 *
 * V17 changes the artwork, not the bounded public MAP contract. Tasks use the blue dimensional pin; places and areas use the count ring.
 * `order` stacks areas, places, then single tasks, north under south. Selection leaves the bulk layer for its existing single-feature layer;
 * the original larger orange-edged task image marks it without replacing the bulk source or changing its public location.
 * Only a selected TASK with an ID-matched EXACT_PUBLIC answer gains a separate price line below that capsule.
 */
export const DiscoveryV1ServerMarkerLayer = memo(function DiscoveryV1ServerMarkerLayer(props: DiscoveryV1ServerMarkerLayerProps) {
  // Validates the bound and the keys (a duplicate or an oversized set is refused, never truncated). Selection plays no part in the data.
  const specs = useMemo(() => discoveryV1ServerMarkerSpecs(props.markers, null), [props.markers]);
  // MAP may return the same buckets in a different row order. Keep native source bytes stable so a refresh does not
  // replace every pin when their geography and business data have not changed.
  const orderedSpecs = useMemo(() => [...specs].sort((a, b) => a.order - b.order), [specs]);
  // Owner, 06.12.2026: tasks that share one public point stand side by side once the map is close enough (see discoveryV1PlaceSpread).
  const spread = useMemo(() => discoveryV1PlaceSpread(props.markers, props.items ?? []).sort((a, b) =>
    a.marker.key < b.marker.key ? -1 : a.marker.key > b.marker.key ? 1 : 0), [props.markers, props.items]);
  const spreadPlaces = useMemo(() => new Set(spread.map(pin => pin.placeKey)), [spread]);
  const mapByKey = useMemo(() => new Map([...props.markers, ...spread.map(pin => pin.marker)].map(marker => [marker.key, marker] as const)),
    [props.markers, spread]);
  const byKey = useMemo(() => {
    // The chosen sprite follows the card's public point through a quiet MAP refresh,
    // while an ordinary MAP pin with the same key can still be touched at its newer point.
    if (!props.selectedMarker || props.selectedMarker.key !== props.selectedKey) return mapByKey;
    return new Map(mapByKey).set(props.selectedMarker.key, props.selectedMarker);
  }, [mapByKey, props.selectedKey, props.selectedMarker]);
  const chosen = props.selectedKey ?? '';
  const itemById = useMemo(() => new Map((props.items ?? []).map(item => [item.id, item] as const)), [props.items]);
  const selectedPrice = useMemo(() => {
    const marker = byKey.get(chosen);
    return marker ? discoveryV1SelectedTaskPrice(marker, props.selectedKey, props.selectedTask) : null;
  }, [byKey, chosen, props.selectedKey, props.selectedTask]);
  const data = useMemo(() => JSON.stringify({ type: 'FeatureCollection', features: [...orderedSpecs.map(spec => ({
    type: 'Feature', geometry: { type: 'Point', coordinates: [spec.point.lng, spec.point.lat] },
    properties: { key: spec.marker.key, kind: spec.marker.kind, count: spec.marker.taskCount, label: spec.pin.count,
      image: spec.pin.image, chosenImage: spec.pin.chosenImage, order: spec.order, iconOffset: [0, 0], textOffset: [0, 0.4],
      ...(spreadPlaces.has(spec.marker.key) ? { spreadPlace: true } : {}) },
  })), ...spread.map((pin, index) => ({
    // The shared public point itself; only the drawn icon moves. icon-offset is multiplied by icon-size, so dp are given in sprite pixels.
    type: 'Feature', geometry: { type: 'Point', coordinates: [pin.marker.point.lng, pin.marker.point.lat] },
    properties: { key: pin.marker.key, kind: 'TASK', count: 1, label: '', image: 'v17-task', chosenImage: 'v17-task-selected',
      order: orderedSpecs.length + index, spreadTask: true, iconOffset: [pin.offset[0] / PIN_ICON_SIZE, pin.offset[1] / PIN_ICON_SIZE],
      // The chosen task's price line follows its pin (text-offset is in ems of the 14 dp price text).
      textOffset: [Math.round(pin.offset[0] / 14 * 100) / 100, Math.round((pin.offset[1] / 14 + 0.4) * 100) / 100] },
  }))] }), [orderedSpecs, spread, spreadPlaces]);
  // PAGE price changes must not replace the native source containing every pin. Only this small text source changes;
  // its points and IDs are still the public MAP buckets and a press still selects that same bucket.
  const priceData = useMemo(() => JSON.stringify({ type: 'FeatureCollection', features: orderedSpecs.flatMap(spec => {
    if (spec.marker.kind !== 'TASK') return [];
    const price = discoveryV1PinPrice(spec.marker, itemById.get(spec.marker.taskId));
    return price ? [{ type: 'Feature', geometry: { type: 'Point', coordinates: [spec.point.lng, spec.point.lat] },
      properties: { key: spec.marker.key, price, order: spec.order } }] : [];
  }) }), [orderedSpecs, itemById]);
  // Selection uses one feature. Keep its native source and layers mounted when
  // the card closes: replacing the map style's layer graph on every pin tap
  // can briefly blank the pins and trigger an unrelated native settle. Only
  // this small source's data changes; the bulk geometry stays untouched.
  const selectedData = useMemo(() => {
    const marker = byKey.get(chosen);
    if (!marker) return EMPTY_SELECTED_SOURCE;
    const spec = specs.find(candidate => candidate.marker.key === chosen)
      ?? discoveryV1ServerMarkerSpecs([marker], null)[0];
    const pin = spread.find(candidate => candidate.marker.key === chosen);
    const iconOffset = pin ? [pin.offset[0] / PIN_ICON_SIZE, pin.offset[1] / PIN_ICON_SIZE] : [0, 0];
    const textOffset = pin ? [Math.round(pin.offset[0] / 14 * 100) / 100, Math.round((pin.offset[1] / 14 + 0.4) * 100) / 100] : [0, 0.4];
    return JSON.stringify({ type: 'Feature', geometry: { type: 'Point', coordinates: [marker.point.lng, marker.point.lat] },
      properties: { kind: marker.kind, chosenImage: spec?.pin.chosenImage ?? 'v17-task-selected', label: spec?.pin.count ?? '',
        iconOffset, ...(selectedPrice ? { selectedPrice, textOffset } : {}) } });
  }, [byKey, chosen, selectedPrice, specs, spread]);
  const pressBucket: ComponentProps<typeof GeoJSONSource>['onPress'] = event => {
    event.stopPropagation();
    const key = event.nativeEvent?.features?.[0]?.properties?.key;
    const marker = typeof key === 'string' ? mapByKey.get(key) : undefined;
    if (marker) props.onSelect(marker);
  };
  // DEV package only: how many buckets are on the native map.
  useEffect(() => { traceDiscoveryV1('markers', `${Math.min(specs.length, 9999)}/1`); }, [specs.length]);
  return <>
  <GeoJSONSource id={SERVER_PRICE_SOURCE_ID} data={priceData} hitbox={{ top: 24, right: 24, bottom: 24, left: 24 }} onPress={pressBucket}>
    <Layer id="p6-pin-price" type="symbol" filter={['!=', ['get', 'key'], chosen]}
      layout={{ 'symbol-sort-key': ['get', 'order'], 'text-field': ['get', 'price'], 'text-font': ['literal', ['Noto Sans Regular']], 'text-size': 13,
        'text-anchor': 'top', 'text-offset': [0, 0.6], 'text-max-width': 12, 'text-optional': true }}
      paint={{ 'text-color': sys.color.ink, 'text-halo-color': sys.color.surface, 'text-halo-width': 2 }} />
  </GeoJSONSource>
  <GeoJSONSource id={SERVER_MARKER_SOURCE_ID} data={data} hitbox={{ top: 24, right: 24, bottom: 24, left: 24 }} onPress={pressBucket}>
    <Layer id="p6-pins" type="symbol" filter={['all', ['!=', ['get', 'key'], chosen], ['!', ['has', 'spreadPlace']], ['!', ['has', 'spreadTask']]]}
      layout={PIN_LAYOUT} paint={PIN_PAINT} />
    {/* A place whose tasks can stand apart: its capsule farther out, its own task pins from DISCOVERY_V1_SPREAD_ZOOM on. */}
    <Layer id="p6-place-far" type="symbol" maxzoom={DISCOVERY_V1_SPREAD_ZOOM} filter={['all', ['!=', ['get', 'key'], chosen], ['has', 'spreadPlace']]}
      layout={PIN_LAYOUT} paint={PIN_PAINT} />
    <Layer id="p6-place-spread" type="symbol" minzoom={DISCOVERY_V1_SPREAD_ZOOM} filter={['all', ['!=', ['get', 'key'], chosen], ['has', 'spreadTask']]}
      layout={PIN_LAYOUT} paint={PIN_PAINT} />
  </GeoJSONSource>
  <GeoJSONSource id={SERVER_SELECTED_SOURCE_ID} data={selectedData}
    onPress={event => { event.stopPropagation(); const marker = byKey.get(chosen); if (marker) props.onSelect(marker); }}>
    <Layer id="p6-chosen" type="symbol"
      layout={{ 'icon-image': ['get', 'chosenImage'], 'icon-size': PIN_ICON_SIZE, 'icon-anchor': ANCHOR, 'icon-offset': ['get', 'iconOffset'],
        'icon-allow-overlap': true, 'icon-ignore-placement': true,
        'text-field': ['get', 'label'], 'text-font': ['literal', ['Noto Sans Regular']], 'text-size': COUNT_SIZE, 'text-offset': COUNT_OFFSET,
        'text-allow-overlap': true, 'text-ignore-placement': true }}
      paint={PIN_PAINT} />
    <Layer id="p6-selected-price" type="symbol" filter={['has', 'selectedPrice']}
      layout={{ 'text-field': ['get', 'selectedPrice'], 'text-font': ['literal', ['Noto Sans Regular']], 'text-size': 14,
        'text-anchor': 'top', 'text-offset': ['get', 'textOffset'], 'text-max-width': 18, 'text-justify': 'center',
        'text-allow-overlap': true, 'text-ignore-placement': true }}
      paint={{ 'text-color': sys.color.orangeInk, 'text-halo-color': sys.color.surface, 'text-halo-width': 2.5 }} />
  </GeoJSONSource>
  </>;
});
