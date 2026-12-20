import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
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

test('RN symbol properties match Android array setters as well as the style specification', () => {
  // MapLibre Native 11.x accepts a number in the spec for icon-padding,
  // but its RN bridge unconditionally reads an array for a non-expression.
  const native = readFileSync(new URL('../../node_modules/@maplibre/maplibre-react-native/android/src/main/java/' +
    'org/maplibre/reactnative/components/layer/style/MLRNStyleFactory.kt', import.meta.url), 'utf8')
  const setters = new Map([...native.matchAll(
    /PropertyFactory\.(\w+)\(styleValue\.get(Float|String)Array\(VALUE_KEY\)/g,
  )].map(result => [result[1], result[2]]))
  assert.ok(setters.has('iconPadding') && setters.has('textFont') && setters.has('textOffset'))
  for (const layer of [personalLayer, ...markerLayers('#17221D', '#FFFFFF')]) {
    for (const [key, value] of Object.entries({ ...layer.layout, ...layer.paint })) {
      const type = setters.get(key.replace(/-(\w)/g, (_, char: string) => char.toUpperCase()))
      if (!type) continue
      assert.ok(Array.isArray(value), key)
      // An array beginning with a string is parsed as a native expression.
      if (type === 'String') {
        assert.equal(value[0], 'literal')
        assert.ok(Array.isArray(value[1]) && value[1].every(item => typeof item === 'string'))
      } else assert.ok(value.every(Number.isFinite), key)
    }
  }
})
