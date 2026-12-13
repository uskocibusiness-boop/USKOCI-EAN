'use strict';
// Actual SQL lifecycle + actual Edge + actual client + file adapter. The inert
// boundaries are Auth transport, Storage, Android SAF and Expo Crypto (Node's real SHA256).
const test=require('node:test'), assert=require('node:assert/strict'), fs=require('node:fs'), os=require('node:os'), path=require('node:path');
const ts=require('typescript'), {webcrypto}=require('node:crypto');
const {fixture,crossing,PART,A,B,uid,sha,md5}=require('./export-parts-fixture.cjs');
const ROOT=path.resolve(__dirname,'..'), compiled=new Map();
const loaderSource=fs.readFileSync(path.join(__dirname,'conversation-intent-integration.test.cjs'),'utf8');
const ast=ts.createSourceFile('fixture.js',loaderSource,ts.ScriptTarget.Latest,true,ts.ScriptKind.JS);
const factory=ast.statements.find(n=>ts.isFunctionDeclaration(n)&&n.name.text==='sourceLoader').getText(ast);
const sourceLoader=new Function('fs','path','ts','assert','ROOT','compiled','require',factory+';return sourceLoader;')(fs,path,ts,assert,ROOT,compiled,require);
const json=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'Content-Type':'application/json'}});
const absent=()=>json({statusCode:'404',error:'NoSuchKey'},400);

async function host(t, options={}){
 const f=await fixture(t), storage=new Map(), calls=[], logs=[];
 const env={SUPABASE_URL:'https://export-fixture.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'synthetic.service.signature',SUPABASE_ANON_KEY:'synthetic.anon.signature'};
 let offset=0, user=A, unknownUpload=!!options.unknownUpload, unknownAck=!!options.unknownAck, expires=false;
 class Clock extends Date{static now(){return Date.now()+offset;}}
 const fetch=async(input,init={})=>{
  const url=new URL(input),headers=new Headers(init.headers),args=typeof init.body==='string'?JSON.parse(init.body):null;
  assert.equal(url.origin,env.SUPABASE_URL);calls.push({path:url.pathname,method:init.method,args});
  if(url.pathname==='/auth/v1/user')return json({id:user,role:'authenticated'});
  if(url.pathname.startsWith('/rest/v1/rpc/')){
   const name=url.pathname.split('/').at(-1),service=headers.get('authorization')==='Bearer '+env.SUPABASE_SERVICE_ROLE_KEY;
   await f.db.query("select set_config('test.uid',$1,false),set_config('test.role',$2,false)",[user,service?'service_role':'authenticated']);
   try{
    if(options.beforeRpc)await options.beforeRpc({name,args,f,storage,calls});
    const value=await f.call('public.'+name,Object.values(args??{}));
    if(options.afterRpc)await options.afterRpc({name,value,advance:ms=>{offset+=ms;}});
    if(name==='rpc_record_data_export_part'&&unknownAck){unknownAck=false;throw new Error('synthetic lost ACK response');}
    return json(value);
   }catch(error){if(error.message==='synthetic lost ACK response')throw error;return json({code:error.code??'fixture_denied'},409);}
  }
  const bucket='/storage/v1/object/data-export-artifacts';
  if(url.pathname===bucket&&init.method==='DELETE'){
   for(const key of args.prefixes)storage.delete(key);return json([]);
  }
  assert.ok(url.pathname.startsWith(bucket+'/'));
  const key=url.pathname.slice(bucket.length+1);
  if(init.method==='GET'){
   if(options.afterStorageRead)await options.afterStorageRead({key,f,storage,calls});
   if(expires)offset+=1_000_000;
   return storage.has(key)?new Response(new Uint8Array(storage.get(key))):options.genericAbsence&&key.endsWith(options.genericAbsence)?json({code:'proxy_missing'},404):absent();
  }
  assert.equal(init.method,'POST');assert.equal(headers.get('x-upsert'),'false');assert.equal(headers.get('content-type'),'application/octet-stream');
  assert.ok(init.body.byteLength<=PART);
  if(storage.has(key))return json({error:'Duplicate'},409);
  storage.set(key,new Uint8Array(init.body));
  if(options.yieldAfterUpload)offset+=36_000;
  if(unknownUpload){unknownUpload=false;throw new Error('synthetic lost upload response');}
  return json({Key:key});
 };
 const edge=file=>{let handler;sourceLoader({}, {fetch,crypto:webcrypto,Date:Clock,
   Deno:{env:{get:key=>env[key]},serve:value=>{handler=value;}},console:{error:(...a)=>logs.push(a),warn:(...a)=>logs.push(a),log:(...a)=>logs.push(a)}})(file);return handler;};
 const worker=edge('supabase/functions/uskoci-data-export-worker/index.ts'),download=edge('supabase/functions/uskoci-data-export-download/index.ts');
 const request=(handler,body)=>handler(new Request(env.SUPABASE_URL+'/functions/v1/fixture',{method:'POST',headers:{Authorization:'Bearer synthetic.user.signature','Content-Type':'application/json'},body:JSON.stringify(body)}));
 const prepare=async receipt=>{offset+=1500;const r=await request(worker,{action:'prepare',receiptId:receipt});return {status:r.status,body:await r.json()};};
 const cleanup=async receipt=>{offset+=1500;return request(worker,{action:'cleanup',receiptId:receipt});};
 const session={user:{id:A},accountRevision:1};
 const client=()=>sourceLoader({
  'expo/fetch':{fetch:(url,init)=>download(new Request(url,init))},
  'expo-crypto':{CryptoDigestAlgorithm:{SHA256:'SHA-256'},digest:(algorithm,bytes)=>webcrypto.subtle.digest(algorithm,bytes)},
  'src/store/sesija.ts':{sesijaSada:()=>session},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>({auth:{getSession:async()=>({data:{session:{user:session.user,access_token:'synthetic.user.signature'}},error:null})}})},
 },{process:{env:{EXPO_PUBLIC_SUPABASE_URL:env.SUPABASE_URL,EXPO_PUBLIC_SUPABASE_ANON_KEY:env.SUPABASE_ANON_KEY}},crypto:webcrypto,Date:Clock})('src/data/dataExportDeliveryService.ts');
 const descriptor=async receipt=>{await f.db.query("select set_config('test.uid',$1,false)",[A]);const status=await f.call('public.rpc_get_data_export_status');return {receiptId:receipt,...status.fulfillment};};
 return {f,storage,calls,logs,prepare,cleanup,session,client,descriptor,downloadPart:input=>request(download,input),user:next=>{user=next;},expire:()=>{expires=true;},offset:value=>{offset+=value;}};
}
function native(t,options={}){
 const directory=fs.mkdtempSync(path.join(os.tmpdir(),'uskoci-export-parts-'));t.after(()=>fs.rmSync(directory,{recursive:true,force:true}));
 const uri=options.saf?'content://fixture.documents/tree/selected':'file://'+directory, order=[], chunks=[];
 let existing=options.existing??false;
 const filePath=name=>path.join(directory,name);
 class File{
  constructor(dir,name){this.name=name;this.uri=options.saf?uri+'/'+name:'file://'+filePath(name);this.path=filePath(name);}
  create(){fs.closeSync(fs.openSync(this.path,'wx'));order.push('create');}
  open(mode){assert.equal(mode,'w');order.push('open');const fd=fs.openSync(this.path,'r+');let closed=false;
   return {writeBytes:async bytes=>{assert.equal(closed,false);order.push('write-start');chunks.push(bytes);await options.beforeWrite?.(bytes,chunks.length);fs.writeSync(fd,bytes);order.push('write-end');await options.afterWrite?.(chunks.length);},
    close(){assert.equal(closed,false);closed=true;fs.closeSync(fd);order.push('close');}};}
  get exists(){return fs.existsSync(this.path);}get size(){return this.exists?fs.statSync(this.path).size:0;}
  async digest(algorithm){assert.equal(algorithm,'MD5');await options.beforeDigest?.();return md5(fs.readFileSync(this.path));}
  delete(){assert.ok(!order.includes('open')||order.at(-1)==='close');order.push('delete');if(options.cleanupFails)throw new Error('fixture cleanup');fs.unlinkSync(this.path);}
 }
 class Directory{
  static async pickDirectoryAsync(){order.push('pick');await options.pick?.();return {uri,list:()=>existing?[{name:options.name,uri:uri+'/existing'}]:[],
   createFile(name,mime){assert.equal(mime,'application/json');const file=new File({uri},name);file.create();return file;}};}
 }
 const save=sourceLoader({'expo-file-system':{File,Directory,FileMode:{WriteOnly:'w'}}})('src/lib/dataExportFile.native.ts').saveDataExportFile;
 return {save,order,chunks,files:()=>fs.readdirSync(directory),read:name=>fs.readFileSync(filePath(name)),seed:(name,bytes)=>fs.writeFileSync(filePath(name),bytes)};
}

test('actual SQL → worker → Storage → session-bound client → SAF saves one >8 MiB JSON, resolving an unknown upload on its original path',async t=>{
 const h=await host(t,{unknownUpload:true}), text=crossing(),expected=Buffer.from(text);await h.f.source(text);const req=await h.f.request();
 assert.deepEqual((await h.prepare(req.receiptId)).body,{receiptId:req.receiptId,kind:'READY'});assert.equal(h.storage.size,2);
 const source=await h.client().downloadExport(await h.descriptor(req.receiptId));assert.equal(source.ok,true);
 const n=native(t,{saf:true}),saved=await n.save({artifact:source.podatak,isCurrent:()=>true,signal:new AbortController().signal});
 assert.equal(saved.status,'SAVED');const bytes=n.read(saved.fileName);assert.equal(bytes.length,expected.length);assert.equal(sha(bytes),sha(expected));
 assert.equal(JSON.parse(bytes.toString('utf8')).value,JSON.parse(text).value);
 assert.deepEqual(n.order,['pick','create','open','write-start','write-end','write-start','write-end','close']);
 assert.ok(n.chunks.every(part=>part.length<=PART&&part.every(byte=>byte===0)));assert.equal((await h.f.artifact()).snapshot_text,null);
 assert.deepEqual(h.logs,[]);assert.equal(h.calls.filter(c=>c.path.endsWith('rpc_fail_data_export')).length,0);
});

test('lost ACK and voluntary time-quantum resume keep the same generation, frozen bytes and confirmed Storage prefix',async t=>{
 for(const options of [{unknownAck:true},{yieldAfterUpload:true}]){
  const h=await host(t,options);await h.f.source(crossing());const req=await h.f.request(),first=await h.prepare(req.receiptId);
  assert.equal(first.body.kind,options.unknownAck?'NOT_READY':'PROCESSING');const original=await h.f.artifact();assert.equal(original.uploaded_part_count,1);
  await h.f.source('{"fixture":"changed after first piece"}');
  await h.f.db.query('update public.data_export_requests set export_next_attempt_at=null where id=$1',[req.receiptId]);
  const next=await h.prepare(req.receiptId);assert.equal(next.body.kind,'READY');
  const final=await h.f.artifact();assert.equal(final.id,original.id);assert.equal(final.sha256,original.sha256);assert.equal(h.storage.size,2);
  const uploads=h.calls.filter(c=>c.method==='POST'&&c.path.includes('/storage/v1/object/'));assert.equal(uploads.length,2);
  assert.deepEqual(h.logs,[]);
 }
});

test('revoke between parts prevents the second release and removes the owned partial file',async t=>{
 let parts=0;
 const h=await host(t,{beforeRpc:async({name,f})=>{if(name==='rpc_authorize_data_export_download'&&++parts===2){const a=await f.artifact();await f.call('private.revoke_data_export_receipt',[a.receipt_id,A]);}}});
 await h.f.source(crossing());const req=await h.f.request();await h.prepare(req.receiptId);
 const result=await h.client().downloadExport(await h.descriptor(req.receiptId));assert.equal(result.ok,true);
 const n=native(t),saved=await n.save({artifact:result.podatak,isCurrent:()=>true,signal:new AbortController().signal});
 assert.equal(saved.status,'FAILED');assert.deepEqual(n.files(),[]);assert.equal(n.order.filter(x=>x==='write-end').length,1);
 assert.deepEqual(n.order.slice(-2),['close','delete']);assert.ok(n.chunks.every(part=>part.every(byte=>byte===0)));assert.deepEqual(h.logs,[]);
});

test('A→B→A retirement after a completed native write deletes only the owned partial copy without requesting another part',async t=>{
 const h=await host(t);await h.f.source(crossing());const req=await h.f.request();await h.prepare(req.receiptId);
 const result=await h.client().downloadExport(await h.descriptor(req.receiptId)),revision=h.session.accountRevision;
 const n=native(t,{afterWrite:async()=>{h.session.user={id:B};h.session.accountRevision++;h.session.user={id:A};h.session.accountRevision++;}});
 const saved=await n.save({artifact:result.podatak,isCurrent:()=>h.session.accountRevision===revision,signal:new AbortController().signal});
 assert.equal(saved.status,'STALE');assert.deepEqual(n.files(),[]);assert.equal(h.calls.filter(c=>c.path.endsWith('rpc_authorize_data_export_download')).length,1);
});

test('part reorder, corruption, expired authority and a foreign owner never release bytes or report a saved file',async t=>{
 const h=await host(t);await h.f.source(crossing());const req=await h.f.request();await h.prepare(req.receiptId);const descriptor=await h.descriptor(req.receiptId);
 let file=(await h.client().downloadExport(descriptor)).podatak;
 await assert.rejects(file.readPart(1,new AbortController().signal),/EXPORT_DOWNLOAD_RETIRED/);
 const a=await h.f.artifact(),key=a.object_path;h.storage.get(key)[0]^=1;
 const corrupted=await h.downloadPart({receiptId:req.receiptId,artifactGeneration:a.id,partIndex:0});assert.equal(corrupted.status,502);
 assert.match(await corrupted.text(),/EXPORT_INVALID_RESPONSE/);h.storage.get(key)[0]^=1;
 h.user(B);const foreign=await h.downloadPart({receiptId:req.receiptId,artifactGeneration:a.id,partIndex:0});assert.notEqual(foreign.status,200);h.user(A);
 h.expire();const expired=await h.downloadPart({receiptId:req.receiptId,artifactGeneration:a.id,partIndex:0});assert.notEqual(expired.status,200);assert.deepEqual(h.logs,[]);
});

test('multipart cleanup deletes and confirms all exact paths, then keeps reconciliation eligibility',async t=>{
 const h=await host(t);await h.f.source(crossing());const req=await h.f.request();await h.prepare(req.receiptId);const a=await h.f.artifact();
 await h.f.call('private.revoke_data_export_receipt',[req.receiptId,A]);
 await h.f.db.query("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 second',cleanup_not_before=clock_timestamp()-interval '1 second' where id=$1",[a.id]);
 assert.equal((await h.cleanup(req.receiptId)).status,200);assert.equal(h.storage.size,0);
 const settled=await h.f.artifact();assert.equal(settled.cleanup_deleted,true);assert.ok(settled.cleanup_next_at);
 const deletion=h.calls.find(c=>c.method==='DELETE');assert.deepEqual(deletion.args.prefixes,[a.object_path,a.object_path+'.1.part']);assert.deepEqual(h.logs,[]);
});

test('browser assembles verified raw parts into one JSON Blob and reports only download initiation',async t=>{
 const h=await host(t);const original=Buffer.from(crossing());await h.f.source(original.toString('utf8'));const req=await h.f.request();await h.prepare(req.receiptId);
 const source=await h.client().downloadExport(await h.descriptor(req.receiptId)),controller=new AbortController();
 let blob=null,clicks=0,removed=0;const revoked=[],timers=[];
 const save=sourceLoader({}, {URL:{createObjectURL:value=>{blob=value;return'blob:export-fixture';},revokeObjectURL:value=>revoked.push(value)},
  document:{body:{appendChild(){}},createElement:()=>({style:{},click(){clicks++;},remove(){removed++;}})},
  setTimeout:(callback,delay)=>{assert.equal(delay,1000);timers.push(callback);return 1;}})('src/lib/dataExportFile.web.ts').saveDataExportFile;
 const result=await save({artifact:source.podatak,isCurrent:()=>true,signal:controller.signal});
 assert.equal(result.status,'DOWNLOAD_STARTED');assert.equal(clicks,1);assert.equal(removed,1);assert.equal(blob.type,'application/json');
 assert.equal(blob.size,original.length);assert.equal(sha(Buffer.from(await blob.arrayBuffer())),sha(original));
 controller.abort();assert.deepEqual(revoked,['blob:export-fixture']);timers.forEach(callback=>callback());assert.equal(revoked.length,1);
});

test('a failed partial-file cleanup is explicit; an existing filename is never overwritten or deleted',async t=>{
 const data={receiptId:uid(810),artifactGeneration:uid(811),artifactExpiresAt:new Date(Date.now()+60000).toISOString(),byteLength:PART+1,
  sha256:'a'.repeat(64),md5:'b'.repeat(32),readPart:async index=>{if(index)throw Error('synthetic transport failure');return new Uint8Array(PART).fill(7);}};
 const n=native(t,{cleanupFails:true}),result=await n.save({artifact:data,isCurrent:()=>true,signal:new AbortController().signal});
 assert.deepEqual(result,{status:'FAILED',code:'CLEANUP_FAILED'});assert.equal(n.files().length,1);assert.ok(n.chunks[0].every(byte=>byte===0));
 const other=native(t),name=`uskoci-izvoz-${data.receiptId}-${data.artifactGeneration}.json`,original=Buffer.from('existing-user-file');other.seed(name,original);
 const exists=await other.save({artifact:{...data,readPart:()=>assert.fail('No bytes before exclusive creation')},isCurrent:()=>true,signal:new AbortController().signal});
 assert.equal(exists.status,'FAILED');assert.deepEqual(other.read(name),original);assert.equal(other.order.includes('delete'),false);
});

test('a generic missing response never completes cleanup; exact late-part reconciliation remains available',async t=>{
 const options={},h=await host(t,options);await h.f.source(crossing());const req=await h.f.request();await h.prepare(req.receiptId);const a=await h.f.artifact();
 const late=new Uint8Array(h.storage.get(a.object_path+'.1.part'));await h.f.call('private.revoke_data_export_receipt',[req.receiptId,A]);
 await h.f.db.query("update private.data_export_artifacts set lease_until=clock_timestamp()-interval '1 second',cleanup_not_before=clock_timestamp()-interval '1 second' where id=$1",[a.id]);
 options.genericAbsence='.1.part';await h.cleanup(req.receiptId);assert.equal((await h.f.artifact()).cleanup_deleted,false);assert.equal((await h.f.artifact()).deleted_at,null);
 options.genericAbsence=null;h.storage.set(a.object_path+'.1.part',late);
 await h.f.db.query('update private.data_export_artifacts set cleanup_next_at=null where id=$1',[a.id]);
 await h.cleanup(req.receiptId);assert.equal(h.storage.size,0);assert.equal((await h.f.artifact()).cleanup_deleted,true);
});

test('closure worker accepts canonical later parts and reconciles each exact path without a second destructive dispatch',async()=>{
 const {decodeAction,executeClosureStep}=sourceLoader({})('supabase/functions/uskoci-account-closure-worker/closure.ts');
 const generation=uid(902),a={accountId:A,requestId:uid(903),generation,actionId:uid(904),attemptId:uid(905),kind:'STORAGE_DELETE',state:'DISPATCHED',
  bucket:'data-export-artifacts',objectPath:`${A}/${uid(906)}/${uid(907)}.json.12.part`,policySha256:'a'.repeat(64)};
 assert.deepEqual(decodeAction(a,A,generation),a);
 for(const path of [a.objectPath.replace('.12.part','.0.part'),a.objectPath.replace('.12.part','.01.part'),a.objectPath.replace(A,B),a.objectPath+'/..',a.objectPath+'.json'])
  assert.throws(()=>decodeAction({...a,objectPath:path},A,generation),/CLOSURE_RESPONSE_INVALID/);
 const calls=[],transport={signal:new AbortController().signal,rpc:async(name,args)=>{calls.push(name);if(name==='rpc_claim_account_closure_action_service')return a;
  assert.equal(name,'rpc_complete_account_closure_action_service');assert.equal(args.p_evidence,'STORAGE_OBJECT_ABSENT');return{...a,state:'VERIFIED',evidence:args.p_evidence};},
  request:async(path,init)=>{calls.push(init.method);assert.equal(init.method,'GET');assert.equal(path,'/storage/v1/object/data-export-artifacts/'+a.objectPath);return absent();}};
 assert.equal((await executeClosureStep(transport,A,generation)).kind,'STEP_VERIFIED');assert.deepEqual(calls,['rpc_claim_account_closure_action_service','GET','rpc_complete_account_closure_action_service']);
});

test('sequential download parts preserve the one-in-flight guard without the old ten-parts-per-minute ceiling',()=>{
 const {reserve}=sourceLoader({})('supabase/functions/_shared/data-export.ts');
 for(let i=0;i<20;i++){const release=reserve(A,true);assert.throws(()=>reserve(A,true),/RATE_LIMITED/);release();}
});

function directoryBrowser(t,options={}){
 const base=fs.mkdtempSync(path.join(os.tmpdir(),'uskoci-web-export-'));t.after(()=>fs.rmSync(base,{recursive:true,force:true}));
 const handles=new Map(),events=[];let target=null;
 const missing=()=>new DOMException('synthetic missing','NotFoundError');
 const make=(name)=>({name,kind:'file',async getFile(){const filePath=path.join(base,name);if(!fs.existsSync(filePath))throw missing();const value=new Blob([fs.readFileSync(filePath)]);Object.defineProperty(value,'lastModified',{value:Math.trunc(fs.statSync(filePath).mtimeMs)});return value;},
  async isSameEntry(other){return other===this;},
  async createWritable(config){assert.deepEqual(config,{keepExistingData:true,mode:'exclusive'});events.push('lock');await options.beforeLock?.(path.join(base,name));
   const swap=path.join(base,name+'.swap');fs.copyFileSync(path.join(base,name),swap);const fd=fs.openSync(swap,'r+');let closed=false;
   return {async write(bytes){assert.equal(closed,false);events.push('write-start');fs.writeSync(fd,bytes);events.push('write-end');await options.afterWrite?.();},
    async close(){events.push('close');fs.closeSync(fd);closed=true;fs.renameSync(swap,path.join(base,name));if(options.corruptOnClose){const bytes=fs.readFileSync(path.join(base,name));bytes[0]^=1;fs.writeFileSync(path.join(base,name),bytes);}await options.afterClose?.(path.join(base,name));},
    async abort(){assert.equal(closed,false);events.push('abort');fs.closeSync(fd);closed=true;fs.unlinkSync(swap);}};
  }});
 const directory={async getFileHandle(name,config){events.push(config?.create?'create':'get');target=name;
  if(!handles.has(name)){if(!config?.create)throw missing();fs.closeSync(fs.openSync(path.join(base,name),'wx'));handles.set(name,make(name));}return handles.get(name);},
  async removeEntry(name){events.push('remove');fs.unlinkSync(path.join(base,name));handles.delete(name);}};
 const held=new Set(),locks={async request(name,config,callback){assert.match(name,/^uskoci-export:uskoci-izvoz-/);assert.deepEqual(config,{mode:'exclusive',ifAvailable:true});
  if(held.has(name))return callback(null);held.add(name);events.push('origin-lock');try{return await callback({name,mode:'exclusive'});}finally{held.delete(name);events.push('origin-release');}}};
 const tab=()=>sourceLoader({}, {window:{showDirectoryPicker:async config=>{assert.deepEqual(config,{mode:'readwrite'});events.push('pick');return directory;}},navigator:{locks},crypto:webcrypto})('src/lib/dataExportFile.web.ts').saveDataExportFile;
 return {save:tab(),tab,events,files:()=>fs.readdirSync(base),read:()=>fs.readFileSync(path.join(base,target)),seed:(name,bytes)=>{fs.writeFileSync(path.join(base,name),bytes);handles.set(name,make(name));}};
}
const smallFile=()=>{const data=new Uint8Array([123,125]);return{receiptId:uid(960),artifactGeneration:uid(961),artifactExpiresAt:new Date(Date.now()+60000).toISOString(),
 byteLength:data.length,sha256:sha(data),md5:md5(data),readPart:async index=>{assert.equal(index,0);return new Uint8Array(data);}};};

test('directory streaming saves the same complete JSON and verifies it through bounded physical slices',async t=>{
 const h=await host(t);const original=Buffer.from(crossing());await h.f.source(original.toString('utf8'));const req=await h.f.request();await h.prepare(req.receiptId);
 const file=(await h.client().downloadExport(await h.descriptor(req.receiptId))).podatak,n=directoryBrowser(t);
 const result=await n.save({artifact:file,isCurrent:()=>true,signal:new AbortController().signal});
 assert.equal(result.status,'SAVED');assert.equal(sha(n.read()),sha(original));assert.equal(n.events.filter(e=>e==='write-end').length,2);
 assert.equal(n.events.includes('abort'),false);assert.equal(n.events.includes('remove'),false);assert.equal(n.files().length,1);
});

test('directory stream aborts its swap before deleting an owned empty entry; preexisting and concurrently changed files survive',async t=>{
 let current=true;const stale=directoryBrowser(t,{afterWrite:()=>{current=false;}});
 assert.equal((await stale.save({artifact:smallFile(),isCurrent:()=>current,signal:new AbortController().signal})).status,'STALE');
 assert.ok(stale.events.indexOf('abort')<stale.events.indexOf('remove'));assert.deepEqual(stale.files(),[]);
 const file=smallFile(),name=`uskoci-izvoz-${file.receiptId}-${file.artifactGeneration}.json`,old=Buffer.from('preexisting user content');
 const existing=directoryBrowser(t);existing.seed(name,old);
 assert.deepEqual(await existing.save({artifact:{...file,readPart:()=>assert.fail('No download to an existing entry')},isCurrent:()=>true,signal:new AbortController().signal}),{status:'FAILED',code:'EXISTS'});
 assert.deepEqual(existing.read(),old);assert.equal(existing.events.includes('lock'),false);assert.equal(existing.events.includes('remove'),false);
 const raced=directoryBrowser(t,{beforeLock:async p=>fs.writeFileSync(p,old)});
 assert.deepEqual(await raced.save({artifact:{...file,readPart:()=>assert.fail('No download after creation race')},isCurrent:()=>true,signal:new AbortController().signal}),{status:'FAILED',code:'EXISTS'});
 assert.deepEqual(raced.read(),old);assert.equal(raced.events.includes('abort'),true);assert.equal(raced.events.includes('remove'),false);
});

test('web physical readback preserves an unverified committed file; async native digest retirement never reports SAVED',async t=>{
 const corrupt=directoryBrowser(t,{corruptOnClose:true});
 assert.deepEqual(await corrupt.save({artifact:smallFile(),isCurrent:()=>true,signal:new AbortController().signal}),{status:'FAILED',code:'CLEANUP_FAILED'});
 assert.equal(corrupt.files().length,1);assert.equal(corrupt.events.includes('remove'),false);
 let current=true,digests=0;const n=native(t,{beforeDigest:async()=>{digests++;current=false;}});
 const result=await n.save({artifact:smallFile(),isCurrent:()=>current,signal:new AbortController().signal});
 assert.equal(digests,1);assert.equal(result.status,'STALE');assert.deepEqual(n.files(),[]);
});

test('post-close cleanup re-proves its own content and never deletes a later writer version even with matching size and timestamp',async t=>{
 let current=true;
 const owned=directoryBrowser(t,{afterClose:()=>{current=false;}});
 assert.equal((await owned.save({artifact:smallFile(),isCurrent:()=>current,signal:new AbortController().signal})).status,'STALE');
 assert.deepEqual(owned.files(),[]);assert.ok(owned.events.indexOf('close')<owned.events.indexOf('remove'));
 const foreign=Buffer.from('[]'),changed=directoryBrowser(t,{afterClose:async file=>{
  const stat=fs.statSync(file);fs.writeFileSync(file,foreign);fs.utimesSync(file,stat.atime,stat.mtime);
 }});
 assert.deepEqual(await changed.save({artifact:smallFile(),isCurrent:()=>true,signal:new AbortController().signal}),{status:'FAILED',code:'CLEANUP_FAILED'});
 assert.deepEqual(changed.read(),foreign);assert.equal(changed.events.includes('remove'),false);
});

test('two app tabs lock before existence/create and a refused exclusive writer never owns a deletable empty entry',async t=>{
 let release,arrive;const blocked=new Promise(resolve=>{release=resolve;}),created=new Promise(resolve=>{arrive=resolve;});
 const n=directoryBrowser(t,{beforeLock:async()=>{arrive();await blocked;}}),file=smallFile(),options={artifact:file,isCurrent:()=>true,signal:new AbortController().signal};
 const first=n.save(options);await created;
 assert.deepEqual(await n.tab()(options),{status:'BUSY'});assert.equal(n.events.filter(e=>e==='create').length,1);assert.equal(n.events.includes('remove'),false);
 release();assert.equal((await first).status,'SAVED');assert.deepEqual(n.read(),Buffer.from('{}'));
 const refused=directoryBrowser(t,{beforeLock:async()=>{throw new DOMException('synthetic held lock','NoModificationAllowedError');}});
 assert.deepEqual(await refused.save(options),{status:'FAILED',code:'CLEANUP_FAILED'});
 assert.equal(refused.events.includes('remove'),false);assert.deepEqual(refused.read(),Buffer.alloc(0));
 assert.ok(refused.events.indexOf('origin-release')>refused.events.indexOf('lock'));
});

test('an expired grant in a delayed confirmed-session response releases no bytes',async t=>{
 let confirmed=false;const h=await host(t,{afterRpc:async({name,value,advance})=>{if(name==='rpc_confirm_data_export_download'){assert.equal(value,true);confirmed=true;advance(1_000_000);}}});
 const req=await h.f.request();await h.prepare(req.receiptId);const a=await h.f.artifact();
 const response=await h.downloadPart({receiptId:req.receiptId,artifactGeneration:a.id,partIndex:0});
 assert.equal(confirmed,true);assert.equal(response.status,409);assert.match(await response.text(),/EXPORT_NOT_AVAILABLE/);assert.deepEqual(h.logs,[]);
});
