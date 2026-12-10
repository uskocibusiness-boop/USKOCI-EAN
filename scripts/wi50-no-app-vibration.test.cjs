'use strict';
// WI-50 / O-06: the app never vibrates. Step 1 made the one tick wrapper a no-op; step 2 removed the wrapper, every call
// and every haptic prop, so no source file can ask for a vibration. Step 3 removed the expo-haptics dependency, so no
// native vibration module ships (the phone-preview APK build is its native proof). A Press runs its callback exactly once.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHarness,ROOT}=require('./ux-component-harness.cjs');

function sources(dir){
 return fs.readdirSync(dir,{withFileTypes:true}).flatMap(e=>{const p=path.join(dir,e.name);
  return e.isDirectory()?sources(p):/\.(ts|tsx)$/.test(e.name)?[p]:[];});
}
test('no source file plays haptics, vibrates or asks for a tick',()=>{
 assert.equal(fs.existsSync(path.join(ROOT,'src/ui/system/haptics.ts')),false,'the no-op wrapper is gone with its callers');
 const hits=[];
 for(const p of sources(path.join(ROOT,'src'))){
  const code=fs.readFileSync(p,'utf8').split('\n').filter(l=>!/^\s*(\/\/|\*|\/\*|\{\/\*)/.test(l)).join('\n');
  if(/expo-haptics|Vibration\.vibrate|system\/haptics|\bhaptic(On)?\s*[=:?]|\btickKind\b|\bHapticKind\b/.test(code))hits.push(path.relative(ROOT,p));
 }
 assert.deepEqual(hits,[]);
 const pkg=JSON.parse(fs.readFileSync(path.join(ROOT,'package.json'),'utf8'));
 const lock=JSON.parse(fs.readFileSync(path.join(ROOT,'package-lock.json'),'utf8'));
 assert.equal({...pkg.dependencies,...pkg.devDependencies}['expo-haptics'],undefined,'the app does not depend on expo-haptics');
 assert.equal(lock.packages['node_modules/expo-haptics'],undefined,'and the lockfile installs no copy of it');
});
test('Press hands the callback through untouched and calls it exactly once, for both kinds of surface',async()=>{
 const {React,RTR}=require('./ux-component-harness.cjs');
 const Pressable=props=>React.createElement('Pressable',props,props.children);
 const h=createHarness();
 h.stubs['react-native']={...h.stubs['react-native'],Pressable};
 h.stubs['react-native-reanimated']={...h.stubs['react-native-reanimated'],createAnimatedComponent:c=>c};  // a CommonJS stub is its own default import
 const src=fs.readFileSync(path.join(ROOT,'src/ui/Press.tsx'),'utf8').split('\n').filter(l=>!/^\s*(\/\/|\*|\/\*)/.test(l)).join('\n');
 assert.doesNotMatch(src,/haptic|tick/i);
 delete h.stubs['src/ui/Press.tsx'];  // the real Press, not the harness's stand-in
 const {Press}=h.load('src/ui/Press.tsx');
 for(const scaleTo of [1,undefined]){
  let n=0;const onPress=()=>{n++;};let r;
  await RTR.act(async()=>{r=RTR.create(React.createElement(Press,{onPress,scaleTo,accessibilityLabel:'x'}));});
  const node=r.root.findByType('Pressable');
  assert.equal(node.props.onPress,onPress,'the callback is the caller\'s own, not a wrapper');
  node.props.onPress({});assert.equal(n,1);
  await RTR.act(async()=>r.unmount());
 }
});
