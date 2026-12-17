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
 assert.equal(check({action:'EXTEND_MODE',mode:'ON_SITE',categoryId:id(3)}).categoryId,id(3),'an already fulfilled extension keeps the same service and mode');
 assert.throws(()=>check({action:'REUSE_EXISTING',mode:'REMOTE',categoryId:id(3)}),/MODE_ACTION_INVALID/);
});
test('AI-13.2 entirely new branch may have meaningful intermediate levels under the single root',()=>{
 const path=[{kind:'GROUP',label:'Obrada plemenitih materijala',modes:[]},{kind:'GROUP',label:'Obrada dragog kamenja',modes:[]},{kind:'SERVICE',label:'Brušenje dijamanata',modes:['ON_SITE']}];
 const p={action:'CREATE_NEW_BRANCH',mode:'ON_SITE',parentId:id(1),path};
 assert.deepEqual(check(p).path,path);
 assert.throws(()=>check({...p,path:[path[0],{...path[1],label:'KREČENJE ZIDOVA'},path[2]]}),/EXISTING_CATALOG_LABEL_REQUIRES_ID/);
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
 assert.throws(()=>check({...proposal,path:[{...path[0],label:'KREČENJE ZIDOVA'}]}),/EXISTING_CATALOG_LABEL_REQUIRES_ID/);
 assert.throws(()=>check({...proposal,path:[{...path[0],label:'Molerski radovi'}]}),/EXISTING_CATALOG_LABEL_REQUIRES_ID/,
  'repeating the selected parent cannot reach the first-plan SQL writer');
 assert.throws(()=>check({...proposal,path:[{...path[0],aliases:['sinonim']}]}),/PATH_NODE_INVALID/);
});
test('AI-13.2 no duplicate sibling, orphan, second root, disconnected cycle or mode on grouping node',()=>{
 const bad=[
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


test('AI-13.8 shared typed provider schema and capture accept SERVICE with children, not GROUP or model fingerprint',async()=>{
 const {withSinglePassTaxonomySchemaV2,singlePassTaxonomyInstructionV2,takeSinglePassTaxonomyV2,singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'a'.repeat(64)};
 const schema=withSinglePassTaxonomySchemaV2({type:'OBJECT',required:['answer'],properties:{answer:{type:'STRING'}}});
 assert.deepEqual(schema.required,['answer','taxonomyDecisions']);
 assert.equal(schema.properties.taxonomyDecisions.items.properties.path.items.properties.kind.enum[1],'SERVICE');
 const prompt=singlePassTaxonomyInstructionV2(envelope,'NEED_SERVICE');
 const rows=JSON.parse(prompt.split('\n').at(-1));
 const parent=rows.findIndex(row=>row[3]===nodes.find(n=>n.id===id(3)).label);
 assert.equal(rows[parent][2],'S');
 assert.ok(rows.some(row=>row[1]===parent),'a SERVICE with children remains selectable');
 const d={service:'Molerske usluge',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(3),parentId:'',path:[],ambiguityPrompt:''};
 const args={envelope,purpose:'NEED_SERVICE',expectedItems:[{service:d.service,mode:d.mode}],decisions:[d]};
 assert.deepEqual(takeSinglePassTaxonomyV2({answer:'Razumem.',taxonomyDecisions:[d]}).output,{answer:'Razumem.'});
 const p=singlePassCapturePlanV2(args);
 assert.equal(p.proposals[0].categoryId,id(3));assert.equal(p.catalogFingerprint,envelope.catalogFingerprint);
 for(const decisions of [[{...d,categoryId:id(2)}],[{...d,service:'Druga usluga'}],[{...d,catalogFingerprint:'b'.repeat(64)}],[d,d],[]])
  assert.equal(singlePassCapturePlanV2({...args,decisions}),null);
 assert.equal(singlePassCapturePlanV2({...args,envelope:snapshot()}),null);
 assert.deepEqual(takeSinglePassTaxonomyV2({answer:'Činjenice',taxonomyDecisions:[null]}),{output:{answer:'Činjenice'},decisions:[],valid:false});
});
test('AI-13.8 new branch and mixed mode capture require one typed path/identity',async()=>{
 const {singlePassCapturePlanV2,takeSinglePassTaxonomyV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'c'.repeat(64)};
 const d={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:id(1),path:[{kind:'GROUP',label:'Drago kamenje',modes:[]},{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE','REMOTE']}],ambiguityPrompt:''};
 const remote={...d,mode:'REMOTE',path:[d.path[0],{...d.path[1],modes:['REMOTE','ON_SITE']}]};
 const expectedItems=[d,remote].map(({service,mode})=>({service,mode})),args={envelope,purpose:'NEED_SERVICE',expectedItems,decisions:[d,remote]};
 assert.equal(singlePassCapturePlanV2(args).proposals.length,2);
 assert.equal(singlePassCapturePlanV2({...args,decisions:[d,{...remote,parentId:id(2),action:'CREATE_CHILD'}]}),null);
 assert.equal(singlePassCapturePlanV2({...args,decisions:[d,{...remote,path:[remote.path[0],{...remote.path[1],modes:['REMOTE']}]}]}),null);
 assert.equal(singlePassCapturePlanV2({...args,expectedItems:[expectedItems[0],expectedItems[0]]}),null);
 assert.equal(singlePassCapturePlanV2({...args,decisions:[d,{...remote,action:'AMBIGUOUS',parentId:'',path:[],ambiguityPrompt:'Koju obradu želite?'}]}),null);
 assert.equal(takeSinglePassTaxonomyV2({taxonomyDecisions:[{...d,path:[{kind:'GROUP',label:'Drago kamenje',modes:['ON_SITE']}]}]}).valid,false);
 const known={service:'Krečenje zidova',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(4),parentId:'',path:[],ambiguityPrompt:''};
 const extend={...known,mode:'REMOTE',action:'EXTEND_MODE'};
 const worker={...args,purpose:'WORKER_CAPABILITY',expectedItems:[known,extend].map(({service,mode})=>({service,mode}))};
 assert.equal(singlePassCapturePlanV2({...worker,decisions:[known,extend]}).proposals.length,2);
 // Owner, 17.12.2026: in a worker profile the conflicting service stays out and is named; the valid one is kept.
 const dropped=[];
 const kept=singlePassCapturePlanV2({...worker,decisions:[known,{...extend,categoryId:id(3)}],onDrop:s=>dropped.push(s)});
 assert.deepEqual(kept.proposals.map(p=>[p.service,p.mode]),[['Krečenje zidova','ON_SITE']]);
 assert.deepEqual(dropped,['Krečenje zidova']);
});
test('AI-13.8 structural catalog conflict returns a reason for the existing reply path',async()=>{
 const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'a'.repeat(64)};
 const d={service:'Molerski radovi',mode:'ON_SITE',action:'CREATE_CHILD',categoryId:'',parentId:id(3),
  path:[{kind:'SERVICE',label:'Molerski radovi',modes:['ON_SITE']}],ambiguityPrompt:''};
 const errors=[];
 assert.equal(singlePassCapturePlanV2({envelope,purpose:'NEED_SERVICE',expectedItems:[{service:d.service,mode:d.mode}],decisions:[d],
  onReject:code=>errors.push(code)}),null);
 assert.deepEqual(errors,['EXISTING_CATALOG_LABEL_REQUIRES_ID']);
});
test('AI-13.8 complete current seed prompt contains all typed nodes without aliases',async()=>{
 const {singlePassTaxonomyInstructionV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const {readFileSync}=await import('node:fs');
 const seed=JSON.parse(readFileSync(new URL('./catalog/uskoci_catalog_v2_seed.candidate.json',import.meta.url),'utf8'));
 const prompt=singlePassTaxonomyInstructionV2({schema:'CATALOG_TREE_V2',snapshot:seed,catalogFingerprint:'e'.repeat(64)},'WORKER_CAPABILITY');
 const rows=JSON.parse(prompt.split('\n').at(-1));
 assert.equal(rows.length,seed.nodes.length);
 const {takeSinglePassTaxonomy}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const expected=[...seed.nodes].sort((a,b)=>a.id.localeCompare(b.id));
 const catalog={typedEnvelope:{schema:'CATALOG_TREE_V2',snapshot:{...seed,nodes:[...seed.nodes].reverse()},catalogFingerprint:'e'.repeat(64)}};
 assert.ok(!prompt.includes(seed.rootId));
 const decoded=rows.map(([ref,parent,kind,label,modes])=>({
  id:expected[ref].id,parentId:parent===null?null:expected[parent].id,kind:({R:'ROOT',G:'GROUP',S:'SERVICE'})[kind],label,
  modes:[...modes].map(tag=>({O:'ON_SITE',R:'REMOTE'})[tag]),
 }));
 assert.deepEqual(decoded,seed.nodes.map(n=>({...n,modes:[...n.modes].sort()})).sort((a,b)=>a.id.localeCompare(b.id)));
 assert.equal(decoded.filter(n=>n.kind==='ROOT').length,1);
 const decision={service:'Pomoć pri radu',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:'',parentId:'',path:[],ambiguityPrompt:''};
 const resolve=d=>takeSinglePassTaxonomy({assistantMessage:'Važi.',taxonomyDecisions:[d]},catalog);
 for(const [i,node] of expected.entries()){
  assert.equal(rows[i][0],i);
  if(node.kind==='SERVICE')assert.equal(resolve({...decision,categoryId:String(i)}).decisions[0].categoryId,node.id);
  const create=resolve({...decision,action:node.kind==='ROOT'?'CREATE_NEW_BRANCH':'CREATE_CHILD',parentId:String(i),
    path:[{kind:'SERVICE',label:'Probna usluga',modes:['ON_SITE']}]});
  assert.equal(create.decisions[0].parentId,node.id);
 }
 for(const categoryId of [String(rows.length),'-1','01','4.1','1e0','',0,null,'toString']){
   const rejected=resolve({...decision,categoryId});
   assert.equal(rejected.valid,false);
   assert.equal(rejected.output.assistantMessage,'Važi.');
 }
 assert.equal(decoded.find(n=>n.label==='Molerski radovi').kind,'SERVICE');
 assert.ok(rows.every(r=>r.length===5));assert.ok(singlePassTaxonomyInstructionV2(null,'NEED_SERVICE').includes('taxonomyDecisions=[]'));
});


test('AI-13.11 exact typed UUID and database-sized labels without control characters or surrounding whitespace',()=>{
 for(const bad of [
  {...snapshot(),rootId:[id(1)]},
  snapshot(nodes.map(x=>x.id===id(3)?{...x,id:[id(3)]}:x)),
  snapshot(nodes.map(x=>x.id===id(4)?{...x,parentId:[id(3)]}:x)),
  ...['AB','x'.repeat(121),'Naziv\u0085test',' Naziv'].map(label=>snapshot([...nodes,n(8,2,'SERVICE',label,['ON_SITE'])]))
 ])assert.throws(()=>validateCatalogTreeV2(bad));
 const tree=validateCatalogTreeV2(snapshot());
 assert.throws(()=>validateCatalogProposalV2(tree,{version:1,action:'REUSE_EXISTING',mode:'ON_SITE',categoryId:[id(3)]}),/PROPOSAL_INVALID/);
 for(const label of ['AB','x'.repeat(121),'Naziv\u0085test',' Naziv'])
  assert.throws(()=>validateCatalogProposalV2(tree,{version:1,action:'CREATE_CHILD',mode:'ON_SITE',parentId:id(2),path:[{kind:'SERVICE',label,modes:['ON_SITE']}]}),/PATH_NODE_INVALID/);
});
test('AI-13.11 two display names cannot silently create duplicate canonical worker service identities',async()=>{
 const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'d'.repeat(64)};
 const d={service:'Krečenje zidova',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(4),parentId:'',path:[],ambiguityPrompt:''};
 const e={...d,service:'Farbanje zidova'};
 const args={envelope,purpose:'WORKER_CAPABILITY',expectedItems:[d,e].map(({service,mode})=>({service,mode}))};
 // The second display name of the same identity is not merged: it stays out and is named (owner, 17.12.2026).
 const dropped=[];
 assert.deepEqual(singlePassCapturePlanV2({...args,decisions:[d,e],onDrop:s=>dropped.push(s)}).proposals.map(p=>p.service),['Krečenje zidova']);
 assert.deepEqual(dropped,['Farbanje zidova']);
 const f={...e,mode:'REMOTE',action:'EXTEND_MODE'};
 assert.deepEqual(singlePassCapturePlanV2({...args,expectedItems:[d,f].map(({service,mode})=>({service,mode})),decisions:[d,f]}).proposals.map(p=>p.service),['Krečenje zidova']);
 const distinct={...e,service:'Gletovanje zidova',categoryId:id(3)};
 assert.equal(singlePassCapturePlanV2({...args,expectedItems:[d,distinct].map(({service,mode})=>({service,mode})),decisions:[d,distinct]}).proposals.length,2);
});


test('Owner 09.12.2026: catalog modes and a broader SERVICE ancestor of a new path are catalog structure, not a request',async()=>{
 const {singlePassCapturePlanV2}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'d'.repeat(64)};
 const d={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:id(1),path:[{kind:'GROUP',label:'Drago kamenje',modes:[]},{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE','REMOTE']}],ambiguityPrompt:''};
 const run=decisions=>singlePassCapturePlanV2({envelope,purpose:'WORKER_CAPABILITY',expectedItems:decisions.map(({service,mode})=>({service,mode})),decisions});
 // A new SERVICE may list ON_SITE and REMOTE while this person offers only ON_SITE.
 assert.equal(run([d]).proposals.length,1);
 assert.equal(run([d,{...d,mode:'REMOTE'}]).proposals.length,2);
 const parent={kind:'SERVICE',label:'Obrada dragog kamenja',modes:['ON_SITE']};
 const narrow={...d,path:[parent,{...d.path[1],modes:['ON_SITE']}]};
 assert.equal(run([narrow]).proposals.length,1,'a broader SERVICE ancestor is created as structure, not offered');
 // Kept: the endpoint must support the decision mode, and the slot must be the person's own.
 assert.equal(run([{...d,mode:'REMOTE',path:[d.path[0],{...d.path[1],modes:['ON_SITE']}]}]),null);
 assert.equal(singlePassCapturePlanV2({envelope,purpose:'WORKER_CAPABILITY',expectedItems:[{service:'Nešto drugo',mode:'ON_SITE'}],decisions:[d]}),null);
});

test('typed Worker draft keeps a new path and existing mode extension on unrelated turns without invented IDs',async()=>{
 const {singlePassCapturePlanV2,singlePassCapturePlan}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const {decodeFullCatalogSnapshot,buildWorkerFullTreeTaxonomyProposals}=await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
 const {readWorkerServiceModeContext}=await import('../supabase/functions/_shared/workerServiceModeContext.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'a'.repeat(64)};
 const catalog=decodeFullCatalogSnapshot(envelope);
 const fresh={service:'Obrada dijamanata',mode:'ON_SITE',action:'CREATE_NEW_BRANCH',categoryId:'',parentId:id(1),path:[{kind:'SERVICE',label:'Obrada dijamanata',modes:['ON_SITE']}],ambiguityPrompt:''};
 const extend={service:'Krečenje zidova',mode:'REMOTE',action:'EXTEND_MODE',categoryId:id(4),parentId:'',path:[],ambiguityPrompt:''};
 const decisions=[fresh,extend],skills=decisions.map(d=>d.service),expectedItems=decisions.map(({service,mode})=>({service,mode}));
 const captured=singlePassCapturePlanV2({envelope,purpose:'WORKER_CAPABILITY',expectedItems,decisions});
 assert.ok(captured);
 const draftServices=captured.proposals.map(p=>({service:p.service,mode:p.mode,categoryId:p.categoryId??null,proposal:p}));
 const modeContext={schemaVersion:'WORKER_SERVICE_MODE_CONTEXT_V1',revision:3,savedServices:[],draftServices,unresolvedServices:[]};
 assert.deepEqual(readWorkerServiceModeContext({revision:3,candidate:{skills},serviceModeContext:modeContext}),modeContext);
 assert.throws(()=>readWorkerServiceModeContext({revision:3,candidate:{skills},serviceModeContext:{...modeContext,savedServices:[draftServices[0]]}}),/WORKER_MODE_CONTEXT_INVALID/);
 const args={skills,messages:[{role:'USER',body:'Promenite samo opis.'}],serviceModeContext:modeContext,serviceModeChangesJson:'[]',draftRevision:4,suppliedCatalog:catalog,suppliedDecisions:[]};
 const result=await buildWorkerFullTreeTaxonomyProposals(args);
 assert.deepEqual(singlePassCapturePlan(result,catalog),captured);
 const removed=await buildWorkerFullTreeTaxonomyProposals({...args,skills:[fresh.service]});
 assert.equal(singlePassCapturePlan(removed,catalog).proposals.length,1);
 const newer=decodeFullCatalogSnapshot({...envelope,catalogFingerprint:'b'.repeat(64),
  snapshot:{...snapshot([...nodes,n(8,1,'SERVICE','Pletenje korpi',['ON_SITE'])]),version:2}});
 const continued=singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...args,suppliedCatalog:newer}),newer);
 assert.ok(continued,'an unrelated catalog addition must not erase owned draft intent');
 assert.equal(continued.catalogVersion,2);
 assert.equal(continued.catalogFingerprint,newer.catalogFingerprint);
 assert.deepEqual(continued.proposals.map(({version,catalogFingerprint,...p})=>p),
  captured.proposals.map(({version,catalogFingerprint,...p})=>p),'only the current technical binding changes');
 assert.deepEqual(modeContext.draftServices,draftServices,'revalidation never mutates the owned receipt');
 for(const [changed,broken] of [
  [nodes.filter(node=>node.id!==id(4)),extend.service],
  [nodes.map(node=>node.id===id(4)?{...node,kind:'GROUP',modes:[]}:node),extend.service],
  [[...nodes,n(8,1,'GROUP',fresh.service,[])],fresh.service],
 ]){
  const conflict=decodeFullCatalogSnapshot({...envelope,catalogFingerprint:'c'.repeat(64),snapshot:{...snapshot(changed),version:2}});
  const dropped=[];
  const plan=singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...args,suppliedCatalog:conflict}),conflict,undefined,s=>dropped.push(s));
  // A removed/retyped ID or incompatible new-path collision still fails for that service; the other service is kept.
  assert.ok(!plan||plan.proposals.every(p=>p.service!==broken),'the broken service is never captured');
  assert.ok(dropped.includes(broken),'and it is named for the reply');
 }
 const reused=decodeFullCatalogSnapshot({...envelope,catalogFingerprint:'c'.repeat(64),
  snapshot:{...snapshot([...nodes,n(8,1,'SERVICE',fresh.service,['ON_SITE'])]),version:2}});
 const rebound=singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...args,suppliedCatalog:reused}),reused);
 assert.equal(rebound.proposals[0].action,'REUSE_EXISTING');
 assert.equal(rebound.proposals[0].categoryId,id(8));
 const fulfilled=decodeFullCatalogSnapshot({...envelope,catalogFingerprint:'c'.repeat(64),
  snapshot:{...snapshot(nodes.map(node=>node.id===id(4)?{...node,modes:['ON_SITE','REMOTE']}:node)),version:2}});
 assert.equal(singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...args,suppliedCatalog:fulfilled}),fulfilled)
  .proposals.find(p=>p.categoryId===id(4)).action,'EXTEND_MODE','fulfillment does not rewrite the owned intent');
 const futureContext={...modeContext,draftServices:draftServices.map(entry=>({...entry,proposal:{...entry.proposal,version:3}}))};
 assert.equal(singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...args,serviceModeContext:futureContext,suppliedCatalog:newer}),newer),null);
 const changedMode=await buildWorkerFullTreeTaxonomyProposals({...args,suppliedCatalog:newer,
  serviceModeChangesJson:JSON.stringify([{service:fresh.service,modes:['REMOTE']}])});
 assert.ok(changedMode.unresolvedServices.includes(fresh.service),'a fresh mode edit needs its own resolved decision');
 assert.equal(singlePassCapturePlan(changedMode,newer).proposals.some(p=>p.service===fresh.service),false);
 const childDraft={...draftServices[0],proposal:{...draftServices[0].proposal,action:'CREATE_CHILD',parentId:id(7)}};
 const childArgs={...args,skills:[fresh.service],serviceModeContext:{...modeContext,draftServices:[childDraft]}};
 assert.ok(singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...childArgs,suppliedCatalog:newer}),newer));
 const missingParent=decodeFullCatalogSnapshot({...envelope,catalogFingerprint:'d'.repeat(64),
  snapshot:{...snapshot(nodes.filter(node=>node.id!==id(7))),version:2}});
 assert.equal(singlePassCapturePlan(await buildWorkerFullTreeTaxonomyProposals({...childArgs,suppliedCatalog:missingParent}),missingParent),null);
});

test('MENI TREBA f266be19: Gemini may name the competence differently from the task; the decision reaches Capture',async()=>{
 const {singlePassCapturePlan}=await import('../supabase/functions/_shared/singlePassTaxonomy.mjs');
 const {decodeFullCatalogSnapshot,buildFullTreeTaxonomyProposals}=await import('../supabase/functions/_shared/backgroundTaxonomyArchitect.mjs');
 const envelope={schema:'CATALOG_TREE_V2',snapshot:snapshot(),catalogFingerprint:'e'.repeat(64)};
 const catalog=decodeFullCatalogSnapshot(envelope);
 const task='Ukrašavanje prozora za Novu godinu';
 const build=decisions=>buildFullTreeTaxonomyProposals({suppliedCatalog:catalog,suppliedDecisions:decisions,
  items:[{service:task,mode:'ON_SITE'}],conversationId:id(900),draftRevision:3});
 // A reusable new competence with both catalog modes, for a task that needs ON_SITE.
 const create={service:'Praznično ukrašavanje',mode:'ON_SITE',action:'CREATE_CHILD',categoryId:'',parentId:id(2),
  path:[{kind:'SERVICE',label:'Praznično ukrašavanje',modes:['ON_SITE','REMOTE']}],ambiguityPrompt:''};
 const built=await build([create]);
 assert.equal(built.failures.length,0);
 assert.equal(built.proposals[0].service,task,'the slot stays the task, server-side');
 const plan=singlePassCapturePlan(built,catalog);
 assert.ok(plan,'capture plan exists');
 assert.equal(plan.proposals[0].service,task);
 assert.deepEqual(plan.proposals[0].path[0].modes,['ON_SITE','REMOTE']);
 // REUSE of an existing ID with a different wording.
 const reuse=await build([{service:'Molerski radovi',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(3),parentId:'',path:[],ambiguityPrompt:''}]);
 assert.equal(reuse.failures.length,0); assert.ok(singlePassCapturePlan(reuse,catalog));
 // Kept: a decision for another mode is not the task's decision.
 const other=await build([{...create,mode:'REMOTE'}]);
 assert.equal(other.proposals.length,0); assert.equal(other.failures[0].code,'PROVIDER_INVALID_DECISION');
});
