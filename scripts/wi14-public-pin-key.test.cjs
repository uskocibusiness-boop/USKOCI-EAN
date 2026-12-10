'use strict';
// WI-14 / FA-094: every public point key the app writes for the 0.002° grid is read back; nothing finer is accepted.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createHarness}=require('./ux-component-harness.cjs');
const h=createHarness({'src/data/needClientService.ts':{readPublicNeedDetail:async()=>null}});
const {discoveryV1PointMembersScope:scope}=h.load('src/data/discoveryV1MarketplaceAdapter.ts');
const {pointKey}=h.load('src/data/marketplaceView.ts');

test('valid public keys with 0 to 3 decimals and negatives round-trip',()=>{
 for(const point of [{lat:45,lng:19},{lat:45.25,lng:19.84},{lat:45.254,lng:19.842},{lat:-33.868,lng:151.208},{lat:45.2,lng:-0.002}]){
  const key=pointKey(point);
  assert.deepEqual(scope(key),{kind:'POINT_MEMBERS',point},key);
 }
});
test('the old two-decimal form of the retired 0.01° grid still reads',()=>{
 assert.deepEqual(scope('45.26,19.84').point,{lat:45.26,lng:19.84});
});
test('malformed, off-grid, finer than the public grid, out of range or non-canonical keys are refused',()=>{
 for(const key of ['','45.2541,19.842','45.253,19.842','45.250,19.840','045.25,19.84','45.25, 19.84','91,19','45,181','NaN,1','45.25;19.84','+45,19','45.,19'])
  assert.throws(()=>scope(key),/DISCOVERY_V1_VIEW_PIN_INVALID/,key);
});

test('sign-out erasure also removes the account\'s confirmed Zadaci map place (no private place left for the next account)',()=>{
 const fs=require('node:fs'),path=require('node:path'),{ROOT}=require('./ux-component-harness.cjs');
 const erasure=fs.readFileSync(path.join(ROOT,'src/data/agreementOutboxStorage.ts'),'utf8');
 assert.match(erasure,/`uskoci\.zadaci\.confirmed-map-place\.v1\.\$\{accountId\}`/);
 const {confirmedDiscoveryMapPlaceKey}=createHarness({'@react-native-async-storage/async-storage':{default:{}}}).load('src/data/confirmedDiscoveryMapPlace.ts');
 assert.equal(confirmedDiscoveryMapPlaceKey('A'),'uskoci.zadaci.confirmed-map-place.v1.A','the erased prefix is the real key');
});
