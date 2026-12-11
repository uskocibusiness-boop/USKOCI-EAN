'use strict';
/** Real LAB HTTP qualification driver. Only root executes the network phases.
 * No server key/JWT secret, provider call, synthetic signature or R10 bypass.
 * `prepare` writes ephemeral passwords and seed SQL OUTSIDE the repository.
 * Seed requires the actually qualified closure binding; verify an operational
 * server-side cleanup transport separately before committing any fixture.
 */
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),zlib=require('node:zlib');
const bcrypt=require('bcryptjs');
const ROOT=path.resolve(__dirname,'../../../..');
const PROJECT='fvyqqudqvizjrxaflhex',ORIGIN=`https://${PROJECT}.supabase.co`;
const ACTORS=['requester','photo','voice','outsider'];
const uid=n=>`00000000-0000-4000-8000-00000000fd${String(n).padStart(2,'0')}`;
const json=value=>JSON.stringify(value,null,2)+'\n';
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const sql=value=>"'"+String(value).replaceAll("'","''")+"'";
function dir(arg){
 if(!arg||!path.isAbsolute(arg))throw new Error('ABSOLUTE_PRIVATE_DIRECTORY_REQUIRED');
 const p=path.resolve(arg);if(p===ROOT||p.startsWith(ROOT+path.sep))throw new Error('PRIVATE_RUNTIME_FILES_MUST_STAY_OUTSIDE_REPOSITORY');
 fs.mkdirSync(p,{recursive:true,mode:0o700});fs.chmodSync(p,0o700);return p;
}
function save(base,name,value){fs.writeFileSync(path.join(base,name),typeof value==='string'?value:json(value),{mode:0o600});fs.chmodSync(path.join(base,name),0o600);}
function read(base,name){return JSON.parse(fs.readFileSync(path.join(base,name),'utf8'));}
function prepare(base){
 if(fs.existsSync(path.join(base,'credentials.json')))throw new Error('EXISTING_HTTP_FIXTURE_MUST_BE_RESUMED_OR_CLEANED');
 const actors=ACTORS.map((name,i)=>({name,id:uid(i+1),email:`lab-media-${name}-${crypto.randomBytes(6).toString('hex')}@uskoci.invalid`,password:crypto.randomBytes(32).toString('base64url')}));
 save(base,'credentials.json',{project:PROJECT,createdAt:new Date().toISOString(),actors});
 const manifest=read(__dirname,'manifest.json');
 const pins=manifest.after.map(p=>`(to_regprocedure(${sql(p.signature)}) IS NULL OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure(${sql(p.signature)})) IS DISTINCT FROM ${sql(p.sourceMd5)})`).join(' OR\n ');
 const auth=actors.map(a=>`INSERT INTO auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data,confirmation_token,recovery_token,email_change_token_new,email_change)
 VALUES('00000000-0000-0000-0000-000000000000',${sql(a.id)},'authenticated','authenticated',${sql(a.email)},${sql(bcrypt.hashSync(a.password,12))},clock_timestamp(),clock_timestamp(),clock_timestamp(),'{"provider":"email","providers":["email"]}',jsonb_build_object('full_name',${sql('LAB HTTP '+a.name)},'adult_self_attested_v1',true),'','','','');
 INSERT INTO auth.identities(user_id,provider_id,provider,identity_data,created_at,updated_at)
 VALUES(${sql(a.id)},${sql(a.id)},'email',jsonb_build_object('sub',${sql(a.id)},'email',${sql(a.email)},'email_verified',true,'phone_verified',false),clock_timestamp(),clock_timestamp());`).join('\n');
 const group=fs.readFileSync(path.join(ROOT,'scripts/lab/group-media-20261211/behavioral-probe.sql'),'utf8');
 const start=group.indexOf('INSERT INTO public.needs('),end=group.indexOf('INSERT INTO group_media_probe VALUES(\'a1\'');
 if(start<0||end<start)throw new Error('CURRENT_GROUP_FIXTURE_SOURCE_NOT_FOUND');
 let business=group.slice(start,end).replaceAll('00000000-0000-4000-8000-00000000bb','00000000-0000-4000-8000-00000000fd')
  .replace("'executionScope','REMOTE');","'executionScope','REMOTE','scope_note','');");
 const seed=`-- EPHEMERAL PRIVATE RUNTIME FILE. Contains password hashes; NEVER COMMIT.\nBEGIN;\nSET LOCAL search_path=pg_catalog;\nSET LOCAL lock_timeout='5s';\nSET LOCAL statement_timeout='120s';\nDO $target$ BEGIN
 IF current_user<>'postgres' OR current_database()<>'postgres' OR (SELECT count(*) FROM uskoci_lab.environment_marker)<>1
 OR NOT EXISTS(SELECT 1 FROM uskoci_lab.environment_marker WHERE project_ref='${PROJECT}' AND purpose='ISOLATED_DEVELOPMENT_LAB_NOT_PUBLIC_PRODUCTION') THEN RAISE EXCEPTION 'HTTP_MEDIA_WRONG_PROJECT';END IF;
 IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM storage.objects) OR EXISTS(SELECT 1 FROM net.http_request_queue) THEN RAISE EXCEPTION 'HTTP_MEDIA_REQUIRES_EMPTY_LAB';END IF;
 IF private.closure_erasure_binding_v5() IS NULL OR private.retention_ai_source_ready() IS DISTINCT FROM true THEN RAISE EXCEPTION 'HTTP_MEDIA_QUALIFIED_CLEANUP_AUTHORITY_NOT_READY';END IF;
 IF ${pins} THEN RAISE EXCEPTION 'HTTP_MEDIA_CLOSURE_SOURCE_NOT_INSTALLED';END IF;
END $target$;\nSELECT set_config('request.jwt.claims','{}',true);\n${auth}\nCREATE TEMP TABLE http_media_seed(name text PRIMARY KEY,id uuid NOT NULL);\n${business}\nINSERT INTO http_media_seed VALUES('privateAgreement',pg_temp.group_media_add_member('${uid(2)}',2)),('secondAgreement',pg_temp.group_media_add_member('${uid(3)}',1));
INSERT INTO http_media_seed SELECT 'group',id FROM private.group_conversations_v5 WHERE need_id='${uid(20)}';
SET CONSTRAINTS ALL IMMEDIATE;
DO $seed$ BEGIN IF (SELECT count(*) FROM http_media_seed)<>3 OR (SELECT count(*) FROM auth.users)<>4 OR EXISTS(SELECT 1 FROM auth.sessions) THEN RAISE EXCEPTION 'HTTP_MEDIA_SEED_INCOMPLETE';END IF;END $seed$;
SELECT jsonb_build_object('project','${PROJECT}','needId','${uid(20)}','actors',jsonb_build_object('requester','${uid(1)}','photo','${uid(2)}','voice','${uid(3)}','outsider','${uid(4)}'),
 'groupId',(SELECT id FROM http_media_seed WHERE name='group'),'privateAgreementId',(SELECT id FROM http_media_seed WHERE name='privateAgreement'),'secondAgreementId',(SELECT id FROM http_media_seed WHERE name='secondAgreement')) AS http_media_context;\nCOMMIT;\n`;
 save(base,'seed.sql',seed);
 save(base,'evidence.json',{project:PROJECT,status:'PREPARED_NO_REMOTE_MUTATION',createdAt:new Date().toISOString(),steps:[],limits:{physicalPhone:false,providerCalls:false,cleanupTransportVerified:false}});
 console.log(json({status:'PREPARED_ONLY',project:PROJECT,actorCount:4,seedSha256:sha(seed),next:'Root verifies cleanup transport and exact project, executes private seed.sql, saves returned context as context.json; publishable.json contains only the LAB public key.'}));
}
function png(){
 const crc=b=>{let c=0xffffffff;for(const x of b){c^=x;for(let i=0;i<8;i++)c=(c>>>1)^((c&1)?0xedb88320:0);}return(c^0xffffffff)>>>0;};
 const chunk=(name,data)=>{const type=Buffer.from(name),head=Buffer.alloc(4),tail=Buffer.alloc(4);head.writeUInt32BE(data.length);tail.writeUInt32BE(crc(Buffer.concat([type,data])));return Buffer.concat([head,type,data,tail]);};
 const header=Buffer.alloc(13);header.writeUInt32BE(24,0);header.writeUInt32BE(24,4);header[8]=8;header[9]=2;
 const rows=Buffer.alloc(24*(1+24*3));for(let y=0;y<24;y++)for(let x=0;x<24;x++){const k=y*73+1+x*3;rows[k]=26;rows[k+1]=138;rows[k+2]=86;}
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',header),chunk('IDAT',zlib.deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]);
}
async function qualify(base){
 const credentials=read(base,'credentials.json'),context=read(base,'context.json'),publicKey=read(base,'publishable.json').key;
 if(credentials.project!==PROJECT||context.project!==PROJECT||typeof publicKey!=='string'||publicKey.startsWith('sb_secret_'))throw new Error('HTTP_MEDIA_PROJECT_OR_PUBLIC_KEY_INVALID');
 if(!publicKey.startsWith('sb_publishable_')){
  const claims=JSON.parse(Buffer.from(publicKey.split('.')[1]??'','base64url').toString('utf8'));
  if(claims.role!=='anon'||claims.ref!==PROJECT)throw new Error('HTTP_MEDIA_REQUIRES_LAB_PUBLISHABLE_KEY_ONLY');
 }
 const evidence=read(base,'evidence.json');evidence.status='RUNNING';save(base,'evidence.json',evidence);
 const sessions=new Map();
 const record=(name,result)=>{evidence.steps.push({name,...result,at:new Date().toISOString()});save(base,'evidence.json',evidence);};
 const demand=(ok,code)=>{if(!ok)throw new Error(code);};
 const account=name=>credentials.actors.find(a=>a.name===name);
 async function request(name,endpoint,{body,headers={},binary=false,expected=200,method='POST'}={}){
  if(!endpoint.startsWith('/')||endpoint.includes('..'))throw new Error('HTTP_MEDIA_ENDPOINT_INVALID');
  const token=sessions.get(name);const init={method,headers:{apikey:publicKey,...(token?{Authorization:'Bearer '+token}:{}),...headers},signal:AbortSignal.timeout(60000),redirect:'error',cache:'no-store'};
  if(body!==undefined){if(binary)init.body=body;else{init.body=JSON.stringify(body);init.headers['Content-Type']='application/json';}}
  const response=await fetch(ORIGIN+endpoint,init);
  if(response.status!==expected){void response.body?.cancel();throw new Error(`HTTP_MEDIA_STATUS_${response.status}_EXPECTED_${expected}`);}
  return response;
 }
 const rpc=async(name,procedure,args)=>{const r=await request(name,'/rest/v1/rpc/'+procedure,{body:args});return r.json();};
 const media=async(name,op,body,extra={})=>request(name,'/functions/v1/uskoci-media',{body,headers:{'x-media-operation':op,...extra.headers},binary:extra.binary,expected:extra.expected??200});
 try{
  for(const a of credentials.actors){
   const response=await request(null,'/auth/v1/token?grant_type=password',{body:{email:a.email,password:a.password}});
   const session=await response.json();demand(session.user?.id===a.id&&typeof session.access_token==='string','HTTP_MEDIA_AUTH_IDENTITY_MISMATCH');
   sessions.set(a.name,session.access_token);
   const claims=JSON.parse(Buffer.from(session.access_token.split('.')[1],'base64url').toString('utf8'));
   demand(claims.sub===a.id&&claims.role==='authenticated'&&claims.iss===ORIGIN+'/auth/v1'&&typeof claims.session_id==='string','HTTP_MEDIA_SIGNED_SESSION_CONTEXT_INVALID');
   record('actualPasswordSignIn',{actor:a.name,status:'PASS'});
  }
  const voice=fs.readFileSync(path.join(ROOT,'scripts/fixtures/voice-m4a/v5_android_mdta_synthetic.m4a'));
  const sourcePhoto=png(),assets=[];
  for(const kind of ['PHOTO','VOICE']){
   const name=kind==='PHOTO'?'photo':'voice',data=kind==='PHOTO'?sourcePhoto:voice,key=crypto.randomUUID();
   const headers={'x-media-target':context.groupId,'x-media-request-id':key,'x-media-scope':kind,'Content-Type':kind==='PHOTO'?'image/png':'audio/mp4'};
   const receipt=await(await media(name,'group-media-upload',data,{headers,binary:true})).json();
   demand(receipt.state==='READY'&&receipt.kind===kind&&receipt.groupId===context.groupId,'HTTP_MEDIA_UPLOAD_NOT_READY');
   record('groupUpload',{actor:name,kind,status:'PASS',assetId:receipt.assetId,clientRequestId:key,bytes:receipt.media.byteSize});
   const replay=await(await media(name,'group-media-upload',data,{headers,binary:true})).json();
   demand(replay.assetId===receipt.assetId&&replay.state==='READY','HTTP_MEDIA_REPLAY_CHANGED_ASSET');
   const sent=await rpc(name,'rpc_send_group_media_message_v5',{p_expected_user_id:account(name).id,p_group_id:context.groupId,p_client_request_id:key,p_body:'',p_media_asset_id:receipt.assetId});
   demand(sent.mediaAssetId===receipt.assetId&&sent.groupId===context.groupId&&typeof sent.messageId==='string'&&sent.authoritative===true,'HTTP_MEDIA_GROUP_MESSAGE_NOT_ATTACHED');
   const input={groupId:context.groupId,messageId:sent.messageId,assetId:receipt.assetId};
   const owner=await media(name,'group-media-read',input),bytes=Buffer.from(await owner.arrayBuffer());
   demand(bytes.length===receipt.media.byteSize,'HTTP_MEDIA_OWNER_READ_SIZE');
   if(kind==='VOICE')demand(sha(bytes)===sha(voice),'HTTP_MEDIA_VOICE_BYTES_CHANGED');
   const peer=await media('requester','group-media-read',input),peerBytes=Buffer.from(await peer.arrayBuffer());
   demand(sha(bytes)===sha(peerBytes),'HTTP_MEDIA_PEER_READ_HASH');
   const denied=await fetch(ORIGIN+'/functions/v1/uskoci-media',{method:'POST',headers:{apikey:publicKey,Authorization:'Bearer '+sessions.get('outsider'),'Content-Type':'application/json','x-media-operation':'group-media-read'},body:JSON.stringify(input),signal:AbortSignal.timeout(60000),redirect:'error'});
   demand(denied.status===403||denied.status===409,'HTTP_MEDIA_FOREIGN_READ_NOT_DENIED');void denied.body?.cancel();
   assets.push({kind,assetId:receipt.assetId,messageId:sent.messageId,sha256:sha(bytes),byteLength:bytes.length});bytes.fill(0);peerBytes.fill(0);
   record('groupAttachedRead',{actor:name,kind,status:'PASS',peer:'requester',foreignDenied:true});
  }
  const privateKey=crypto.randomUUID(),privateHeaders={'x-media-target':context.privateAgreementId,'x-media-version':'1','x-media-request-id':privateKey,'Content-Type':'audio/mp4'};
  const privateReceipt=await(await media('photo','agreement-voice-upload',voice,{headers:privateHeaders,binary:true})).json();
  demand(privateReceipt.state==='READY','HTTP_MEDIA_PRIVATE_VOICE_NOT_READY');
  const privateSent=await rpc('photo','rpc_send_agreement_voice_message_v1',{p_expected_user_id:account('photo').id,p_agreement_id:context.privateAgreementId,p_expected_version:1,p_client_message_id:privateKey,p_asset_id:privateReceipt.assetId});
  const privateInput={agreementId:context.privateAgreementId,messageId:privateSent.messageId,assetId:privateReceipt.assetId};
  const privateRead=await media('requester','agreement-voice-read',privateInput),privateBytes=Buffer.from(await privateRead.arrayBuffer());
  demand(sha(privateBytes)===sha(voice),'HTTP_MEDIA_PRIVATE_VOICE_BYTES_CHANGED');privateBytes.fill(0);
  record('androidMdtaPrivateVoice',{status:'PASS',assetId:privateReceipt.assetId,messageId:privateSent.messageId,sha256:sha(voice),byteLength:voice.length,fixture:'SYNTHETIC_AOSP_LAYOUT_NOT_PHYSICAL_PHONE_RECORDING'});
  voice.fill(0);sourcePhoto.fill(0);
  evidence.status='HTTP_MEDIA_PASS_CLEANUP_PENDING';evidence.assets=assets;
  evidence.limits.cleanupTransportVerified=false;save(base,'evidence.json',evidence);
  console.log(json({status:evidence.status,steps:evidence.steps.length,project:PROJECT,physicalPhone:false,next:'Root executes established real cleanup transport and records exact empty readback before final qualification.'}));
 }catch(error){
  evidence.status='HTTP_MEDIA_INCOMPLETE_CLEANUP_REQUIRED';evidence.failure={code:/^[A-Z0-9_]+$/.test(error.message)?error.message:'HTTP_MEDIA_NETWORK_OR_RESPONSE_UNKNOWN',at:new Date().toISOString()};save(base,'evidence.json',evidence);
  throw new Error(evidence.failure.code);
 }finally{sessions.clear();for(const a of credentials.actors)a.password='';}
}
if(require.main===module){
 (async()=>{const command=process.argv[2],base=dir(process.argv[3]);if(command==='prepare')prepare(base);else if(command==='qualify')await qualify(base);else throw new Error('USE_PREPARE_OR_QUALIFY');})().catch(e=>{console.error(/^[A-Z0-9_]+$/.test(e.message)?e.message:'HTTP_MEDIA_DRIVER_FAILED');process.exitCode=1;});
}
module.exports={png};
