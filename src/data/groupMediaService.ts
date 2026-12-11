import type { Ishod } from './ports';
import { supabaseKlijent } from './supabaseClient';
import { failure, readOwnedResult, readReceipt, record, sameId, timestamp, uuid, type ReceiptAccount } from './serverReceipt';
import { readVoiceBinary } from './voiceBinaryRead';
import type { GroupReceipt } from './groupConversationService';
import { agreementPayloadHash } from '../ui/agreements/agreementActionsModel';
export type GroupMediaKind='PHOTO'|'VOICE';
export type GroupMediaAsset=Readonly<{assetId:string;byteSize:number}&({kind:'PHOTO';contentType:'image/jpeg';width:number;height:number}|{kind:'VOICE';contentType:'audio/mp4';durationMs:number})>;
export type GroupMediaRef=Readonly<{groupId:string;clientRequestId:string;kind:GroupMediaKind}>;
export type GroupMediaUpload=Readonly<{accountId:string;groupId:string;clientRequestId:string;assetId:string|null;kind:GroupMediaKind|null;
 state:'ABSENT'|'PROCESSING'|'STAGED'|'READY'|'FAILED'|'CANCELLING'|'CANCELLED';attachedMessageId:string|null;media:GroupMediaAsset|null;authoritative:true}>;
export type GroupMediaReceipt=GroupReceipt&{mediaAssetId:string};
const exact=(r:Record<string,unknown>,keys:string[])=>Object.keys(r).length===keys.length&&keys.every(k=>Object.hasOwn(r,k));
const integer=(v:unknown,max:number,min=1):v is number=>typeof v==='number'&&Number.isSafeInteger(v)&&v>=min&&v<=max;
const errors={AUTH_REQUIRED:'Prijavite se da nastavite.',GROUP_NOT_AVAILABLE:'Grupni razgovor nije dostupan.',GROUP_READ_ONLY:'Nove poruke trenutno nisu dostupne.',
 MEDIA_NOT_FOUND:'Prilog nije dostupan.',MEDIA_INPUT_INVALID:'Prilog nije ispravan. Pokušajte ponovo.',MEDIA_FORMAT_UNSUPPORTED:'Ovaj format nije podržan.',
 MEDIA_SANITIZATION_FAILED:'Fotografija nije mogla da se obradi.',MEDIA_LIMIT_REACHED:'Prvo pošaljite ili uklonite pripremljene priloge.',MEDIA_UPLOAD_PENDING:'Slanje je trenutno zauzeto. Pokušajte ponovo.',
 MEDIA_RATE_LIMITED:'Previše priloga u kratkom roku. Pokušajte malo kasnije.',MEDIA_NOT_EDITABLE:'Prilog sada ne može da se pošalje.',MEDIA_COMMAND_CONFLICT:'Zahtev pripada drugom prilogu.',ACCOUNT_CLOSING:'Nalog je u postupku zatvaranja.'};
const options={errors,fallback:'GROUP_MEDIA_UNCONFIRMED',invalid:'GROUP_MEDIA_INVALID_RESPONSE'};
export function decodeGroupMediaAsset(raw:unknown):GroupMediaAsset|null{
 const r=record(raw);if(!r||!uuid(r.assetId))return null;
 if(r.kind==='PHOTO')return exact(r,['assetId','kind','byteSize','contentType','width','height'])&&r.contentType==='image/jpeg'&&integer(r.byteSize,5242880)&&integer(r.width,1600)&&integer(r.height,1600)?r as GroupMediaAsset:null;
 if(r.kind==='VOICE')return exact(r,['assetId','kind','byteSize','contentType','durationMs'])&&r.contentType==='audio/mp4'&&integer(r.byteSize,4194304)&&integer(r.durationMs,300000,300)?r as GroupMediaAsset:null;
 return null;
}
export function decodeGroupMediaUpload(raw:unknown,accountId:string,groupId:string,key?:string):GroupMediaUpload|null{
 const r=record(raw);if(!r||!exact(r,['accountId','groupId','clientRequestId','assetId','kind','state','attachedMessageId','media','authoritative'])||!sameId(r.accountId,accountId)||!sameId(r.groupId,groupId)
  ||!uuid(r.clientRequestId)||(key!==undefined&&!sameId(r.clientRequestId,key))||r.authoritative!==true||!['ABSENT','PROCESSING','STAGED','READY','FAILED','CANCELLING','CANCELLED'].includes(r.state as string)
  ||(r.state==='ABSENT'?r.assetId!==null||r.kind!==null:!uuid(r.assetId)||!['PHOTO','VOICE'].includes(r.kind as string))
  ||(r.attachedMessageId!==null&&(!uuid(r.attachedMessageId)||r.state!=='READY')))return null;
 const media=decodeGroupMediaAsset(r.media);if(r.state==='READY'?!media||!sameId(media.assetId,String(r.assetId))||media.kind!==r.kind:r.media!==null)return null;
 return r as GroupMediaUpload;
}
function valid(ref:GroupMediaRef){return uuid(ref.groupId)&&uuid(ref.clientRequestId)&&['PHOTO','VOICE'].includes(ref.kind);}
async function edge<T>(op:string,body:ArrayBuffer|Record<string,unknown>,account:ReceiptAccount,decode:(v:unknown)=>T|null,write=false,signal?:AbortSignal,headers?:Record<string,string>):Promise<Ishod<T>>{
 return readOwnedResult({...options,account:{...account},write,decode,signal,timeoutMs:55_000,request:async signal=>{
  const r=await supabaseKlijent().functions.invoke('uskoci-media',{body,headers:{'x-media-operation':op,...headers},signal});
  if(r.error){const response=record(r.error)?.context;if(response instanceof Response){try{const e=record(await response.json());if(e&&typeof e.code==='string'&&Object.hasOwn(errors,e.code))return{data:null,error:{message:e.code}};}catch{/* safe transport fallback */}}}return r;
 }});
}
function receipt(v:unknown,ref:GroupMediaRef,assetId:string,account:ReceiptAccount):GroupMediaReceipt|null{
 const r=record(v);return r&&exact(r,['accountId','groupId','clientRequestId','messageId','sequence','bodySha256','createdAt','idempotentReplay','authoritative','mediaAssetId'])
  &&sameId(r.accountId,account.accountId)&&sameId(r.groupId,ref.groupId)&&sameId(r.clientRequestId,ref.clientRequestId)&&sameId(r.mediaAssetId,assetId)
  &&uuid(r.messageId)&&typeof r.sequence==='string'&&/^[1-9][0-9]{0,15}$/.test(r.sequence)&&Number(r.sequence)<=9007199254740990
  &&r.bodySha256===agreementPayloadHash('')&&timestamp(r.createdAt)&&typeof r.idempotentReplay==='boolean'&&r.authoritative===true?r as GroupMediaReceipt:null;
}
export const groupMediaService={
 list(groupId:string,account:ReceiptAccount,signal?:AbortSignal){
  account={...account};
  if(!uuid(groupId))return Promise.resolve(failure('GROUP_NOT_AVAILABLE',errors.GROUP_NOT_AVAILABLE));
  return edge<GroupMediaUpload[]>('group-media-upload-list',{groupId},account,v=>{const r=record(v);if(!r||!exact(r,['accountId','groupId','uploads','authoritative'])||!sameId(r.accountId,account.accountId)||!sameId(r.groupId,groupId)||r.authoritative!==true||!Array.isArray(r.uploads)||r.uploads.length>6)return null;
   const items=r.uploads.map(u=>decodeGroupMediaUpload(u,account.accountId,groupId));return items.some(u=>!u||['ABSENT','FAILED','CANCELLED'].includes(u.state)||u.attachedMessageId!==null)||new Set(items.map(u=>u!.clientRequestId.toLowerCase())).size!==items.length?null:items as GroupMediaUpload[];},false,signal);
 },
 read(ref:GroupMediaRef,account:ReceiptAccount,signal?:AbortSignal){ref={...ref};account={...account};if(!valid(ref))return Promise.resolve(failure('MEDIA_INPUT_INVALID',errors.MEDIA_INPUT_INVALID));return edge('group-media-upload-read',{groupId:ref.groupId,clientRequestId:ref.clientRequestId},account,v=>{const u=decodeGroupMediaUpload(v,account.accountId,ref.groupId,ref.clientRequestId);return u&&(u.kind===null||u.kind===ref.kind)?u:null;},false,signal);},
 cancel(ref:GroupMediaRef,account:ReceiptAccount,signal?:AbortSignal){ref={...ref};account={...account};if(!valid(ref))return Promise.resolve(failure('MEDIA_INPUT_INVALID',errors.MEDIA_INPUT_INVALID));return edge('group-media-upload-cancel',{...ref},account,v=>{const u=decodeGroupMediaUpload(v,account.accountId,ref.groupId,ref.clientRequestId);return u&&u.kind===ref.kind?u:null;},true,signal);},
 upload(ref:GroupMediaRef,bytes:ArrayBuffer,contentType:string,account:ReceiptAccount,signal?:AbortSignal){
  ref={...ref};account={...account};if(!valid(ref)||!(bytes instanceof ArrayBuffer)||bytes.byteLength<1||bytes.byteLength>(ref.kind==='VOICE'?4194304:10485760)
   ||(ref.kind==='VOICE'?contentType!=='audio/mp4':!['image/jpeg','image/png','image/webp'].includes(contentType)))return Promise.resolve(failure('MEDIA_INPUT_INVALID',errors.MEDIA_INPUT_INVALID));
  return edge('group-media-upload',bytes,account,v=>{const u=decodeGroupMediaUpload(v,account.accountId,ref.groupId,ref.clientRequestId);return u&&u.kind===ref.kind?u:null;},true,signal,
   {'Content-Type':contentType,'x-media-target':ref.groupId,'x-media-request-id':ref.clientRequestId,'x-media-scope':ref.kind});
 },
 send(ref:GroupMediaRef,assetId:string,account:ReceiptAccount){
  ref={...ref};account={...account};if(!valid(ref)||!uuid(assetId))return Promise.resolve(failure('MEDIA_INPUT_INVALID',errors.MEDIA_INPUT_INVALID));
  return readReceipt<GroupMediaReceipt>({...options,account,write:true,rpc:'rpc_send_group_media_message_v5',args:{p_expected_user_id:account.accountId,p_group_id:ref.groupId,p_client_request_id:ref.clientRequestId,p_body:'',p_media_asset_id:assetId},decode:v=>receipt(v,ref,assetId,account)});
 },
 playback(input:{groupId:string;assetId:string;messageId?:string},account:ReceiptAccount,signal?:AbortSignal){
  input={...input};account={...account};if(!uuid(input.groupId)||!uuid(input.assetId)||(input.messageId!==undefined&&!uuid(input.messageId)))return Promise.resolve(failure('MEDIA_INPUT_INVALID',errors.MEDIA_INPUT_INVALID));
  return readOwnedResult({...options,account,signal,timeoutMs:30_000,request:async signal=>{const r=await readVoiceBinary({account,body:{...input},signal,operation:'group-media-read'});return r.data?{data:{...r.data,assetId:input.assetId},error:null}:r;},decode:v=>{const r=record(v);return r&&r.bytes instanceof ArrayBuffer&&r.contentType==='audio/mp4'&&sameId(r.assetId,input.assetId)?{bytes:r.bytes,assetId:input.assetId,contentType:'audio/mp4' as const}:null;}});
 },
};
