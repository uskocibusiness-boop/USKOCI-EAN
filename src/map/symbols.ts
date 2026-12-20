import type { SymbolLayerSpecification } from '@maplibre/maplibre-react-native'

export const markerSource = 'uskoci-markers'
export const locationSource = 'uskoci-me'
export const pinScale = 33 / 120
export const selectedScale = 40 / 138

const regular = ['literal', ['Noto Sans Regular']] as ['literal', string[]]
const bold = ['literal', ['Noto Sans Bold']] as ['literal', string[]]

/** Shipped artwork is 120 × 168, 138 × 192, 132 × 132 and 96 × 96 respectively at 3 px per dp. */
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
        'text-anchor': 'top', 'text-offset': [0, .35], 'text-max-width': 11,
        'text-allow-overlap': false,
      },
      paint: { 'text-color': ink, 'text-halo-color': paper, 'text-halo-width': 2 },
    },
    {
      id: 'uskoci-pins', type: 'symbol', source: markerSource,
      layout: {
        'symbol-sort-key': ['get', 'priority'],
        'icon-image': ['get', 'image'],
        'icon-size': ['match', ['get', 'image'], ['start', 'end'], 36 / 192,
          'pin', pinScale, 'selected', selectedScale, 1 / 3],
        'icon-anchor': ['case', ['==', ['get', 'image'], 'cluster'], 'center', 'bottom'],
        'icon-allow-overlap': true, 'icon-ignore-placement': false,
        'text-field': ['get', 'label'], 'text-font': bold,
        'text-size': ['step', ['length', ['get', 'label']], 17, 3, 15, 4, 12],
        'text-allow-overlap': true, 'text-ignore-placement': true,
      },
      paint: { 'text-color': '#246FB4' },
    },
    {
      id: 'uskoci-selected-price', type: 'symbol', source: markerSource,
      filter: ['all', ['has', 'price'], ['==', ['get', 'selected'], true]],
      layout: {
        'text-field': ['get', 'price'], 'text-font': regular, 'text-size': 14,
        'text-anchor': 'top', 'text-offset': [0, .4], 'text-max-width': 15,
        'text-allow-overlap': true, 'text-ignore-placement': false,
      },
      paint: { 'text-color': '#B84508', 'text-halo-color': paper, 'text-halo-width': 2.5 },
    },
  ]
}
