const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const source = fs.readFileSync(path.join(__dirname, '../src/ui/closure/ClosurePresentation.tsx'), 'utf8');
const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2020 } }).outputText;
const leaf = name => Object.defineProperty(() => null, 'name', { value: name });
const mock = new Proxy({}, { get: (_, k) => k === 'erasureAdapter' ? 'OWNER_AF_D22_EVENT_ERASURE_V1' : k === 'sys' ? { space: { sm: 8, xs: 4 }, radius: { pill: 9, primary: 9 }, color: {} } : /Labels$/.test(k) ? {} : leaf(k) });
const exportsObject = {};
vm.runInNewContext(js, { exports: exportsObject, require: id => id === 'react/jsx-runtime' ? require(id) : id === 'react-native' ? { View: leaf('View'), StyleSheet: { create: x => x } } : mock });
const { ClosureView } = exportsObject;
const support = () => {};
const commands = { onSupport: support, onClose() {}, onRefresh() {}, onAskStart() {}, onPrepare() {} };
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !value.props) return [];
  return [value, ...nodes(value.props.children), ...nodes(value.props.footer)];
}
function view(code, busy = false, exceptions = []) {
  return nodes(ClosureView({ model: { busy, working: null, message: '', review: { ready: false, code, blockers: [], exceptions, adapterVersion: 'OWNER_AF_D22_EVENT_ERASURE_V1' }, intent: null, state: null, absent: false }, commands }));
}
const links = tree => tree.filter(e => e.props.label === 'Otvorite privatnu podršku');
test('unavailable policy offers the existing private support action while closure stays disabled', () => {
  const tree = view('CLOSURE_POLICY_NOT_READY');
  assert.equal(links(tree).length, 1);
  assert.equal(links(tree)[0].props.onPress, support);
  assert.equal(links(tree)[0].props.disabled, false);
  const danger = tree.find(e => e.props.label === 'Pokrenite zatvaranje naloga');
  assert.equal(danger.props.unavailable, 'Zatvaranje trenutno nije dostupno.');
});
test('busy state disables support; preparation does not show a redundant link', () => {
  assert.equal(links(view('CLOSURE_POLICY_NOT_READY', true))[0].props.disabled, true);
  assert.equal(links(view('CLOSURE_PREPARATION_REQUIRED')).length, 0);
});
test('existing exception support is not duplicated', () => {
  assert.equal(links(view('CLOSURE_POLICY_NOT_READY', false, ['SCOPED_EVIDENCE_REVIEW_REQUIRED'])).length, 1);
});

test('native export waits for async write and deletes only its own stale file', async () => {
 const {createHarness,deferred}=require('./ux-component-harness.cjs');
 for(const stale of [false,true]){
  const started=deferred(),pending=deferred();
  let current=true,stored=null,deleted=0,closed=0;
  const md5='a'.repeat(32),receiptId='00000000-0000-4000-8000-000000000001',artifactGeneration='00000000-0000-4000-8000-000000000002';
  class File {
   constructor(directory,name){this.uri=directory.uri+'/'+name;}
   create(){stored=new Uint8Array();}
   open(mode){assert.equal(mode,'w');return {
    writeBytes(bytes){started.resolve();return pending.promise.then(()=>{stored=new Uint8Array(bytes);});},
    close(){closed++;},
   };}
   get exists(){return stored!==null;} get size(){return stored?.length??0;}
   async digest(algorithm){assert.equal(algorithm,'MD5');return md5;}
   delete(){assert.equal(closed,1,'Close the descriptor before deleting the owned partial file');deleted++;stored=null;}
  }
  class Directory {static async pickDirectoryAsync(){return {uri:'file:///selected',list:()=>[]};}}
  const h=createHarness({'expo-file-system':{Directory,File,FileMode:{WriteOnly:'w'}}});
  const {saveDataExportFile}=h.load('src/lib/dataExportFile.native.ts');
  const part=new Uint8Array([1,2,3]);
  const artifact={receiptId,artifactGeneration,readPart:async index=>{assert.equal(index,0);return part;},byteLength:3,sha256:'b'.repeat(64),md5};
  let settled=false;const task=saveDataExportFile({artifact,isCurrent:()=>current,signal:new AbortController().signal}).then(result=>{settled=true;return result;});
  try{
   await started.promise;await Promise.resolve();assert.equal(settled,false);assert.equal(deleted,0);
   const competing=await saveDataExportFile({artifact,isCurrent:()=>current,signal:new AbortController().signal});
   assert.deepEqual(competing,{status:'BUSY'});
   if(stale)current=false;
   pending.resolve();const result=await task;
   assert.equal(result.status,stale?'STALE':'SAVED');assert.equal(deleted,stale?1:0);
   assert.equal(closed,1);assert.ok(part.every(byte=>byte===0));
   assert.equal(stored?.length??0,stale?0:3);
  }finally{pending.resolve();await task;}
 }
});
