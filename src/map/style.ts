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
const transport = classes('railway', 'rail', 'station', 'bus_station', 'bus_stop', 'tram_stop', 'subway', 'ferry_terminal')
const landmark = classes(
  'hospital', 'college', 'university', 'school', 'town_hall', 'townhall', 'library', 'courthouse', 'museum',
  'theatre', 'stadium', 'sports_centre', 'police', 'fire_station', 'post', 'park', 'monument', 'attraction',
  'cemetery', 'marketplace', 'mall', 'place_of_worship', 'embassy', 'convention_centre', 'zoo',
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

function road(id: string, filter: ClassFilter, minzoom: number, stroke: string, fill: string,
  widths: [number, number, number, number]): LayerSpecification[] {
  const [far, middle, near, close] = widths
  const width = (border: number): NonNullable<LineWidth> => [
    'interpolate', ['exponential', 1.35], ['zoom'],
    6, far + border * .60, 11, middle + border * .72, 15, near + border, 19, close + border * 1.5,
  ]
  const surface: FilterSpecification = ['all', filter, ['!=', ['get', 'brunnel'], 'tunnel']]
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
  function label(id: string, layer: string, minzoom: number, size: number, color: string,
    filter?: FilterSpecification, options: LabelLayout = {}, maxzoom = 24): SymbolLayerSpecification {
    return {
      id, type: 'symbol', source, 'source-layer': layer, minzoom, maxzoom, ...(filter && { filter }),
      layout: {
        'text-field': name, 'text-font': ['Noto Sans Regular'], 'text-size': size, 'text-padding': 3,
        'text-max-width': 10, 'text-line-height': 1.13, ...options,
      },
      paint: { 'text-color': color, 'text-halo-color': 'rgba(255,255,255,0.96)', 'text-halo-width': 1.6 },
    }
  }
  const bold: LabelLayout = { 'text-font': ['Noto Sans Bold'] }
  const town: LabelLayout = { 'text-anchor': 'bottom', 'text-offset': [0, -.20], 'text-padding': 2 }
  const city: FilterSpecification = ['==', ['get', 'class'], 'city']
  const along: LabelLayout = { 'symbol-placement': 'line', 'symbol-spacing': 245, 'text-max-angle': 35 }
  const poi: LabelLayout = {
    'text-variable-anchor': ['top', 'bottom', 'left', 'right'], 'text-radial-offset': .38,
    'text-max-width': 9, 'text-padding': 5,
    'symbol-sort-key': ['coalesce', ['get', 'rank'], 99],
  }
  // Later symbol layers have priority during collision placement. Task pins are added above all of them.
  return [
    label('small-shops', 'poi', 17.6, 11, '#5B6762', classes('grocery', 'shop', 'pharmacy', 'bakery', 'cafe', 'restaurant', 'bank', 'hotel'), poi),
    label('addresses', 'housenumber', 16.75, 11, '#465550', undefined,
      { 'text-field': ['to-string', ['get', 'housenumber']], 'text-padding': 1.5 }),
    label('stream-names', 'waterway', 13, 11, '#356F88', undefined, along),
    label('river-names', 'water_name', 6, 13, '#356F88', ['==', ['geometry-type'], 'LineString'], along),
    label('lake-names', 'water_name', 6, 13, '#356F88', ['==', ['geometry-type'], 'Point']),
    label('park-names', 'park', 11.6, 12, '#387258'),
    label('street-names', 'transportation_name', 13.5, 12, '#45544F',
      classes('minor', 'service', 'residential', 'unclassified', 'living_street', 'pedestrian'), along),
    label('civic-places', 'poi', 14.4, 12, '#426A5F', landmark, poi),
    label('train-stations', 'poi', 11.8, 12, '#365F84', ['all', transport,
      ['!=', ['get', 'class'], 'bus_stop'], ['!=', ['get', 'subclass'], 'bus_stop']], poi),
    label('bus-stops', 'poi', 15.1, 11.5, '#365F84',
      ['any', classes('bus_stop'), ['==', ['get', 'subclass'], 'bus_stop']], poi),
    label('artery-names', 'transportation_name', 10.9, 13, '#3F4F4D',
      classes('motorway', 'trunk', 'primary', 'secondary', 'tertiary'), along),
    label('airport-names', 'aerodrome_label', 10, 12, '#4F6574'),
    label('district-names', 'place', 10.5, 13, '#556761',
      classes('neighbourhood', 'suburb', 'quarter', 'borough'), { 'text-letter-spacing': .04 }, 16.3),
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
      { id: 'ground', type: 'background', paint: { 'background-color': '#F3F3EB' } },
      area('residential', 'landuse', '#ECEDE9', classes('residential')),
      area('industrial', 'landuse', '#E6E9E8', classes('industrial', 'railway', 'commercial')),
      area('public-grounds', 'landuse', '#F4EFE2', classes('school', 'hospital', 'university')),
      area('meadow', 'landcover', '#DBEBD1', classes('grass', 'farmland')),
      area('wood', 'landcover', '#C3DFBE', classes('wood')),
      area('recreation', 'landuse', '#CEE6C9', classes('park', 'recreation_ground', 'stadium', 'cemetery', 'grass')),
      area('parks', 'park', '#CDE7C9'),
      area('water', 'water', '#9ED9ED'),
      line('rivers', 'waterway', '#78BDD5', 5, ['interpolate', ['linear'], ['zoom'], 5, 1, 14, 2.5, 19, 5]),
      line('borders', 'boundary', '#A9B8AF', 3, 1.3, ['==', ['to-string', ['get', 'admin_level']], '2'], [5, 4]),
      line('tunnels', 'transportation', '#D5DAD8', 12, 2, ['==', ['get', 'brunnel'], 'tunnel'], [3, 3]),
      line('tracks', 'transportation', '#BFCFC0', 14, ['interpolate', ['linear'], ['zoom'], 14, .55, 19, 1.8],
        classes('path', 'track', 'cycleway', 'footway'), [3, 1.5]),
      line('rail', 'transportation', '#B6C0C1', 11.5, 1.5, classes('rail', 'transit'), [4, 2]),
      ...road('access-roads', classes('service', 'pedestrian', 'living_street'), 13.4, '#E2E4DE', '#FCFCFA', [0, .3, 1.8, 9]),
      ...road('streets', classes('minor', 'residential', 'unclassified'), 11.6, '#D6DCD8', '#FFFFFF', [0, .6, 4, 19]),
      ...road('secondary', classes('secondary', 'tertiary'), 8, '#BFCBC4', '#FFFFFF', [.5, 1.55, 5.4, 23]),
      ...road('main', classes('primary', 'motorway', 'trunk'), 4.6, '#D0B981', '#FFEDBD', [.92, 2.3, 7.2, 28]),
      line('bridges', 'transportation', '#FFFDF5', 12.2, ['interpolate', ['linear'], ['zoom'], 12, 1, 17, 3.5],
        ['all', ['==', ['get', 'brunnel'], 'bridge'], classes('path', 'footway', 'pedestrian')]),
      {
        id: 'buildings', type: 'fill', source, 'source-layer': 'building', minzoom: 13.5,
        paint: {
          'fill-color': '#D5D9D5', 'fill-outline-color': '#AEB9B4',
          'fill-opacity': ['interpolate', ['linear'], ['zoom'], 13.5, .12, 15, .76, 17, 1],
        },
      },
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
