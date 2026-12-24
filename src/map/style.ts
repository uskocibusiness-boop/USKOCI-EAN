import type {
  FilterSpecification, LayerSpecification, LineLayerSpecification, StyleSpecification, SymbolLayerSpecification,
} from '@maplibre/maplibre-react-native'
import type { Language } from '../region/index.ts'

const source = 'openmaptiles'
const labels = {
  'sr-Latn': ['name:sr-Latn', 'name:latin', 'name'],
  'sr-Cyrl': ['name:sr', 'name', 'name:nonlatin'],
  bs: ['name:bs', 'name:latin', 'name'],
  hr: ['name:hr', 'name:latin', 'name'],
  sl: ['name:sl', 'name:latin', 'name'],
  mk: ['name:mk', 'name', 'name:nonlatin'],
  sq: ['name:sq', 'name:latin', 'name'],
  en: ['name:en', 'name:latin', 'name'],
} satisfies Record<Language, string[]>

type LineWidth = NonNullable<LineLayerSpecification['paint']>['line-width']
type LabelLayout = NonNullable<SymbolLayerSpecification['layout']>
type TextField = NonNullable<LabelLayout['text-field']>

type ClassFilter = ['in', ['get', 'class'], ['literal', string[]]]
const classes = (...names: string[]): ClassFilter => ['in', ['get', 'class'], ['literal', names]]
// OpenMapTiles groups pedestrian streets and narrower footways under path.
const pedestrian = ['all', classes('path'), ['==', ['get', 'subclass'], 'pedestrian']] satisfies FilterSpecification
const paths = ['all', classes('path', 'track'), ['!=', ['get', 'subclass'], 'pedestrian']] satisfies FilterSpecification
const transport = classes('railway', 'rail', 'station', 'bus', 'bus_station', 'subway', 'ferry_terminal')
const stops = ['any', classes('bus_stop', 'tram_stop'),
  ['in', ['get', 'subclass'], ['literal', ['bus_stop', 'tram_stop']]]] satisfies FilterSpecification
const landmark = classes(
  'hospital', 'college', 'university', 'school', 'town_hall', 'townhall', 'library', 'courthouse', 'museum',
  'theatre', 'stadium', 'sports_centre', 'police', 'fire_station', 'post', 'park', 'monument', 'attraction',
  'cemetery', 'marketplace', 'mall', 'place_of_worship', 'embassy', 'convention_centre', 'zoo', 'castle', 'art_gallery',
)

function area(id: string, layer: string, fill: string, filter?: FilterSpecification): LayerSpecification {
  return {
    id, type: 'fill', source, 'source-layer': layer, ...(filter && { filter }),
    paint: { 'fill-color': fill },
  }
}

function line(id: string, layer: string, color: string, minzoom: number, width: NonNullable<LineWidth>,
  filter?: FilterSpecification, dash?: number[]): LayerSpecification {
  return {
    id, type: 'line', source, 'source-layer': layer, minzoom, ...(filter && { filter }),
    layout: { 'line-join': 'round', 'line-cap': 'round' },
    paint: { 'line-color': color, 'line-width': width, ...(dash && { 'line-dasharray': dash }) },
  }
}

function road(id: string, filter: ClassFilter | typeof pedestrian, minzoom: number, stroke: string, fill: string,
  widths: [number, number, number, number]): LayerSpecification[] {
  const [far, middle, near, close] = widths
  const width = (border: number): NonNullable<LineWidth> => [
    'interpolate', ['exponential', 1.35], ['zoom'],
    6, far + border * .60, 11, middle + border * .72, 15, near + border, 19, close + border * 1.5,
  ]
  const surface: FilterSpecification = ['all', filter, ['==', ['geometry-type'], 'LineString'], ['!=', ['get', 'brunnel'], 'tunnel']]
  return [
    line(id + '-edge', 'transportation', stroke, minzoom, width(1.5), surface),
    line(id, 'transportation', fill, minzoom, width(0), surface),
  ]
}

function namedLayers(language: Language): LayerSpecification[] {
  const [preferred, second, fallback] = labels[language]
  const name: TextField = [
    'coalesce', ['get', preferred], ['get', second], ['get', fallback],
  ]
  function label(id: string, layer: string, minzoom: number, size: NonNullable<LabelLayout['text-size']>, color: string,
    filter?: FilterSpecification, options: LabelLayout = {}, maxzoom = 24): SymbolLayerSpecification {
    return {
      id, type: 'symbol', source, 'source-layer': layer, minzoom, maxzoom, ...(filter && { filter }),
      layout: {
        'text-field': name, 'text-font': ['Noto Sans Regular'], 'text-size': size, 'text-padding': 3,
        'text-max-width': 10, 'text-line-height': 1.2, ...options,
      },
      paint: { 'text-color': color, 'text-halo-color': 'rgba(255,255,255,0.96)', 'text-halo-width': 1.6 },
    }
  }
  const bold: LabelLayout = { 'text-font': ['Noto Sans Bold'] }
  const town: LabelLayout = { 'text-anchor': 'bottom', 'text-offset': [0, -.20], 'text-padding': 2 }
  const city: FilterSpecification = ['==', ['get', 'class'], 'city']
  const along: LabelLayout = { 'symbol-placement': 'line', 'symbol-spacing': 250, 'text-max-angle': 32, 'text-padding': 2 }
  const poi: LabelLayout = {
    'text-variable-anchor': ['top', 'bottom', 'left', 'right'], 'text-radial-offset': .38,
    'text-max-width': 9, 'text-padding': 4,
    'symbol-sort-key': ['coalesce', ['get', 'rank'], 99],
  }
  // Later symbol layers win collisions. Keep house numbers at their actual
  // anchors, above shops and stops but below street names and the app's pins.
  return [
    label('small-shops', 'poi', 17.5, 11.5, '#53645D',
      classes('grocery', 'shop', 'pharmacy', 'bakery', 'cafe', 'restaurant', 'bank', 'hotel', 'lodging', 'fuel'), poi),
    label('stream-names', 'waterway', 13, 11, '#356F88', undefined, along),
    label('river-names', 'water_name', 6, 13, '#356F88', ['==', ['geometry-type'], 'LineString'], along),
    label('lake-names', 'water_name', 6, 13, '#356F88', ['==', ['geometry-type'], 'Point']),
    label('park-names', 'park', 11.6, 12.5, '#29694D'),
    label('bus-stops', 'poi', 15, 11.5, '#315D7D', stops, poi),
    label('civic-places', 'poi', 14, 12.5, '#17654E', landmark, poi),
    label('train-stations', 'poi', 11.8, 12.5, '#315D7D', ['all', transport, ['!', stops]], poi),
    label('path-names', 'transportation_name', 15.5, 11.5, '#3A6451', paths, along),
    label('addresses', 'housenumber', 16,
      ['interpolate', ['linear'], ['zoom'], 16, 11, 17, 12, 19, 14], '#334942', ['has', 'housenumber'],
      { 'text-field': ['to-string', ['get', 'housenumber']], 'text-padding': 1 }),
    label('street-names', 'transportation_name', 13,
      ['interpolate', ['linear'], ['zoom'], 13, 11.5, 15, 12.5, 18, 14.5], '#334840',
      ['any', classes('minor', 'service', 'residential', 'unclassified', 'living_street', 'pedestrian'), pedestrian],
      { ...along, 'symbol-spacing': 210 }),
    label('artery-names', 'transportation_name', 11,
      ['interpolate', ['linear'], ['zoom'], 11, 12, 15, 13.5, 18, 15], '#273D37',
      classes('motorway', 'trunk', 'primary', 'secondary', 'tertiary'),
      { ...along, 'text-field': ['coalesce', name, ['get', 'ref'], ''] }),
    label('route-numbers', 'transportation_name', 7, 11.5, '#785016',
      ['all', classes('motorway', 'trunk', 'primary'), ['has', 'ref']],
      { ...along, ...bold, 'text-field': ['to-string', ['get', 'ref']], 'symbol-spacing': 360,
        'text-rotation-alignment': 'viewport' }, 11),
    label('airport-names', 'aerodrome_label', 10, 12, '#4F6574'),
    label('district-names', 'place', 10.5, 13.5, '#486559',
      classes('neighbourhood', 'suburb', 'quarter', 'borough'), { ...bold, 'text-letter-spacing': .035 }, 15.5),
    label('village-names', 'place', 8.5, 12, '#425850', classes('village', 'hamlet'), {}, 15.7),
    label('country-names', 'place', 3, 13, '#5A6C62', ['==', ['get', 'class'], 'country'], bold, 6.8),
    label('town-names', 'place', 6, 13, '#354A43', ['==', ['get', 'class'], 'town'], town, 14.8),
    label('city-names', 'place', 3, 16, '#273D37', city, {
      ...town, ...bold, 'text-size': ['interpolate', ['linear'], ['zoom'], 4, 12, 7, 15, 11, 18],
    }, 13.5),
  ]
}

/** Local style, independent of every user's points. All public base resources use OpenFreeMap. */
export function mapStyle(language: Language): StyleSpecification {
  return {
    version: 8,
    name: 'USKOČI',
    glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
    sources: { [source]: { type: 'vector', url: 'https://tiles.openfreemap.org/planet' } },
    layers: [
      { id: 'ground', type: 'background', paint: { 'background-color': '#F4F6F1' } },
      area('residential', 'landuse', '#E9EEEB', classes('residential')),
      area('industrial', 'landuse', '#E3E8EA', classes('industrial', 'railway', 'commercial', 'retail')),
      area('public-grounds', 'landuse', '#F7EFDE', classes('school', 'hospital', 'university', 'college', 'kindergarten', 'library')),
      area('meadow', 'landcover', '#DDEDD8', classes('grass', 'farmland')),
      area('wood', 'landcover', '#B7DBBE', classes('wood')),
      area('recreation', 'landuse', '#C4E5CA', classes('park', 'recreation_ground', 'stadium', 'cemetery', 'pitch', 'playground')),
      area('parks', 'park', '#C9E9D1'),
      area('water', 'water', '#A4DDF1'),
      line('rivers', 'waterway', '#78BDD5', 5, ['interpolate', ['linear'], ['zoom'], 5, 1, 14, 2.5, 19, 5]),
      line('borders', 'boundary', '#A9B8AF', 3, 1.3, ['==', ['to-string', ['get', 'admin_level']], '2'], [5, 4]),
      line('tunnels', 'transportation', '#B9C4C3', 12, 2, ['==', ['get', 'brunnel'], 'tunnel'], [3, 3]),
      // Squares have polygon geometry. Do not trace the perimeter as a road.
      { ...area('squares', 'transportation', '#FFFDF6', ['all', pedestrian, ['==', ['geometry-type'], 'Polygon']]), minzoom: 13 },
      {
        id: 'buildings', type: 'fill', source, 'source-layer': 'building', minzoom: 13.5,
        paint: {
          'fill-color': '#D0D9D5', 'fill-outline-color': '#A3B3AC',
          'fill-opacity': ['interpolate', ['linear'], ['zoom'], 13.5, .16, 15, .83, 16, 1],
        },
      },
      line('tracks', 'transportation', '#88AA98', 14,
        ['interpolate', ['linear'], ['zoom'], 14, .8, 16, 1.3, 19, 2.1],
        ['all', paths, ['==', ['geometry-type'], 'LineString'], ['!=', ['get', 'brunnel'], 'tunnel']], [2, 2]),
      line('rail', 'transportation', '#A6B5BA', 11.5, 1.5,
        ['all', classes('rail', 'transit'), ['!=', ['get', 'brunnel'], 'tunnel']], [4, 2]),
      ...road('access-roads', classes('service', 'living_street'), 13.4, '#CBD5CF', '#FFFFFF', [0, .3, 2.4, 11]),
      ...road('promenades', pedestrian, 13, '#B6D2C2', '#FFFDF6', [0, .5, 3.5, 15]),
      ...road('streets', classes('minor', 'residential', 'unclassified'), 11.6, '#BDCBC4', '#FFFFFF', [0, .75, 4.8, 21]),
      ...road('secondary', classes('secondary', 'tertiary'), 8, '#ADBBB5', '#FFFFFF', [.5, 1.8, 6.3, 26]),
      ...road('main', classes('primary', 'motorway', 'trunk'), 4.6, '#D0AE6C', '#FFE6A8', [.95, 2.65, 8.4, 31]),
      line('bridges', 'transportation', '#FFFDF5', 12.2, ['interpolate', ['linear'], ['zoom'], 12, 1, 17, 3.5],
        ['all', ['==', ['get', 'brunnel'], 'bridge'], classes('path')]),
      {
        id: 'city-centres', type: 'circle', source, 'source-layer': 'place', minzoom: 4, maxzoom: 9.6,
        filter: ['==', ['get', 'class'], 'city'],
        paint: { 'circle-color': '#5B6D64', 'circle-radius': 2.1, 'circle-stroke-color': '#FFFFFF', 'circle-stroke-width': 1.2 },
      },
      ...namedLayers(language),
    ],
  }
}

const styles = new Map<Language, string>()

export function styleJson(language: Language): string {
  let cached = styles.get(language)
  if (!cached) {
    cached = JSON.stringify(mapStyle(language))
    styles.set(language, cached)
  }
  return cached
}
