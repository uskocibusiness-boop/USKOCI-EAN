'use strict';
// Bounded, explicitly synthetic LAB Auth + private Broadcast test.
// Passwords stay outside the repository; real access tokens stay only in memory.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {createClient}=require('@supabase/supabase-js');
const {LAB_URL,LAB_PUBLIC_KEY}=require('../../build-contract.cjs');
const ROOT=path.resolve(__dirname,'../../..'),PROJECT='fvyqqudqvizjrxaflhex';
const ID={owner:'00000000-0000-4000-8000-00000000fc11',peer:'00000000-0000-4000-8000-00000000fc12'};
const demand=(v,c)=>{if(!v)throw Error(c);},quote=s=>"'"+String(s).replaceAll("'","''")+"'";
const json=v=>JSON.stringify(v,null,2)+'\n';
function directory(value){
 demand(value&&path.isAbsolute(value),'PRIVATE_ABSOLUTE_DIRECTORY_REQUIRED');const base=path.resolve(value);
 demand(base!==ROOT&&!base.startsWith(ROOT+path.sep),'PRIVATE_FILES_MUST_BE_OUTSIDE_REPOSITORY');
 fs.mkdirSync(base,{recursive:true,mode:0o700});return base;
}
const save=(base,name,value)=>fs.writeFileSync(path.join(base,name),typeof value==='string'?value:json(value),{mode:0o600});
const read=(base,name)=>JSON.parse(fs.readFileSync(path.join(base,name),'utf8'));
function prepare(base){
 demand(!fs.existsSync(path.join(base,'credentials.json')),'EXISTING_FIXTURE_MUST_BE_RESUMED');
 const bcrypt=require(path.join(process.env.CODEX_PRIMARY_RUNTIME_NODE_MODULES,'bcryptjs'));
 const actors=Object.entries(ID).map(([name,id])=>({name,id,email:`lab-inbox-${name}-${crypto.randomBytes(6).toString('hex')}@uskoci.invalid`,
  password:crypto.randomBytes(32).toString('base64url'),prepareKey:crypto.randomUUID(),closeKey:crypto.randomUUID()}));
 save(base,'credentials.json',{project:PROJECT,actors});
 const rows=actors.map(a=>`INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
 VALUES('00000000-0000-0000-0000-000000000000',${quote(a.id)},'authenticated','authenticated',${quote(a.email)},${quote(bcrypt.hashSync(a.password,12))},clock_timestamp(),clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}',jsonb_build_object('full_name',${quote('LAB Inbox '+a.name)},'adult_self_attested_v1',true),'','','','');
 INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at)
 VALUES(${quote(a.id)},${quote(a.id)},'email',jsonb_build_object('sub',${quote(a.id)},'email',${quote(a.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());`).join('\n');
 save(base,'seed.sql',`-- PRIVATE ephemeral password hashes. Never publish this file.
 BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
 DO $guard$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.retention_ai_source_ready() IS DISTINCT FROM true OR private.closure_erasure_binding_v5() IS NULL
 OR NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='realtime' AND tablename='messages' AND policyname='inbox_signal_read_v1')
 OR EXISTS(SELECT 1 FROM auth.users WHERE id IN('${ID.owner}','${ID.peer}'))
 THEN RAISE EXCEPTION 'INBOX_SOCKET_FIXTURE_TARGET_NOT_READY';END IF; END $guard$;
 SELECT set_config('request.jwt.claims','{}',true);
 ${rows}
 SET CONSTRAINTS ALL IMMEDIATE;
 SELECT jsonb_build_object('kind','INBOX_SOCKET_FIXTURE_CREATED','actors',(SELECT count(*) FROM public.app_accounts WHERE id IN('${ID.owner}','${ID.peer}'))) AS proof;
 COMMIT;`);
 save(base,'evidence.json',{project:PROJECT,status:'PREPARED_NO_REMOTE_MUTATION',steps:[],closures:{},
  runtime:{node:process.version,supabaseJs:require('@supabase/supabase-js/package.json').version},
  boundaries:{actualAuth:false,actualPrivateSockets:false,physicalDevice:false,serviceCredentialRead:false,emailSent:false,pushDeviceRegistered:false,paidProviderCalls:false}});
 return {kind:'INBOX_SOCKET_PREPARED',actors:2,seedSha256:crypto.createHash('sha256').update(fs.readFileSync(path.join(base,'seed.sql'))).digest('hex')};
}
async function run(base,action){
 const credentials=read(base,'credentials.json'),evidence=read(base,'evidence.json'),sessions=new Map(),clients=[];
 demand(credentials.project===PROJECT&&LAB_URL===`https://${PROJECT}.supabase.co`,'INBOX_SOCKET_TARGET_MISMATCH');
 demand(credentials.actors.length===2&&credentials.actors.every(a=>ID[a.name]===a.id),'INBOX_SOCKET_ACTOR_MISMATCH');
 const persist=()=>save(base,'evidence.json',evidence),record=(name,detail={})=>{evidence.steps.push({name,...detail,status:'PASS',at:new Date().toISOString()});persist();};
 async function request(name,endpoint,{body,statuses=[200]}={}){
  demand(endpoint.startsWith('/')&&!endpoint.includes('..'),'INBOX_SOCKET_ENDPOINT_INVALID');
  const response=await fetch(LAB_URL+endpoint,{method:'POST',headers:{apikey:LAB_PUBLIC_KEY,'Content-Type':'application/json',
   ...(name?{Authorization:'Bearer '+sessions.get(name)}:{})},body:JSON.stringify(body??{}),redirect:'error',cache:'no-store',signal:AbortSignal.timeout(20000)});
  demand(statuses.includes(response.status),'INBOX_SOCKET_HTTP_'+response.status);return response;
 }
 const rpc=async(name,fn,body)=>(await request(name,'/rest/v1/rpc/'+fn,{body})).json();
 async function login(a){
  const result=await(await request(null,'/auth/v1/token?grant_type=password',{body:{email:a.email,password:a.password}})).json();
  const claims=JSON.parse(Buffer.from(result.access_token.split('.')[1],'base64url'));
  demand(result.user?.id===a.id&&claims.sub===a.id&&claims.iss===LAB_URL+'/auth/v1'&&typeof claims.session_id==='string','INBOX_SOCKET_SESSION_MISMATCH');
  sessions.set(a.name,result.access_token);evidence.boundaries.actualAuth=true;record('actualPasswordSignIn',{actor:a.name});
 }
 try{
  if(action==='verify-closed'){
   for(const a of credentials.actors){
    const response=await request(null,'/auth/v1/token?grant_type=password',{body:{email:a.email,password:a.password},statuses:[400,401]});
    const result=await response.json();demand(result.error_code==='invalid_credentials','INBOX_SOCKET_CLOSED_AUTH_NOT_DENIED');
    record('closedPasswordSignInDenied',{actor:a.name,httpStatus:response.status});
   }
   evidence.status='HOSTED_SOCKET_AUTH_CLOSED';persist();return {kind:evidence.status,project:PROJECT};
  }
  for(const a of credentials.actors)if(action!=='close'||!evidence.closures[a.name])await login(a);
  if(action==='close'){
   for(const a of credentials.actors){
    if(evidence.closures[a.name])continue;
    await rpc(a.name,'rpc_prepare_account_closure',{p_expected_user_id:a.id,p_expected_revision:0,p_client_request_id:a.prepareKey});
    const review=await rpc(a.name,'rpc_review_account_closure_execution',{p_expected_user_id:a.id});
    demand(review.ready===true,'INBOX_SOCKET_CLOSURE_NOT_READY');
    const started=await rpc(a.name,'rpc_start_account_closure_execution',{p_expected_user_id:a.id,p_request_id:review.requestId,
     p_expected_revision:review.revision,p_client_request_id:a.closeKey,p_policy_sha256:review.policySha256});
    demand(started.state==='EXECUTING'&&typeof started.generation==='string','INBOX_SOCKET_CLOSURE_UNCONFIRMED');
    evidence.closures[a.name]={accountId:a.id,generation:started.generation};record('ownerClosureStarted',{actor:a.name});
   }
   evidence.status='HOSTED_SOCKET_CLOSURES_STARTED';persist();return {kind:evidence.status,closures:evidence.closures};
  }
  demand(action==='qualify','INBOX_SOCKET_UNKNOWN_ACTION');
  const client=name=>{const c=createClient(LAB_URL,LAB_PUBLIC_KEY,{accessToken:async()=>name?sessions.get(name):null,
   realtime:{transport:WebSocket,timeout:15000},auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});clients.push(c);return c;};
  const owner=client('owner'),peer=client('peer'),anon=client(null),observations=[];
  // As in the application's existing Auth forwarding, install the owned JWT
  // before the first join; an async callback alone can race a fresh socket.
  await Promise.all([owner.realtime.setAuth(sessions.get('owner')),peer.realtime.setAuth(sessions.get('peer'))]);
  let wake=()=>{};
  function join(c,actor,topic,allowed){
   const entry={actor,topic,allowed,messages:[]};observations.push(entry);
   const channel=c.channel('inbox:'+topic,{config:{private:true}}).on('broadcast',{event:'changed'},event=>{entry.messages.push(event);wake();});
   return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>reject(Error('INBOX_SOCKET_JOIN_TIMEOUT')),20000);
    channel.subscribe((status,error)=>{
     if(!['SUBSCRIBED','CHANNEL_ERROR','TIMED_OUT'].includes(status))return;
     clearTimeout(timer);
     if(allowed?status!=='SUBSCRIBED':status!=='CHANNEL_ERROR'){
      evidence.joinFailure={actor,topic,allowed,channelStatus:status,
       reason:typeof error?.message==='string'&&/^[A-Za-z0-9 _:.()\-\[\]]{1,220}$/.test(error.message)?error.message:'UNCONFIRMED'};
      persist();return reject(Error('INBOX_SOCKET_JOIN_AUTHORIZATION_MISMATCH'));
     }
     record('privateTopicAuthorization',{actor,topic,allowed,channelStatus:status});resolve(entry);
    });
   });
  }
  await Promise.all([join(owner,'owner',ID.owner,true),join(peer,'peer',ID.peer,true),
   join(owner,'owner',ID.peer,false),join(peer,'peer',ID.owner,false),join(anon,'anonymous',ID.owner,false)]);
  evidence.status='HOSTED_SOCKET_LISTENING';persist();
  process.stdout.write(json({kind:'HOSTED_SOCKET_LISTENING',topics:[ID.owner,ID.peer]}));
  await new Promise((resolve,reject)=>{
   const timer=setTimeout(()=>reject(Error('INBOX_SOCKET_SIGNAL_TIMEOUT')),30000);
   wake=()=>{if(observations.filter(v=>v.allowed).every(v=>v.messages.length>=1)){clearTimeout(timer);resolve();}};wake();
  });
  await new Promise(resolve=>setTimeout(resolve,400));
  for(const entry of observations){
   demand(entry.messages.length===(entry.allowed?1:0),'INBOX_SOCKET_DELIVERY_SCOPE_MISMATCH');
   for(const event of entry.messages)demand(event.event==='changed'&&event.payload&&typeof event.payload==='object'
    &&Object.keys(event.payload).every(k=>k==='id'),'INBOX_SOCKET_BUSINESS_PAYLOAD_UNEXPECTED');
   record('scopedEmptyBroadcast',{actor:entry.actor,topic:entry.topic,messages:entry.messages.length});
  }
  evidence.boundaries.actualPrivateSockets=true;evidence.status='HOSTED_SOCKET_PASS_CLEANUP_PENDING';persist();
  return {kind:evidence.status,privateJoins:2,deniedJoins:3,receivedHints:2,physicalDevice:false};
 }catch(error){
  evidence.failure={action,code:/^[A-Z0-9_]+$/.test(error.message)?error.message:'INBOX_SOCKET_TRANSPORT_UNCONFIRMED',at:new Date().toISOString()};
  evidence.status='HOSTED_SOCKET_INCOMPLETE_CLEANUP_REQUIRED';persist();throw Error(evidence.failure.code);
 }finally{
  await Promise.allSettled(clients.map(async c=>{await c.removeAllChannels();c.realtime.disconnect();}));
  sessions.clear();credentials.actors.forEach(a=>{a.password='';});
 }
}
if(require.main===module)(async()=>{
 const action=process.argv[2],base=directory(process.argv[3]);console.log(json(action==='prepare'?prepare(base):await run(base,action)));
})().catch(error=>{console.error(/^[A-Z0-9_]+$/.test(error.message)?error.message:'INBOX_SOCKET_PROBE_FAILED');process.exitCode=1;});
