// O27: one attachment transport for the existing group stream. Auth is supplied
// only after /auth/v1/user verification; no user/account id is accepted from JSON.
const row=v=>v!==null&&typeof v==='object'&&!Array.isArray(v)?v:null;
const id=v=>typeof v==='string'&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(v);
const hash=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const exact=(v,keys)=>!!row(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
const integer=(v,max,min=1)=>Number.isSafeInteger(v)&&v>=min&&v<=max;
const kind=v=>v==='PHOTO'||v==='VOICE';
const bucket=k=>k==='PHOTO'?'profile-media':'agreement-voice';
const mime=k=>k==='PHOTO'?'image/jpeg':'audio/mp4';
const limit=k=>k==='VOICE'?4194304:5242880;
const pathFor=(aid,k,asset,sha)=>`${aid}/${k==='PHOTO'?'group-photo-v5':'group-voice-v5'}/${asset}/${sha}${k==='PHOTO'?'.jpg':'.m4a'}`;
export function decodeGroupMediaReceipt(raw,aid,gid,key){
 const r=row(raw),m=row(r?.media);
 if(!exact(r,['accountId','groupId','clientRequestId','assetId','kind','state','attachedMessageId','media','authoritative'])
  ||r.accountId!==aid||r.groupId!==gid||!id(r.clientRequestId)||(key!==undefined&&r.clientRequestId!==key)||r.authoritative!==true
  ||!['ABSENT','PROCESSING','STAGED','READY','FAILED','CANCELLING','CANCELLED'].includes(r.state)
  ||(r.state==='ABSENT'?r.assetId!==null||r.kind!==null:!id(r.assetId)||!kind(r.kind))
  ||(r.attachedMessageId!==null&&(!id(r.attachedMessageId)||r.state!=='READY')))throw new Error('GROUP_MEDIA_RECEIPT_INVALID');
 if(r.state==='READY'){
  if(!m||m.assetId!==r.assetId||m.kind!==r.kind||m.contentType!==mime(r.kind)||!integer(m.byteSize,limit(r.kind)))throw new Error('GROUP_MEDIA_RECEIPT_INVALID');
  if(r.kind==='PHOTO'?!exact(m,['assetId','kind','byteSize','contentType','width','height'])||!integer(m.width,1600)||!integer(m.height,1600)
   :!exact(m,['assetId','kind','byteSize','contentType','durationMs'])||!integer(m.durationMs,300000,300))throw new Error('GROUP_MEDIA_RECEIPT_INVALID');
 }else if(r.media!==null)throw new Error('GROUP_MEDIA_RECEIPT_INVALID');
 return r;
}
export function decodeGroupMediaTransfer(raw,aid,gid,key){
 const t=row(raw);if(!exact(t,['receipt','attemptId','path','sha256','byteSize','dispatchState','dispatchOutcome','acquired']))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');
 const r=decodeGroupMediaReceipt(t.receipt,aid,gid,key);
 if((r.state==='ABSENT'?t.attemptId!==null:!id(t.attemptId))||typeof t.acquired!=='boolean'||!['NOT_DISPATCHED','DISPATCHING','SETTLED'].includes(t.dispatchState)
  ||(t.dispatchState==='SETTLED'?!['STORED','REJECTED'].includes(t.dispatchOutcome):t.dispatchOutcome!==null))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');
 if(t.path!==null){if(!hash(t.sha256)||t.path!==pathFor(aid,r.kind,r.assetId,t.sha256)||!integer(t.byteSize,limit(r.kind)))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');}
 else if(t.sha256!==null||t.byteSize!==null||t.dispatchState!=='NOT_DISPATCHED'||['READY','STAGED'].includes(r.state))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');
 if((r.state==='CANCELLING'&&t.dispatchState!=='DISPATCHING')||(r.state==='CANCELLED'&&t.dispatchState==='DISPATCHING'))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');
 if(r.state==='READY'&&(t.dispatchOutcome!=='STORED'||r.media.byteSize!==t.byteSize))throw new Error('GROUP_MEDIA_TRANSFER_INVALID');return t;
}
export async function handleGroupMedia(req,ctx){
 const {accountId:aid,sessionId,operation:op,signal,rpc,bytes,parse,digest,reply,refuse,readObject,writeObject,sanitize,inspectVoice,admission,reauthorize}=ctx;
 if(op==='group-media-read'){
  const i=row(parse(await bytes(req,2048,signal)));
  if(!i||!id(i.groupId)||!id(i.assetId)||!(exact(i,['groupId','assetId'])||(exact(i,['groupId','assetId','messageId'])&&id(i.messageId))))throw refuse('MEDIA_INPUT_INVALID');
  const args={p_account_id:aid,p_session_id:sessionId,p_group_id:i.groupId,p_message_id:i.messageId??null,p_asset_id:i.assetId};
  const authorize=async()=>{
   const r=row(await rpc('rpc_group_media_read_service_v5',args)),parts=typeof r?.path==='string'?r.path.split('/'):[];
   if(!exact(r,['assetId','groupId','messageId','kind','bucket','path','sha256','contentType','byteSize','authoritative'])||r.assetId!==i.assetId||r.groupId!==i.groupId||r.messageId!==(i.messageId??null)
    ||!kind(r.kind)||r.bucket!==bucket(r.kind)||r.contentType!==mime(r.kind)||!hash(r.sha256)||!integer(r.byteSize,limit(r.kind))||r.authoritative!==true
    ||parts.length!==4||!id(parts[0])||r.path!==pathFor(parts[0],r.kind,i.assetId,r.sha256))throw new Error('GROUP_MEDIA_READ_INVALID');return r;
  };
  const a=await authorize(),b=await readObject(a.bucket,a.path,a.sha256,a.byteSize,a.contentType);
  try{reauthorize();const latest=await authorize();if(JSON.stringify(latest)!==JSON.stringify(a)||signal.aborted)throw new Error('GROUP_MEDIA_READ_CHANGED');
   return new Response(new Uint8Array(b).buffer,{status:200,headers:{...ctx.cors,'Content-Type':a.contentType,'Content-Length':String(b.length)}});
  }finally{b.fill(0);}
 }
 const upload=op==='group-media-upload';let gid,key,mediaKind;
 if(upload){gid=req.headers.get('x-media-target');key=req.headers.get('x-media-request-id');mediaKind=req.headers.get('x-media-scope');
  if(!id(gid)||!id(key)||!kind(mediaKind))throw refuse('MEDIA_INPUT_INVALID');
 }else{
  const i=row(parse(await bytes(req,2048,signal)));if(!i||!id(i.groupId))throw refuse('MEDIA_INPUT_INVALID');gid=i.groupId;
  if(op==='group-media-upload-list'){if(!exact(i,['groupId']))throw refuse('MEDIA_INPUT_INVALID');}
  else if(op==='group-media-upload-read'){if(!exact(i,['groupId','clientRequestId'])||!id(i.clientRequestId))throw refuse('MEDIA_INPUT_INVALID');key=i.clientRequestId;}
  else if(op==='group-media-upload-cancel'){if(!exact(i,['groupId','clientRequestId','kind'])||!id(i.clientRequestId)||!kind(i.kind))throw refuse('MEDIA_INPUT_INVALID');key=i.clientRequestId;mediaKind=i.kind;}
  else throw refuse('MEDIA_INPUT_INVALID');
 }
 const callRaw=(operation,input={})=>rpc('rpc_group_media_upload_service_v5',{p_account_id:aid,p_session_id:sessionId,p_group_id:gid,p_client_request_id:key??null,p_operation:operation,p_input:input},32768);
 const call=async(operation,input={})=>decodeGroupMediaTransfer(await callRaw(operation,input),aid,gid,key);
 if(op==='group-media-upload-list'){
  const l=await callRaw('LIST');if(!exact(l,['accountId','groupId','uploads','authoritative'])||l.accountId!==aid||l.groupId!==gid||l.authoritative!==true||!Array.isArray(l.uploads)||l.uploads.length>6)throw new Error('GROUP_MEDIA_LIST_INVALID');
  const keys=new Set();for(const u of l.uploads){const r=decodeGroupMediaReceipt(u,aid,gid),key=r.clientRequestId.toLowerCase();if(['ABSENT','FAILED','CANCELLED'].includes(r.state)||r.attachedMessageId!==null||keys.has(key))throw new Error('GROUP_MEDIA_LIST_INVALID');keys.add(key);}return reply(200,l);
 }
 const recover=async t=>{
  if(t.dispatchState==='DISPATCHING'&&['STAGED','CANCELLING'].includes(t.receipt.state)){
   let stored;try{stored=await readObject(bucket(t.receipt.kind),t.path,t.sha256,t.byteSize,mime(t.receipt.kind));}
   catch{if(signal.aborted)throw new Error('GROUP_MEDIA_RECOVERY_ABORTED');}
   if(stored){stored.fill(0);return call('SETTLE',{sha256:t.sha256,outcome:'STORED'});}
   // SQL owns the immutable deadline and serializes absence with the first
   // Storage INSERT. A failed read alone can never classify an object as absent.
   return call('EXPIRE');
  }return t;
 };
 if(!upload){let t=await call(op==='group-media-upload-cancel'?'CANCEL':'READ',op==='group-media-upload-cancel'?{kind:mediaKind}:{});if(op==='group-media-upload-cancel'&&t.receipt.kind!==mediaKind)throw new Error('GROUP_MEDIA_KIND_CHANGED');t=await recover(t);return reply(200,t.receipt);}
 const release=await admission(mediaKind).acquire(signal);if(!release)throw refuse('MEDIA_UPLOAD_PENDING',429);
 let input,clean;
 try{
  const contentType=req.headers.get('content-type')?.split(';')[0].trim().toLowerCase();
  if(mediaKind==='VOICE'?contentType!=='audio/mp4':!['image/jpeg','image/png','image/webp'].includes(contentType))throw refuse('MEDIA_FORMAT_UNSUPPORTED');
  input=await bytes(req,mediaKind==='VOICE'?4194304:10485760,signal);if(!input.length)throw refuse('MEDIA_INPUT_INVALID');
  let t=await call('CLAIM',{kind:mediaKind,sha256:await digest(input),byteSize:input.length,contentType});
  if(t.receipt.kind!==mediaKind)throw new Error('GROUP_MEDIA_KIND_CHANGED');
  if(!t.acquired)return reply(200,(await recover(t)).receipt);
  if(t.receipt.state!=='PROCESSING'||t.path!==null)throw new Error('GROUP_MEDIA_CLAIM_INVALID');
  let metadata;
  try{
   if(mediaKind==='PHOTO'){const image=await sanitize(input,contentType);clean=image.bytes;metadata={width:image.width,height:image.height};input.fill(0);}
   else{const info=inspectVoice(input);if(info.byteSize!==input.length)throw new Error('VOICE_CONTAINER_INVALID');clean=input;metadata={durationMs:info.durationMs};}
  }catch(error){const allowed=['VOICE_SIZE_INVALID','VOICE_CONTAINER_INVALID','VOICE_FORMAT_UNSUPPORTED','VOICE_DURATION_INVALID'];
   const reason=mediaKind==='PHOTO'?'MEDIA_SANITIZATION_FAILED':allowed.includes(error?.message)?error.message:'VOICE_PARSER_EXCEPTION';
   await call('FAIL',{reason});throw refuse(mediaKind==='PHOTO'?'MEDIA_SANITIZATION_FAILED':'MEDIA_FORMAT_UNSUPPORTED');}
  const sha256=await digest(clean);t=await call('STAGE',{attemptId:t.attemptId,sha256,byteSize:clean.length,...metadata});
  if(t.receipt.state==='CANCELLED')return reply(200,t.receipt);
  if(t.receipt.state!=='STAGED'||t.sha256!==sha256||t.byteSize!==clean.length)throw new Error('GROUP_MEDIA_STAGE_INVALID');
  t=await call('DISPATCH');if(!t.acquired)return reply(200,t.receipt);
  if(t.receipt.state!=='STAGED'||t.dispatchState!=='DISPATCHING'||t.sha256!==sha256||t.byteSize!==clean.length)throw new Error('GROUP_MEDIA_DISPATCH_INVALID');
  const posted=await writeObject(bucket(mediaKind),t.path,mime(mediaKind),clean);void posted.body?.cancel();
  if(!posted.ok&&posted.status!==409){if(posted.status>=400&&posted.status<500)await call('SETTLE',{sha256,outcome:'REJECTED'});throw new Error('GROUP_MEDIA_STORAGE_UNCONFIRMED');}
  const stored=await readObject(bucket(mediaKind),t.path,sha256,t.byteSize,mime(mediaKind));stored.fill(0);
  return reply(200,(await call('SETTLE',{sha256,outcome:'STORED'})).receipt);
 }finally{input?.fill(0);clean?.fill(0);release();}
}
