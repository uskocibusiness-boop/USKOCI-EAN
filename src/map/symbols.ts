import type { SymbolLayerSpecification } from '@maplibre/maplibre-react-native'

export const markerSource = 'uskoci-markers'
export const locationSource = 'uskoci-me'
export const pinScale = 33 / 120
export const selectedScale = 40 / 138
// Dimensions in dp. The 180 × 162 group pin ends exactly at the public point.
export const clusterPin = { halfWidth: 30, height: 54, headY: 34, labelX: 10.5, radius: 19 } as const

// Numeric pairs are precomputed per feature. Both layers still refer to the
// original public point. The engine scales icon offsets by icon-size and
// label offsets by text-size in em.
export function pinOffsets(layout: { x: number; y: number; label?: { dx?: number } }, selected: boolean) {
  const scale = selected ? selectedScale : pinScale
  const size = selected ? 14 : 12.5
  const captionX = layout.x + (layout.label?.dx ?? 0)
  return {
    pinOffset: [layout.x / scale, layout.y / scale],
    ...(layout.label ? { priceOffset: [captionX / size, layout.y / size + (selected ? .4 : .35)] } : {}),
  }
}

type SymbolLayout = NonNullable<SymbolLayerSpecification['layout']>

function offset(field: 'pinOffset' | 'priceOffset', y = 0): NonNullable<SymbolLayout['icon-offset']> {
  return ['case', ['has', field], ['array', 'number', 2, ['get', field]], ['literal', [0, y]]]
}


const regular = ['literal', ['Noto Sans Regular']] as ['literal', string[]]
const bold = ['literal', ['Noto Sans Bold']] as ['literal', string[]]

/** Shipped artwork is 120 × 168, 138 × 192, 180 × 162 and 96 × 96 respectively at 3 px per dp. */
export const personalLayer: SymbolLayerSpecification = {
  id: 'uskoci-location', source: locationSource, type: 'symbol',
  layout: {
    'icon-image': 'location', 'icon-size': 1 / 3, 'icon-anchor': 'center',
    'icon-allow-overlap': true, 'icon-ignore-placement': true,
  },
}

export function markerLayers(ink: string, paper: string): SymbolLayerSpecification[] {
  return [
    {
      id: 'uskoci-prices', type: 'symbol', source: markerSource,
      filter: ['all', ['has', 'price'], ['==', ['get', 'selected'], false]],
      layout: {
        'text-field': ['get', 'price'], 'text-font': regular, 'text-size': 12.5,
        'text-anchor': 'top', 'text-offset': offset('priceOffset', .35), 'text-max-width': 11,
        'text-allow-overlap': false,
      },
      paint: { 'text-color': ink, 'text-halo-color': paper, 'text-halo-width': 2 },
    },
    {
      id: 'uskoci-pins', type: 'symbol', source: markerSource,
      layout: {
        'symbol-sort-key': ['get', 'priority'],
        'icon-image': ['get', 'image'], 'icon-offset': offset('pinOffset'),
        'icon-size': ['match', ['get', 'image'], ['start', 'end'], 36 / 192,
          'pin', pinScale, 'selected', selectedScale, 1 / 3],
        'icon-anchor': 'bottom',
        'icon-allow-overlap': true, 'icon-ignore-placement': false,
        'text-field': ['get', 'label'], 'text-font': bold,
        'text-size': ['step', ['length', ['get', 'label']], 17, 3, 13, 4, 11],
        'text-allow-overlap': true, 'text-ignore-placement': true,
      },
      // Only clusters have a label here. A pixel translation is independent of digit count.
      paint: { 'text-color': '#174F87', 'text-translate': [clusterPin.labelX, -clusterPin.headY] },
    },
    {
      id: 'uskoci-selected-price', type: 'symbol', source: markerSource,
      filter: ['all', ['has', 'price'], ['==', ['get', 'selected'], true]],
      layout: {
        'text-field': ['get', 'price'], 'text-font': regular, 'text-size': 14,
        'text-anchor': 'top', 'text-offset': offset('priceOffset', .4), 'text-max-width': 15,
        'text-allow-overlap': true, 'text-ignore-placement': false,
      },
      paint: { 'text-color': '#B84508', 'text-halo-color': paper, 'text-halo-width': 2.5 },
    },
  ]
}
