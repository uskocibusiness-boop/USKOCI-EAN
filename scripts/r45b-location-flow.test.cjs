'use strict';
// R45b location flow (WI-14/WI-16): Grbavica -> "ne, Novo naselje" -> map offered in time -> the declined pin is kept
// for re-confirmation -> the public place, the private lookup text and the map seed all follow the last correction.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');
const {staleExactAddressRealignment}=require('../supabase/functions/_shared/placeCorrection.mjs');
const harness=createHarness();
const check=harness.load('src/ui/location/publicPlaceCheck.ts');
const place=harness.load('src/ui/location/placeText.ts');
const read=p=>fs.readFileSync(path.join(ROOT,p),'utf8');
const geo=(area,city='Novi Sad',mode='STATIONARY')=>({mode,start:{city,area,label:area}});
const fact=(key,value)=>({fact_key:key,status:'PROPOSED',fact_value:value});
const geoProposal=value=>({key:'need.task_geography',value,displayValue:'x',confidence:0.92,evidence:'ne, Novo naselje'});
const P=(slot,lat,lng,address)=>({slot,latitudeE6:lat,longitudeE6:lng,origin:{kind:'MANUAL_PIN'},...(address?{address}:{})});

test('Grbavica -> Novo naselje: the stale private lookup text is realigned to the corrected place, with the user evidence',()=>{
 const out=staleExactAddressRealignment([geoProposal(geo('Novo naselje'))],
  [fact('need.task_geography',geo('Grbavica')),fact('need.exact_address','Grbavica, Novi Sad')]);
 assert.deepEqual(out,{key:'need.exact_address',value:'Novo naselje, Novi Sad',displayValue:'Novo naselje, Novi Sad',confidence:0.92,evidence:'ne, Novo naselje'});
 // The map seed then searches the corrected place, not Grbavica.
 const seed=place.slotSeed('start',{geography:geo('Novo naselje'),exactAddress:out.value});
 assert.match(seed,/^Novo naselje/); assert.doesNotMatch(seed,/Grbavic/i);
 assert.equal(check.publicPlaceText(geo('Novo naselje'),'start'),'Novo naselje, Novi Sad');
});
test('the stale private text without the guard really did send the map to the old place (regression shape)',()=>{
 assert.match(place.slotSeed('start',{geography:geo('Novo naselje'),exactAddress:'Grbavica, Novi Sad'}),/^Grbavica/);
});
test('no guessing: unchanged place, restated address, plain street, other city and non-stationary modes are untouched',()=>{
 const prior=[fact('need.task_geography',geo('Grbavica')),fact('need.exact_address','Grbavica, Novi Sad')];
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Grbavica'))],prior),null,'same place');
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Novo naselje')),{key:'need.exact_address',value:'Bulevar Evrope, Novi Sad'}],prior),null,'model restated it');
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Novo naselje'))],
  [fact('need.task_geography',geo('Grbavica')),fact('need.exact_address','Bulevar Evrope 5')]),null,'a street that does not name the old place is not contradicted');
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Zemun','Beograd'))],prior),null,'a city change is restated by the conversation');
 const route={mode:'POINT_TO_POINT',start:{city:'Novi Sad',area:'Liman'},end:{city:'Novi Sad',area:'Grbavica'}};
 assert.equal(staleExactAddressRealignment([geoProposal(route)],prior),null,'A->B keeps both stops; no single private text is rewritten');
 assert.equal(staleExactAddressRealignment([geoProposal({mode:'REMOTE'})],prior),null,'REMOTE has no address');
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Novo naselje'))],[fact('need.task_geography',geo('Grbavica'))]),null,'nothing private to realign');
 assert.equal(staleExactAddressRealignment([geoProposal(geo('Novo naselje'))],
  [fact('need.task_geography',geo('Grbavica')),fact('need.exact_address','Novo naselje 3, Grbavica')]),null,'text already names the new place');
});
test('the Edge turn applies the guard after public scrubbing, within the proposal limit, never for a rejected geography',()=>{
 const src=read('supabase/functions/uskoci-ai-interview/index.ts');
 assert.match(src,/import \{ staleExactAddressRealignment \} from '\.\.\/_shared\/placeCorrection\.mjs';/);
 const at=src.indexOf('staleExactAddressRealignment(guarded.proposals, activeFacts)');
 assert.ok(at>src.indexOf('guarded = scrubPublicTaskProposals(guarded).turn;'));
 const gate=src.slice(src.lastIndexOf('if (',at),at);
 assert.match(gate,/!guarded\.geographyRejected/); assert.match(gate,/guarded\.proposals\.length < maxProposals/);
});
test('"Ne, ispravite mesto" keeps the marked pin in memory only, per account/conversation/slot, and saves nothing',()=>{
 const scope='acc:1:conv',pin=P('start',45250000,19830000,'Privatna 7');
 assert.equal(check.heldDeclinedPoint(scope,'start'),undefined);
 check.holdDeclinedPoint(scope,pin);
 assert.equal(check.heldDeclinedPoint(scope,'start'),pin,'re-entry (remount) finds the same pin');
 assert.equal(check.heldDeclinedPoint('acc:2:conv','start'),undefined,'another account revision never sees it');
 assert.equal(check.heldDeclinedPoint(scope,'end'),undefined);
 check.holdDeclinedPoint('other:1:conv',P('start',1,1));
 check.releaseDeclinedPoints(scope);
 assert.equal(check.heldDeclinedPoint(scope,'start'),undefined,'a save releases it');
 assert.ok(check.heldDeclinedPoint('other:1:conv','start'),'other scopes are untouched');
 const src=read('src/ui/location/publicPlaceCheck.ts');
 assert.doesNotMatch(src,/AsyncStorage|SecureStore|localStorage|FileSystem/,'WI-15: never persisted');
 const ask=read('src/ui/location/ConversationPointAsk.tsx');
 const cancel=ask.slice(ask.indexOf('onCancel: () => { if (canAct()) { holdDeclinedPoint'));
 assert.match(cancel.slice(0,200),/holdDeclinedPoint\(holdScope, point\); view\.current = null; reportEditing\(false\); props\.onClose\(\);/);
 assert.match(ask,/releaseDeclinedPoints\(holdScope\);\n    const saved = result\.podatak\.review/,'released only after a confirmed save');
 assert.match(ask,/heldPoint=\{points\.some\(point => point\.slot === activeSlot\) \? undefined : heldDeclinedPoint\(holdScope, activeSlot\)\}/);
 assert.match(ask,/napišite u razgovoru tačno naselje/);
});
test('a held pin reopens unconfirmed: it seeds the map, blocks the automatic search, and still needs the place check',()=>{
 const src=read('src/ui/location/LocationPointEditor.tsx');
 assert.match(src,/const seed = point \?\? \(heldPoint && heldPoint\.slot === slot \? heldPoint : undefined\);/);
 assert.match(src,/const \[pending, setPending\] = useState\(!point && !!seed\);/);
 assert.match(src,/!focused \|\| disabled \|\| seed \|\| !searchText\.trim\(\)\) return;/);
 // Re-confirmation goes through the same public-place question against the corrected place.
 assert.equal(check.movedPointNeedsPlaceCheck(geo('Novo naselje'),[],P('start',45250000,19830000)),'Novo naselje, Novi Sad');
});
test('the map is offered once the place is clear; description, schedule and price no longer hold it back',()=>{
 const src=read('src/ui/v2/IntakePresentation.tsx');
 assert.doesNotMatch(src,/coreFactsReady/);
 assert.match(src,/const askOpen = !props\.roleSwitchPrompt && showPlace && \(placeComplete \? editingSavedPlace : addressReady && !pointAskHidden\);/);
 // The final card keeps its own readiness and is not opened by the map.
 assert.match(src,/const reviewContentReady = props\.canReview && !editingPlace;/);
 // A corrected place has a new identity, so a map put away for the old place comes back for the new one.
 assert.match(src,/const placeKey = `\$\{conversation\.conversationId\}:\$\{JSON\.stringify\(placeFacts\)\}`;/);
 assert.match(src,/const pointAskHidden = hiddenPlace === placeKey;/);
});
