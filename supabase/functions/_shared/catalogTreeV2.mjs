// Typed catalog structural contract and service-only conditional transport.
// V2 transport is opt-in; live intake cutover requires its paired SQL. The model supplies meaning;
// this module never chooses a category from a user phrase or stores aliases.
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const isUUID=v=>typeof v==='string'&&UUID.test(v);
const KINDS=new Set(['ROOT','GROUP','SERVICE']);
const MODES=new Set(['ON_SITE','REMOTE']);
const fail=code=>{throw new Error(code)};
const record=v=>v!==null&&typeof v==='object'&&!Array.isArray(v);
const exact=(v,keys)=>record(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
const key=label=>label.normalize('NFKC').trim().replace(/\s+/gu,' ').toLocaleLowerCase('sr-Latn');
function labelOk(label){
 return typeof label==='string'&&label===label.trim()&&Array.from(label).length>=3&&Array.from(label).length<=120&&!/\p{Cc}/u.test(label)&&!['ostalo','остало'].includes(key(label));
}
function validKindModes(kind,modes){
 return KINDS.has(kind)&&Array.isArray(modes)&&new Set(modes).size===modes.length&&modes.every(m=>MODES.has(m))
   &&(kind==='SERVICE'?modes.length>0:modes.length===0);
}

/** A full, current server snapshot. Group/Service is explicit and is NOT inferred from depth or number of children. */
export function validateCatalogTreeV2(snapshot){
 if(!exact(snapshot,['version','rootId','nodes'])||!Number.isSafeInteger(snapshot.version)||snapshot.version<1||
   !isUUID(snapshot.rootId)||!Array.isArray(snapshot.nodes)||snapshot.nodes.length===0||snapshot.nodes.length>100000)fail('CATALOG_INVALID');
 const byId=new Map(),siblingKeys=new Set(),children=new Map();
 for(const n of snapshot.nodes){
  if(!exact(n,['id','parentId','kind','label','modes'])||!isUUID(n.id)||byId.has(n.id)||
    !(n.parentId===null||isUUID(n.parentId))||!labelOk(n.label)||!validKindModes(n.kind,n.modes))fail('NODE_INVALID');
  if((n.id===snapshot.rootId)!==(n.kind==='ROOT')||(n.kind==='ROOT')!==(n.parentId===null))fail('ROOT_INVALID');
  const sibling=(n.parentId??'root')+'|'+key(n.label);
  if(siblingKeys.has(sibling))fail('DUPLICATE_SIBLING_LABEL');
  siblingKeys.add(sibling);byId.set(n.id,Object.freeze({...n,modes:Object.freeze([...n.modes])}));
  const list=children.get(n.parentId)??[];list.push(n.id);children.set(n.parentId,list);
 }
 if(!byId.has(snapshot.rootId))fail('ROOT_INVALID');
 for(const n of byId.values())if(n.parentId!==null&&!byId.has(n.parentId))fail('ORPHAN_NODE');
 const seen=new Set(),stack=[snapshot.rootId];
 while(stack.length){
  const id=stack.pop();if(seen.has(id))fail('CATALOG_CYCLE');seen.add(id);
  for(const child of children.get(id)??[])stack.push(child);
 }
 if(seen.size!==byId.size)fail('CATALOG_CYCLE_OR_DISCONNECTED');
// No arbitrary maximum semantic depth. Operational input size limits remain.
 return {version:snapshot.version,rootId:snapshot.rootId,byId};
}

/** Reuse, extend, or create is a MODEL decision. Admission validates its shape;
 * there is no synonym dictionary, label-based category lookup, implicit grant,
 * automatic reparenting, or new root. Database writes are separate and atomic.
 */
export function validateCatalogProposalV2(tree,proposal){
 if(!record(proposal)||proposal.version!==tree.version||!MODES.has(proposal.mode))fail('STALE_OR_INVALID_PROPOSAL');
 const {action,mode}=proposal;
 if(action==='REUSE_EXISTING'||action==='EXTEND_MODE'){
  if(!exact(proposal,['version','action','mode','categoryId'])||!isUUID(proposal.categoryId))fail('PROPOSAL_INVALID');
  const selected=tree.byId.get(proposal.categoryId);
  if(selected?.kind!=='SERVICE')fail('SERVICE_ID_REQUIRED');
  if((action==='REUSE_EXISTING')!==selected.modes.includes(mode))fail('MODE_ACTION_INVALID');
  return {action,categoryId:selected.id,mode};
 }
 if(!['CREATE_CHILD','CREATE_NEW_BRANCH'].includes(action)||!exact(proposal,['version','action','mode','parentId','path'])||
   !isUUID(proposal.parentId)||!Array.isArray(proposal.path)||!proposal.path.length||proposal.path.length>32)fail('PATH_INVALID');
 const parent=tree.byId.get(proposal.parentId);
 if(!parent||(action==='CREATE_NEW_BRANCH')!==(parent.kind==='ROOT'))fail('PARENT_INVALID');
 for(const [i,n] of proposal.path.entries()){
  if(!exact(n,['kind','label','modes'])||!labelOk(n.label)||n.kind==='ROOT'||!validKindModes(n.kind,n.modes))fail('PATH_NODE_INVALID');
  if(i===0&&[...tree.byId.values()].some(existing=>existing.parentId===parent.id&&key(existing.label)===key(n.label)))fail('EXISTING_CHILD_REQUIRES_ID');
 }
 const last=proposal.path.at(-1);
 if(last.kind!=='SERVICE'||!last.modes.includes(mode))fail('FINAL_SERVICE_REQUIRED');
 return {action,parentId:parent.id,mode,path:proposal.path.map(n=>({kind:n.kind,label:n.label,modes:[...n.modes]}))};
}


/** Read-only reference traversal for SQL parity tests, never a matching grant.
 * Only exact IDs and the actual parent chain are considered. Groups are
 * traversed, not offered; each service's mode is checked independently.
 * Returned IDs alone cannot establish worker consent, exclusion, location,
 * time, handoff compatibility, or account/need eligibility.
 */
export function catalogServiceAncestorsV2(tree,categoryId,mode){
 if(typeof categoryId!=='string'||!isUUID(categoryId)||!MODES.has(mode))fail('SERVICE_SCOPE_INVALID');
 const task=tree.byId.get(categoryId);
 if(task?.kind!=='SERVICE'||!task.modes.includes(mode))fail('SERVICE_SCOPE_INVALID');
 const scopes=[],seen=new Set();
 let node=task,depth=0;
 while(node){
  if(seen.has(node.id))fail('CATALOG_CYCLE');
  seen.add(node.id);
  if(node.kind==='SERVICE')scopes.push(Object.freeze({categoryId:node.id,depth,modeSupported:node.modes.includes(mode)}));
  if(node.parentId===null){
   if(node.id!==tree.rootId||node.kind!=='ROOT')fail('ROOT_INVALID');
   return Object.freeze(scopes);
  }
  node=tree.byId.get(node.parentId);depth++;
  if(!node)fail('ORPHAN_NODE');
 }
 fail('ROOT_INVALID');
}


// AI-13.6: hosted snapshot envelope is deliberately distinct from the seed
// and from V1. Fingerprint is an opaque server-generated SHA-256 of the exact
// canonical snapshot, not a digest computed from model-supplied data.
// Only call with a trusted server readback. No signature or write authority.
export function validateBoundCatalogTreeV2(envelope){
 if(!exact(envelope,['schema','snapshot','catalogFingerprint'])||
   envelope.schema!=='CATALOG_TREE_V2'||typeof envelope.catalogFingerprint!=='string'||
   !/^[0-9a-f]{64}$/.test(envelope.catalogFingerprint))fail('CATALOG_BINDING_INVALID');
 return Object.freeze({...validateCatalogTreeV2(envelope.snapshot),catalogFingerprint:envelope.catalogFingerprint});
}

// No V1 fallback and no version-only admission. Binding is preserved for the
// later transactional recheck against the CURRENT authoritative snapshot.
export function validateBoundCatalogProposalV2(tree,proposal){
 if(!record(proposal)||proposal.schema!=='CATALOG_PROPOSAL_V2'||
   typeof tree?.catalogFingerprint!=='string'||! /^[0-9a-f]{64}$/.test(tree.catalogFingerprint)||
   proposal.catalogFingerprint!==tree.catalogFingerprint)fail('STALE_OR_INVALID_CATALOG_BINDING');
 const {schema,catalogFingerprint,...structural}=proposal;
 const admitted=validateCatalogProposalV2(tree,structural);
 return {schema,version:tree.version,catalogFingerprint,...admitted};
}

/** Load a complete typed snapshot through the existing catalog RPC. A cache
 * is supplied by the caller and belongs to that backend, not a global tenant.
 * No stale fallback, second request, or implicit V1 conversion on error. */
export async function loadBoundCatalogTreeV2(rpc,signal,previous=null){
 if(signal?.aborted)fail('CATALOG_V2_ABORTED');
 const cached=previous===null?null:validateBoundCatalogTreeV2(previous);
 const request={operation:'TYPED_TREE_V2',...(cached?{
   catalogVersion:cached.version,catalogFingerprint:cached.catalogFingerprint
 }: {})};
 const result=await rpc('rpc_taxonomy_query_catalog_service',{p_query:request},signal,2500);
 if(signal?.aborted)fail('CATALOG_V2_ABORTED');
 if(!record(result)||result.ok!==true)fail('CATALOG_V2_UNAVAILABLE');
 const doc=result.data;
 if(record(doc)&&doc.schema==='CATALOG_TREE_V2_NOT_MODIFIED'){
  if(!exact(doc,['schema','catalogVersion','catalogFingerprint'])||!cached||
   doc.catalogVersion!==cached.version||doc.catalogFingerprint!==cached.catalogFingerprint)fail('CATALOG_V2_CACHE_BINDING_INVALID');
  return previous;
 }
 validateBoundCatalogTreeV2(doc);
 return doc;
}
