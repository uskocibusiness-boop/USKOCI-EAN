import AsyncStorage from './appStorage';
import { agreementStorageSerial, captureAgreementStorageOwner } from './agreementOutboxStorage';
import { record, uuid } from './serverReceipt';
import type { GroupMediaRef } from './groupMediaService';
type Storage={getItem(key:string):Promise<string|null>;setItem(key:string,value:string):Promise<void>;removeItem(key:string):Promise<void>};
function parse(raw:string|null,accountId:string,groupId:string):GroupMediaRef[]{
 if(raw===null)return[];if(raw.length>3000)throw new Error('GROUP_MEDIA_JOURNAL_INVALID');const r=record(JSON.parse(raw));
 if(!r||Object.keys(r).length!==4||r.version!==1||r.accountId!==accountId||r.groupId!==groupId||!Array.isArray(r.uploads)||r.uploads.length>6)throw new Error('GROUP_MEDIA_JOURNAL_INVALID');
 const refs=r.uploads.map(x=>{const v=record(x);if(!v||Object.keys(v).length!==3||v.groupId!==groupId||!uuid(v.clientRequestId)||v.clientRequestId!==v.clientRequestId.toLowerCase()||!['PHOTO','VOICE'].includes(v.kind as string))throw new Error('GROUP_MEDIA_JOURNAL_INVALID');return v as GroupMediaRef;});
 if(new Set(refs.map(r=>r.clientRequestId)).size!==refs.length)throw new Error('GROUP_MEDIA_JOURNAL_INVALID');return refs;
}
/** Opaque upload identities only. Uses the existing account erasure queue; no image/audio or message text is stored here. */
export function createGroupMediaJournal(storage:Storage=AsyncStorage){
 function run<T>(accountId:string,groupId:string,work:(key:string,owned:()=>boolean)=>Promise<T>){
  if(!uuid(accountId)||!uuid(groupId))return Promise.reject(new Error('GROUP_MEDIA_JOURNAL_INVALID'));
  const owner=captureAgreementStorageOwner(accountId);return agreementStorageSerial(accountId,async()=>{
   if(!owner.current())throw new Error('GROUP_MEDIA_SCOPE_CHANGED');const result=await work(`uskoci.group.media.v1.${accountId}.${groupId}`,owner.current);if(!owner.current())throw new Error('GROUP_MEDIA_SCOPE_CHANGED');return result;
  });
 }
 function mutate(accountId:string,ref:GroupMediaRef,current:()=>boolean,remove:boolean){
  ref={...ref};parse(JSON.stringify({version:1,accountId,groupId:ref.groupId,uploads:[ref]}),accountId,ref.groupId);
  return run(accountId,ref.groupId,async(key,owned)=>{const old=parse(await storage.getItem(key),accountId,ref.groupId);if(!current()||!owned())throw new Error('GROUP_MEDIA_SCOPE_CHANGED');
   const found=old.find(x=>x.clientRequestId===ref.clientRequestId);if(found&&found.kind!==ref.kind)throw new Error('GROUP_MEDIA_JOURNAL_CONFLICT');
   const uploads=remove?old.filter(x=>x.clientRequestId!==ref.clientRequestId):found?old:[...old,ref];if(uploads.length>6)throw new Error('GROUP_MEDIA_JOURNAL_CAPACITY');
   if(uploads.length)await storage.setItem(key,JSON.stringify({version:1,accountId,groupId:ref.groupId,uploads}));else await storage.removeItem(key);return uploads;
  });
 }
 return{load:(accountId:string,groupId:string)=>run(accountId,groupId,async key=>parse(await storage.getItem(key),accountId,groupId)),
  save:(accountId:string,ref:GroupMediaRef,current:()=>boolean)=>mutate(accountId,ref,current,false),clear:(accountId:string,ref:GroupMediaRef,current:()=>boolean)=>mutate(accountId,ref,current,true)};
}
export const groupMediaJournal=createGroupMediaJournal();
