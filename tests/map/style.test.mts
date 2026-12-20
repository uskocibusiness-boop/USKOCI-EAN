import assert from 'node:assert/strict'
import test from 'node:test'
import { validateStyleMin } from '@maplibre/maplibre-gl-style-spec'
import { languages } from '../../src/region/index.ts'
import { mapStyle, styleJson } from '../../src/map/style.ts'
import { markerLayers, markerSource, personalLayer, locationSource } from '../../src/map/symbols.ts'

test('MapLibre validates every base language and native overlay, without network access', () => {
  for (const language of languages) {
    const style = mapStyle(language)
    assert.deepEqual(style, JSON.parse(styleJson(language)))
    for (const source of [markerSource, locationSource]) {
      style.sources[source] = { type: 'geojson', data: { type: 'FeatureCollection', features: [] } }
    }
    style.layers.push(personalLayer, ...markerLayers('#17221D', '#FFFFFF'))
    assert.deepEqual(validateStyleMin(style).map(error => error.message), [], language)
    assert.equal(new Set(style.layers.map(layer => layer.id)).size, style.layers.length)
    assert.equal(style.layers.at(-1)?.id, 'uskoci-selected-price')
    assert.ok(!styleJson(language).includes(markerSource))
  }
})

test('one public vector source, no device-dependent URLs, local names and curated zoom levels', () => {
  const style = mapStyle('sr-Latn')
  assert.deepEqual(style.sources, { openmaptiles: { type: 'vector', url: 'https://tiles.openfreemap.org/planet' } })
  assert.equal(style.glyphs, 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf')
  assert.equal(style.sprite, undefined)
  const at = (id: string) => style.layers.find(layer => layer.id === id)?.minzoom ?? 99
  assert.ok(at('city-names') < at('district-names'))
  assert.ok(at('artery-names') < at('street-names'))
  assert.ok(at('buildings') < at('addresses'))
  assert.ok(at('train-stations') < at('bus-stops'))
  assert.ok(at('civic-places') < at('small-shops'))
  assert.ok(styleJson('sr-Latn').includes('name:sr-Latn'))
  assert.ok(styleJson('sr-Cyrl').includes('name:sr'))
  assert.ok(!styleJson('sr-Cyrl').includes('name:sr-Latn'))
  assert.ok(styleJson('mk').includes('name:mk'))
  assert.ok(styleJson('sq').includes('name:sq'))
})
