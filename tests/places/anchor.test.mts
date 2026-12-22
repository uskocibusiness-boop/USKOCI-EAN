import assert from 'node:assert/strict'
import test from 'node:test'
import { anchorFor, assessPin, neighborhoodAttribution, neighborhoods } from '../../src/places/anchor.ts'
import { searchPlaces } from '../../src/places/index.ts'
import { anchorFor as sharedAnchor } from '../../supabase/functions/_shared/places/anchor.ts'
import { bindCoverage, coverageIssues } from '../../supabase/functions/_shared/interview/coverage.ts'
import { startingPin } from '../../src/interview/geo.ts'

test('local neighborhoods are public map hints with the same city ID in the app and on the server', () => {
  assert.equal(neighborhoodAttribution.source,'Republički geodetski zavod')
  assert.equal(neighborhoodAttribution.asOf,'2026-12-20')
  assert.equal(neighborhoodAttribution.url,'https://data.gov.rs/sr/datasets/adresni-registar/')
  assert.equal(new Set(neighborhoods.map(d => d.label)).size,neighborhoods.length)
  for (const d of neighborhoods) {
    for (const label of [d.label,...d.aliases]) {
      const anchor = anchorFor(label,'RS')
      assert.ok(anchor,label)
      const { place,...details } = anchor
      assert.equal(place.id,'gn:3194360')
      assert.equal(place.name,'Novi Sad')
      assert.equal(anchor.placeId,place.id)
      assert.equal(anchor.kind,'neighborhood')
      assert.equal(anchor.label,d.label)
      assert.deepEqual(details,sharedAnchor(label,'RS'))
      assert.deepEqual(searchPlaces(label,{ market: 'RS' }).map(p => p.id),[d.placeId])
      assert.ok(anchor.center.latitude > 45.21 && anchor.center.latitude < 45.3)
      assert.ok(anchor.center.longitude > 19.74 && anchor.center.longitude < 19.9)
      assert.equal(Object.hasOwn(anchor,'confirmed'),false)
      assert.equal(anchorFor(label,'HR'),null)
    }
  }
})

test('a qualified neighborhood centers locally without resolving a street or a second stop', () => {
  const north = anchorFor('на Старој Детелинари у Новом Саду','RS')
  const main = anchorFor('Novi Sad, Detelinara','RS')
  const south = anchorFor('sa nove detelinare','RS')
  const other = anchorFor('Југовићево','RS')
  assert.ok(north && main && south && other)
  assert.ok(north.center.latitude > main.center.latitude)
  assert.ok(main.center.latitude > south.center.latitude)
  assert.ok(other.center.longitude < main.center.longitude)
  assert.deepEqual(assessPin(main,main.center),{ status: 'NEAR',distanceMeters: 0,placeMismatch: false })
  assert.equal(assessPin(main,other.center).status,'FAR')
  assert.equal(assessPin(main,{...main.center,placeId:'gn:792680'}).placeMismatch,true)
  assert.equal(assessPin(main,{latitude:NaN,longitude:19}).status,'UNKNOWN')
  assert.equal(assessPin(null,main.center).status,'UNKNOWN')
  assert.equal(assessPin(main).status,'UNKNOWN')
  assert.equal(anchorFor('u Novom Sadu','RS')?.kind,'city')
  assert.equal(anchorFor('na Savskom vencu','RS')?.kind,'municipality')
  for (const label of ['Detelinara, izmišljena ulica 123','sa Detelinare na Liman','Beograd Detelinara','Liman 27','']) {
    assert.equal(anchorFor(label,'RS'),null,label)
  }
})

test('ordered map hints keep distinct neighborhoods and numbered stops in one city', () => {
  for (const [from,to] of [
    ['Stara Detelinara','Nova Detelinara'],['Detelinara','Liman'],['Jugovićevo','Liman III'],
    ['Liman II','Liman IV'],['Telep','Nova Detelinara'],
  ] as const) {
    const stops = [from,to].map(label => startingPin(label,'RS',false,null))
    assert.deepEqual(stops.map(point => point?.district?.label),[from,to])
    assert.deepEqual(stops.map(point => point?.place?.id),['gn:3194360','gn:3194360'])
    assert.notDeepEqual(stops[0]?.pin,stops[1]?.pin)
    for (const point of stops) {
      assert.equal(point?.provided,false)
      assert.equal(point?.receipt,undefined)
    }
  }
  for (const label of ['Liman 2 osobe','Liman 3 km','Liman 2.500 dinara','Liman V','Novi Sad, nepoznata ulica 12']) {
    assert.equal(startingPin(label,'RS',false,null),null,label)
  }
})

test('a changed map hint can recenter an unconfirmed stop but never overrides a confirmed pin', () => {
  const main = startingPin('Detelinara','RS',false,null)
  const other = startingPin('Jugovićevo','RS',false,null)
  assert.ok(main && other)
  assert.notDeepEqual(main.pin,other.pin)
  const previous = {...main.pin,placeId:'gn:3194360',confirmed:true as const}
  const retained = startingPin('Jugovićevo','RS',false,previous)
  assert.equal(retained?.provided,true)
  assert.deepEqual(retained?.pin,main.pin)
  assert.equal(startingPin('Jugovićevo','HR',false,previous),null)
})

test('a radius preserves every selected neighborhood without creating an extra city or confirming a pin', () => {
  for (const {label} of neighborhoods) {
    const facts = bindCoverage('RS',[label],8)
    assert.deepEqual(facts,{areas:[label],radiusKm:8})
    assert.deepEqual(coverageIssues({market:'RS'},{services:[],...facts}),[])
    assert.equal(startingPin(label,'RS',true,null)?.provided,false)
    assert.throws(() => bindCoverage('RS',[label]),{message:'INVALID_COVERAGE'},label)
    assert.throws(() => bindCoverage('HR',[label],8),{message:'INVALID_COVERAGE'},label)
  }
  const points = bindCoverage('RS',['Детелинара','Liman','Југовићево'],8)
  assert.deepEqual(points,{areas:['Detelinara','Liman','Jugovićevo'],radiusKm:8})
  assert.deepEqual(bindCoverage('RS',['Detelinara','Jugovićevo'],8),{areas:['Detelinara','Jugovićevo'],radiusKm:8})
  assert.deepEqual(points.areas,['Detelinara','Liman','Jugovićevo'])
})

test('a public settlement view keeps the correct municipal anchor without confirming a pin', () => {
  const choice = bindCoverage('RS',['Futog','Bukovac (Novi Sad)'],25)
  assert.deepEqual(choice,{areas:['Futog','Bukovac (Novi Sad)'],radiusKm:25})
  for (const label of choice.areas!) {
    const initial=startingPin(label,'RS',true,null)!
    assert.equal(initial.provided,false)
    assert.equal(initial.place?.name,'Novi Sad')
    assert.equal(initial.zoom,13)
    assert.notDeepEqual(initial.pin,{latitude:initial.place.latitude,longitude:initial.place.longitude})
    assert.equal(initial.settlement?.municipality,'Novi Sad')
    assert.equal(initial.receipt,undefined)
  }
  assert.equal(startingPin('Bukovac','RS',true,null),null)
})
