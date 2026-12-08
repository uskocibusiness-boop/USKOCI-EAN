const test=require('node:test');const assert=require('node:assert/strict');const fs=require('node:fs');const path=require('node:path');const ts=require('typescript');
const root=path.resolve(__dirname,'..');const code=fs.readFileSync(path.join(root,'src/ui/entry/r46IntroTimeline.ts'),'utf8');
const moduleValue={exports:{}};new Function('module','exports',ts.transpileModule(code,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(moduleValue,moduleValue.exports);
const {r46Frame,R46_DURATION}=moduleValue.exports;const end={left:60,top:80,width:270};const at=t=>r46Frame(t,390,844,end);const names=t=>at(t).layers.map(l=>l.name);
test('heads approach without prematurely displaying bodies or letters',()=>{assert.deepEqual(names(0),[]);assert.deepEqual(names(250),['green-head','orange-head']);assert.ok(at(250).layers[0].tx<0);assert.equal(Math.abs(at(460).layers[0].tx),0)});
test('joined original art is revealed spatially, then complete',()=>{assert.ok(at(800).circles.length>0);assert.equal(at(1150).joined,1);assert.equal(at(1150).circles.length,0);assert.ok(names(1150).includes('joined'))});
test('pin, smile and blink follow original timeline',()=>{assert.ok(!names(1150).includes('pin'));assert.ok(names(1450).includes('pin'));assert.ok(names(1600).includes('smile'));assert.equal(at(1800).smile,1);assert.equal(at(1970).layers.find(x=>x.name==='green-head').sy,.25);assert.equal(at(2180).layers.find(x=>x.name==='green-head').sy,1)});
test('letter reveal and full artwork handoff are not replaced by invented parts',()=>{assert.ok(!names(2490).includes('s'));assert.ok(names(2750).includes('s'));assert.deepEqual(names(3030),['full'])});
test('final full logo aligns exactly to measured rect and playback is bounded',()=>{const f=at(R46_DURATION);assert.equal(f.done,true);assert.equal(f.x,end.left);assert.equal(f.y,end.top);assert.equal(f.scale,end.width/2322);assert.deepEqual(at(9999),f)});
test('all recorded geometry stays finite across portrait sizes and frame times',()=>{for(const w of [320,390,430,768])for(let t=0;t<=4030;t+=17){const f=r46Frame(t,w,844,end);assert.ok([f.x,f.y,f.scale].every(Number.isFinite));assert.ok(f.layers.every(l=>Object.values(l).slice(1).every(Number.isFinite)))}});

const policyModule={exports:{}};
new Function('module','exports',ts.transpileModule(fs.readFileSync(path.join(root,'src/ui/entry/r46StartupPolicy.ts'),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(policyModule,policyModule.exports);
const {r46OrdinaryLaunch,r46OrdinaryRoute,r46Destination,r46AccountInterrupted}=policyModule.exports;
test('deep links and notification responses bypass cosmetic intro',()=>{assert.equal(r46OrdinaryLaunch(null,false),true);assert.equal(r46OrdinaryLaunch('uskoci://oporavak',false),false);assert.equal(r46OrdinaryLaunch(null,true),false)});
test('known protected destination bypasses intro even before route resolution',()=>{for(const p of ['/oporavak','/dogovor/123','/nova','/prijave']){assert.equal(r46OrdinaryRoute(p,false),false);assert.equal(r46OrdinaryRoute(p,true),false)}assert.equal(r46OrdinaryRoute('/',true),true);assert.equal(r46OrdinaryRoute('/auth',true),true);assert.equal(r46OrdinaryRoute('',false),true)});
test('welcome handoff uses measured window-relative position, with finite fallback',()=>{assert.deepEqual(r46Destination(390,844,{x:10,y:20},{left:80,top:100,width:220}),{left:70,top:80,width:220});const fallback=r46Destination(390,844,{x:0,y:0},{left:Infinity,top:10,width:220});assert.equal(fallback.width,312);assert.ok(Object.values(fallback).every(Number.isFinite))});

test('restoring auth does not interrupt a cold launch, but losing an established account or incarnation does',()=>{
  assert.equal(r46AccountInterrupted(null,false,null),false);
  assert.equal(r46AccountInterrupted(null,true,'A:1'),false);
  assert.equal(r46AccountInterrupted({value:'A:1'},true,'A:1'),false);
  assert.equal(r46AccountInterrupted({value:'A:1'},false,'A:1'),true);
  assert.equal(r46AccountInterrupted({value:'A:1'},true,'A:2'),true);
  assert.equal(r46AccountInterrupted({value:'A:1'},true,'B:1'),true);
  assert.equal(r46AccountInterrupted({value:'signed-out:1'},true,'signed-out:2'),true);
});
