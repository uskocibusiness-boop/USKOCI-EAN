'use strict';
// Two explicitly owned synthetic LAB subjects. Credentials stay outside the
// repository; real GoTrue tokens stay in memory. No service-key extraction.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {LAB_URL,LAB_PUBLIC_KEY}=require('../../build-contract.cjs');
const PROJECT='fvyqqudqvizjrxaflhex',SOURCE='c57112bcd1c5bee9185b0bebebfcd0abd5b4f23ee6089f16e68e289dd642c41c';
const ROOT=path.resolve(__dirname,'../../..'),id=n=>`00000000-0000-4000-8000-00000000fd0${n}`;
const demand=(v,c)=>{if(!v)throw Error(c);},sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const quote=s=>"'"+String(s).replaceAll("'","''")+"'";
const save=(base,name,value)=>fs.writeFileSync(path.join(base,name),typeof value==='string'?value:JSON.stringify(value,null,2)+'\n',{mode:0o600});
const read=(base,name)=>JSON.parse(fs.readFileSync(path.join(base,name),'utf8'));
function directory(value){demand(value&&path.isAbsolute(value),'PRIVATE_ABSOLUTE_DIRECTORY_REQUIRED');const dir=path.resolve(value);
 demand(dir!==ROOT&&!dir.startsWith(ROOT+path.sep),'PRIVATE_FILES_MUST_BE_OUTSIDE_REPOSITORY');fs.mkdirSync(dir,{recursive:true,mode:0o700});return dir;}
function prepare(base){
 demand(!fs.existsSync(path.join(base,'credentials.json')),'EXISTING_FIXTURE_MUST_BE_RESUMED');
 const bcrypt=require('bcryptjs'),actors=['auth','export'].map((name,i)=>({name,id:id(i+1),email:`lab-privacy-${name}-${crypto.randomBytes(6).toString('hex')}@uskoci.invalid`,password:crypto.randomBytes(32).toString('base64url')}));
 save(base,'credentials.json',{project:PROJECT,actors});
 const rows=actors.map(a=>`INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
 VALUES('00000000-0000-0000-0000-000000000000',${quote(a.id)},'authenticated','authenticated',${quote(a.email)},${quote(bcrypt.hashSync(a.password,12))},clock_timestamp(),clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}',jsonb_build_object('full_name',${quote('LAB Privacy '+a.name)},'adult_self_attested_v1',true),'','','','');
 INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at) VALUES(${quote(a.id)},${quote(a.id)},'email',jsonb_build_object('sub',${quote(a.id)},'email',${quote(a.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());`).join('\n');
 save(base,'seed.sql',`-- PRIVATE ephemeral password hashes. Never publish this file.
 BEGIN; SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s';
 DO $guard$ BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION')
 OR private.closure_source_digest_v5()<>'${SOURCE}' OR private.retention_ai_source_ready() IS DISTINCT FROM true OR private.closure_erasure_binding_v5() IS NULL OR private.data_export_policy_binding() IS NULL
 OR EXISTS(SELECT 1 FROM auth.users WHERE id IN('${id(1)}','${id(2)}')) OR EXISTS(SELECT 1 FROM private.closure_executions_v5 WHERE state='EXECUTING')
 THEN RAISE EXCEPTION 'PRIVACY_HOSTED_FIXTURE_TARGET_NOT_READY';END IF;END $guard$;
 SELECT set_config('request.jwt.claims','{}',true);
 ${rows}
 SET CONSTRAINTS ALL IMMEDIATE;
 SELECT jsonb_build_object('kind','PRIVACY_HOSTED_FIXTURE_CREATED','actors',(SELECT count(*) FROM public.app_accounts WHERE id IN('${id(1)}','${id(2)}'))) AS proof;
 COMMIT;`);
 save(base,'evidence.json',{project:PROJECT,sourceDigest:SOURCE,status:'PREPARED_NO_REMOTE_MUTATION',steps:[],context:{},boundaries:{realPasswordAuth:false,realExportBytes:false,serviceCredentialRead:false,emailSent:false,paidProviderCalls:false,physicalDevice:false}});
 return {status:'PREPARED_NO_REMOTE_MUTATION',actors:2,seedSha256:sha(fs.readFileSync(path.join(base,'seed.sql')))};
}
async function run(base,action){
 const credentials=read(base,'credentials.json'),evidence=read(base,'evidence.json'),sessions=new Map();
 demand(credentials.project===PROJECT&&LAB_URL===`https://${PROJECT}.supabase.co`,'PRIVACY_HOSTED_TARGET_MISMATCH');
 const actor=name=>credentials.actors.find(a=>a.name===name),persist=()=>save(base,'evidence.json',evidence);
 const record=(name,detail={})=>{evidence.steps.push({name,...detail,status:'PASS',at:new Date().toISOString()});persist();};
 async function request(name,endpoint,{body,method='POST',statuses=[200],headers={}}={}){
  demand(endpoint.startsWith('/')&&!endpoint.includes('..'),'PRIVACY_HOSTED_ENDPOINT_INVALID');
  const res=await fetch(LAB_URL+endpoint,{method,headers:{apikey:LAB_PUBLIC_KEY,...(name?{Authorization:'Bearer '+sessions.get(name)}:{}),...(body===undefined?{}:{'Content-Type':'application/json'}),...headers},body:body===undefined?undefined:JSON.stringify(body),redirect:'error',cache:'no-store',signal:AbortSignal.timeout(60000)});
  if(!statuses.includes(res.status)){const raw=await res.json().catch(()=>null);throw Error(`HTTP_${res.status}_${/^[A-Z0-9_]{1,80}$/.test(raw?.code)?raw.code:'UNCONFIRMED'}`);}return res;
 }
 const rpc=async(name,procedure,body)=>(await request(name,'/rest/v1/rpc/'+procedure,{body})).json();
 const worker=async(name,operation,receiptId)=>(await request(name,'/functions/v1/uskoci-data-export-worker',{body:{action:operation,receiptId}})).json();
 async function login(name){const a=actor(name),result=await(await request(null,'/auth/v1/token?grant_type=password',{body:{email:a.email,password:a.password}})).json();
  const claims=JSON.parse(Buffer.from(result.access_token.split('.')[1],'base64url'));demand(result.user?.id===a.id&&claims.sub===a.id&&claims.iss===LAB_URL+'/auth/v1'&&typeof claims.session_id==='string','PRIVACY_HOSTED_SESSION_MISMATCH');sessions.set(name,result.access_token);evidence.boundaries.realPasswordAuth=true;record('actualPasswordSignIn',{actor:name});return claims.session_id;}
 try{
  if(action==='login-auth'){const sessionId=await login('auth');save(base,'auth-session.json',{accountId:actor('auth').id,sessionId});return {kind:'AUTH_SESSION_VERIFIED',accountId:actor('auth').id,sessionId};}
  if(action==='verify-auth-closed'||action==='verify-export-closed'){
   const name=action==='verify-auth-closed'?'auth':'export',a=actor(name);const res=await request(null,'/auth/v1/token?grant_type=password',{body:{email:a.email,password:a.password},statuses:[400,401]});
   const value=await res.json();demand(value.error_code==='invalid_credentials','PRIVACY_AUTH_CLOSED_DENIAL_UNCONFIRMED');record('closedPasswordSignInDenied',{actor:name,httpStatus:res.status});return {kind:'CLOSED_PASSWORD_AUTH_DENIED',actor:name,httpStatus:res.status};
  }
  await login('export');
  if(action==='request-export'){
   if(evidence.context.receiptId){evidence.previousExports??=[];evidence.previousExports.push(evidence.context);}
   const result=await rpc('export','rpc_request_data_export',{p_client_request_id:'privacy_inflight_'+crypto.randomUUID()});
   demand(typeof result.receiptId==='string','PRIVACY_EXPORT_REQUEST_INVALID');evidence.context={receiptId:result.receiptId};record('secondOwnedExportRequested');return {kind:'EXPORT_REQUESTED',receiptId:result.receiptId};
  }
  if(action==='prepare-existing'){
   const result=await worker('export','prepare',evidence.context.receiptId);record('inflightPrepareWorkerReturned',{result});return {kind:'INFLIGHT_PREPARE_RETURNED',result};
  }
  if(action==='export'){
   const receipt=evidence.context.receiptId?{receiptId:evidence.context.receiptId}:await rpc('export','rpc_request_data_export',{p_client_request_id:'privacy_hosted_'+crypto.randomUUID()});demand(typeof receipt.receiptId==='string','PRIVACY_EXPORT_REQUEST_INVALID');evidence.context.receiptId=receipt.receiptId;persist();
   let status=await rpc('export','rpc_get_data_export_status',{});
   if(status.request?.status!=='READY'){const prepared=await worker('export','prepare',receipt.receiptId);demand(prepared.kind==='READY','PRIVACY_EXPORT_NOT_READY');status=await rpc('export','rpc_get_data_export_status',{});}
   const r=status.request,fulfillment=status.fulfillment;demand(status.hasRequest===true&&r.status==='READY'&&r.receiptId===receipt.receiptId&&typeof fulfillment?.artifactGeneration==='string','PRIVACY_EXPORT_STATUS_INVALID');
   evidence.context.artifactGeneration=fulfillment.artifactGeneration;persist();
   const res=await request('export','/functions/v1/uskoci-data-export-download',{body:{receiptId:receipt.receiptId,artifactGeneration:fulfillment.artifactGeneration,partIndex:0}});
   const bytes=Buffer.from(await res.arrayBuffer());demand(sha(bytes)===res.headers.get('x-uskoci-export-part-sha256')&&String(bytes.length)===res.headers.get('x-uskoci-export-byte-length')&&res.headers.get('x-uskoci-export-part-count')==='1','PRIVACY_EXPORT_BYTES_INVALID');
   record('actualExportPrepareDownloadBytes',{receiptId:receipt.receiptId,artifactGeneration:fulfillment.artifactGeneration,bytes:bytes.length,sha256:sha(bytes)});bytes.fill(0);evidence.boundaries.realExportBytes=true;evidence.status='EXPORTED_CLEANUP_PENDING';persist();return {kind:'EXPORT_BYTES_VERIFIED',...evidence.context};
  }
  if(action==='revoke'){const result=await rpc('export','rpc_revoke_data_export_download',{p_receipt_id:evidence.context.receiptId});record('ownerRevokedExport');return {kind:'EXPORT_REVOKED',result};}
  if(action==='cleanup'){await worker('export','cleanup',evidence.context.receiptId);record('actualCleanupWorkerReturned');const res=await request('export','/functions/v1/uskoci-data-export-download',{body:{...evidence.context,partIndex:0},statuses:[403,409]});await res.body?.cancel();record('revokedDownloadDenied',{httpStatus:res.status});return {kind:'CLEANUP_RETURNED_DOWNLOAD_DENIED',httpStatus:res.status};}
  if(action==='close-export'){const a=actor('export');await rpc('export','rpc_prepare_account_closure',{p_expected_user_id:a.id,p_expected_revision:0,p_client_request_id:crypto.randomUUID()});const review=await rpc('export','rpc_review_account_closure_execution',{p_expected_user_id:a.id});demand(review.ready===true,'PRIVACY_EXPORT_CLOSURE_NOT_READY');const result=await rpc('export','rpc_start_account_closure_execution',{p_expected_user_id:a.id,p_request_id:review.requestId,p_expected_revision:review.revision,p_client_request_id:crypto.randomUUID(),p_policy_sha256:review.policySha256});demand(result.state==='EXECUTING','PRIVACY_EXPORT_CLOSURE_NOT_STARTED');record('exportOwnerClosureStarted',{generation:result.generation});return {kind:'EXPORT_OWNER_CLOSURE_STARTED',accountId:a.id,generation:result.generation};}
  throw Error('PRIVACY_HOSTED_UNKNOWN_ACTION');
 }catch(e){evidence.failure={action,code:/^[A-Z0-9_]+$/.test(e.message)?e.message:'PRIVACY_HOSTED_TRANSPORT_UNCONFIRMED',at:new Date().toISOString()};persist();throw Error(evidence.failure.code);}
 finally{sessions.clear();credentials.actors.forEach(a=>{a.password='';});}
}
if(require.main===module){(async()=>{const base=directory(process.argv[3]);console.log(JSON.stringify(process.argv[2]==='prepare'?prepare(base):await run(base,process.argv[2]),null,2));})().catch(e=>{console.error(/^[A-Z0-9_]+$/.test(e.message)?e.message:'PRIVACY_HOSTED_PROBE_FAILED');process.exitCode=1;});}
