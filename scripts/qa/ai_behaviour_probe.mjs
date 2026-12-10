// WI-30 / O-32: opt-in paid AI behaviour probe on DEV through the normal owned app path (same transport as the phone).
// Never publishes or activates; never retries a turn. Credentials and key come from the environment only.
// Usage: QA_EMAIL=.. QA_PASSWORD=.. QA_KEY=.. node scripts/qa/ai_behaviour_probe.mjs <NEED|WORKER> <scenarios.json> <out.jsonl>
import { createClient } from '@supabase/supabase-js';
import { createRequire } from 'node:module';
import { readFileSync, existsSync, statSync, appendFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { randomUUID } from 'node:crypto';
import path from 'node:path';
const require=createRequire(import.meta.url);
// Optional: run the Edge functions in a chosen Supabase region (e.g. eu-central-1, next to the DEV database and to users in
// Serbia) instead of the one nearest to this machine. Only the probe's own fetch is wrapped; the app transport is unchanged.
if(process.env.QA_EDGE_REGION){const base=globalThis.fetch;globalThis.fetch=(url,init={})=>String(url).includes('/functions/v1/')
 ?base(url,{...init,headers:{...(init.headers??{}),'x-region':process.env.QA_EDGE_REGION}}):base(url,init);}
const ROOT=fileURLToPath(new URL('../../',import.meta.url));
const DEV='https://leqcwgzvjsxugfgzdmth.supabase.co';
const need=(n,m)=>{const v=process.env[n];if(!v)throw Error('MISSING_ENV:'+n);return v;};
function loadTransport(){
 const ts=require('typescript'),cache=new Map();
 const stubs={'expo/fetch':{fetch},'src/store/sesija.ts':{sesijaSada:()=>null},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('NO_NATIVE_SDK');}}};
 function load(rel){
  if(Object.hasOwn(stubs,rel))return stubs[rel];
  const file=['','.ts','.tsx','.js','.mjs'].map(e=>path.resolve(ROOT,rel+e)).find(f=>existsSync(f)&&statSync(f).isFile());
  if(!file)throw Error('IMPORT_MISSING:'+rel);
  rel=path.relative(ROOT,file).replaceAll(path.sep,'/');
  if(Object.hasOwn(stubs,rel))return stubs[rel];
  if(cache.has(rel))return cache.get(rel).exports;
  const js=ts.transpileModule(readFileSync(file,'utf8'),{fileName:file,compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  const m={exports:{}};cache.set(rel,m);
  new Function('require','module','exports',js)(s=>{
   if(s.startsWith('.'))return load(path.relative(ROOT,path.resolve(path.dirname(file),s)).replaceAll(path.sep,'/'));
   if(Object.hasOwn(stubs,s))return stubs[s];throw Error('EXTERNAL_IMPORT:'+s);},m,m.exports);
  return m.exports;
 }
 return load('src/data/aiNeedTurnStream.ts').requestAiTurnStream;
}
async function rpc(c,name,args){const {data,error}=await c.rpc(name,args);if(error)throw Error(name+':'+(error.code??'')+':'+error.message);return data;}
async function main(){
 const [purpose,scenFile,out]=process.argv.slice(2);
 const isNeed=purpose==='NEED';
 const key=need('QA_KEY'),client=createClient(DEV,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:auth,error}=await client.auth.signInWithPassword({email:need('QA_EMAIL'),password:need('QA_PASSWORD')});
 if(error)throw Error('AUTH_FAILED');
 const token=auth.session.access_token,accountId=auth.user.id,transport=loadTransport();
 const only=process.env.QA_ONLY?.split(',');let lastStart=-1e9;
 for(const sc of JSON.parse(readFileSync(scenFile,'utf8'))){
  if(only&&!only.includes(sc.id))continue;
  const opened=await rpc(client,isNeed?'rpc_ai_open_need_conversation_owned_v2':'rpc_open_worker_ai',{p_client_request_id:randomUUID()});
  const conversationId=opened.conversationId;
  for(const [i,text] of sc.turns.entries()){
   // The server allows 6 turns a minute per account; keep under it instead of being refused.
   const gap=11000-(performance.now()-lastStart);if(gap>0)await new Promise(r=>setTimeout(r,gap));lastStart=performance.now();
   const clientRequestId=randomUUID(),t0=performance.now();let preview='',ttftMs=null;
   const res=await transport({endpoint:isNeed?'uskoci-ai-interview':'uskoci-worker-interview',url:DEV,anonKey:key,accessToken:token,
    conversationId,clientRequestId,text,deadline:Date.now()+55000,current:()=>true,onText:d=>{if(ttftMs===null&&d)ttftMs=Math.round(performance.now()-t0);preview+=d;},onConversationIntent:()=>{}});
   const ms=Math.round(performance.now()-t0);
   let snap=null,err=res.error?.message??null;
   try{snap=await rpc(client,isNeed?'rpc_ai_need_review_v2':'rpc_read_worker_ai_taxonomy',{p_conversation_id:conversationId});}catch(e){err=(err?err+' | ':'')+e.message;}
   let assistant=null;
   try{const {data}=await client.from('ai_messages').select('body,role,sequence_no').eq('conversation_id',conversationId).order('sequence_no',{ascending:false}).limit(1);
    assistant=data?.[0]?.role!=='user'?data?.[0]?.body??null:null;}catch{}
   const row={scenario:sc.id,purpose,turn:i+1,user:text,assistant,ms,ttftMs,error:err,turnState:res.data?.state??null,preview,turnData:res.data,snapshot:snap};
   appendFileSync(out,JSON.stringify(row)+'\n');
   console.log(sc.id,i+1,'ttft='+ttftMs+'ms','total='+ms+'ms',err??'',res.data?.state??'');
   if(err||res.data?.state!=='SUCCEEDED')break;
  }
 }
 await client.auth.signOut({scope:'local'});
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
