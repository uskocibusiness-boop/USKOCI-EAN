'use strict';
// WI-16 (FA-072): a moved pin cannot be saved next to a public place it may contradict without the owner's confirmation;
// the private address never enters the public text.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');
const {publicPlaceText,movedPointNeedsPlaceCheck}=createHarness().load('src/ui/location/publicPlaceCheck.ts');
const P=(slot,lat,lng,address)=>({slot,latitudeE6:lat,longitudeE6:lng,origin:{kind:'MANUAL_PIN'},...(address?{address}:{})});
const stationary={mode:'STATIONARY',start:{area:'Detelinara',city:'Novi Sad'}};

test('Detelinara -> Liman manual move asks about the public place, without the private street',()=>{
 const saved=[P('start',45260000,19810000,'Privatna 1')];
 const place=movedPointNeedsPlaceCheck(stationary,saved,P('start',45240000,19850000,'Bulevar Despota Stefana 7'));
 assert.equal(place,'Detelinara, Novi Sad');
 assert.doesNotMatch(place,/Privatna|Bulevar|\d/);
});
test('first placement also checks the public place; unchanged saved coordinates do not',()=>{
 assert.equal(movedPointNeedsPlaceCheck(stationary,[],P('start',1,2,'Novo naselje, Novi Sad')),'Detelinara, Novi Sad');
 assert.equal(movedPointNeedsPlaceCheck(stationary,[P('start',1,2,'A')],P('start',1,2,'B')),null);
});
test('A->B: only the moved slot is checked, with that slot\'s public place',()=>{
 const route={mode:'POINT_TO_POINT',start:{city:'Novi Sad'},end:{area:'Zemun',city:'Beograd'}};
 const saved=[P('start',1,1),P('end',2,2)];
 assert.equal(movedPointNeedsPlaceCheck(route,saved,P('end',3,3)),'Zemun, Beograd');
 assert.equal(movedPointNeedsPlaceCheck(route,saved,P('start',1,1)),null);
 assert.equal(publicPlaceText({mode:'POINT_TO_POINT',waypoints:[{label:'Usput'}]},'waypoints/0'),'Usput');
});
test('REMOTE has no public place and no question; no geocoder text is ever used',()=>{
 assert.equal(publicPlaceText({mode:'REMOTE'},'start'),null);
 assert.equal(movedPointNeedsPlaceCheck({mode:'REMOTE'},[P('start',1,1)],P('start',2,2)),null);
 const moved={...P('start',2,2),origin:{kind:'PROVIDER_CANDIDATE',providerHint:'Liman 3, Novi Sad',candidateHint:'Liman'}};
 assert.equal(movedPointNeedsPlaceCheck(stationary,[P('start',1,1)],moved),'Detelinara, Novi Sad','the public place is the signed one, never the hint');
});
test('the point editor asks before saving a moved pin and saves nothing on "Ne"',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/location/ConversationPointAsk.tsx'),'utf8');
 const body=src.slice(src.indexOf('const confirm = (point'),src.indexOf('const select = (slot'));
 const check=body.indexOf('movedPointNeedsPlaceCheck(geography, baseline.current, point)');
 const ask=body.indexOf('confirmation.ask(');
 assert.ok(check>0&&ask>check&&body.indexOf('if (!place) { save(); return; }')>check);
 assert.match(body,/onConfirm: \(\) => \{ if \(canAct\(\)\) save\(\); \}/);
 const cancel=body.slice(body.indexOf('onCancel:'));
 assert.doesNotMatch(cancel,/save\(|commit\(/,'"Ne" never saves');
 assert.doesNotMatch(body.slice(ask),/\.address/,'the question never shows the private address');
});
test('the final review map asks about the same public place before accepting its first or moved pin',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/location/NeedLocationForm.tsx'),'utf8');
 const body=src.slice(src.indexOf('onConfirm={(point, pinPlace) => {'),src.indexOf('}} /> : null}',src.indexOf('onConfirm={(point, pinPlace) => {')));
 assert.match(body,/movedPointNeedsPlaceCheck\(geography, restored\?\.points \?\? \[\], point\)/);
 assert.match(body,/confirmation\.ask\(\{ title: 'Da li je mesto isto\?'/);
 assert.match(body,/onConfirm: \(\) => acceptPoint\.current\(point\)/);
 assert.match(body,/onCancel: \(\) => \{ if \(alive\.current && ownsReview\(\)\) onEditInConversation\?\.\(\); \}/);
 assert.doesNotMatch(body,/point\.address|point\.origin/,'the public-place question never uses a private address or unverified geocoder label');
 assert.match(body,/if \(pinPlace\) \{ acceptPoint\.current\(point, geographyWithPinPlace\(geography, point\.slot, pinPlace\) \?\? undefined\); return; \}/);
 const form=src.slice(src.indexOf('const submit = () =>'));
 assert.match(form,/geography: savedGeography, resolvedLocation: \{ version: 1,\n\s+binding: \{ taskCountryCode: country, geography: savedGeography,/);
});

// WI-16/FA-072 (owner, 09.12.2026, Dopuna 3 tačka 9): the provider's structured locality of a moved pin replaces the
// public place of that slot in the same confirmed save; never parsed from the address; without it the person is asked.
const {geographyWithPinPlace}=createHarness().load('src/ui/location/publicPlaceCheck.ts');
test('Grbavica -> pin on Novo naselje: the slot public place becomes the provider locality, no street or number',()=>{
 const next=geographyWithPinPlace({mode:'STATIONARY',start:{area:'Grbavica',city:'Novi Sad',label:'kod pijace na Grbavici'}},'start',{city:'Novi Sad',area:'Novo naselje'});
 assert.deepEqual(next,{mode:'STATIONARY',start:{city:'Novi Sad',area:'Novo naselje'}},'the old label with the old place is not kept');
 assert.equal(geographyWithPinPlace(stationary,'start',{city:'novi sad',area:'DETELINARA'}),null,'same place: nothing changes');
});
test('without a reliable neighbourhood the old one is dropped, never kept beside a pin elsewhere',()=>{
 assert.deepEqual(geographyWithPinPlace(stationary,'start',{city:'Novi Sad'}),{mode:'STATIONARY',start:{city:'Novi Sad'}});
});
test('A->B, stops and area: only the moved slot changes; REMOTE never',()=>{
 const route={mode:'POINT_TO_POINT',start:{city:'Novi Sad',area:'Liman'},end:{area:'Zemun',city:'Beograd'}};
 assert.deepEqual(geographyWithPinPlace(route,'end',{city:'Beograd',area:'Vračar'}),{...route,end:{city:'Beograd',area:'Vračar'}});
 const stops={mode:'MULTI_STOP',start:{city:'Niš'},waypoints:[{city:'Niš',area:'Pantelej'},{city:'Niš',area:'Palilula'}],end:{city:'Niš'}};
 const moved=geographyWithPinPlace(stops,'waypoints/1',{city:'Niš',area:'Medijana'});
 assert.deepEqual(moved.waypoints,[{city:'Niš',area:'Pantelej'},{city:'Niš',area:'Medijana'}]);
 assert.deepEqual(stops.waypoints[1],{city:'Niš',area:'Palilula'},'input is not mutated');
 assert.deepEqual(geographyWithPinPlace({mode:'AREA_BASED',serviceArea:{city:'Subotica'}},'serviceArea',{city:'Palić'}),{mode:'AREA_BASED',serviceArea:{city:'Palić'}});
 assert.equal(geographyWithPinPlace({mode:'REMOTE'},'start',{city:'Novi Sad'}),null);
});
test('the conversation point sheet saves the pin place in the same confirmed save, and asks only without it',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/location/ConversationPointAsk.tsx'),'utf8');
 const body=src.slice(src.indexOf('const confirm = (point'),src.indexOf('const select = (slot'));
 const pin=body.indexOf('if (pinPlace && geography) { save(geographyWithPinPlace(geography, point.slot, pinPlace) ?? undefined); return; }');
 assert.ok(pin>body.indexOf('if (!place) { save(); return; }')&&pin<body.indexOf('confirmation.ask('));
 const commit=src.slice(src.indexOf('const commit = useCallback'),src.indexOf('const confirm = (point'));
 assert.match(commit,/geography: geographyToSave,[\s\S]*binding: \{ taskCountryCode, geography: geographyToSave,/,'public place and private binding stay one value');
});
test('the place is known only for the exact pin it was computed for',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/location/LocationPointEditor.tsx'),'utf8');
 assert.match(src,/const place = reversed && reversed\.latitude === position\.latitude && reversed\.longitude === position\.longitude \? reversed\.place : undefined;/);
 assert.match(src,/retireSearch\(\); setCorrectionOpen\(false\); setReversed\(null\);/,'a newly dragged pin forgets the previous place');
});
test('the location search Edge reads the locality from structured address parts, only for reverse',()=>{
 const ts=require('typescript');
 const src=fs.readFileSync(path.join(ROOT,'supabase/functions/uskoci-location-search/index.ts'),'utf8');
 const pick=name=>src.slice(src.indexOf(`function ${name}(`),src.indexOf('\n}\n',src.indexOf(`function ${name}(`))+2);
 const js=ts.transpileModule(pick('locationText')+pick('reversePlace')+'return reversePlace;',{compilerOptions:{target:ts.ScriptTarget.ES2022}}).outputText;
 const reversePlace=new Function(js)();
 assert.deepEqual(reversePlace({road:'Bulevar oslobođenja',house_number:'7',suburb:'Novo naselje',city:'Novi Sad',city_district:'Gradska opština Novi Sad'}),{city:'Novi Sad',area:'Novo naselje'});
 assert.deepEqual(reversePlace({town:'Inđija',road:'Glavna'}),{city:'Inđija'},'no neighbourhood is guessed from the street');
 assert.equal(reversePlace({road:'Neka ulica',county:'Južnobački okrug'}),undefined,'no city: no place');
 assert.match(src,/normalizationReason = reason; coordinateReason = coordinate \?\? null;\n      \}, reverse\);/);
});
test('the app resolver admits a bounded place only on reverse and rejects a malformed one',async()=>{
 const {createConfiguredLocationResolver}=createHarness().load('src/data/configuredLocationResolver.ts');
 const config={endpoint:'https://example.test/functions/v1/uskoci-location-search',providerHint:'locationiq'};
 const row=extra=>({label:'Bulevar 7, Novo naselje, Novi Sad',countryCode:'RS',position:{latitude:45.25,longitude:19.8},providerHint:'locationiq',candidateId:'1',...extra});
 const resolver=body=>createConfiguredLocationResolver(config,async()=>({ok:true,redirected:false,status:200,json:async()=>body}));
 const reverse=r=>r.reverse({position:{latitude:45.25,longitude:19.8},countryCode:'RS',scopeKey:'k'});
 const ok=await reverse(resolver({candidates:[row({place:{city:'Novi Sad',area:'Novo naselje'}})]}));
 assert.deepEqual(ok.candidates[0].place,{city:'Novi Sad',area:'Novo naselje'});
 assert.equal((await reverse(resolver({candidates:[row({place:{city:'Novi Sad',extra:'x'}})]}))).status,'UNAVAILABLE');
 assert.equal((await reverse(resolver({candidates:[row({place:{area:'Novo naselje'}})]}))).status,'UNAVAILABLE');
 const search=await resolver({candidates:[row({place:{city:'Novi Sad'}})]}).search({text:'Bulevar 7',countryCode:'RS',scopeKey:'k'});
 assert.equal(search.status,'UNAVAILABLE','a forward search never carries a place');
 assert.equal((await reverse(resolver({candidates:[row()]}))).candidates[0].place,undefined);
});
