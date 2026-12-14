'use strict';
// Explicitly authorized, bounded LAB qualification. Real Auth, the existing mobile
// stream transport, and canonical owned readback. Never call the provider directly.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),ts=require('typescript');
const {LAB_URL,LAB_PUBLIC_KEY}=require('../../build-contract.cjs');
const ROOT=path.resolve(__dirname,'../../..'),PROJECT='fvyqqudqvizjrxaflhex';
const IDS={NEED:'00000000-0000-4000-8000-00000000fa61',WORKER:'00000000-0000-4000-8000-00000000fa62'};
const demand=(v,c)=>{if(!v)throw Error(c);},json=v=>JSON.stringify(v,null,2)+'\n',quote=s=>"'"+String(s).replaceAll("'","''")+"'";
const scenarios=()=>JSON.parse(fs.readFileSync(path.join(__dirname,'scenarios.json'),'utf8'));
const save=(base,name,value)=>fs.writeFileSync(path.join(base,name),typeof value==='string'?value:json(value),{mode:0o600});
const read=(base,name)=>JSON.parse(fs.readFileSync(path.join(base,name),'utf8'));
function privateDirectory(value){
 demand(value&&path.isAbsolute(value),'GEMINI_PRIVATE_DIRECTORY_REQUIRED');const base=path.resolve(value);
 demand(base!==ROOT&&!base.startsWith(ROOT+path.sep),'GEMINI_PRIVATE_DIRECTORY_OUTSIDE_REPO_REQUIRED');
 fs.mkdirSync(base,{recursive:true,mode:0o700});return base;
}
function persist(base,evidence){
 save(base,'evidence.json',evidence);
 // Contains only synthetic dialogue, public operation IDs, metrics and readbacks.
 save(__dirname,'live-execution.json',evidence);
}
function prepare(base){
 demand(!fs.existsSync(path.join(base,'credentials.json')),'GEMINI_EXISTING_FIXTURE_MUST_RESUME');
 const bcrypt=require(path.join(process.env.CODEX_PRIMARY_RUNTIME_NODE_MODULES,'bcryptjs'));
 const actors=Object.entries(IDS).map(([purpose,id])=>({purpose,id,
  email:`lab-gemini-${purpose.toLowerCase()}-${crypto.randomBytes(6).toString('hex')}@uskoci.invalid`,
  password:crypto.randomBytes(32).toString('base64url'),openId:crypto.randomUUID(),prepareId:crypto.randomUUID(),closureId:crypto.randomUUID()}));
 save(base,'credentials.json',{project:PROJECT,actors});
 const rows=actors.map(a=>`INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,is_anonymous,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
 VALUES('00000000-0000-0000-0000-000000000000',${quote(a.id)},'authenticated','authenticated',${quote(a.email)},${quote(bcrypt.hashSync(a.password,12))},clock_timestamp(),false,clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}',jsonb_build_object('full_name',${quote('LAB Gemini '+a.purpose)},'adult_self_attested_v1',true),'','','','');
 INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at)
 VALUES(${quote(a.id)},${quote(a.id)},'email',jsonb_build_object('sub',${quote(a.id)},'email',${quote(a.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());
 INSERT INTO private.ai_test_accounts_v5(account_id) VALUES(${quote(a.id)});`).join('\n');
 save(base,'seed.sql',`-- PRIVATE ephemeral salted password hashes: never commit this fixture.
 BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
 DO $guard$ BEGIN
 IF current_user<>'postgres' OR (SELECT system_identifier::text FROM pg_control_system())<>'7703760980994770283'
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.retention_ai_source_ready() IS DISTINCT FROM true
 OR NOT EXISTS(SELECT 1 FROM private.ai_test_budget_v5 WHERE singleton AND enabled AND ceiling_microusd=5000000 AND reserved_microusd<=ceiling_microusd AND reservation_cap_enforced)
 OR EXISTS(SELECT 1 FROM auth.users WHERE id IN('${IDS.NEED}','${IDS.WORKER}'))
 THEN RAISE EXCEPTION 'GEMINI_FIXTURE_TARGET_NOT_READY';END IF;END $guard$;
 SELECT set_config('request.jwt.claims','{}',true);
 ${rows}
 SET CONSTRAINTS ALL IMMEDIATE;
 SELECT jsonb_build_object('kind','GEMINI_SYNTHETIC_ACTORS_CREATED','accounts',(SELECT count(*) FROM public.app_accounts WHERE id IN('${IDS.NEED}','${IDS.WORKER}')),'eligible',(SELECT count(*) FROM auth.users WHERE id IN('${IDS.NEED}','${IDS.WORKER}') AND private.ai_account_eligible_v1(id))) AS proof;
 COMMIT;`);
 const evidence={project:PROJECT,status:'PREPARED',approval:{date:'2026-12-14',ownerText:'Odobravam do 5 USD za LAB Gemini testove',ceilingMicrousd:5000000,
  scope:'Global LAB ceiling including following owner phone tests; no DEV write, transfer, reset or other ceiling change.'},
  subjects:IDS,opened:{},turns:[],closures:{},runtime:{node:process.version},
  boundaries:{realAuth:false,paidProviderPossible:true,directProvider:false,serviceCredentialRead:false,published:false,activated:false,
   emailSent:false,pushRegistered:false,nativeDevice:false,measurement:'Node HTTP/mobile transport callbacks; not physical UI TTFT'}};
 persist(base,evidence);return {status:'PREPARED',actors:2,seedSha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(base,'seed.sql'))).digest('hex')};
}
function mobileTransport(fetchAdapter){
 const cache=new Map(),stubs={'expo/fetch':{fetch:fetchAdapter},'src/store/sesija.ts':{sesijaSada:()=>null},
  'src/data/supabaseClient.ts':{supabaseKlijent:()=>{throw Error('GEMINI_NATIVE_SDK_UNEXPECTED');}}};
 function load(relative){
  if(Object.hasOwn(stubs,relative))return stubs[relative];
  const filename=['','.ts','.tsx','.js','.mjs'].map(ext=>path.resolve(ROOT,relative+ext)).find(f=>fs.existsSync(f)&&fs.statSync(f).isFile());
  demand(filename,'GEMINI_TRANSPORT_IMPORT_MISSING');relative=path.relative(ROOT,filename).replaceAll(path.sep,'/');
  if(Object.hasOwn(stubs,relative))return stubs[relative];if(cache.has(relative))return cache.get(relative).exports;
  const js=ts.transpileModule(fs.readFileSync(filename,'utf8'),{fileName:filename,compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  const m={exports:{}};cache.set(relative,m);
  new Function('require','module','exports',js)(spec=>{
   if(spec.startsWith('.'))return load(path.relative(ROOT,path.resolve(path.dirname(filename),spec)).replaceAll(path.sep,'/'));
   if(Object.hasOwn(stubs,spec))return stubs[spec];throw Error('GEMINI_TRANSPORT_EXTERNAL_IMPORT');
  },m,m.exports);return m.exports;
 }
 return load('src/data/aiNeedTurnStream.ts').requestAiTurnStream;
}
async function measuredTurn({purpose,conversationId,clientRequestId,text,token}){
 const started=performance.now(),clock=()=>Math.round(performance.now()-started);
 const metrics={startedAt:new Date().toISOString(),headersMs:null,firstByteMs:null,acceptedEventMs:null,firstWordMs:null,completeMs:null,lastByteMs:null,
  httpStatus:null,requests:0,textChunks:0,responseBytes:0,wireComplete:false};
 let confirmedText='',wire='',trace=Promise.resolve();
 const transport=mobileTransport(async(url,init)=>{
  demand(++metrics.requests===1,'GEMINI_DUPLICATE_HTTP_REQUEST');
  demand(url===LAB_URL+'/functions/v1/'+(purpose==='NEED'?'uskoci-ai-interview':'uskoci-worker-interview'),'GEMINI_WRONG_EDGE_TARGET');
  const response=await fetch(url,init);metrics.headersMs=clock();metrics.httpStatus=response.status;
  if(!response.body)return response;
  const [clientBody,traceBody]=response.body.tee();
  trace=(async()=>{
   const reader=traceBody.getReader(),decoder=new TextDecoder();
   try{while(true){const part=await reader.read();if(part.done){metrics.wireComplete=true;break;}
    if(metrics.firstByteMs===null&&part.value.byteLength)metrics.firstByteMs=clock();
    metrics.lastByteMs=clock();metrics.responseBytes+=part.value.byteLength;
    demand(metrics.responseBytes<=262144,'GEMINI_TRACE_TOO_LARGE');wire+=decoder.decode(part.value,{stream:true});
    if(metrics.acceptedEventMs===null&&/"kind"\s*:\s*"accepted"/.test(wire))metrics.acceptedEventMs=clock();
   }wire+=decoder.decode();}catch(error){metrics.traceError=/^[A-Z0-9_]+$/.test(error.message)?error.message:'GEMINI_TRACE_INTERRUPTED';}
   finally{try{await reader.cancel();}catch{}}
  })();
  // The mobile transport intentionally releases a non-OK body immediately.
  // Finish this bounded observer first so an error response is not lost when
  // its AbortController is closed. This changes only diagnostic error capture.
  if(!response.ok)await trace;
  return new Response(clientBody,{status:response.status,headers:response.headers});
 });
 const result=await transport({endpoint:purpose==='NEED'?'uskoci-ai-interview':'uskoci-worker-interview',url:LAB_URL,anonKey:LAB_PUBLIC_KEY,
  accessToken:token,conversationId,clientRequestId,text,deadline:Date.now()+55000,current:()=>true,
  onText:delta=>{confirmedText+=delta;metrics.textChunks++;if(metrics.firstWordMs===null&&/\p{L}/u.test(delta))metrics.firstWordMs=clock();},onConversationIntent:()=>{}});
 metrics.completeMs=clock();await trace;
 return {metrics,confirmedText,wire,transportResult:result};
}
async function run(base,action,purpose,index){
 demand(LAB_URL===`https://${PROJECT}.supabase.co`,'GEMINI_LAB_TARGET_MISMATCH');
 const credentials=read(base,'credentials.json'),evidence=read(base,'evidence.json');
 demand(credentials.project===PROJECT&&credentials.actors.every(a=>IDS[a.purpose]===a.id),'GEMINI_ACTOR_MISMATCH');
 let sessions=fs.existsSync(path.join(base,'sessions.json'))?read(base,'sessions.json'):{};
 const persistNow=()=>persist(base,evidence);
 async function http(endpoint,body,token,timeout=20000){
  demand(endpoint.startsWith('/')&&!endpoint.includes('..'),'GEMINI_ENDPOINT_INVALID');
  const response=await fetch(LAB_URL+endpoint,{method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(timeout),
   headers:{apikey:LAB_PUBLIC_KEY,'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify(body??{})});
  const raw=await response.text();demand(raw.length<1048576,'GEMINI_RPC_RESPONSE_TOO_LARGE');
  let data;try{data=JSON.parse(raw);}catch{data={unparsed:raw};}
  return {status:response.status,data};
 }
 async function login(actor){
  const cached=sessions[actor.purpose];
  if(cached&&cached.expiresAt>Date.now()+60000)return cached.token;
  const response=await http('/auth/v1/token?grant_type=password',{email:actor.email,password:actor.password});
  demand(response.status===200&&response.data.user?.id===actor.id&&typeof response.data.access_token==='string','GEMINI_AUTH_FAILED');
  const claims=JSON.parse(Buffer.from(response.data.access_token.split('.')[1],'base64url'));
  demand(claims.sub===actor.id&&claims.iss===LAB_URL+'/auth/v1'&&typeof claims.session_id==='string','GEMINI_AUTH_OWNER_INVALID');
  sessions[actor.purpose]={token:response.data.access_token,expiresAt:claims.exp*1000};save(base,'sessions.json',sessions);
  evidence.boundaries.realAuth=true;persistNow();return sessions[actor.purpose].token;
 }
 async function rpc(actor,name,args){
  const response=await http('/rest/v1/rpc/'+name,args,await login(actor));
  if(response.status!==200){(evidence.rpcErrors??=[]).push({purpose:actor.purpose,name,...response,at:new Date().toISOString()});persistNow();throw Error('GEMINI_RPC_FAILED_'+name);}
  return response.data;
 }
 if(action==='open'){
  for(const actor of credentials.actors){
   if(evidence.opened[actor.purpose])continue;
   const value=await rpc(actor,actor.purpose==='NEED'?'rpc_ai_open_need_conversation_owned_v2':'rpc_open_worker_ai',{p_client_request_id:actor.openId});
   demand(typeof value.conversationId==='string','GEMINI_OPEN_UNCONFIRMED');
   evidence.opened[actor.purpose]={conversationId:value.conversationId,readback:value,at:new Date().toISOString()};persistNow();
  }evidence.status='OPENED';persistNow();return {status:evidence.status,conversations:Object.keys(evidence.opened)};
 }
 if(action==='turn'){
  const actor=credentials.actors.find(a=>a.purpose===purpose),scenario=scenarios()[purpose]?.[index];
  demand(actor&&scenario&&evidence.opened[purpose],'GEMINI_SCENARIO_INVALID');
  demand(!evidence.turns.some(t=>t.purpose===purpose&&t.scenario.id===scenario.id),'GEMINI_ATTEMPT_ALREADY_RECORDED_NO_AUTOMATIC_RETRY');
  demand(evidence.turns.length+(evidence.diagnostics?.length??0)<12,'GEMINI_CYCLE_TURN_BOUND_REACHED');
  const conversationId=evidence.opened[purpose].conversationId,clientRequestId=crypto.randomUUID();
  const row={purpose,accountId:actor.id,conversationId,clientRequestId,scenario,status:'ATTEMPTED_UNCONFIRMED'};
  evidence.turns.push(row);persistNow();
  const result=await measuredTurn({purpose,conversationId,clientRequestId,text:scenario.text,token:await login(actor)});
  Object.assign(row,result);persistNow();
  try{
   const started=performance.now();
   row.recovery=await rpc(actor,purpose==='NEED'?'rpc_ai_recover_need_turn_v2':'rpc_read_worker_ai_turn_recovery',{
    p_conversation_id:conversationId,p_client_request_id:clientRequestId,...(purpose==='WORKER'?{p_expected_user_id:actor.id}:{})});
   row.snapshot=await rpc(actor,purpose==='NEED'?'rpc_ai_need_review_v2':'rpc_read_worker_ai_taxonomy',{p_conversation_id:conversationId});
   row.readbackMs=Math.round(performance.now()-started);
   row.status=row.recovery?.authoritative===true&&row.recovery?.accountId===actor.id&&row.recovery?.turn?.state==='SUCCEEDED'?'SUCCEEDED_OWNED_READBACK':'UNCONFIRMED_OWNED_READBACK';
  }catch{row.status='READBACK_UNAVAILABLE';}
  evidence.status='LIVE_QUALIFICATION_IN_PROGRESS';persistNow();
  return {purpose,scenario:scenario.id,status:row.status,metrics:row.metrics,confirmedText:row.confirmedText,transportError:row.transportResult.error};
 }
 if(action==='diagnose-undispatched-need'){
  const actor=credentials.actors.find(a=>a.purpose==='NEED');
  const original=evidence.turns.find(t=>t.purpose==='NEED'&&t.scenario.id==='need-ambiguous');
  demand(actor&&original,'GEMINI_DIAGNOSTIC_SOURCE_REQUIRED');
  demand(!evidence.diagnostics?.length,'GEMINI_DIAGNOSTIC_ALREADY_RECORDED');
  demand(evidence.turns.length<12,'GEMINI_CYCLE_TURN_BOUND_REACHED');
  const args={p_conversation_id:original.conversationId,p_client_request_id:original.clientRequestId};
  const before=await rpc(actor,'rpc_ai_recover_need_turn_v2',args);
  demand(before.authoritative===true&&before.accountId===actor.id&&before.conversationId===original.conversationId
   &&before.clientRequestId===original.clientRequestId&&before.turn?.state==='FAILED'
   &&before.turn?.retryAllowed===true&&before.providerDispatched===false,'GEMINI_DIAGNOSTIC_RETRY_NOT_AUTHORIZED');
  const row={purpose:'NEED',kind:'EXPLICIT_SAME_REQUEST_JSON_RETRY',conversationId:original.conversationId,
   clientRequestId:original.clientRequestId,scenarioId:original.scenario.id,status:'ATTEMPTED',before};
  evidence.diagnostics=[row];persistNow();
  const token=await login(actor),started=performance.now(),elapsed=()=>Math.round(performance.now()-started);
  row.metrics={startedAt:new Date().toISOString(),headersMs:null,firstByteMs:null,completeMs:null,responseBytes:0};
  const response=await fetch(LAB_URL+'/functions/v1/uskoci-ai-interview',{method:'POST',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(55000),
   headers:{apikey:LAB_PUBLIC_KEY,Authorization:'Bearer '+token,'Content-Type':'application/json',Accept:'application/json',
    'x-uskoci-need-facts':'registry-v1'},
   body:JSON.stringify({conversationId:original.conversationId,clientRequestId:original.clientRequestId,text:original.scenario.text})});
  row.metrics.headersMs=elapsed();row.httpStatus=response.status;row.contentType=response.headers.get('content-type');
  const reader=response.body.getReader(),decoder=new TextDecoder();let raw='';
  while(true){const part=await reader.read();if(part.done)break;
   if(row.metrics.firstByteMs===null&&part.value.byteLength)row.metrics.firstByteMs=elapsed();
   row.metrics.responseBytes+=part.value.byteLength;demand(row.metrics.responseBytes<=262144,'GEMINI_DIAGNOSTIC_RESPONSE_TOO_LARGE');
   raw+=decoder.decode(part.value,{stream:true});}
  raw+=decoder.decode();row.metrics.completeMs=elapsed();row.raw=raw;
  try{row.body=JSON.parse(raw);}catch{row.body=null;}
  row.status='HTTP_RESPONSE_CAPTURED';persistNow();
  row.after=await rpc(actor,'rpc_ai_recover_need_turn_v2',args);persistNow();
  return {status:row.status,httpStatus:row.httpStatus,body:row.body,metrics:row.metrics,after:row.after};
 }
 if(action==='close'){
  for(const actor of credentials.actors){
   if(evidence.closures[actor.purpose])continue;
   await rpc(actor,'rpc_prepare_account_closure',{p_expected_user_id:actor.id,p_expected_revision:0,p_client_request_id:actor.prepareId});
   const review=await rpc(actor,'rpc_review_account_closure_execution',{p_expected_user_id:actor.id});
   demand(review.ready===true,'GEMINI_CLOSURE_NOT_READY');
   const started=await rpc(actor,'rpc_start_account_closure_execution',{p_expected_user_id:actor.id,p_request_id:review.requestId,
    p_expected_revision:review.revision,p_client_request_id:actor.closureId,p_policy_sha256:review.policySha256});
   demand(started.state==='EXECUTING'&&typeof started.generation==='string','GEMINI_CLOSURE_UNCONFIRMED');
   evidence.closures[actor.purpose]={accountId:actor.id,generation:started.generation,startedAt:new Date().toISOString()};persistNow();
  }evidence.status='LIVE_QUALIFICATION_CLOSURES_STARTED';persistNow();return {status:evidence.status,closures:evidence.closures};
 }
 if(action==='verify-closed'){
  for(const actor of credentials.actors){
   const result=await http('/auth/v1/token?grant_type=password',{email:actor.email,password:actor.password});
   demand((result.status===400||result.status===401)&&result.data.error_code==='invalid_credentials','GEMINI_CLOSED_LOGIN_NOT_DENIED');
   evidence.closures[actor.purpose].passwordSignInDenied=true;
  }evidence.status='LIVE_QUALIFICATION_AUTH_CLOSED';persistNow();return {status:evidence.status};
 }
 throw Error('GEMINI_ACTION_INVALID');
}
if(require.main===module)(async()=>{
 const action=process.argv[2],base=privateDirectory(process.argv[3]);
 console.log(json(action==='prepare'?prepare(base):await run(base,action,process.argv[4],Number(process.argv[5]))));
})().catch(error=>{console.error(/^[A-Za-z0-9_]+$/.test(error.message)?error.message:'GEMINI_RUN_FAILED');process.exitCode=1;});
