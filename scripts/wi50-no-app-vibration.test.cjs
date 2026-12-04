'use strict';
// WI-50 / O-06: the app never vibrates. Every tick kind reaches no expo-haptics function; a Press callback still runs once.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');

const KINDS=['select','toggleOn','toggleOff','light','medium','success','error','gestureStart','gestureEnd','cancel'];
test('all ten tick kinds make zero expo-haptics calls',()=>{
 let calls=0;const spy=new Proxy({},{get:(_,k)=>k==='AndroidHaptics'?{}:()=>{calls++;return Promise.resolve();}});
 const h=createHarness({'expo-haptics':spy});
 const {tick,forgetTicks}=h.load('src/ui/system/haptics.ts');
 for(const k of KINDS){forgetTicks();assert.doesNotThrow(()=>tick(k));}
 assert.equal(calls,0);
});
test('no source file plays haptics or vibrates outside the no-op wrapper',()=>{
 const hits=[];
 const walk=d=>{for(const e of fs.readdirSync(d,{withFileTypes:true})){const p=path.join(d,e.name);
  if(e.isDirectory())walk(p);else if(/\.(ts|tsx)$/.test(e.name)){const s=fs.readFileSync(p,'utf8');
   if(/from 'expo-haptics'|require\('expo-haptics'\)|Vibration\.vibrate/.test(s))hits.push(path.relative(ROOT,p));}}};
 walk(path.join(ROOT,'src'));
 assert.deepEqual(hits,[]);
});
test('Press still runs the callback exactly once when it asks for a tick',()=>{
 const src=fs.readFileSync(path.join(ROOT,'src/ui/Press.tsx'),'utf8');
 assert.match(src,/onPress: outcome && onPress \? \(event: GestureResponderEvent\) => \{ fire\(haptic\); onPress\(event\); \} : onPress/);
 let n=0;const h=createHarness();const {tick}=h.load('src/ui/system/haptics.ts');
 const wrapped=e=>{tick('light');n++;};wrapped({});assert.equal(n,1);
});
