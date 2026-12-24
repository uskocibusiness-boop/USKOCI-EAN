import assert from 'node:assert/strict'
import test from 'node:test'
import {
  appliedOrder, chooseArea, chooseCity, chooseMarket, chooseMode, clearedFilters, defaults, filterCount, fromRoute, chooseAudience,
  restoreFilters, roundedCenter, sameSaved, sameSearch, savedFilters, searchBody, toggleMode, validBounds,
  validRadius, type Filters,
} from '../../src/discovery/filters.ts'
import { searchPlaces } from '../../src/places/index.ts'

const city = searchPlaces('Kragujevac')[0]
const point = { latitude: 44.012345678, longitude: 20.901234567 }
const bounds = { west: 20.4, east: 21.2, north: 44.5, south: 43.6 }
const id = 'ddee1199-0000-4000-8000-000000000000'

test('clearing the draft removes the last mode restriction without changing the first visit',()=>{
  assert.equal(fromRoute({}).filters.mode,'ON_SITE')
  assert.equal(filterCount(clearedFilters),0)
  assert.deepEqual(searchBody(clearedFilters),{mode:'ALL',order:'NEW',limit:20,forMe:false,withPrice:false})
  assert.equal(filterCount(chooseCity(clearedFilters,city)),1)
  assert.equal(filterCount(chooseAudience(clearedFilters,true)),1)
  assert.equal(filterCount(chooseMode(clearedFilters,'REMOTE')),1)
  assert.equal(filterCount({...clearedFilters,query:'  ',order:'CLOSING'}),0)
})

test('panning keeps viewport results without adding a selected place or incrementing the filter badge', () => {
  const viewport = chooseArea(clearedFilters,{ kind:'bounds', bounds })
  assert.deepEqual(searchBody(viewport).bounds,bounds)
  assert.equal(filterCount(viewport),0)
  assert.equal(filterCount({...viewport,day:'TODAY'}),1)
  assert.equal(filterCount(chooseArea(viewport,{kind:'near',center:point,radiusKm:10})),1)
  assert.equal(filterCount(chooseCity(viewport,city)),1)
  assert.equal(savedFilters(viewport).area,undefined)
})

test('the initial mode is onsite and two independent controls never leave a search without a mode', () => {
  assert.equal(defaults.mode, 'ON_SITE')
  assert.equal(filterCount(defaults), 1)
  assert.equal(toggleMode('ON_SITE', 'ON_SITE'), 'ON_SITE')
  assert.equal(toggleMode('ON_SITE', 'REMOTE'), 'ALL')
  assert.equal(toggleMode('ALL', 'ON_SITE'), 'REMOTE')
  assert.equal(toggleMode('REMOTE', 'REMOTE'), 'REMOTE')
  assert.equal(toggleMode('REMOTE', 'ON_SITE'), 'ALL')
  assert.equal(toggleMode('ALL', 'REMOTE'), 'ON_SITE')
  assert.equal(filterCount({ ...defaults, mode: 'ALL', query: '  ', day: 'TODAY', forMe: true, withPrice: true }), 3)
})

test('external route params use only a known public place and UUID', () => {
  assert.equal(fromRoute({ selectedId: '../neko' }).selectedId, null)
  assert.deepEqual(fromRoute({ placeId: '0', forMe: 'yes' }).filters, defaults)
  assert.equal(fromRoute({ forMe: '1' }).filters.mode, 'ALL')
  assert.equal(fromRoute({ selectedId: id }).filters.mode, 'ALL')
  assert.deepEqual(fromRoute({ selectedId: id, placeId: city.id, forMe: '1' }), {
    filters: { ...defaults, area: { kind: 'city', placeId: city.id }, forMe: true }, selectedId: id,
  })
})

test('remote search drops map, device coordinates, city, viewport and proximity, preserving dormant area', () => {
  for (const area of [
    { kind: 'near', center: point, radiusKm: 10 },
    { kind: 'city', placeId: city.id },
    { kind: 'bounds', bounds },
  ] as const) {
    const filters: Filters = { ...defaults, mode: 'REMOTE', area, order: 'NEAR', query: '  časovi ', forMe: true }
    assert.deepEqual(searchBody(filters), {
      mode: 'REMOTE', order: 'NEW', map: false, query: 'časovi', limit: 20, forMe: true, withPrice: false,
    })
    assert.equal(appliedOrder({ ...filters, mode: 'ALL' }), 'NEAR')
    assert.equal(filters.area, area)
  }
})

test('a radius around a public city includes its surroundings, while exact city selection has no hidden radius', () => {
  const selected = chooseCity(defaults, city)
  const body = searchBody(selected)
  assert.equal(body.placeId, city.id)
  assert.equal(body.center, undefined)
  const near = searchBody(chooseArea(selected, { kind: 'city', placeId: city.id, radiusKm: 12 }))
  assert.equal(near.placeId, undefined)
  assert.equal(near.radiusKm, 12)
  assert.deepEqual(near.center, { latitude: city.latitude, longitude: city.longitude })
  assert.equal(chooseMarket(selected, 'HR').area, undefined)
  for (const bad of [0, 501, 1.2, NaN]) {
    assert.equal(validRadius(bad), false)
    assert.throws(() => searchBody({ ...selected, area: { kind: 'near', center: point, radiusKm: bad } }))
  }
  assert.ok(validRadius(1) && validRadius(500))
})

test('phone coordinates are rounded for proximity and absent from a saved filter', () => {
  const f: Filters = { ...defaults, mode: 'ALL', query: ' Seoba ', area: { kind: 'near', center: point, radiusKm: 8 },
    day: 'WEEKEND', order: 'NEAR', withPrice: true }
  assert.deepEqual(searchBody(f).center, { latitude: 44.012, longitude: 20.901 })
  assert.equal(roundedCenter({ ...point, latitude: 99 }), null)
  const saved = savedFilters(f)
  assert.deepEqual(saved, { ...defaults, mode: 'ALL', query: 'Seoba', day: 'WEEKEND', withPrice: true })
  assert.ok(sameSaved(f, saved))
  assert.deepEqual(savedFilters(chooseArea(f, { kind: 'bounds', bounds })), saved)
  assert.ok(validBounds(bounds))
  assert.equal(validBounds({ ...bounds, east: bounds.west }), false)
})

test('only allowlisted saved search values round-trip and no input can restore a push option or GPS state', () => {
  const f: Filters = { ...defaults, area: { kind: 'city', placeId: city.id, radiusKm: 20 }, order: 'NEAR' }
  const extra = { ...f, push: true, me: point, bounds, area: { ...f.area, center: point } }
  assert.deepEqual(restoreFilters(JSON.stringify([extra])), [f])
  assert.deepEqual(restoreFilters(null), [])
  for (const invalid of [{ ...f, mode: 'BAD' }, { ...f, query: 'x'.repeat(121) },
    { ...f, area: { kind: 'near', center: point } }, { ...f, area: { kind: 'city', placeId: 'bad' } }]) {
    assert.throws(() => restoreFilters(JSON.stringify([invalid])))
  }
})

test('switching to remote mid-edit cannot restore a malformed radius through the quick controls', () => {
  const noArea = chooseMode({ ...defaults, order: 'NEAR' }, 'REMOTE')
  assert.equal(chooseMode(noArea, 'ALL').order, 'NEW')
  for (const radiusKm of [0, 501, NaN]) {
    const unfinished = chooseMode({ ...defaults, order: 'NEAR', area: { kind: 'near', center: point, radiusKm } }, 'REMOTE')
    assert.equal(unfinished.area, undefined)
    assert.equal(searchBody(chooseMode(unfinished, 'ALL')).order, 'NEW')
    const explicit = chooseMode({ ...defaults, area: { kind: 'city', placeId: city.id, radiusKm } }, 'REMOTE')
    assert.equal(searchBody(explicit).placeId, undefined)
    assert.equal(searchBody(chooseMode(explicit, 'ALL')).placeId, city.id)
  }
  const valid = chooseMode({ ...defaults, area: { kind: 'near', center: point, radiusKm: 15 } }, 'REMOTE')
  assert.equal(searchBody(chooseMode(valid, 'ALL')).radiusKm, 15)
})

test('the filter button refreshes an unchanged query and applies new sorting or location only on confirmation', () => {
  assert.equal(sameSearch(defaults, { ...defaults, query: '  ' }), true)
  assert.equal(sameSearch(defaults, { ...defaults, order: 'CLOSING' }), false)
  const selected = chooseCity(defaults, city)
  assert.equal(sameSearch(defaults, selected), false)
  assert.equal(sameSearch(selected, { ...selected, order: 'NEAR' }), false)
  const near = { ...defaults, order: 'NEAR' as const, area: { kind: 'near' as const, center: point, radiusKm: 10 } }
  assert.equal(sameSearch(near, { ...near, area: { ...near.area, radiusKm: 12 } }), false)
  assert.equal(sameSearch(near, { ...near, area: { ...near.area, center: { ...point, latitude: 44.1 } } }), false)
})

test('personal searches have the same scope from home, quick filters and the editor', () => {
  const home=fromRoute({forMe:'1'}).filters
  const quick=chooseAudience(defaults,true)
  assert.deepEqual(searchBody(quick),searchBody(home))
  for (const start of [defaults, {...defaults,day:'TODAY' as const}, {...defaults,query:'časovi'},
    chooseArea(defaults,{kind:'bounds',bounds})]) {
    const mine=chooseAudience(start,true)
    assert.equal(mine.mode,'ALL')
    assert.deepEqual(searchBody(mine),{...searchBody(start),forMe:true,mode:'ALL'})
    assert.deepEqual(chooseAudience(mine,false),start)
    assert.equal('modeSource' in savedFilters(mine),false)
  }
})

test('explicit mode, saved scope, city or distance beats an automatic personal expansion', () => {
  const mine=chooseAudience(defaults,true)
  for (const area of [{kind:'city' as const,placeId:city.id},{kind:'near' as const,center:point,radiusKm:10}]) {
    const local=chooseArea(defaults,area)
    const jump=chooseAudience(local,true)
    assert.equal(jump.mode,'ON_SITE')
    assert.deepEqual(searchBody(chooseArea(mine,area)),searchBody(jump))
    assert.deepEqual(searchBody(chooseArea(jump)), searchBody(mine))
    assert.equal(chooseArea(chooseMode(jump,'ON_SITE')).mode,'ON_SITE')
  }
  assert.equal(chooseCity(mine,city).mode,'ON_SITE')
  for (const mode of ['REMOTE','ALL','ON_SITE'] as const) {
    const picked=chooseMode(mine,mode)
    const all=chooseAudience(picked,false)
    assert.equal(all.mode,mode)
    assert.equal(chooseAudience(all,true).mode,mode)
    const [saved]=restoreFilters(JSON.stringify([savedFilters(all)]))
    assert.equal(chooseAudience(chooseMode(saved,saved.mode),true).mode,mode)
  }
  const changedBack=chooseMode(chooseMode(defaults,'ALL'),'ON_SITE')
  assert.equal(chooseAudience(changedBack,true).mode,'ON_SITE')
  assert.equal(chooseAudience(defaults,true).mode,'ALL')
})
