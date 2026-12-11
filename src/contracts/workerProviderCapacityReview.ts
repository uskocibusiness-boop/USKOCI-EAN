// Server-digested review projection. Neither UI nor Gemini grants eligibility.
import { WORKER_SERVICE_LIMIT } from './workerRegions';
export type WorkerProviderCapacity = 'PRIVATE'|'BUSINESS'|'UNKNOWN';
export type WorkerReviewedProviderCapacity = Readonly<{service:string;categoryId:string|null;capacity:WorkerProviderCapacity;previousRevision:number}>;
type WorkerCapacityPlan = Readonly<{service:string;action:string;categoryId?:string;parentId?:string|null;path?:readonly unknown[]}>;
export const WORKER_PROVIDER_CAPACITY_POLICY='SIGNED_PROVIDER_CAPACITY_V1' as const;
export const WORKER_PROVIDER_CAPACITY_MISSING='Svojstvo pružaoca usluge' as const;
export function decodeReviewedProviderCapacities(raw:unknown,skills:readonly string[],plans:readonly WorkerCapacityPlan[]):WorkerReviewedProviderCapacity[]|null{
  if(!Array.isArray(raw)||!Array.isArray(skills)||!Array.isArray(plans)||raw.length!==skills.length||raw.length>WORKER_SERVICE_LIMIT||new Set(skills).size!==skills.length)return null;
  if(raw.length===0)return plans.length===0?[]:null;
  const seen=new Set(), ids=new Set(), result:WorkerReviewedProviderCapacity[]=[];
  for(const item of raw){
    if(!item||typeof item!=='object'||Array.isArray(item)||Object.keys(item).length!==4||
       !Object.hasOwn(item,'service')||!Object.hasOwn(item,'categoryId')||!Object.hasOwn(item,'capacity')||!Object.hasOwn(item,'previousRevision')||
       !skills.includes(item.service)||seen.has(item.service)||!['PRIVATE','BUSINESS','UNKNOWN'].includes(item.capacity)||
       !Number.isSafeInteger(item.previousRevision)||item.previousRevision<0||item.previousRevision>2147483647||
       (item.capacity==='UNKNOWN'&&item.previousRevision!==0))return null;
    const matches=plans.filter(plan=>plan.service===item.service);
    if(!matches.length)return null;
    const existing=matches.filter(plan=>plan.action==='REUSE_EXISTING'||plan.action==='EXTEND_MODE');
    if(existing.length){
      if(existing.length!==matches.length||typeof item.categoryId!=='string'||!/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(item.categoryId)||
         existing.some(plan=>typeof plan.categoryId!=='string'||plan.categoryId.toLowerCase()!==item.categoryId.toLowerCase())||ids.has(item.categoryId.toLowerCase()))return null;
      ids.add(item.categoryId.toLowerCase());
    }else{
      // New category: only the server can resolve the reviewed catalog plan.
      if(item.categoryId!==null||item.previousRevision!==0||matches.some(plan=>!['CREATE_CHILD','CREATE_NEW_BRANCH'].includes(plan.action)))return null;
      if(matches.some(plan=>plan.action!==matches[0].action||plan.parentId!==matches[0].parentId||JSON.stringify(plan.path)!==JSON.stringify(matches[0].path)))return null;
    }
    seen.add(item.service);result.push({service:item.service,categoryId:item.categoryId,capacity:item.capacity,previousRevision:item.previousRevision});
  }
  return result;
}

export function workerProviderCapacityLabel(capacity:WorkerProviderCapacity|undefined):string|null{
  return capacity==='PRIVATE'?'Privatno lice':capacity==='BUSINESS'?'Trgovac':capacity==='UNKNOWN'?'Svojstvo nije potvrđeno':null;
}
