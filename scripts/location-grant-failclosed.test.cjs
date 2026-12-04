'use strict';
// WI-15 (Q-R44-03, O-15, O-16): the exact Dogovor address is never persisted on the phone; every display is a fresh
// server reveal. This replaces the earlier test that allowed a persistent cache to retain the exact reveal.
const test=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const vm=require('node:vm');
const ts=require('typescript');
const root=path.join(__dirname,'..');
const file=fs.readFileSync(path.join(root,'src','ui','AgreementPrivateLocation.tsx'),'utf8');
const parsed=ts.createSourceFile('AgreementPrivateLocation.tsx',file,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX);
const compile=source=>ts.transpileModule(source,{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText;
let readExpression=null, showExpression=null;
const visit=node=>{
  if(ts.isVariableDeclaration(node)&&node.initializer&&ts.isCallExpression(node.initializer)){
    const name=node.name.getText(parsed), callee=node.initializer.expression.getText(parsed);
    if(name==='read'&&callee==='useCallback') readExpression=node.initializer.getText(parsed);
  }
  if(ts.isVariableDeclaration(node)&&node.name.getText(parsed)==='show'&&node.initializer&&ts.isArrowFunction(node.initializer)
    &&ts.isCallExpression(node.initializer.body)&&node.initializer.body.expression.getText(parsed)==='editor.save')
    showExpression=node.initializer.body.arguments[0].getText(parsed);
  ts.forEachChild(node,visit);
};
visit(parsed);
assert.ok(readExpression,'must test the real private-location reader');
assert.ok(showExpression,'must test the real reveal command');
const compiledRead=compile('const read = '+readExpression+';\nthis.extractedRead = read;');
const compiledShow=compile('this.extractedShow = '+showExpression+';');

const idA='11111111-1111-4111-8111-111111111111', idB='22222222-2222-4222-8222-222222222222',
 idC='33333333-3333-4333-8333-333333333333';
const granted={id:idC,status:'GRANTED',ownerAccountId:idA,recipientAccountId:idB,
  grantedAt:'2026-11-06T20:00:00Z',expiresAt:null};
const state={agreementId:idC,accountId:idB,grants:[granted]};
const reveal={authoritative:true,agreementId:idC,grantId:idC,ownerAccountId:idA,grantedAt:granted.grantedAt,expiresAt:null,adresa:'Privatna 1'};

// A storage object that fails the test on any write and records reads: the component may not use it to retain an address.
function guardedStorage(){
  const calls=[];
  const deny=name=>(...args)=>{calls.push([name,...args]);throw new Error('PERSISTENT_STORAGE_FORBIDDEN:'+name);};
  return {calls,storage:{getItem:deny('getItem'),setItem:deny('setItem'),multiSet:deny('multiSet'),mergeItem:deny('mergeItem')}};
}
function context(extra){
  const g=guardedStorage();
  let clears=0;
  const ctx={useCallback:fn=>fn,agreementId:idC,accountId:idB,requesterId:idA,workerId:idB,
    intent:{current:{}},mounted:{current:true},appActive:()=>true,
    invalid:()=>({ok:false,kod:'LOCATION_SCOPE_CHANGED'}),
    clearCachedAgreementLocation:async()=>{clears++;},activeGrant:grant=>grant?.status==='GRANTED',
    AsyncStorage:g.storage,Date,...extra};
  return {ctx,g,clears:()=>clears};
}
async function readScenario(response){
  const c=context({source:{lokacijskaDozvola:async()=>response}});
  vm.runInNewContext(compiledRead,c.ctx,{timeout:1000});
  const result=await c.ctx.extractedRead();
  return {result,clears:c.clears(),storageCalls:c.g.calls};
}

for(const code of ['NOT_PARTY','AUTH_REQUIRED','LOCATION_UNAVAILABLE','NETWORK_ERROR']) {
  test('failed '+code+' grant read never reveals an address and clears any legacy copy',async()=>{
    const s=await readScenario({ok:false,kod:code});
    assert.equal(s.result.ok,false);
    assert.equal(s.storageCalls.length,0);
    assert.equal(s.clears,1);
  });
}
test('reopen with an active grant shows nothing until a fresh server reveal (no cached address)',async()=>{
  const s=await readScenario({ok:true,podatak:state});
  assert.equal(s.result.ok,true);
  assert.equal(s.result.podatak.revealed,null);
  assert.equal(s.storageCalls.length,0);
});
test('revoked grant hides the address and clears any legacy copy',async()=>{
  const s=await readScenario({ok:true,podatak:{...state,grants:[{...granted,status:'REVOKED'}]}});
  assert.equal(s.result.ok,true);
  assert.equal(s.result.podatak.revealed,null);
  assert.equal(s.clears,1);
});
test('wrong account response fails closed',async()=>{
  const s=await readScenario({ok:true,podatak:{...state,accountId:idA}});
  assert.equal(s.result.ok,false);
  assert.equal(s.clears,1);
});

async function showScenario(revealResult,readResult={ok:true,podatak:{state,revealed:null}}){
  let reads=0;
  const c=context({source:{otkrijTacnuLokaciju:async()=>revealResult},read:async()=>{reads++;return readResult;}});
  vm.runInNewContext(compiledShow,c.ctx,{timeout:1000});
  const result=await c.ctx.extractedShow();
  return {result,reads,storageCalls:c.g.calls};
}
test('fresh server reveal is shown from memory only and never written to storage',async()=>{
  const s=await showScenario({ok:true,podatak:reveal});
  assert.equal(s.result.ok,true);
  assert.equal(s.result.podatak.revealed.adresa,'Privatna 1');
  assert.equal(s.reads,1,'the reveal is checked against the current grant');
  assert.equal(s.storageCalls.length,0);
});
test('offline or refused reveal shows no address',async()=>{
  for(const kod of ['NETWORK_ERROR','AGREEMENT_NOT_ACTIVE','NO_ACTIVE_GRANT']){
    const s=await showScenario({ok:false,kod});
    assert.equal(s.result.ok,false);
    assert.equal(s.reads,0);
    assert.equal(s.storageCalls.length,0);
  }
});
test('reveal for a grant revoked meanwhile is refused',async()=>{
  const s=await showScenario({ok:true,podatak:reveal},{ok:true,podatak:{state:{...state,grants:[{...granted,status:'REVOKED'}]},revealed:null}});
  assert.equal(s.result.ok,false);
});

test('component source has no persistent read or write of the exact address',()=>{
  assert.doesNotMatch(file,/AsyncStorage\.(getItem|setItem|multiSet|mergeItem|multiGet)/);
  assert.doesNotMatch(file,/readCachedLocation|writeCachedLocation/);
  assert.match(file,/autoShownFor\.current !== editor\.data/,'each fresh read gets one fresh reveal attempt');
});

const legacySource=fs.readFileSync(path.join(root,'src','data','agreementLocationLegacy.ts'),'utf8');
const legacy={};
const eraseExports={};
vm.runInNewContext(compile(fs.readFileSync(path.join(root,'src','data','storageErase.ts'),'utf8')),{exports:eraseExports,module:{exports:eraseExports}},{timeout:1000});
vm.runInNewContext(compile(legacySource),{exports:legacy,module:{exports:legacy},require:id=>{assert.equal(id,'./storageErase');return eraseExports;}},{timeout:1000});
function memoryStorage(keys){
  const store=new Set(keys);
  return {store,getAllKeys:async()=>[...store],multiRemove:async list=>{for(const k of list) store.delete(k);}};
}
test('launch purge removes every legacy exact-address key and nothing else',async()=>{
  const s=memoryStorage([`uskoci:agreement-location:v1:${idA}:${idC}`,`uskoci:agreement-location:v1:${idB}:${idC}`,
    `uskoci:agreement-outbox:v1:${idA}:x`,'other']);
  assert.equal(await legacy.purgeLegacyAgreementLocationCache(s),2);
  assert.deepEqual([...s.store].sort(),['other',`uskoci:agreement-outbox:v1:${idA}:x`].sort());
});
test('account-scoped purge (logout / account change) removes only that account',async()=>{
  const s=memoryStorage([`uskoci:agreement-location:v1:${idA}:${idC}`,`uskoci:agreement-location:v1:${idB}:${idC}`]);
  assert.equal(await legacy.purgeLegacyAgreementLocationCache(s,idA),1);
  assert.deepEqual([...s.store],[`uskoci:agreement-location:v1:${idB}:${idC}`]);
});
test('storage failure never blocks launch',async()=>{
  assert.equal(await legacy.purgeLegacyAgreementLocationCache({getAllKeys:async()=>{throw new Error('x');},multiRemove:async()=>{}}),0);
});
test('logout erasure and app launch both remove legacy exact addresses',()=>{
  const erasure=fs.readFileSync(path.join(root,'src','data','agreementOutboxStorage.ts'),'utf8');
  assert.match(erasure,/`\$\{LEGACY_AGREEMENT_LOCATION_PREFIX\}\$\{accountId\}:`/);
  const layout=fs.readFileSync(path.join(root,'src','app','_layout.tsx'),'utf8');
  assert.match(layout,/purgeLegacyAgreementLocationCache\(AsyncStorage\)/);
  assert.equal(legacy.legacyAgreementLocationKey(idA,idC),`uskoci:agreement-location:v1:${idA}:${idC}`);
});

test('AsyncStorage v3 (removeMany only, no multiRemove) is erased, not silently skipped',async()=>{
  const store=new Set([`uskoci:agreement-location:v1:${idA}:${idC}`,'keep']);
  const v3={getAllKeys:async()=>[...store],removeMany:async keys=>{for(const k of keys) store.delete(k);}};
  assert.equal(await legacy.purgeLegacyAgreementLocationCache(v3),1);
  assert.deepEqual([...store],['keep']);
  const installed=fs.readFileSync(path.join(root,'node_modules','@react-native-async-storage','async-storage','lib','module','createAsyncStorage.native.js'),'utf8');
  const legacyClass=installed.slice(installed.indexOf('class LegacyAsyncStorageImpl'));
  assert.match(legacyClass,/removeMany = async/,'installed default storage offers removeMany');
  assert.doesNotMatch(legacyClass,/\bmultiRemove = /,'installed default storage has no multiRemove; erasure must not depend on it');
});
test('every account erasure uses the shared helper, never a bare multiRemove call',()=>{
  for(const f of ['agreementOutboxStorage.ts','groupConversationDraft.ts','agreementLocationLegacy.ts']){
    const src=fs.readFileSync(path.join(root,'src','data',f),'utf8');
    assert.doesNotMatch(src,/storage\.multiRemove\(/,f);
    assert.match(src,/removeStorageKeys\(storage, keys\)/,f);
  }
});

test('WI-17: opening the screen never grants exact-location access from the client', () => {
  assert.doesNotMatch(file, /autoGranted/);
  // The only grant call is the requester's explicit action (button onPress).
  const calls = [...file.matchAll(/setGrant\(([^)]*)\)/g)].map(m => m[1]);
  assert.deepEqual(calls.filter(arg => arg !== 'allow: boolean'), ['!granted'], 'only the explicit Podelite/Sakrijte button calls setGrant');
  assert.match(file, /onPress=\{\(\) => \{ void setGrant\(!granted\); \}\}/);
});
