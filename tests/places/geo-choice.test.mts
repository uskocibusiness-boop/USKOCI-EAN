import assert from 'node:assert/strict'
import test from 'node:test'
import { anchorFor } from '../../src/places/anchor.ts'
import { placeById } from '../../src/places/index.ts'
import { nativeCamera, viewport, visibleFrame } from '../../src/map/geometry.ts'
import { pointName, samePin } from '../../src/interview/point-flow.ts'
import { settlementFor, settlementById } from '../../src/interview/pick-area.ts'
import {
  areaView, associateCity, choicesFor, confirmPin, localLabel, localPin, manualPoint, manualSearchMode, matchReading, movedPin,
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

test('zoom alone keeps the original pin and receipt without tolerating a changed lookup', () => {
  const view=visibleFrame({width:369.5,height:210})!
  const camera=nativeCamera({center:position,zoom:15},view)!
  const zoomed=viewport({...camera,zoom:19},view)!.center
  const verified=matchReading(searchPin(result),'RS',result)!
  assert.equal(movedPin(verified,zoomed),verified)
  const noise={...position,longitude:position.longitude+1e-12}
  assert.equal(movedPin(verified,noise),verified)
  assert.equal(matchReading(verified,'RS',{...result,...noise}),null)
  assert.equal(movedPin(verified,noise,true).receipt,undefined)
  assert.equal(movedPin(verified,{...position,longitude:position.longitude+1e-9}).receipt,undefined)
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

test('known labels use the official viewport and never provide a task pin without a gesture',()=>{
  for (const label of ['Grad Novi Sad','Novi Sad, Srbija','Град Нови Сад, Србија']) {
    const view=startingPin(label,'RS',false,null)!
    assert.equal(view.place?.id,ns)
    assert.equal(view.zoom,12)
    assert.equal(view.provided,false)
    assert.equal(confirmPin(view,false,''),'CITY')
  }
  assert.equal(startingPin('Општина Земун, Београд','RS',false,null)?.place?.id,'gn:783920')
  assert.equal(startingPin('Zemun, Novi Sad','RS',false,null),null)
  assert.equal(startingPin('Beograd, Novi Sad','RS',false,null),null)
  assert.equal(startingPin('Novi Sad, Hrvatska','RS',false,null),null)
  const view=startingPin('Футог','RS',false,null)!
  assert.equal(view.provided,false)
  assert.equal(pinTitle(view,'sr-Latn'),'Futog, Novi Sad')
  assert.equal(view.zoom,13)
  assert.ok(Math.abs(view.pin.longitude-19.71)<0.03 && Math.abs(view.pin.latitude-45.24)<0.03)
  assert.equal(confirmPin(view,true,''),'CITY')
  assert.equal(confirmPin(view,false,''),'CITY')
  assert.equal(startingPin('Bukovac','RS',false,null),null)
  assert.equal(startingPin('Bukovac (Novi Sad)','RS',false,null)?.place?.id,ns)
  assert.equal(startingPin('Bukovac (Novi Sad)','BA',false,null),null)
  const far={latitude:44.804,longitude:20.465}
  const moved=movedPin(view,far)
  assert.equal(manualSearchMode(null),'find')
  assert.equal(manualSearchMode(view),'find')
  assert.equal(manualSearchMode(moved),'assign')
  assert.equal(manualSearchMode(matchReading(searchPin(result),'RS',result)),'find')
  assert.equal(moved.place,null)
  assert.equal(pinTitle(moved,'sr-Latn'),undefined)
  assert.equal(confirmPin(moved,false,''),'CITY')
  const assigned=associateCity(moved,placeById('gn:792680')!)
  assert.deepEqual(confirmPin(assigned,false,''),{...far,confirmed:true,placeId:'gn:792680'})
})

test('an offline view uses whole public registry entries and never derives an area from address fragments',()=>{
  const town=startingPin('Futog','RS',false,null)!
  assert.deepEqual(startingPin('Футог, Нови Сад','RS',false,null)?.pin,town.pin)
  assert.equal(settlementFor('Futog, Primer 18','RS'),null)
  assert.equal(settlementFor('Primer 18','RS'),null)
  assert.equal(settlementFor('Futog','HR'),null)
  assert.equal(settlementFor('Bukovac','RS'),null)
  assert.equal(settlementFor('Grad Stalać','RS')?.name,'Grad Stalać')
  assert.equal(settlementFor('Сталаћ','RS')?.name,'Stalać')
  assert.equal(choicesFor('Bukovac','RS',true).filter(c=>c.settlement).length>1,true)
})

test('suggested city, district and search areas require an actual choice rather than zoom alone',()=>{
  for (const view of [startingPin('Novi Sad','RS',false,null)!,
    startingPin('Detelinara, Novi Sad','RS',false,null)!,areaView({...result,label:'Detelinara, Novi Sad'})]) {
    assert.equal(view.provided,false)
    const drift={...view.pin,longitude:view.pin.longitude+0.0000001}
    for (const point of [view.pin,drift]) {
      const still=movedPin(view,point)
      assert.equal(still,view)
      assert.equal(matchReading(still,'RS',{...result,...view.pin}),null)
      assert.equal(confirmPin(still,false,''),'CITY')
    }
    assert.ok(movedPin(view,{...view.pin,latitude:view.pin.latitude+0.0002}).provided)
    assert.ok(movedPin(view,view.pin,true).provided)
  }
})

test('a moved settlement requires another reading or an explicit place, not its nearby city by default',()=>{
  const view=startingPin('Futog','RS',false,null)!
  const pin={latitude:45.24168,longitude:19.70634}
  const pending=movedPin(view,pin)
  assert.equal(confirmPin(pending,false,''),'CITY')
  assert.equal(pending.suggested?.territoryId,'rs:n:802883')
  assert.equal(pinTitle(pending,'sr-Latn'),undefined)
  assert.equal(manualSearchMode(pending),'assign')
  const result=choicesFor('Футог','RS',true)[0]!
  assert.equal(result.place.id,ns)
  const selected=associateCity(pending,result.place,result.settlement)
  const point=confirmPin(selected,false,'')
  assert.ok(typeof point==='object')
  assert.deepEqual(point,{...pin,placeId:ns,confirmed:true,city:'Novi Sad',area:'Futog',manualTerritoryId:'rs:n:802883'})
  assert.equal(pointName('Novi Sad',point,'sr-Cyrl'),'Футог, Нови Сад')
  assert.equal(settlementById(point.manualTerritoryId,'gn:783920'),undefined)
  assert.equal(samePin(point,{...point,manualTerritoryId:undefined}),false)
  const lost=startingPin('Novi Sad','RS',false,point)!
  assert.equal(pinTitle(lost,'sr-Latn'),'Futog, Novi Sad')
  assert.deepEqual(confirmPin(lost,false,''),point)
  const edit=movedPin(lost,{...pin,latitude:45.244})
  assert.equal(confirmPin(edit,false,''),'CITY')
  const wider=confirmPin(associateCity(edit,result.place),false,'')
  assert.deepEqual(wider,{...edit.pin,confirmed:true,placeId:ns})
  const verified=matchReading(edit,'RS',{...edit.pin,placeId:ns,city:'Novi Sad',area:'Veternik',
    label:'Novi Sad, Veternik',resolutionId:'new-reading'})!
  assert.deepEqual(confirmPin(verified,false,''),{...edit.pin,confirmed:true,placeId:ns,
    city:'Novi Sad',area:'Veternik',resolutionId:'new-reading'})
  assert.equal(confirmPin(movedPin(verified,pin),false,''),'CITY')
  assert.equal(confirmPin(associateCity(edit,placeById('gn:783920')!,result.settlement),false,''),'CITY')
  const worker=confirmPin(movedPin(view,pin,false,true),true,'')
  assert.deepEqual(worker,{...pin,confirmed:true,placeId:ns})
})
