import assert from 'node:assert/strict'
import test from 'node:test'
import { anchorFor, assessPin, neighborhoodAttribution, neighborhoods } from '../../src/places/anchor.ts'
import { searchPlaces } from '../../src/places/index.ts'
import { anchorFor as sharedAnchor } from '../../supabase/functions/_shared/places/anchor.ts'
import { readPlaces } from '../../supabase/functions/_shared/interview/details.ts'
import { conversation } from '../interview/dialogue.mts'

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
      assert.deepEqual(readPlaces('u ' + label),[d.label],label)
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

test('real inflections, conjunctions, routes and quantities stay distinct from numbered neighborhoods', () => {
  for (const [text,labels] of [
    ['na detelinari u novom sadu',['Detelinara']],
    ['Novi Sad, na Staroj Detelinari',['Stara Detelinara']],
    ['sa stare na novu Detelinaru',['Stara Detelinara','Nova Detelinara']],
    ['из Новог Сада, са Старе Детелинаре на Лиман',['Stara Detelinara','Liman']],
    ['Detelinara-Liman',['Detelinara','Liman']],
    ['Liman i Detelinara',['Liman','Detelinara']],
    ['na Limanu i na Telepu',['Liman','Telep']],
    ['у Новом Саду са трећег Лимана на Југовићево',['Liman III','Jugovićevo']],
    ['sa Limana 2 na Liman IV',['Liman II','Liman IV']],
    ['sa Detelinare na Liman III u Novom Sadu',['Detelinara','Liman III']],
    ['Liman 2 osobe',['Liman']],
    ['na Limanu dva ormara',['Liman']],
    ['na Limanu 3 km',['Liman']],
    ['na Limanu 2.500 dinara',['Liman']],
  ] as const) assert.deepEqual(readPlaces(text),labels,text)
})

test('a short painting request is a draft without an address, corrections retain price and time', async () => {
  const chat = conversation('sr-Latn','NEED')
  const initial = await chat.say('Treba mi krečenje na Detelinari')
  assert.equal(initial.status,'ASK')
  assert.deepEqual(initial.facts.locations,['Detelinara'])
  assert.doesNotMatch(JSON.stringify(initial.facts),/latitude|longitude|placeId|confirmed|address/)
  const ready = await chat.say('Sutra od 9 do 12, 5000 dinara ukupno')
  assert.equal(ready.status,'READY')
  for (const [message,label] of [
    ['Ipak na Jugovićevu.','Jugovićevo'],
    ['Ne na Jugovićevu, nego na Detelinari u Novom Sadu.','Detelinara'],
    ['На Лиману, не на Детелинари.','Liman'],
    ['Ne na Limanu, na Staroj Detelinari.','Stara Detelinara'],
  ] as const) {
    const edit = await chat.say(message)
    assert.deepEqual(edit.facts.locations,[label],message)
    assert.deepEqual(edit.facts.price,ready.facts.price)
    assert.deepEqual(edit.facts.schedule,ready.facts.schedule)
    assert.equal(edit.facts.description,ready.facts.description)
  }
  assert.equal(chat.calls(),0)
})

test('moving between two parts of one city keeps the route when correcting either endpoint', async () => {
  const chat = conversation('sr-Latn','NEED')
  const moving = await chat.say('Treba mi selidba sa Detelinare na Liman u Novom Sadu, dve osobe, sutra od 9 do 12, 8000 dinara ukupno')
  assert.equal(moving.status,'READY')
  assert.equal(moving.facts.people,2)
  assert.deepEqual(moving.facts.locations,['Detelinara','Liman'])
  assert.deepEqual((await chat.say('Polazak ipak sa Jugovićeva')).facts.locations,['Jugovićevo','Liman'])
  assert.deepEqual((await chat.say('Odredište na Novoj Detelinari')).facts.locations,['Jugovićevo','Nova Detelinara'])
  assert.deepEqual((await chat.say('Sa Telepa umesto sa Jugovićeva')).facts.locations,['Telep','Nova Detelinara'])
  assert.equal(chat.calls(),0)
})

test('a worker can add and remove individual neighborhoods without an extra parent city', async () => {
  const chat = conversation('sr-Latn','WORKER')
  const profile = await chat.say('Krečenje privatno na Detelinari i Limanu u Novom Sadu, radijus 8 km.')
  assert.equal(profile.status,'READY')
  assert.deepEqual(profile.facts.areas,['Detelinara','Liman'])
  const extended = await chat.say('Dodaj i Jugovićevo')
  assert.deepEqual(extended.facts.areas,['Detelinara','Liman','Jugovićevo'])
  const reduced = await chat.say('Ukloni Liman')
  assert.deepEqual(reduced.facts.areas,['Detelinara','Jugovićevo'])
  assert.equal(reduced.facts.radiusKm,8)
  assert.equal(chat.calls(),0)
})
