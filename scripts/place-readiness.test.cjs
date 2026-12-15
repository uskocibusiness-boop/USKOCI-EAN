'use strict';
// Owner, 06.12.2026: ONE definition of how far a task's place is known, shared by the app's map and the NEED Edge function.
// Every kind of geography from the owner's list; the city is a camera hint, never a point; only the person confirms a point.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {createHarness}=require('./ux-component-harness.cjs');
const root=path.join(__dirname,'..');
const m=createHarness({}).load('src/contracts/placeReadiness.ts');
const v=(geography,exactAddress=null)=>({geography,exactAddress});
const city=c=>({city:c,label:c});

test('a city is context, a closer place is a place: street, part of the city, object, village, "bilo gde"',()=>{
  const g=start=>({mode:'STATIONARY',start});
  assert.equal(m.slotNeedsCloserPlace('start',v(g(city('Novi Sad')))),true);
  assert.equal(m.slotNeedsCloserPlace('start',v(g({city:'Novi Sad',area:'Liman'}))),false,'part of the city');
  assert.equal(m.slotNeedsCloserPlace('start',v(g({city:'Novi Sad',label:'Spens'}))),false,'object');
  assert.equal(m.slotNeedsCloserPlace('start',v(g(city('Kalenić')),'selo Kalenić')),false,'a village named as the place');
  assert.equal(m.slotNeedsCloserPlace('start',v(g({city:'Niš',label:'ovde'}))),true,'"ovde" is not a place');
  assert.equal(m.slotNeedsCloserPlace('start',v(g({city:'Нови Сад',label:'Нови Сад'}))),true,'Cyrillic city alone');
  assert.equal(m.slotNeedsCloserPlace('serviceArea',v({mode:'AREA_BASED',serviceArea:city('Novi Sad')})),false,'an area needs an area, not a street');
});

test('city-only stationary and route maps open before unrelated draft facts are known',()=>{
  const route=(start,end)=>({mode:'POINT_TO_POINT',start,end});
  const cases=[
    ['stationary, city only',v({mode:'STATIONARY',start:city('Novi Sad')}),true],
    ['stationary, part of the city',v({mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman'}}),true],
    ['route, both only cities (pljeskavica)',v(route(city('Niš'),city('Novi Sad'))),true],
    ['route, closer start',v(route({city:'Niš',label:'Kalča'},city('Novi Sad'))),true],
    ['route, closer end',v(route(city('Niš'),{city:'Novi Sad',area:'Liman'})),true],
    ['several stops',v({mode:'MULTI_STOP',start:city('Beograd'),waypoints:[city('Novi Sad')],end:city('Subotica')}),true],
    ['area',v({mode:'AREA_BASED',serviceArea:city('Novi Sad')}),true],
    ['remote',v({mode:'REMOTE'}),false],
    ['nothing yet',v(null),false],
  ];
  for(const [name,value,opens] of cases){
    assert.equal(m.mapCanOpen(value),opens,name);
    assert.deepEqual(m.confirmedSlots(value.geography,null),[],name+' never invents a confirmed point');
  }
});

test('the AI gets route labels, map guidance and no private address or coordinates',()=>{
  const pljeskavica=v({mode:'POINT_TO_POINT',start:city('Niš'),end:city('Novi Sad')});
  const early=m.placeStateForAi(pljeskavica);
  assert.match(early,/polazište: Niš/);assert.match(early,/odredište: Novi Sad/);
  assert.match(early,/Grad je dovoljan za mapu/);
  assert.match(early,/Tačne tačke označava i potvrđuje korisnik/);
  assert.match(m.placeStateForAi(v({mode:'REMOTE'})),/na daljinu; fizička lokacija nije potrebna/);
  // A private street address is a search seed for the app, not words for the model.
  assert.doesNotMatch(m.placeStateForAi(v({mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman'}},'Bulevar 12')),/Bulevar/);
  // Confirmed slots are read without the coordinates; a slot of another geography does not count.
  const resolved={points:[{slot:'start',lat:45,lng:19},{slot:'waypoints/3'}]};
  assert.deepEqual(m.confirmedSlots(pljeskavica.geography,resolved),['start']);
});

test('one copy: the app and the Edge function read the same file',()=>{
  const read=f=>fs.readFileSync(path.join(root,f),'utf8');
  assert.match(read('src/ui/location/placeText.ts'),/export \{ exactAddressForSlot, normalizedPlaceText, slotIsCityOnly, slotNeedsCloserPlace, slotSeed \} from '..\/..\/contracts\/placeReadiness'/);
  assert.match(read('supabase/functions/uskoci-ai-interview/index.ts'),/from '..\/..\/..\/src\/contracts\/placeReadiness\.ts'/);
  assert.doesNotMatch(read('supabase/functions/uskoci-ai-interview/index.ts'),/const closerThanCity|const placeholder = \(hint/,'no second copy in the Edge');
  // Runtime-import-free, so Deno loads it.
  assert.doesNotMatch(read('src/contracts/placeReadiness.ts'),/^import (?!type )/m);
});
