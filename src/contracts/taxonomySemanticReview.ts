/**
 * R04/F05: signed owner-review comparison, NOT a verified category admission.
 * Even a valid result is not capability permission or automatic taxonomy reuse.
 * The server must bind it to current source/revision and sign the enclosing
 * review digest. This pure decoder never makes the comparison READY.
 */
import { WORKER_SERVICE_LIMIT, WORKER_SERVICE_MODE_LIMIT } from './workerRegions';
export type TaxonomySemanticReviewCandidate = Readonly<{
  service:string;
  mode:'ON_SITE'|'REMOTE';
  categoryId:string;
  categoryLabel:string;
  categoryParentId:string|null;
  reason:string;
  catalogVersion:number;
}>;
const uuid=(v:unknown):v is string=>typeof v==='string'&&
  /^[a-f\d]{8}-[a-f\d]{4}-[1-8][a-f\d]{3}-[89ab][a-f\d]{3}-[a-f\d]{12}$/i.test(v);
const text=(v:unknown,min:number,max:number):v is string=>
  typeof v==='string'&&v.trim().length>=min&&v.length<=max&&!/[<>\u0000-\u001f\u007f]/.test(v);
const record=(v:unknown):v is Record<string,unknown>=>v!==null&&typeof v==='object'&&!Array.isArray(v);
const fields=['service','mode','categoryId','categoryLabel','categoryParentId','reason','catalogVersion'];
const exact=(o:Record<string,unknown>)=>Object.keys(o).length===fields.length&&fields.every(k=>Object.hasOwn(o,k));

/** All-or-nothing decoding; a partial/malformed signed comparison is not shown. */
export function decodeTaxonomySemanticReviewCandidates(
  raw:unknown,version:unknown,services:readonly string[],
  expectedMode?:'ON_SITE'|'REMOTE'|null,
):TaxonomySemanticReviewCandidate[]|null{
  if(!Number.isSafeInteger(version)||!(Number(version)>0)
    ||!Array.isArray(raw)||raw.length<1||raw.length>WORKER_SERVICE_MODE_LIMIT
    ||!Array.isArray(services)||services.length<1||services.length>WORKER_SERVICE_LIMIT
    ||services.some(s=>!text(s,3,120)))return null;
  const allowed=new Set(services),seen=new Set<string>(),sameId=new Map<string,string>();
  const result:TaxonomySemanticReviewCandidate[]=[];
  for(const value of raw){
    if(!record(value)||!exact(value)||!text(value.service,3,120)||!allowed.has(value.service)
      ||(value.mode!=='ON_SITE'&&value.mode!=='REMOTE')
      ||(expectedMode&&value.mode!==expectedMode)
      ||!uuid(value.categoryId)||!text(value.categoryLabel,3,120)
      ||(value.categoryParentId!==null&&!uuid(value.categoryParentId))
      ||!text(value.reason,10,1000)||value.catalogVersion!==version)return null;
    const key=value.service+'|'+value.mode;
    if(seen.has(key)||sameId.has(value.service)&&sameId.get(value.service)!==value.categoryId)return null;
    seen.add(key);sameId.set(value.service,value.categoryId);
    result.push({
      service:value.service,mode:value.mode,categoryId:value.categoryId,
      categoryLabel:value.categoryLabel,categoryParentId:value.categoryParentId,
      reason:value.reason,catalogVersion:value.catalogVersion as number
    });
  }
  return result;
}

/** Same signed V2 proposal shape on both owner review screens.
 * No category inference or conversion into a legacy reason/label. */
export type TypedCatalogReviewSlot=Readonly<{service:string;mode:'ON_SITE'|'REMOTE'}>;
export type TypedCatalogPathNode=Readonly<{kind:'GROUP'|'SERVICE';label:string;modes:readonly ('ON_SITE'|'REMOTE')[]}>;
export type TypedCatalogReviewCandidate=Readonly<TypedCatalogReviewSlot & {
 schema:'CATALOG_PROPOSAL_V2';version:number;catalogFingerprint:string;
 handoff?:import('./serviceHandoff').ServiceHandoff;
} & (
 {action:'REUSE_EXISTING'|'EXTEND_MODE';categoryId:string} |
 {action:'CREATE_CHILD'|'CREATE_NEW_BRANCH';parentId:string;path:readonly TypedCatalogPathNode[]}
)>;
export function decodeTypedCatalogReviewCandidates(
 raw:unknown,slots:readonly TypedCatalogReviewSlot[],version:unknown,fingerprint:unknown,
 validHandoff:(value:unknown)=>boolean,
):TypedCatalogReviewCandidate[]|null{
 if(!Number.isSafeInteger(version)||Number(version)<1||typeof fingerprint!=='string'||!/^[a-f0-9]{64}$/.test(fingerprint)
   ||!Array.isArray(raw)||!slots.length||raw.length!==slots.length||raw.length>WORKER_SERVICE_MODE_LIMIT)return null;
 const keys=(x:Record<string,unknown>,fields:string[])=>Object.keys(x).length===fields.length&&fields.every(k=>Object.hasOwn(x,k));
 const id=(x:unknown):x is string=>typeof x==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x);
 const allowed=new Set(slots.map(s=>JSON.stringify([s.service,s.mode]))),seen=new Set<string>(),identities=new Map<string,string>(),reverse=new Map<string,string>();
 if(allowed.size!==slots.length)return null;
 for(const p of raw){
  if(!record(p)||p.schema!=='CATALOG_PROPOSAL_V2'||p.version!==version||p.catalogFingerprint!==fingerprint
   ||!text(p.service,3,120)||(p.mode!=='ON_SITE'&&p.mode!=='REMOTE'))return null;
  const slot=JSON.stringify([p.service,p.mode]);
  if(!allowed.has(slot)||seen.has(slot))return null;
  seen.add(slot);
  const handoff=Object.hasOwn(p,'handoff');
  if(handoff&&(p.mode!=='REMOTE'||!validHandoff(p.handoff)))return null;
  const base=['schema','version','catalogFingerprint','action','service','mode',...(handoff?['handoff']:[])];
  let identity:string;
  if(p.action==='REUSE_EXISTING'||p.action==='EXTEND_MODE'){
   if(!keys(p,[...base,'categoryId'])||!id(p.categoryId))return null;
   identity=JSON.stringify(['id',p.categoryId]);
  }else if(p.action==='CREATE_CHILD'||p.action==='CREATE_NEW_BRANCH'){
   if(!keys(p,[...base,'parentId','path'])||!id(p.parentId)||!Array.isArray(p.path)||p.path.length<1||p.path.length>32)return null;
   for(const node of p.path){
    if(!record(node)||!keys(node,['kind','label','modes'])||!text(node.label,3,120)
     ||(node.kind!=='GROUP'&&node.kind!=='SERVICE')||!Array.isArray(node.modes)
     ||node.modes.some(m=>m!=='ON_SITE'&&m!=='REMOTE')||new Set(node.modes).size!==node.modes.length
     ||(node.kind==='GROUP'?node.modes.length!==0:node.modes.length<1||node.modes.length>2))return null;
   }
   const last=p.path.at(-1);
   if(last.kind!=='SERVICE'||!last.modes.includes(p.mode))return null;
   identity=JSON.stringify(['path',p.action,p.parentId,p.path]);
  }else return null;
  if((identities.has(p.service)&&identities.get(p.service)!==identity)
   ||(reverse.has(identity)&&reverse.get(identity)!==p.service))return null;
  identities.set(p.service,identity);reverse.set(identity,p.service);
 }
 return raw as TypedCatalogReviewCandidate[];
}
