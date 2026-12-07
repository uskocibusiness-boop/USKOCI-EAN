import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {validateCatalogTreeV2,validateCatalogProposalV2,catalogServiceAncestorsV2} from '../supabase/functions/_shared/catalogTreeV2.mjs';
const seed=JSON.parse(readFileSync(new URL('./catalog/uskoci_catalog_v2_seed.candidate.json',import.meta.url),'utf8'));
const tree=validateCatalogTreeV2(seed);
const find=label=>{const hits=[...tree.byId.values()].filter(n=>n.label===label);assert.equal(hits.length,1,label);return hits[0]};
test('AI-13.3 curated source seed has one root, valid modes, no catch-all or aliases',()=>{
 assert.equal(tree.byId.size,seed.nodes.length);
 const groups=seed.nodes.filter(n=>n.kind==='GROUP'),services=seed.nodes.filter(n=>n.kind==='SERVICE');
 assert.ok(services.length>200);assert.ok(groups.length>20);
 assert.ok(seed.nodes.filter(n=>n.parentId===seed.rootId).every(n=>n.kind==='GROUP'));
 assert.ok(services.every(n=>n.modes.length&&n.modes.every(m=>['ON_SITE','REMOTE'].includes(m))));
 assert.equal(new Set(seed.nodes.map(n=>n.label)).size,seed.nodes.length);
});
test('AI-13.3 semantic parent stays selectable; related but independent trades are siblings',()=>{
 const parent=find('Molerski radovi'),child=find('Krečenje zidova'),sibling=find('Gletovanje zidova');
 assert.equal(child.parentId,parent.id);assert.equal(sibling.parentId,parent.id);
 for(const node of [parent,child,sibling])assert.equal(validateCatalogProposalV2(tree,{version:1,action:'REUSE_EXISTING',categoryId:node.id,mode:'ON_SITE'}).categoryId,node.id);
 assert.notEqual(find('Keramičarski radovi').parentId,parent.id);
 assert.notEqual(find('Montaža televizora na zid').parentId,find('Sastavljanje nameštaja').id);
});
test('AI-13.3 academic and language service identities support both modes without fixed leaf requirement',()=>{
 const math=find('Časovi matematike');
 for(const label of ['Matematika za osnovnu školu','Matematika za srednju školu','Matematika za fakultet'])assert.equal(find(label).parentId,math.id);
 for(const label of ['Časovi matematike','Matematika za fakultet','Časovi francuskog jezika'])for(const mode of ['ON_SITE','REMOTE'])
  assert.equal(validateCatalogProposalV2(tree,{version:1,action:'REUSE_EXISTING',categoryId:find(label).id,mode}).mode,mode);
});
test('AI-13.3 new specialty is a proposal anchored at the same root and cannot mutate the seed',()=>{
 const before=tree.byId.size;
 const proposal={version:1,action:'CREATE_NEW_BRANCH',mode:'ON_SITE',parentId:seed.rootId,path:[{kind:'GROUP',label:'Obrada dragog kamenja',modes:[]},{kind:'SERVICE',label:'Brušenje dijamanata',modes:['ON_SITE']}]};
 assert.deepEqual(validateCatalogProposalV2(tree,proposal).path,proposal.path);
 assert.equal(tree.byId.size,before);
});
test('AI-13.3 no automatic mode or category admission by nearby label',()=>{
 assert.throws(()=>validateCatalogProposalV2(tree,{version:1,action:'REUSE_EXISTING',categoryId:find('Video-montaža').id,mode:'ON_SITE'}),/MODE_ACTION_INVALID/);
 assert.throws(()=>validateCatalogProposalV2(tree,{version:1,action:'REUSE_EXISTING',categoryId:find('Fotografija').id,mode:'REMOTE'}),/SERVICE_ID_REQUIRED/);
});

test('AI-13.4 editorial corrections keep true scope, no age-based duplicate, no redundant help label',()=>{
 assert.equal(find('Montaža klima-uređaja').parentId,find('Radovi na klima-uređajima').id);
 assert.equal(find('Dubinsko čišćenje dušeka').parentId,find('Dubinsko čišćenje nameštaja i dušeka').id);
 assert.equal(find('Pomoć pri istovaru građevinskog materijala').parentId,find('Utovar i istovar').id);
 assert.equal(find('Servis laptopova').parentId,find('Servis računara').id);
 assert.ok(!seed.nodes.some(n=>['Nemedicinska pomoć u domaćinstvu','Pomoć pri kupovini za starije'].includes(n.label)));
});
test('AI-13.4 actual seed traversal identifies only exact service and true broader service, not siblings',()=>{
 for(const [task,parent,mode] of [['Krečenje zidova','Molerski radovi','ON_SITE'],['Matematika za fakultet','Časovi matematike','REMOTE'],['Servis laptopova','Servis računara','ON_SITE']]){
  assert.deepEqual(catalogServiceAncestorsV2(tree,find(task).id,mode),[{categoryId:find(task).id,depth:0,modeSupported:true},{categoryId:find(parent).id,depth:1,modeSupported:true}]);
 }
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Molerski radovi').id,'ON_SITE'),[{categoryId:find('Molerski radovi').id,depth:0,modeSupported:true}]);
});
