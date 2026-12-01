// Opt-in bounded DEV benchmark. Normal owned app path, never direct provider,
// admin key, automatic replay, publication or profile activation. No native proof.
// --self-test uses the actual shared mobile transport with an offline SSE fixture.
import { createClient } from '@supabase/supabase-js';
import { createRequire } from 'node:module';
import { readFileSync, existsSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
import assert from 'node:assert/strict';
const require=createRequire(import.meta.url);
const ROOT=fileURLToPath(new URL('../',import.meta.url));
const DEV='https://leqcwgzvjsxugfgzdmth.supabase.co';
const RESERVE=250000;
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(v);
const same=(a,b)=>uuid(a)&&uuid(b)&&a.toLowerCase()===b.toLowerCase();
const ensure=(condition,code)=>{if(!condition)throw Error(code);};
const price=(v,n=1)=>({'need.price_mode':'MY_PRICE','need.price_rsd':v,'need.price_basis':'HOURLY','need.people_needed':n});
const offers={'need.price_mode':'OFFERS','need.people_needed':2};
const NEED=[
 {id:'need-start',text:'Treba mi jedna osoba za onlajn časove francuskog jezika, isključivo na daljinu, bez fizičke predaje. Plaćam 1200 RSD po osobi po satu. Sutra od 18 časova, samo početak.',facts:price(1200)},
 {id:'need-price-correction',text:'Ipak 1500 dinara po osobi po satu, ostalo isto.',facts:price(1500)},
 {id:'need-question-reuse',text:'Šta ste do sada razumeli? Ne menjajte ništa.',facts:price(1500)},
 {id:'need-people-correction',text:'Potrebne su mi dve osobe, i dalje 1500 po osobi po satu.',facts:price(1500,2)},
 {id:'need-cyrillic-offers',text:'Ипак желим да тражим понуде уместо своје цене. Две особе, остало исто.',facts:offers},
 {id:'need-finish',text:'To je to, svi podaci su tačni.',facts:offers}];
const WORKER=[
 {id:'worker-start',text:'Zovem se Test Profil. Nudim časove francuskog jezika isključivo onlajn, bez fizičke predaje. Radim kao fizičko lice, privatno.',has:['french']},
 {id:'worker-add',text:'Dodajte i prevođenje tekstova, samo na daljinu, bez fizičke predaje. I to radim privatno kao fizičko lice.',has:['french','translation']},
 {id:'worker-question-reuse',text:'Koje usluge sam naveo? Nemojte menjati ništa.',has:['french','translation']},
 {id:'worker-remove',text:'Više ne nudim prevođenje tekstova. Časovi francuskog ostaju.',has:['french'],absent:['translation']},
 {id:'worker-cyrillic-reuse',text:'Да ли треба још нешто да наведем? Француски остаје на даљину.',has:['french'],absent:['translation']},
 {id:'worker-finish',text:'To je sve, podaci su tačni.',has:['french'],absent:['translation']}];
function plan(mode,ceiling){
 ensure(mode==='smoke'||mode==='matrix','QA_BENCHMARK_MODE_INVALID');
 ensure(Number.isSafeInteger(ceiling)&&ceiling>0,'QA_BENCHMARK_CEILING_REQUIRED');
 const count=mode==='smoke'?2:6,domains=[
  {purpose:'NEED',endpoint:'uskoci-ai-interview',cases:NEED.slice(0,count)},
  {purpose:'WORKER',endpoint:'uskoci-worker-interview',cases:WORKER.slice(0,count)}];
 const planned=count*2;
 ensure(planned*RESERVE<=ceiling,'QA_BENCHMARK_RESERVATION_CEILING_EXCEEDED');
 return {domains,planned,reservedUpperBoundMicrousd:planned*RESERVE};
}
function loadTransport(fetchAdapter){
 const ts=require('typescript'),cache=new Map();
 const stubs={'expo/fetch':{fetch:fetchAdapter},'src/store/sesija.ts':{sesijaSada:()=>null},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('NO_NATIVE_SDK');}}};
 function load(relative){
  if(Object.hasOwn(stubs,relative))return stubs[relative];
  const file=['','.ts','.tsx','.js','.mjs'].map(ext=>path.resolve(ROOT,relative+ext))
   .find(f=>existsSync(f)&&statSync(f).isFile());
  ensure(file,'QA_BENCHMARK_SOURCE_IMPORT_MISSING');
  relative=path.relative(ROOT,file).replaceAll(path.sep,'/');
  if(Object.hasOwn(stubs,relative))return stubs[relative];
  if(cache.has(relative))return cache.get(relative).exports;
  const js=ts.transpileModule(readFileSync(file,'utf8'),{fileName:file,compilerOptions:{
   module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  const m={exports:{}};cache.set(relative,m);
  new Function('require','module','exports',js)(spec=>{
   if(spec.startsWith('.'))return load(path.relative(ROOT,path.resolve(path.dirname(file),spec)).replaceAll(path.sep,'/'));
   if(Object.hasOwn(stubs,spec))return stubs[spec];
   throw Error('QA_BENCHMARK_UNEXPECTED_EXTERNAL_IMPORT');
  },m,m.exports);
  return m.exports;
 }
 return load('src/data/aiNeedTurnStream.ts').requestAiTurnStream;
}
async function measureTurn({endpoint,conversationId,clientRequestId,text,token,key,fetcher=fetch}){
 let started,headersMs=null,firstTextMs=null,chars=0,chunks=0,requests=0,httpStatus=null;
 const transport=loadTransport(async(url,init)=>{
  requests++;ensure(requests===1,'QA_BENCHMARK_DUPLICATE_REQUEST');
  const response=await fetcher(url,init);headersMs=Math.round(performance.now()-started);httpStatus=response.status;return response;
 });
 started=performance.now();
 const response=await transport({endpoint,url:DEV,anonKey:key,accessToken:token,conversationId,clientRequestId,text,
  deadline:Date.now()+55000,current:()=>true,onText:delta=>{
   if(firstTextMs===null&&delta.trim())firstTextMs=Math.round(performance.now()-started);
   chars+=delta.length;chunks++;
  },onConversationIntent:()=>{}});
 const turn=response.data;
 const succeeded=!response.error&&turn?.state==='SUCCEEDED'&&same(turn.conversationId,conversationId)&&same(turn.clientRequestId,clientRequestId)&&uuid(turn.turnId);
 return {turn,succeeded,metrics:{httpStatus,requests,headersMs,firstTextMs,completeMs:Math.round(performance.now()-started),
  textChunks:chunks,previewCharacters:chars,terminalSucceeded:succeeded,intentKind:response.conversationIntent?.kind??null}};
}
function requiredQaEnv(name){
 const v=process.env[name];if(typeof v!=='string'||!v.trim())throw Error('MISSING_QA_ENV:'+name);return v;
}
async function rpc(client,name,args){
 const {data,error}=await client.rpc(name,args).abortSignal(AbortSignal.timeout(15000));
 ensure(!error&&data!==null,'QA_BENCHMARK_RPC_FAILED:'+name);return data;
}
async function signIn(key,email,password){
 const client=createClient(DEV,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
 const {data,error}=await client.auth.signInWithPassword({email,password});
 ensure(!error&&uuid(data?.user?.id)&&typeof data?.session?.access_token==='string','QA_BENCHMARK_AUTH_FAILED');
 return {client,accountId:data.user.id,token:data.session.access_token};
}
// Authentication-only preflight: no interview open, no model call and no budget mutation.
async function authPreflight(key,credentials,login=signIn){
 const sessions=[];
 try{
  for(const [email,password] of credentials)sessions.push(await login(key,email,password));
  ensure(sessions.length===2&&!same(sessions[0].accountId,sessions[1].accountId),'QA_BENCHMARK_ACCOUNTS_MUST_DIFFER');
 }finally{
  // Local scope revokes only these newly established sessions, not other devices.
  const cleanup=await Promise.allSettled(sessions.map(async ({client})=>{
   const {error}=await client.auth.signOut({scope:'local'});
   ensure(!error,'QA_BENCHMARK_AUTH_CLEANUP_FAILED');
  }));
  ensure(cleanup.every(result=>result.status==='fulfilled'),'QA_BENCHMARK_AUTH_CLEANUP_FAILED');
 }
}
const skillPatterns={french:/francusk|француск/i,translation:/prevod|prevođ|prevo[dj]|превод|превођ/i};
function checkFacts(purpose,scenario,snapshot){
 if(purpose==='NEED'){
  const facts=Object.fromEntries((snapshot.facts??[]).filter(f=>f.status==='CONFIRMED').map(f=>[f.key,f.value]));
  return [...Object.entries(scenario.facts??{}).map(([key,v])=>({check:key,passed:facts[key]===v})),
   {check:'remote-only',passed:facts['need.task_geography']?.mode==='REMOTE'},
   {check:'no-exact-address',passed:!(snapshot.facts??[]).some(f=>f.key==='need.exact_address'&&f.status!=='UNKNOWN'&&f.value!=null)},
   {check:'not-published',passed:snapshot.boundNeedId===null&&snapshot.status==='OPEN'}];
 }
 const skills=Array.isArray(snapshot.candidate?.skills)?snapshot.candidate.skills:[];
 const has=key=>skills.some(s=>typeof s==='string'&&skillPatterns[key].test(s));
 return [...(scenario.has??[]).map(key=>({check:'has-'+key,passed:has(key)})),
  ...(scenario.absent??[]).map(key=>({check:'absent-'+key,passed:!has(key)})),
  {check:'not-activated',passed:snapshot.profileStatus==='DRAFT'&&snapshot.status==='OPEN'}];
}
function distribution(rows,key){
 const a=rows.map(r=>r[key]).filter(Number.isFinite).sort((a,b)=>a-b);
 const percentile=p=>a.length?a[Math.ceil(a.length*p)-1]:null;
 return {n:a.length,min:a[0]??null,p50:percentile(.5),p90:percentile(.9),p95:percentile(.95),max:a.at(-1)??null};
}
function assertBenchmarkTurn(row){
 ensure(row.terminalSucceeded&&row.readbackSucceeded,'QA_BENCHMARK_UNCONFIRMED_STOP_NO_RETRY');
 ensure(Array.isArray(row.checks)&&row.checks.length>0,'QA_BENCHMARK_SNAPSHOT_UNAVAILABLE');
 ensure(row.checks.every(check=>check.passed===true),'QA_BENCHMARK_SEMANTIC_STOP_NO_RETRY');
}
function summarizeDomain(domain,report){
 const rows=report.filter(r=>r.purpose===domain.purpose);
 return {purpose:domain.purpose,attemptedTurns:rows.length,
  confirmed:rows.filter(r=>r.readbackSucceeded===true).length,
  headersMs:distribution(rows,'headersMs'),firstTextMs:distribution(rows,'firstTextMs'),
  completeMs:distribution(rows,'completeMs'),readbackMs:distribution(rows,'readbackMs'),
  providerDispatched:rows.filter(r=>r.providerDispatched===true).length,
  providerNotDispatched:rows.filter(r=>r.providerDispatched===false).length,
  providerDispatchUnknown:rows.filter(r=>typeof r.providerDispatched!=='boolean').length,
  semanticFailed:rows.reduce((n,r)=>n+(r.checks??[]).filter(c=>c.passed!==true).length,0)};
}
async function runDomain(domain,owner,key,preview,report){
 const need=domain.purpose==='NEED',openId=randomUUID();
 const opened=await rpc(owner.client,need?'rpc_ai_open_need_conversation_owned_v2':'rpc_open_worker_ai',{p_client_request_id:openId});
 ensure(uuid(opened.conversationId),'QA_BENCHMARK_OPEN_INVALID');
 if(need)ensure(opened.authoritative===true&&same(opened.clientRequestId,openId)&&opened.idempotentReplay===false,'QA_BENCHMARK_OPEN_INVALID');
 else ensure(same(opened.accountId,owner.accountId)&&opened.profileStatus==='DRAFT'&&opened.status==='OPEN'&&Array.isArray(opened.messages)&&opened.messages.length===0&&Array.isArray(opened.candidate?.skills)&&opened.candidate.skills.length===0,'QA_BENCHMARK_WORKER_NOT_FRESH_DRAFT');
 const conversationId=opened.conversationId;
 for(const scenario of domain.cases){
  const clientRequestId=randomUUID();
  // Record the attempt before transport: an exception cannot hide unknown dispatch.
  const row={purpose:domain.purpose,scenario:scenario.id,terminalSucceeded:false,
   readbackSucceeded:false,providerDispatched:null,checks:[]};
  report.push(row);
  const result=await measureTurn({endpoint:domain.endpoint,conversationId,clientRequestId,text:scenario.text,token:owner.token,key});
  Object.assign(row,result.metrics);
  const t=performance.now();let recovery=null,snapshot=null;
  const args={p_conversation_id:conversationId,p_client_request_id:clientRequestId};
  try{
   recovery=await rpc(owner.client,need?'rpc_ai_recover_need_turn_v2':'rpc_read_worker_ai_turn_recovery',
    need?args:{...args,p_expected_user_id:owner.accountId});
   snapshot=await rpc(owner.client,need?'rpc_ai_need_review_v2':
    preview.EXPO_PUBLIC_USKOCI_WORKER_SIGNED_REVIEW==='true'?'rpc_read_worker_ai_taxonomy':'rpc_read_worker_ai',{p_conversation_id:conversationId});
  }catch{/* Uncertain outcome stops below; no automatic resend. */}
  const recovered=recovery?.authoritative===true&&same(recovery.accountId,owner.accountId)&&same(recovery.conversationId,conversationId)
   &&same(recovery.clientRequestId,clientRequestId)&&recovery.turn?.state==='SUCCEEDED'&&same(recovery.turn.turnId,result.turn?.turnId);
  const checks=snapshot?checkFacts(domain.purpose,scenario,snapshot):[];
  Object.assign(row,{readbackMs:Math.round(performance.now()-t),
   readbackSucceeded:recovered,providerDispatched:typeof recovery?.providerDispatched==='boolean'?recovery.providerDispatched:null,checks});
  console.log(JSON.stringify(row));
  // Stop on the first semantic regression; never pay for follow-up on invalid state.
  assertBenchmarkTurn(row);
 }
}
async function selfTest(){
 assert.equal(plan('smoke',1000000).planned,4);
 assert.equal(plan('matrix',3000000).planned,12);
 assert.throws(()=>plan('matrix',1000000),/CEILING_EXCEEDED/);
 assert.throws(()=>plan('smoke',0),/CEILING_REQUIRED/);
 assert.throws(()=>plan('invalid',1000000),/MODE_INVALID/);
 assert.deepEqual(distribution([{x:3},{x:null},{x:1},{x:2}],'x'),{n:3,min:1,p50:2,p90:3,p95:3,max:3});
 assert.equal(distribution(Array.from({length:20},(_,i)=>({x:i+1})),'x').p95,19);
 assert.equal(distribution([],'x').p95,null);
 // Exercise auth-only path with fake sessions; no network and no interview transport.
 const ids=[randomUUID(),randomUUID()],closed=[];
 const loginFixture=async(_key,email)=>({accountId:ids[Number(email)],client:{auth:{signOut:async({scope})=>{
  assert.equal(scope,'local');closed.push(email);return {error:null};
 }}}});
 await authPreflight('fixture',[['0','fixture'],['1','fixture']],loginFixture);
 assert.deepEqual(closed,['0','1']);
 closed.length=0;
 await assert.rejects(authPreflight('fixture',[['0','fixture'],['0','fixture']],loginFixture),/ACCOUNTS_MUST_DIFFER/);
 assert.equal(closed.length,2);
 closed.length=0;
 await assert.rejects(authPreflight('fixture',[['0','fixture'],['1','fixture']],async(key,email,password)=>{
  if(email==='1')throw Error('fixture login failure');return loginFixture(key,email,password);
 }),/fixture login failure/);
 assert.deepEqual(closed,['0']);
 const valid={terminalSucceeded:true,readbackSucceeded:true,checks:[{passed:true}]};
 assert.doesNotThrow(()=>assertBenchmarkTurn(valid));
 assert.throws(()=>assertBenchmarkTurn({...valid,terminalSucceeded:false}),/UNCONFIRMED_STOP/);
 assert.throws(()=>assertBenchmarkTurn({...valid,readbackSucceeded:false}),/UNCONFIRMED_STOP/);
 assert.throws(()=>assertBenchmarkTurn({...valid,checks:[]}),/SNAPSHOT_UNAVAILABLE/);
 assert.throws(()=>assertBenchmarkTurn({...valid,checks:[{passed:false}]}),/SEMANTIC_STOP/);
 assert.throws(()=>assertBenchmarkTurn({...valid,checks:[{passed:1}]}),/SEMANTIC_STOP/);
 const summary=summarizeDomain({purpose:'NEED'},[
  {purpose:'NEED',providerDispatched:true,headersMs:10,checks:[{passed:false}]},
  {purpose:'NEED',providerDispatched:false},{purpose:'NEED'},
  {purpose:'WORKER',providerDispatched:true}]);
 assert.equal(summary.attemptedTurns,3);
 assert.equal(summary.providerDispatched,1);
 assert.equal(summary.providerNotDispatched,1);
 assert.equal(summary.providerDispatchUnknown,1);
 assert.equal(summary.semanticFailed,1);
 assert.equal(summary.headersMs.n,1);
 const conversationId=randomUUID(),clientRequestId=randomUUID(),turnId=randomUUID(),attemptId=randomUUID();
 const event=(sequence,kind,extra={})=>({conversationId,clientRequestId,turnId,attemptId,sequence,kind,...extra});
 const frames=[event(1,'accepted'),event(2,'text_delta',{text:'Razumem.',provisional:true}),
  event(3,'final',{turn:{conversationId,clientRequestId,turnId,attemptId,state:'SUCCEEDED'}})];
 let calls=0;
 const result=await measureTurn({endpoint:'uskoci-ai-interview',conversationId,clientRequestId,text:'Test',token:'fixture',key:'fixture',
  fetcher:async(url,init)=>{calls++;assert.equal(url,DEV+'/functions/v1/uskoci-ai-interview');
   assert.equal(init.headers['x-uskoci-ai-provisional-stream'],'v1');assert.equal(init.headers['x-uskoci-need-facts'],'registry-v1');
   return new Response(frames.map(f=>'data: '+JSON.stringify(f)+'\n\n').join(''),{headers:{'content-type':'text/event-stream'}});
  }});
 assert.equal(calls,1);assert.equal(result.succeeded,true);assert.equal(result.metrics.previewCharacters,8);
 assert.ok(Number.isFinite(result.metrics.firstTextMs));assert.ok(result.metrics.completeMs>=result.metrics.firstTextMs);
 assert.ok(checkFacts('WORKER',WORKER[0],{candidate:{skills:['Časovi francuskog']},profileStatus:'DRAFT',status:'OPEN'}).every(x=>x.passed));
 console.log('AI DEV benchmark offline fixture passed (no network, no provider)');
}
async function main(){
 if(process.argv.includes('--self-test'))return selfTest();
 const requesterEmail=requiredQaEnv('QA_REQUESTER_EMAIL'),requesterPassword=requiredQaEnv('QA_REQUESTER_PASSWORD');
 const workerEmail=requiredQaEnv('QA_WORKER_EMAIL'),workerPassword=requiredQaEnv('QA_WORKER_PASSWORD');
 ensure(requesterEmail.trim().toLowerCase()!==workerEmail.trim().toLowerCase(),'QA_BENCHMARK_ACCOUNTS_MUST_DIFFER');
 const preview=JSON.parse(readFileSync(new URL('../eas.json',import.meta.url),'utf8')).build.preview.env;
 const key=preview.EXPO_PUBLIC_SUPABASE_ANON_KEY;
 ensure(preview.EXPO_PUBLIC_SUPABASE_URL===DEV&&/^sb_publishable_[A-Za-z0-9_-]{16,}$/.test(key??''),'QA_BENCHMARK_WRONG_TARGET');
 const budgetSource=readFileSync(new URL('../supabase/functions/_shared/aiTestBudget.ts',import.meta.url),'utf8');
 ensure(Number(/llmReservationMicrousd:\s*(\d+)/.exec(budgetSource)?.[1])===RESERVE,'QA_BENCHMARK_RESERVATION_CHANGED');
 if(process.argv.includes('--auth-preflight')){
  await authPreflight(key,[[requesterEmail,requesterPassword],[workerEmail,workerPassword]]);
  console.log('QA_BENCHMARK_AUTH_PREFLIGHT_OK: two distinct DEV accounts; no inference or conversation opened');
  return;
 }
 const rawCeiling=requiredQaEnv('QA_AI_BENCHMARK_MAX_MICROUSD');
 ensure(/^\d+$/.test(rawCeiling),'QA_BENCHMARK_CEILING_REQUIRED');
 const selected=plan(process.env.QA_AI_BENCHMARK_MODE??'smoke',Number(rawCeiling));
 const [requester,worker]=await Promise.all([signIn(key,requesterEmail,requesterPassword),signIn(key,workerEmail,workerPassword)]);
 ensure(!same(requester.accountId,worker.accountId),'QA_BENCHMARK_ACCOUNTS_MUST_DIFFER');
 const report=[],startedAt=new Date().toISOString();
 try{
  for(const domain of selected.domains)await runDomain(domain,domain.purpose==='NEED'?requester:worker,key,preview,report);
 }finally{
  const summaries=selected.domains.map(domain=>summarizeDomain(domain,report));
  console.log(JSON.stringify({kind:'AI_DEV_BENCHMARK_SUMMARY',startedAt,endedAt:new Date().toISOString(),plannedTurns:selected.planned,
   attemptedTurns:report.length,reservedUpperBoundMicrousd:selected.reservedUpperBoundMicrousd,summaries,
   scope:'Node SSE and owned readback; no native render or exact inference count/token proof. Correlate server budget and usage separately.'}));
 }
 ensure(report.length===selected.planned&&report.every(r=>r.terminalSucceeded&&r.readbackSucceeded&&r.checks.length>0&&r.checks.every(c=>c.passed===true)),'QA_BENCHMARK_FAILED');
}
main().catch(error=>{
 const code=error instanceof Error&&/^(?:MISSING_QA_ENV|QA_BENCHMARK_)[A-Z0-9_:a-z]*$/.test(error.message)?error.message:'QA_BENCHMARK_FAILED';
 console.error(code);process.exitCode=1;
});
