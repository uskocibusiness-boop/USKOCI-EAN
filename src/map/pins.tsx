import { memo, useMemo } from 'react'
import { GeoJSONSource, Images, Layer } from '@maplibre/maplibre-react-native'
import { art } from '@/ui/art'
import { color } from '@/ui/theme'
import { validPoint } from './geometry.ts'
import { markerData, markerGroups, pinHit, type PinFrame, type PinGroup } from './markers.ts'
import { browseGroups } from './spread.ts'
import { locationSource, markerLayers, markerSource, personalLayer } from './symbols.ts'
import type { MapMarker, MapPoint } from './types.ts'

const images = {
  pin: art.pin, selected: art.selected, cluster: art.cluster, location: art.location,
  start: art.startPin, end: art.endPin,
}
const layers = markerLayers(color.ink, color.paper)
const hitbox = { top: 22, left: 22, right: 22, bottom: 22 }

type PinsProps = {
  markers: readonly MapMarker[]
  selectedId: string | null
  me: MapPoint | null
  zoom: number
  frame: PinFrame | null
  preview: boolean
  onPress: (group: PinGroup) => void
}

export const Pins = memo(function Pins({ markers, selectedId, me, zoom, frame, preview, onPress }: PinsProps) {
  const { byKey, data } = useMemo(() => markerData(preview
    ? markerGroups(markers, zoom, selectedId, true) : browseGroups(markers, zoom, selectedId, frame)),
    [markers, zoom, selectedId, preview, frame])
  const position = JSON.stringify({
    type: 'FeatureCollection',
    features: validPoint(me) ? [{
      type: 'Feature', geometry: { type: 'Point', coordinates: [me.longitude, me.latitude] }, properties: {},
    }] : [],
  })
  return <>
    <Images images={images} />
    <GeoJSONSource id={locationSource} data={position}>
      <Layer {...personalLayer} />
    </GeoJSONSource>
    <GeoJSONSource id={markerSource} data={data} hitbox={hitbox} onPress={event => {
      event.stopPropagation()
      const { features, lngLat: [longitude, latitude] } = event.nativeEvent
      const group = pinHit(byKey, features.map(feature => feature.properties?.key), { longitude, latitude }, zoom, frame)
      if (group) onPress(group)
    }}>
      {layers.map(layer => <Layer key={layer.id} {...layer} />)}
    </GeoJSONSource>
  </>
})
