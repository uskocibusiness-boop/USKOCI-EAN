import assert from 'node:assert/strict'
import test from 'node:test'
import { rsBelgrade } from '../../supabase/functions/_shared/places/administration.ts'
import { placeById } from '../../src/places/index.ts'
import { neighborhoods } from '../../src/places/anchor.ts'
import { rsSettlementViews } from '../../src/places/rs-settlement-views.ts'
import { confirmPin, movedPin, startingPin } from '../../src/interview/geo.ts'
import { automaticStop, neighborhood, routeOffer } from '../../src/interview/point-flow.ts'
import type { Draft } from '../../src/interview/models.ts'

function make(label:string):Draft {
  return {id:'sample',role:'NEED',market:'RS',stage:'ASK',version:1,updatedAt:'',resultId:null,
    facts:{services:[{id:'test',label:'Test',modes:['ON_SITE']}],locations:[label]},
    missing:['address'],mediaIds:[],points:[],pointHints:[],baseProfileVersion:null,
    turns:[{requestId:'a',text:'Test',state:'DONE',reply:'Test?',at:''}]}
}

function offered(label:string) {
  const d=make(label)
  assert.equal(neighborhood(d,0),true,label)
  assert.ok(routeOffer(d,'a',false),label)
  assert.equal(automaticStop(d,[null]),0,label)
  const view=startingPin(label,'RS',false,null)
  assert.ok(view,label)
  assert.equal(view.provided,false,label)
  assert.equal(view.receipt,undefined,label)
  assert.equal(confirmPin(view,false,''),'CITY',label)
  assert.equal(movedPin(view,view.pin),view,label)
  assert.deepEqual(d.points,[])
  return view
}

test('all known Belgrade municipalities with their city and all prior districts remain unconfirmed views',()=>{
  for(const id of rsBelgrade.values()) {
    const child=placeById('gn:'+id)!
    const parent=placeById(child.parent!)!
    const view=offered(child.name+', '+parent.name)
    assert.equal(view.place?.id,child.id)
    assert.deepEqual(view.pin,{latitude:child.latitude,longitude:child.longitude})
  }
  for(const label of ['Zemun','Врачар','na Vračaru','u Zemunu','Нови Београд','Zemun (Beograd)','Врачар, Београд, Србија'])
    assert.ok(offered(label).place?.parent,label)
  for(const n of neighborhoods)for(const label of [n.label,...n.aliases])
    assert.equal(offered(label).district?.label,n.label,label)
})

test('qualified settlement uses its registered view and requires another deliberate action',()=>{
  for(const label of ['Bukovac, Novi Sad','Буковац (Нови Сад)','Bukovac, Novi Sad, Srbija',
    'Barajevo, Barajevo','Futog, Grad Novi Sad','Велико Село (Палилула (Београд))']){
    const view=offered(label)
    assert.ok(view.settlement?.territoryId,label)
    assert.deepEqual([view.pin.latitude,view.pin.longitude],rsSettlementViews[view.settlement.code])
    const moved=movedPin(view,{...view.pin,longitude:view.pin.longitude+0.001})
    assert.equal(moved.provided,true)
    assert.equal(moved.suggested?.code,view.settlement.code)
    assert.equal(moved.receipt,undefined)
    assert.equal(confirmPin(moved,false,''),'CITY')
  }
})

test('no unqualified settlement, administrative seat, wrong parent, conflicting label or free text can supply a new local view',()=>{
  for(const label of ['Novi Sad','Beograd','Apatin, Apatin','Novi Sad, Novi Sad','Niš','Arilje','Bela Palanka',
      'Barajevo','Futog','Futog, Srbija','Bukovac','Palilula','na Paliluli','Rakovica','Lazarevac','Mladenovac',
      'Zemun, Zemun','Zemun, Novi Sad','Vračar, Niš','Bukovac, Zemun','Futog, Beograd','Bukovac, Novi Sad)',
      'Ulica 17, Novi Sad','Primer ulica, Zemun','Zemun 8','Zemun ١','Zemun, Beograd)','Vračar i Zemun','Zemun, Beograd, Vračar','']){
    const d=make(label)
    assert.equal(neighborhood(d,0),false,label)
    assert.equal(automaticStop(d,[null]),undefined,label)
    assert.equal(routeOffer(d,'a',false),undefined,label)
  }
  const d=make('Novi Sad')
  d.turns[0]!.text='Zemun'
  d.facts.mapRequest={turnId:'a',queries:['Zemun'],suggestions:['several']}
  assert.equal(automaticStop(d,[null]),undefined)
  assert.equal(neighborhood({...make('Zemun'),market:'HR'},0),false)
})

test('expired proposals, existing points and the first unresolved stop keep precedence',()=>{
  const d=make('Zemun')
  d.facts.mapRequest={turnId:'a',queries:['Test'],suggestions:['missing'],expiresAt:1}
  assert.equal(automaticStop(d,[null]),undefined)
  assert.equal(routeOffer(d,'a',true),undefined)
  delete d.facts.mapRequest
  d.facts.locations=['Novi Sad','Zemun']
  assert.equal(automaticStop(d,[null,null]),undefined)
  const pin={placeId:'gn:3194360',latitude:45.26,longitude:19.82,confirmed:true as const}
  assert.equal(automaticStop(d,[pin,null]),1)
  assert.equal(automaticStop(d,[pin,pin]),undefined)
  assert.equal(startingPin('Zemun','RS',false,pin)?.place?.id,pin.placeId)
})
