import assert from 'node:assert/strict'
import test from 'node:test'
import { anchorFor } from '../../src/places/anchor.ts'
import { placeById } from '../../src/places/index.ts'
import {
  associateCity, choicesFor, confirmPin, localLabel, localPin, manualPoint, matchReading, movedPin,
  pinTitle, searchPin, startingPin,
} from '../../src/interview/geo.ts'

const ns = 'gn:3194360'
const position = {latitude:45.2607,longitude:19.8143}
const result = {
  ...position,placeId:ns,city:'Нови Сад',area:'Детелинара',
  resolutionId:'12345678-1111-4111-8111-123456789abc',label:'Izmišljeni trg 8, primer za proveru',
}

test('a neighborhood opens at its own hint, a partial name or street never chooses a city silently', () => {
  for (const term of ['na Detelinari','Нова Детелинара','na Jugovićevu','Liman II']) {
    const hint = anchorFor(term,'RS')!
    const choice = startingPin(term,'RS',false,null)!
    assert.equal(choice.provided,false)
    assert.equal(choice.place?.id,ns)
    assert.deepEqual(choice.pin,hint.center)
    assert.equal(choice.zoom,hint.zoom)
    assert.equal(choice.receipt,undefined)
    assert.notEqual(choice.pin.latitude,choice.place?.latitude)
  }
  assert.equal(startingPin('Novi','RS',false,null),null)
  assert.equal(startingPin('Primer ulica 8','RS',false,null),null)
  assert.equal(startingPin('Detelinara','HR',false,null),null)
  assert.deepEqual(choicesFor('Nova Det','RS').map(p => localLabel(p,'sr-Cyrl')),['Нова Детелинара, Нови Сад'])
  assert.equal(choicesFor('Detelinara','RS').length,1)
  assert.equal(choicesFor('Detelinara','RS',true)[0]?.district,undefined)
  assert.ok(choicesFor('Novi','RS').length > 1)
  assert.equal(localLabel(choicesFor('Liman 2','RS')[0]!,'sr-Cyrl'),'Лиман II, Нови Сад')
})

test('search text and detailed labels are private, even after selecting a nearby city without a lookup', () => {
  const selected = searchPin(result)
  assert.deepEqual(selected.pin,position)
  assert.equal(selected.privateLabel,result.label)
  assert.equal(selected.place,null)
  assert.equal(confirmPin(selected,false,''),'CITY')
  const manual = associateCity(selected,placeById(ns)!)
  assert.deepEqual(manual.pin,position)
  assert.equal(manual.privateLabel,undefined)
  assert.deepEqual(confirmPin(manual,false,' ulaz sa leve strane '),{
    ...position,placeId:ns,confirmed:true,note:'ulaz sa leve strane',
  })
  assert.equal(confirmPin(associateCity(selected,placeById('gn:787657')!),false,''),'FAR')
})

test('the exact pin controls the name and opaque proof, changing it drops both until another confirmation', () => {
  const starting = startingPin('Jugovićevo','RS',false,null)!
  const moved = movedPin(starting,position)
  assert.ok(!pinTitle(moved,'sr-Latn')?.includes('Jugovićevo'))
  assert.equal(matchReading(starting,'RS',result),null)
  assert.equal(matchReading(moved,'ME',result),null)
  assert.equal(matchReading(moved,'RS',{...result,latitude:45.260701}),null)
  const checked = matchReading(moved,'RS',result)!
  assert.deepEqual(checked.pin,position)
  assert.equal(pinTitle(checked,'sr-Cyrl'),'Детелинара, Нови Сад')
  assert.equal(pinTitle(checked,'sr-Latn'),'Detelinara, Novi Sad')
  const accepted = confirmPin(checked,false,'')
  assert.deepEqual(accepted,{...position,confirmed:true,placeId:ns,resolutionId:result.resolutionId,
    city:'Нови Сад',area:'Детелинара'})
  assert.ok(typeof accepted === 'object')
  const restored = startingPin('Jugovićevo','RS',false,accepted)!
  assert.deepEqual(confirmedFields(restored),accepted)
  assert.deepEqual(confirmedFields(movedPin(restored,position)),accepted)
  const shifted = movedPin(checked,{...position,longitude:19.8})
  assert.equal(shifted.receipt,undefined)
  assert.equal(shifted.privateLabel,undefined)
  assert.deepEqual(confirmedFields(shifted),{latitude:position.latitude,longitude:19.8,placeId:ns,confirmed:true})
  assert.deepEqual(confirmPin(checked,true,'nije za radni profil'),{...position,placeId:ns,confirmed:true})
})

function confirmedFields(input: Parameters<typeof confirmPin>[0]) {
  return confirmPin(input,false,'')
}

test('manual coordinates retain precision and reject impossible map centers', () => {
  const area = localPin({place:placeById(ns)!},true)
  assert.equal(area.zoom,12)
  assert.deepEqual(manualPoint('45,2607000','19.8143'),position)
  assert.equal(manualPoint('0','19.8143'),null)
  assert.equal(manualPoint('45.2a','19.8143'),null)
  assert.equal(manualPoint('45.232','180.500'),null)
  assert.equal(manualPoint('90.000','19.8143'),null)
})
