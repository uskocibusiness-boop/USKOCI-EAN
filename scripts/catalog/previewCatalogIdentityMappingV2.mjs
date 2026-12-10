// Offline review utility only. No hosted reads/writes, no migration authority.
// The explicit manifest is evidence, never a semantic classifier or alias resolver.
import {validateCatalogTreeV2} from '../../supabase/functions/_shared/catalogTreeV2.mjs';
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const fail=()=>{throw new Error('CATALOG_IDENTITY_PREVIEW_INVALID')};
const sameModes=(a,b)=>Array.isArray(a)&&a.length===b.length&&new Set(a).size===a.length&&a.every(x=>b.includes(x));
export function previewCatalogIdentityMappingV2(seed,manifest){
 const tree=validateCatalogTreeV2(seed);
 if(manifest?.schema!=='CATALOG_IDENTITY_MAPPING_CANDIDATE_V2'||manifest.status!=='SOURCE_ONLY_REVIEW_REQUIRED'||
  !Number.isSafeInteger(manifest.observedDevCatalogVersion)||manifest.observedDevCatalogVersion<1||
  !Array.isArray(manifest.entries)||!Array.isArray(manifest.aliasConflicts))fail();
 const mapping=new Map(),targets=new Set(),warnings=[];
 for(const entry of manifest.entries){
  const node=tree.byId.get(entry?.candidateId);
  if(entry?.decision!=='RETAIN_ID_CANDIDATE_REQUIRES_REVIEW'||node?.kind!=='SERVICE'||
   node.label!==entry.label||!sameModes(entry.modes,node.modes)||node.parentId!==entry.candidateParentId||
   entry.oldState!=='ESTABLISHED'||entry.oldEstablishedChildren!==0||
   !UUID.test(entry.oldParentId)||!UUID.test(entry.existingId)||tree.byId.has(entry.existingId)||
   mapping.has(node.id)||targets.has(entry.existingId))fail();
  const childCount=seed.nodes.filter(n=>n.parentId===node.id).length;
  if(childCount!==entry.candidateEstablishedChildren)fail();
  mapping.set(node.id,entry.existingId);targets.add(entry.existingId);
  if(childCount>0)warnings.push({categoryId:entry.existingId,reason:'NEW_DESCENDANT_SCOPE_REQUIRES_CONFIRMATION'});
 }
 const aliasIds=new Set();
 for(const conflict of manifest.aliasConflicts){
  const node=tree.byId.get(conflict?.candidateId);
  if(conflict?.decision!=='NO_AUTOMATIC_REUSE'||!node||node.label!==conflict.label||
   !UUID.test(conflict.oldId)||mapping.has(node.id)||aliasIds.has(node.id))fail();
  aliasIds.add(node.id);
 }
 const nodes=seed.nodes.map(n=>({...n,id:mapping.get(n.id)??n.id,parentId:mapping.get(n.parentId)??n.parentId,modes:[...n.modes]}));
 const preview={version:seed.version,rootId:seed.rootId,nodes};
 validateCatalogTreeV2(preview);
 return {schema:'CATALOG_IDENTITY_PREVIEW_V2',status:'NOT_APPROVED_FOR_DEPLOYMENT',observedDevCatalogVersion:manifest.observedDevCatalogVersion,
   snapshot:preview,retainedCandidateIds:mapping.size,unresolvedAliasConflicts:aliasIds.size,warnings};
}
