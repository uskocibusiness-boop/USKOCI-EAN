import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { createExpression, featureFilter, validateStyleMin, type Feature } from '@maplibre/maplibre-gl-style-spec'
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

// Run the real MapLibre filters and expressions against synthetic tile features.
// These are candidates for placement. The device's collision engine decides what fits.
const latin = mapStyle('sr-Latn')
function matching(source: string, zoom: number, feature: Feature, style = latin) {
  return style.layers.filter(layer => 'source-layer' in layer && layer['source-layer'] === source
    && zoom >= (layer.minzoom ?? 0) && zoom < (layer.maxzoom ?? 24)
    && (!('filter' in layer) || featureFilter(layer.filter, layer.id).filter({ zoom }, feature)))
}

function value(expression: unknown, zoom: number, feature?: Feature) {
  const parsed = createExpression(expression, 'test')
  assert.equal(parsed.result, 'success')
  return parsed.value.evaluate({ zoom }, feature)
}

function names(source: string, zoom: number, properties: Feature['properties'], style = latin) {
  const feature: Feature = { type: source === 'transportation_name' ? 'LineString' : 'Point', properties }
  return matching(source, zoom, feature, style).flatMap(layer => {
    if (layer.type !== 'symbol') return []
    const text = value(layer.layout?.['text-field'], zoom, feature)
    return text ? [[layer.id, text]] : []
  })
}

test('a single road reference gives way to a localized street name at city scale', () => {
  const road = { class: 'primary', ref: 'M11', name: 'Avenue', 'name:sr-Latn': 'Bulevar', 'name:sr': 'Булевар' }
  assert.deepEqual(names('transportation_name', 10.9, road), [['route-numbers', 'M11']])
  assert.deepEqual(names('transportation_name', 11, road), [['artery-names', 'Bulevar']])
  assert.deepEqual(names('transportation_name', 15, road, mapStyle('sr-Cyrl')), [['artery-names', 'Булевар']])
  assert.deepEqual(names('transportation_name', 15, { class: 'motorway', ref: 'A1' }), [['artery-names', 'A1']])
  assert.deepEqual(names('transportation_name', 13, { class: 'minor', 'name:latin': 'Ulica' }), [['street-names', 'Ulica']])
  assert.deepEqual(names('transportation_name', 12, { class: 'minor', name: 'Ulica' }), [])
})

test('pedestrian streets, squares, footpaths and tunnels do not draw the same road twice', () => {
  const street = { class: 'path', subclass: 'pedestrian', name: 'Šetalište' }
  const path = { class: 'path', subclass: 'footway', name: 'Staza' }
  const drawn = (properties: Feature['properties'], type: Feature['type'] = 'LineString') =>
    matching('transportation', 16, { type, properties }).map(layer => layer.id)
  assert.deepEqual(drawn(street), ['promenades-edge', 'promenades'])
  assert.deepEqual(drawn(street, 'Polygon'), ['squares'])
  assert.deepEqual(drawn(path), ['tracks'])
  assert.deepEqual(drawn({ ...path, brunnel: 'tunnel' }), ['tunnels'])
  assert.deepEqual(drawn({ class: 'minor', brunnel: 'tunnel' }), ['tunnels'])
  assert.deepEqual(names('transportation_name', 14, street), [['street-names', 'Šetalište']])
  assert.deepEqual(names('transportation_name', 14, path), [])
  assert.deepEqual(names('transportation_name', 16, path), [['path-names', 'Staza']])
})

test('street and house labels take priority at both picker zooms without moving a house number', () => {
  const rank = (id: string) => latin.layers.findIndex(layer => layer.id === id)
  const address = latin.layers[rank('addresses')]!
  assert.ok(address.type === 'symbol')
  assert.equal(address.layout?.['text-variable-anchor'], undefined)
  assert.equal(address.layout?.['text-offset'], undefined)
  assert.deepEqual(names('housenumber', 15.5, { housenumber: '12a/2' }), [])
  for (const zoom of [16, 17]) {
    assert.deepEqual(names('housenumber', zoom, { housenumber: '12a/2' }), [['addresses', '12a/2']])
    assert.deepEqual(names('housenumber', zoom, { housenumber: 12 }), [['addresses', '12']])
    assert.deepEqual(names('housenumber', zoom, { name: '12' }), [])
  }
  for (const layer of latin.layers) if (layer.type === 'symbol') {
    assert.ok(!layer.layout?.['text-allow-overlap'] && !layer.layout?.['text-ignore-placement'], layer.id)
    if (layer['source-layer'] === 'poi') assert.ok(rank(layer.id) < rank('addresses'))
  }
  assert.ok(rank('addresses') < rank('street-names') && rank('street-names') < rank('artery-names'))
  assert.ok(value(address.layout?.['text-size'], 19) > value(address.layout?.['text-size'], 16))
  const size = (id: string, zoom: number) => {
    const layer = latin.layers[rank(id)]!
    assert.ok(layer.type === 'line')
    return value(layer.paint?.['line-width'], zoom)
  }
  for (const zoom of [14, 16, 18, 20]) {
    const widths = ['tracks', 'access-roads', 'promenades', 'streets', 'secondary', 'main'].map(id => size(id, zoom))
    assert.ok(widths.every((width, i) => width > (widths[i-1] ?? 0)))
    assert.ok(size('streets-edge', zoom) > size('streets', zoom))
  }
})

test('a local stop never becomes a station or a duplicate landmark', () => {
  for (const feature of [{ class: 'bus', subclass: 'bus_stop' }, { class: 'railway', subclass: 'tram_stop' }]) {
    const stop = { ...feature, name: 'Centar' }
    assert.deepEqual(names('poi', 13, stop), [])
    assert.deepEqual(names('poi', 16, stop), [['bus-stops', 'Centar']])
  }
  assert.deepEqual(names('poi', 13, { class: 'railway', subclass: 'station', name: 'Centar' }), [['train-stations', 'Centar']])
  assert.deepEqual(names('poi', 14, { class: 'school', name: 'Škola' }), [['civic-places', 'Škola']])
  assert.deepEqual(names('poi', 16, { class: 'shop', name: 'Trgovina' }), [])
})

function checkOffset(input: unknown, key: 'icon-offset' | 'text-offset', layer: string, native: string) {
  const icon = key === 'icon-offset'
  const method = icon ? 'iconOffset' : 'textOffset'
  const field = icon ? 'pinOffset' : 'priceOffset'
  const y = icon ? 0 : layer === 'uskoci-selected-price' ? .4 : .35
  assert.ok(native.includes('PropertyFactory.' + method + '(styleValue.getExpression())'), key)
  assert.deepEqual(value(input, 16, { type: 'Point', properties: {} }), [0, y])
  for (const xy of [[-23.75, 49], [0, -15.5], [11.5, 0]]) {
    const result = value(input, 20, { type: 'Point', properties: { [field]: xy } })
    assert.ok(Array.isArray(result) && result.length === 2 && result.every(Number.isFinite), key)
    assert.deepEqual(result, xy)
  }
}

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
      } else if ((key === 'icon-offset' || key === 'text-offset') && typeof value[0] === 'string') {
        checkOffset(value, key, layer.id, native)
      } else assert.ok(value.every(Number.isFinite), key)
    }
  }
})

test('one bottom-anchored cluster keeps all count lengths alongside the brand mark', () => {
  const layer = markerLayers('#17221D','#FFFFFF').find(layer => layer.id === 'uskoci-pins')!
  assert.equal(layer.layout?.['icon-anchor'], 'bottom')
  assert.deepEqual(layer.paint?.['text-translate'], [10.5, -34])
  for (const [label, size] of [['2',17],['12',17],['99',17],['123',13],['999',13],['999+',11]] as const) {
    const feature: Feature = { type: 'Point', properties: { image: 'cluster', label } }
    assert.equal(value(layer.layout?.['icon-size'], 15, feature), 1 / 3)
    assert.equal(value(layer.layout?.['text-field'], 15, feature), label)
    assert.equal(value(layer.layout?.['text-size'], 15, feature), size)
  }
  const single: Feature = { type: 'Point', properties: { image:'pin', label:'' } }
  assert.equal(value(layer.layout?.['text-field'], 15, single), '')
})
