import {test} from 'node:test';
import assert from 'node:assert/strict';
import {validateCatalogTreeV2,validateCatalogProposalV2,catalogServiceAncestorsV2,validateBoundCatalogTreeV2,validateBoundCatalogProposalV2} from '../supabase/functions/_shared/catalogTreeV2.mjs';
const id=n=>'00000000-0000-4000-8000-'+String(n).padStart(12,'0');
const n=(i,p,kind,label,modes=[])=>({id:id(i),parentId:p===null?null:id(p),kind,label,modes});
const nodes=[n(1,null,'ROOT','USKOČI'),n(2,1,'GROUP','Majstorski radovi'),n(3,2,'SERVICE','Molerski radovi',['ON_SITE']),n(4,3,'SERVICE','Krečenje zidova',['ON_SITE']),n(5,3,'GROUP','Dekorativne tehnike'),n(6,5,'SERVICE','Venecijanski štuko',['ON_SITE']),n(7,2,'SERVICE','Vodoinstalaterski radovi',['ON_SITE'])];
const snapshot=(rows=nodes)=>({version:1,rootId:id(1),nodes:rows});
const check=(p,rows=nodes)=>validateCatalogProposalV2(validateCatalogTreeV2(snapshot(rows)),{version:1,...p});
test('AI-13.2 broad service and child can both be selected independent of leaf status',()=>{
 for(const i of [3,4,6,7])assert.equal(check({action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:id(i)}).categoryId,id(i));
 for(const i of [1,2,5])assert.throws(()=>check({action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:id(i)}),/SERVICE_ID_REQUIRED/);
});
test('AI-13.2 catalog mode extension stays on the same explicit service ID',()=>{
 assert.equal(check({action:'EXTEND_MODE',mode:'REMOTE',categoryId:id(3)}).categoryId,id(3));
 assert.throws(()=>check({action:'EXTEND_MODE',mode:'ON_SITE',categoryId:id(3)}),/MODE_ACTION_INVALID/);
 assert.throws(()=>check({action:'REUSE_EXISTING',mode:'REMOTE',categoryId:id(3)}),/MODE_ACTION_INVALID/);
});
test('AI-13.2 entirely new branch may have meaningful intermediate levels under the single root',()=>{
 const path=[{kind:'GROUP',label:'Obrada plemenitih materijala',modes:[]},{kind:'GROUP',label:'Obrada dragog kamenja',modes:[]},{kind:'SERVICE',label:'Brušenje dijamanata',modes:['ON_SITE']}];
 const p={action:'CREATE_NEW_BRANCH',mode:'ON_SITE',parentId:id(1),path};
 assert.deepEqual(check(p).path,path);
 assert.throws(()=>check({...p,parentId:id(2)}),/PARENT_INVALID/);
 assert.throws(()=>check({...p,path:path.slice(0,2)}),/FINAL_SERVICE_REQUIRED/);
 assert.throws(()=>check({...p,path:[{kind:'ROOT',label:'Drugi koren',modes:[]}]}),/PATH_NODE_INVALID/);
});
test('AI-13.2 new child remains a structural proposal; no forced synonym lookup or automatic mutation',()=>{
 const tree=validateCatalogTreeV2(snapshot());
 const path=[{kind:'SERVICE',label:'Dekorativno krečenje',modes:['ON_SITE']}];
 const proposal={version:1,action:'CREATE_CHILD',mode:'ON_SITE',parentId:id(3),path};
 const admitted=validateCatalogProposalV2(tree,proposal);
 assert.equal(admitted.parentId,id(3));assert.equal(tree.byId.size,nodes.length);
 assert.throws(()=>validateCatalogProposalV2(tree,{...proposal,version:2}),/STALE/);
 assert.throws(()=>check({...proposal,path:[{...path[0],label:'KREČENJE ZIDOVA'}]}),/EXISTING_CHILD_REQUIRES_ID/);
 assert.throws(()=>check({...proposal,path:[{...path[0],aliases:['sinonim']}]}),/PATH_NODE_INVALID/);
});
test('AI-13.2 no catch-all, duplicate sibling, orphan, second root, disconnected cycle or mode on grouping node',()=>{
 const bad=[
  [...nodes,n(8,1,'GROUP','Ostalo')],
  [...nodes,n(8,3,'SERVICE','KREČENJE ZIDOVA',['ON_SITE'])],
  [...nodes,n(8,99,'SERVICE','Nova usluga',['ON_SITE'])],
  [...nodes,n(8,null,'ROOT','Drugi koren')],
  [...nodes,n(8,9,'GROUP','Ciklus A'),n(9,8,'GROUP','Ciklus B')],
  [...nodes,n(8,1,'GROUP','Nevažeća grupa',['ON_SITE'])],
  [...nodes,n(8,2,'SERVICE','Bez načina rada')],
  [...nodes,{...n(8,2,'SERVICE','Sa sinonimima',['ON_SITE']),aliases:['drugo ime']}],
 ];
 for(const rows of bad)assert.throws(()=>validateCatalogTreeV2(snapshot(rows)));
});
test('AI-13.2 adding a child does not invalidate the already selected parent',()=>{
 const p={action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:id(3)};
 const before=check(p),after=check(p,[...nodes,n(8,3,'SERVICE','Gletovanje zidova',['ON_SITE'])]);
 assert.deepEqual(before,after);
});

test('AI-13.4 structural traversal crosses group nodes without granting them service authority',()=>{
 const tree=validateCatalogTreeV2(snapshot());
 assert.deepEqual(catalogServiceAncestorsV2(tree,id(6),'ON_SITE'),[{categoryId:id(6),depth:0,modeSupported:true},{categoryId:id(3),depth:2,modeSupported:true}]);
 for(const i of [1,2,5])assert.throws(()=>catalogServiceAncestorsV2(tree,id(i),'ON_SITE'),/SERVICE_SCOPE_INVALID/);
 assert.throws(()=>catalogServiceAncestorsV2(tree,id(6),'REMOTE'),/SERVICE_SCOPE_INVALID/);
});
test('AI-13.4 mode mismatch remains visible for explicit narrower/ancestor consent policy, not silently removed',()=>{
 const rows=nodes.map(n=>n.id===id(3)?{...n,modes:['REMOTE']}:n);
 const tree=validateCatalogTreeV2(snapshot(rows));
 assert.deepEqual(catalogServiceAncestorsV2(tree,id(6),'ON_SITE'),[{categoryId:id(6),depth:0,modeSupported:true},{categoryId:id(3),depth:2,modeSupported:false}]);
});

test('AI-13.6 versioned bound proposal rejects V1, missing/stale fingerprint, wrong version and GROUP selections',()=>{
 const fingerprint='a'.repeat(64);
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:fingerprint};
 const tree=validateBoundCatalogTreeV2(envelope);
 const proposal={schema:'CATALOG_PROPOSAL_V2',version:1,catalogFingerprint:fingerprint,action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:id(3)};
 assert.deepEqual(validateBoundCatalogProposalV2(tree,proposal),proposal);
 assert.throws(()=>validateBoundCatalogTreeV2(snapshot()),/CATALOG_BINDING_INVALID/);
 assert.throws(()=>validateBoundCatalogTreeV2({...envelope,catalogFingerprint:'a'.repeat(32)}),/CATALOG_BINDING_INVALID/);
 assert.throws(()=>validateBoundCatalogTreeV2({...envelope,schema:'CATALOG_TREE_V1'}),/CATALOG_BINDING_INVALID/);
 assert.throws(()=>validateBoundCatalogProposalV2(validateCatalogTreeV2(snapshot()),proposal),/CATALOG_BINDING/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,catalogFingerprint:undefined}),/CATALOG_BINDING/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,catalogFingerprint:'b'.repeat(64)}),/CATALOG_BINDING/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,schema:'CATALOG_PROPOSAL_V1'}),/CATALOG_BINDING/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,version:2}),/STALE/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,categoryId:id(2)}),/SERVICE_ID_REQUIRED/);
 assert.throws(()=>validateBoundCatalogProposalV2(tree,{...proposal,extra:true}),/PROPOSAL_INVALID/);
});
