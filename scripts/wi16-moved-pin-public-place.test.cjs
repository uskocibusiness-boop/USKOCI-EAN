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
 const body=src.slice(src.indexOf('onConfirm={point => {'),src.indexOf('}} /> : null}',src.indexOf('onConfirm={point => {')));
 assert.match(body,/movedPointNeedsPlaceCheck\(base\.geography, restored\?\.points \?\? \[\], point\)/);
 assert.match(body,/confirmation\.ask\(\{ title: 'Da li je mesto isto\?'/);
 assert.match(body,/onConfirm: \(\) => acceptPoint\.current\(point\)/);
 assert.match(body,/onCancel: \(\) => \{ if \(alive\.current && ownsReview\(\)\) onEditInConversation\?\.\(\); \}/);
 assert.doesNotMatch(body,/point\.address|point\.origin/,'the public-place question never uses a private address or unverified geocoder label');
});
