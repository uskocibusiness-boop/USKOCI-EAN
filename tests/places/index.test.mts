import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import { languages, marketCodes } from '../../src/region/index.ts'
import { placeAttribution, placeById, placeLabel, placeName, searchPlaces } from '../../src/places/index.ts'
import { sources } from '../../src/places/data.ts'
import { names } from '../../src/places/names.ts'

test('all public anchors have distinct identifiers and the same spelling and coordinates as the server seed', () => {
  const sql = readFileSync(new URL('../../supabase/migrations/20261220063846_places.sql', import.meta.url), 'utf8')
  const values = [...sql.matchAll(/\('gn:(\d+)', '([A-Z]{2})', '([^']+)', ([0-9.]+), ([0-9.]+)\)/g)]
  assert.equal(values.length, sources.length)
  const ids = new Set<string>()
  for (const [, number, market, name, lat, lon] of values) {
    const id = 'gn:' + number
    const place = placeById(id)
    assert.ok(place)
    assert.equal(place.name, name)
    assert.equal(place.market, market)
    assert.equal(place.latitude, Number(lat))
    assert.equal(place.longitude, Number(lon))
    assert.ok(place.latitude > 39 && place.latitude < 47)
    assert.ok(place.longitude > 13 && place.longitude < 24)
    ids.add(id)
    if (place.parent) {
      const city = placeById(place.parent)
      assert.equal(city?.market, place.market)
      assert.equal(city?.kind, 'city')
      assert.equal(place.kind, 'municipality')
    }
  }
  assert.equal(ids.size, 248)
  for (const id of Object.keys(names)) assert.ok(ids.has('gn:' + id))
  assert.equal(placeById('gn:0'), null)
  assert.equal(placeAttribution.license, 'CC BY 4.0')
})

test('initial results include every capital and the commonly requested towns', () => {
  assert.deepEqual(searchPlaces('', { limit: 7 }).map(place => place.market), [...marketCodes])
  assert.deepEqual(searchPlaces('', { market: 'RS', limit: 4 }).map(place => place.name),
    ['Beograd', 'Novi Sad', 'Niš', 'Kragujevac'])
  const kg = searchPlaces('КГ')[0]!
  assert.equal(kg.id, 'gn:789128')
  assert.equal(kg.latitude, 44.01667)
  assert.equal(kg.longitude, 20.91667)
  assert.equal(placeLabel(kg, 'sr-Cyrl'), 'Крагујевац, Србија')
  assert.equal(searchPlaces('KG', { market: 'BA' }).length, 0)
  assert.equal(searchPlaces('Крагујевцу')[0], kg)
  assert.equal(searchPlaces('Novom Sadu')[0]?.id, 'gn:3194360')
})

test('municipality and parent order, accents, digraphs and short forms work offline', () => {
  const belgrade = searchPlaces('BG', { limit: 50 })
  assert.equal(belgrade[0]?.name, 'Beograd')
  assert.equal(belgrade.filter(place => place.parent === 'gn:792680').length, 17)
  assert.equal(searchPlaces('Skopje', { limit: 50 }).filter(place => place.parent === 'gn:785842').length, 10)
  assert.equal(placeLabel(searchPlaces('Vracar')[0]!, 'en'), 'Vračar, Belgrade, Serbia')
  assert.equal(searchPlaces('општина палилула БГ')[0]?.name, 'Palilula')
  assert.equal(searchPlaces('Beograd, Cukarica')[0]?.name, 'Čukarica')
  assert.equal(searchPlaces('NBGD')[0]?.name, 'Novi Beograd')
  assert.equal(searchPlaces('Indjija')[0]?.name, 'Inđija')
  assert.equal(searchPlaces('Ђаково')[0]?.name, 'Đakovo')
  assert.equal(searchPlaces('Љубљана')[0]?.name, 'Ljubljana')
  assert.equal(searchPlaces('C\u030Cac\u030Cak')[0]?.name, 'Čačak')
})

test('each localized label can be searched verbatim in its market', () => {
  for (const [geoId, market] of sources) {
    const place = placeById('gn:' + geoId)!
    for (const language of languages) {
      const query = placeLabel(place, language)
      assert.equal(searchPlaces(query, { market, limit: 1 })[0]?.id, place.id, query)
    }
  }
  assert.equal(searchPlaces('Ѓорче')[0]?.id, searchPlaces('Gjorche')[0]?.id)
  assert.equal(placeName(searchPlaces('Скопје')[0]!, 'sq'), 'Shkup')
  assert.equal(placeName(searchPlaces('Kërçovë')[0]!, 'mk'), 'Кичево')
  assert.equal(placeName(searchPlaces('Tirana')[0]!, 'sq'), 'Tiranë')
  assert.equal(searchPlaces('gjirokaster')[0]?.name, 'Gjirokastër')
})

test('local case forms are lookup hints, never new place IDs or street matches', () => {
  for (const [geoId, market, name] of sources) {
    if (market !== 'RS') continue
    const [locative, genitive] = names[geoId]?.aliases ?? []
    assert.ok(locative && genitive)
    assert.equal(searchPlaces('u ' + locative, { market })[0]?.name, name)
    assert.equal(searchPlaces('iz ' + genitive, { market })[0]?.name, name)
  }
  assert.equal(searchPlaces('у Крушевцу')[0]?.name, 'Kruševac')
  assert.equal(searchPlaces('iz Novog Pazara')[0]?.name, 'Novi Pazar')
  assert.equal(searchPlaces('na Savskom vencu')[0]?.name, 'Savski venac')
  assert.equal(searchPlaces('u opštini Voždovac')[0]?.name, 'Voždovac')
  assert.equal(searchPlaces('u Petrovcu na Moru')[0]?.id, 'gn:3193413')
  assert.equal(searchPlaces('из Петровца на Мору')[0]?.id, 'gn:3193413')
  assert.deepEqual(searchPlaces('iz nepoznatog mesta'), [])
  assert.deepEqual(searchPlaces('u Kruševcu na adresi Primer 8'), [])
})

test('same-name towns retain distinct markets and invalid input never selects a default city', () => {
  assert.deepEqual(searchPlaces('pozega').map(place => placeLabel(place, 'hr')),
    ['Požega, Srbija', 'Požega, Hrvatska'])
  assert.equal(searchPlaces('Požega HR')[0]?.market, 'HR')
  assert.equal(searchPlaces('Požega', { market: 'RS' }).length, 1)
  assert.deepEqual(searchPlaces('!!!'), [])
  assert.deepEqual(searchPlaces('Grad koji nije u indeksu'), [])
  assert.deepEqual(searchPlaces('a'.repeat(200)), [])
  assert.deepEqual(searchPlaces('grad', { limit: 0 }), [])
})
