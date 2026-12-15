'use strict';
// WI-16 (FA-072): a moved pin cannot be saved next to a public place it may contradict without the owner's confirmation;
// the private address never enters the public text.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');
const {publicPlaceText,movedPointNeedsPlaceCheck,confirmedAddressChanged}=createHarness().load('src/ui/location/publicPlaceCheck.ts');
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
 assert.match(body,/holdDeclinedPoint\(`\$\{review\.accountId\}:\$\{session\.accountRevision\}:\$\{review\.conversationId\}`, point\)/,
   'a declined pin remains available to the same conversation for correction');
 assert.match(body,/onEditInConversation\?\.\(\)/);
 assert.doesNotMatch(body,/point\.address|point\.origin/,'the public-place question never uses a private address or unverified geocoder label');
 assert.match(body,/if \(pinPlace\) \{ acceptPoint\.current\(point, geographyWithPinPlace\(geography, point\.slot, pinPlace\) \?\? undefined\); return; \}/);
 const form=src.slice(src.indexOf('const submit = () =>'));
 assert.match(form,/geography: savedGeography, exactAddress, resolvedLocation: \{ version: 1,\n\s+binding: \{ taskCountryCode: country, geography: savedGeography, exactAddress \}/);
});

// WI-16/FA-072 (owner, 09.12.2026, Dopuna 3 tačka 9): the provider's structured locality of a moved pin replaces the
// public place of that slot in the same confirmed save; never parsed from the address; without it the person is asked.
const {geographyWithPinPlace}=createHarness().load('src/ui/location/publicPlaceCheck.ts');
const {ownerPlace,confirmedPlaceEntries}=createHarness().load('src/ui/location/placeText.ts');
test('a confirmed manual pin without a street still shows its new public locality in the conversation',()=>{
 const moved=geographyWithPinPlace({mode:'STATIONARY',start:{city:'Novi Sad',area:'Grbavica',label:'kod stare pijace'}},
   'start',{city:'Novi Sad',area:'Novo naselje'});
 const point=P('start',45260000,19810000);
 const displayed=ownerPlace('start',{geography:moved,exactAddress:null,points:[point]});
 assert.equal(displayed.text,'Novo naselje, Novi Sad');
 assert.equal(displayed.source,'MAP','no unverified street is claimed');
 assert.equal(confirmedPlaceEntries([point],{geography:moved,exactAddress:null})[0].spoken,
   'Potvrđeno mesto: Novo naselje, Novi Sad');
 assert.doesNotMatch(displayed.text,/Grbavica|pijace/);
 assert.equal(ownerPlace('start',{geography:{mode:'STATIONARY',start:{label:'kod stare pijace'}},
   exactAddress:null,points:[point]}).text,'Tačka na mapi','a landmark alone is not certified by the pin');
});
test('Grbavica -> pin on Novo naselje: the slot public place becomes the provider locality, no street or number',()=>{
 const next=geographyWithPinPlace({mode:'STATIONARY',start:{area:'Grbavica',city:'Novi Sad',label:'kod pijace na Grbavici'}},'start',{city:'Novi Sad',area:'Novo naselje'});
 assert.deepEqual(next,{mode:'STATIONARY',start:{city:'Novi Sad',area:'Novo naselje'}},'the old label with the old place is not kept');
 assert.equal(geographyWithPinPlace(stationary,'start',{city:'novi sad',area:'DETELINARA'}),null,'same place: nothing changes');
});
test('a moved pin in the same locality drops a label attached to the old point',()=>{
 const before={mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman',label:'kod stare zgrade'}};
 const next=geographyWithPinPlace(before,'start',{city:'Novi Sad',area:'Liman'});
 assert.deepEqual(next,{mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman'}});
 assert.equal(before.start.label,'kod stare zgrade','the source review is not mutated');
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
 assert.match(src,/setAddress\(shown\); setReversed\(null\);[\s\S]*?void lookupAddress\(matchingCandidate\.position, false\);/,
   'the first provider proposal obtains its locality from reverse geocoding');
 assert.match(src,/void lookupAddress\(candidate\.position, false\);/,
   'a selected provider proposal obtains its locality from reverse geocoding');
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

// Dopuna 5, tačka 3: the final review map + immediate publish, without another message to Gemini.
const {pinOnlyLocationChange}=createHarness().load('src/ui/location/publicPlaceCheck.ts');
const loc=(geography,points,exactAddress='Bulevar 1')=>({taskCountryCode:'RS',geography,exactAddress,accessNotes:null,resolvedLocation:points?{points}:null});
test('final review accepts exactly what a moved pin changes',()=>{
 const before=loc({mode:'STATIONARY',start:{city:'Novi Sad',area:'Grbavica'}},[P('start',1,1)]);
 const after=loc({mode:'STATIONARY',start:{city:'Novi Sad',area:'Novo naselje'}},[P('start',2,2,'Kisačka 3')],'Kisačka 3');
 assert.equal(pinOnlyLocationChange(before,after),true);
 assert.equal(pinOnlyLocationChange(before,{...after,resolvedLocation:{points:[P('start',1,1)]}}),false,'no moved pin: no place change');
 assert.equal(pinOnlyLocationChange(before,loc({mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman',label:'kod Štranda'}},[P('start',2,2)])),false,'a free-text label is not a provider place');
 assert.equal(pinOnlyLocationChange(before,loc({mode:'AREA_BASED',serviceArea:{city:'Novi Sad'}},[P('serviceArea',2,2)])),false,'mode stays the conversation\'s');
 assert.equal(pinOnlyLocationChange(before,{...before,accessNotes:'Interfon 4'}),false);
 assert.equal(pinOnlyLocationChange(before,before),true,'unchanged location still confirms points');
 const labelled=loc({mode:'STATIONARY',start:{city:'Novi Sad',area:'Liman',label:'kod stare zgrade'}},[P('start',1,1)]);
 const sameLocality=geographyWithPinPlace(labelled.geography,'start',{city:'Novi Sad',area:'Liman'});
 assert.equal(pinOnlyLocationChange(labelled,loc(sameLocality,[P('start',2,2,'Nova adresa 2')],'Nova adresa 2')),true,
   'the review accepts removal of an old pin label when the public locality itself stays the same');
});
test('A->B: one moved end changes only its place; the private address of a route is not replaced',()=>{
 const route={mode:'POINT_TO_POINT',start:{city:'Novi Sad',area:'Liman'},end:{city:'Beograd',area:'Zemun'}};
 const before=loc(route,[P('start',1,1),P('end',2,2)],null);
 assert.equal(pinOnlyLocationChange(before,loc({...route,end:{city:'Beograd',area:'Vračar'}},[P('start',1,1),P('end',3,3)],null)),true);
 assert.equal(pinOnlyLocationChange(before,loc({...route,start:{city:'Novi Sad',area:'Detelinara'}},[P('start',1,1),P('end',3,3)],null)),false,'the unmoved start keeps its place');
 assert.equal(pinOnlyLocationChange(before,loc({...route,end:{city:'Beograd',area:'Vračar'}},[P('start',1,1),P('end',3,3)],'X 1')),false);
});
test('correcting the address at the same confirmed pin updates only the worksite address',()=>{
 const beforePoint=P('start',45260000,19810000,'Stara ulica 1');
 const afterPoint=P('start',45260000,19810000,'Nova ulica 3');
 const before=loc(stationary,[beforePoint],'Stara ulica 1');
 const after=loc(stationary,[afterPoint],'Nova ulica 3');
 assert.equal(confirmedAddressChanged(beforePoint,afterPoint),true);
 assert.equal(confirmedAddressChanged(beforePoint,{...beforePoint,origin:{kind:'PROVIDER_CANDIDATE'}}),false,
   'changing point metadata alone cannot clear the confirmed address');
 assert.equal(pinOnlyLocationChange(before,after),true);
 assert.equal(pinOnlyLocationChange(before,{...after,exactAddress:'Nevezana adresa 8'}),false,
   'the exact address must be the newly confirmed point address');
 assert.equal(pinOnlyLocationChange(before,{...after,geography:{mode:'STATIONARY',start:{city:'Beograd'}}}),false,
   'an address-only correction cannot silently change the public place');
});
test('the review screen uses the pin rule and the review form saves the moved worksite address with the binding',()=>{
 const screen=fs.readFileSync(path.join(ROOT,'src/app/(app)/pregled-zadatka.tsx'),'utf8');
 assert.match(screen,/\|\| !pinOnlyLocationChange\(base, next\)\) return;/);
 assert.doesNotMatch(screen,/JSON\.stringify\(base\.geography\) !== JSON\.stringify\(next\.geography\)/);
 const form=fs.readFileSync(path.join(ROOT,'src/ui/location/NeedLocationForm.tsx'),'utf8');
 assert.match(form,/const startMoved = confirmedAddressChanged\(savedStart, start\);/);
 assert.match(form,/const exactAddress = savedGeography\.mode === 'STATIONARY' && startMoved \? start\?\.address\?\.trim\(\) \|\| null : review\.value\.exactAddress;/);
 assert.match(form,/binding: \{ taskCountryCode: country, geography: savedGeography, exactAddress \}/);
});
test('Gemini keeps the place out of the public title and description (one source: the public place)',()=>{
 const { interviewInstruction }=require('../supabase/functions/_shared/interviewInstructions.mjs');
 const src=interviewInstruction('NEED_SERVICE');
 assert.match(src,/Ne ponavljajte cenu, datum ili lokaciju koji se čuvaju u zasebnim poljima/);
 assert.match(src,/izostavite ponavljanje podataka koji imaju posebna polja i tačnu privatnu adresu/);
 assert.doesNotMatch(src,/Ulicu bez broja i grad smete navesti/);
});
