'use strict';
// WI-20: a saved service reads ON_SITE, REMOTE and BOTH differently, and only from confirmed modes.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');
const {savedServiceScope,savedServiceScopeText,decodeWorkerSavedServices}=createHarness().load('src/contracts/workerSavedServices.ts');
const svc=(...modes)=>({service:'Moleraj',status:'CONFIRMED',modes:modes.map(([mode,status])=>({mode,status,handoff:null}))});

test('three confirmed scopes, three different spoken texts',()=>{
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'])),'ON_SITE');
 assert.equal(savedServiceScope(svc(['REMOTE','CONFIRMED'])),'REMOTE');
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'],['REMOTE','CONFIRMED'])),'BOTH');
 const texts=['ON_SITE','REMOTE','BOTH'].map(k=>savedServiceScopeText[k]);
 assert.equal(new Set(texts).size,3);
});
test('an unconfirmed or pending second mode never shows as BOTH; no confirmed mode -> no scope',()=>{
 assert.equal(savedServiceScope(svc(['ON_SITE','CONFIRMED'],['REMOTE','PENDING'])),'ON_SITE');
 assert.equal(savedServiceScope(svc(['ON_SITE','UNCONFIRMED'],['REMOTE','CONFIRMED'])),'REMOTE');
 assert.equal(savedServiceScope(svc(['REMOTE','PENDING'])),null);
 assert.equal(savedServiceScope(undefined),null);
});
test('decoded server rows feed the same mapper',()=>{
 const rows=decodeWorkerSavedServices([{service:'Lektura',status:'CONFIRMED',modes:[
  {mode:'ON_SITE',status:'CONFIRMED',handoff:null},{mode:'REMOTE',status:'CONFIRMED',handoff:null}]}]);
 assert.equal(savedServiceScope(rows[0]),'BOTH');
});
test('the saved card pill speaks the mapped scope and marks BOTH visibly',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/workerProfile/WorkerProfileSaved.tsx'),'utf8');
 assert.match(src,/const scope = savedServiceScope\(detail\)/);
 assert.match(src,/accessibilityLabel=\{`\$\{skill\}\$\{scope \? `, \$\{savedServiceScopeText\[scope\]\}` : ''\}/);
 assert.match(src,/scope === 'BOTH' \? <T testID="worker-saved-service-scope"/);
 assert.doesNotMatch(src,/modes\.every\(mode => mode\.mode === 'REMOTE'\)/,'remote-only must not count unconfirmed modes');
});
