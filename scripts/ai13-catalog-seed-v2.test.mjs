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

test('curated catalog keeps distinct trades and object-neutral capabilities',()=>{
 assert.equal(find('Montaža klima-uređaja').parentId,find('Radovi na klima-uređajima').id);
 assert.equal(find('Dubinsko čišćenje nameštaja i dušeka').kind,'SERVICE');
 assert.deepEqual(find('Utovar i istovar').modes,['ON_SITE']);
 assert.equal(find('Servis laptopova').parentId,find('Servis računara').id);
 for(const label of ['Pomoć pri istovaru građevinskog materijala','Dizajn vizitkarti','Dizajn letaka i plakata','Dizajn grafike za društvene mreže','Dostava dokumenata','Nemedicinska pomoć u domaćinstvu','Pomoć pri kupovini za starije'])
  assert.ok(!seed.nodes.some(n=>n.label===label),label);
 assert.deepEqual(find('Grafički dizajn').modes,['REMOTE']);
 assert.equal(find('Dizajn logotipa').parentId,find('Grafički dizajn').id);
 assert.equal(find('Dizajn ambalaže').parentId,find('Grafički dizajn').id);
 const delivery=find('Dostava paketa i dokumenata');
 assert.deepEqual(delivery.modes,['ON_SITE']);
 assert.equal(delivery.parentId,find('Dostava i svakodnevne obaveze').id);
 assert.ok(!tree.byId.has('a1300000-0000-4000-8000-000000000119'));
 assert.ok(!tree.byId.has('a1300000-0000-4000-8000-000000000219'));
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Dostava hrane').id,'ON_SITE').map(x=>x.categoryId),[find('Dostava hrane').id]);
});
test('AI-13.4 actual seed traversal identifies only exact service and true broader service, not siblings',()=>{
 for(const [task,parent,mode] of [['Krečenje zidova','Molerski radovi','ON_SITE'],['Matematika za fakultet','Časovi matematike','REMOTE'],['Servis laptopova','Servis računara','ON_SITE']]){
  assert.deepEqual(catalogServiceAncestorsV2(tree,find(task).id,mode),[{categoryId:find(task).id,depth:0,modeSupported:true},{categoryId:find(parent).id,depth:1,modeSupported:true}]);
 }
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Molerski radovi').id,'ON_SITE'),[{categoryId:find('Molerski radovi').id,depth:0,modeSupported:true}]);
});

test('AI-13.10 real catalog separates language pairs, specialist cleaning and ordinary home help',()=>{
 for(const label of ['Prevođenje tekstova','Usmeno prevođenje']){
  const n=find(label);assert.equal(n.kind,'GROUP');assert.deepEqual(n.modes,[]);
  assert.throws(()=>validateCatalogProposalV2(tree,{version:seed.version,action:'REUSE_EXISTING',mode:'REMOTE',categoryId:n.id}),/SERVICE_ID_REQUIRED/);
 }
 const en=find('Prevođenje tekstova između srpskog i engleskog'),fr=find('Prevođenje tekstova između srpskog i francuskog');
 assert.deepEqual(catalogServiceAncestorsV2(tree,fr.id,'REMOTE').map(x=>x.categoryId),[fr.id]);
 assert.ok(!catalogServiceAncestorsV2(tree,fr.id,'REMOTE').some(x=>x.categoryId===en.id));
 assert.ok(!catalogServiceAncestorsV2(tree,find('Čišćenje nakon renoviranja').id,'ON_SITE').some(x=>x.categoryId===find('Čišćenje stambenog prostora').id));
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Čišćenje stambenog prostora').id,'ON_SITE').map(x=>x.categoryId),[find('Čišćenje stambenog prostora').id]);
 assert.deepEqual(find('Pomoć pri korišćenju telefona').modes,['ON_SITE','REMOTE']);
});
test('AI-13.10 directional ancestry scenarios prevent sibling, upward and GROUP matches',()=>{
 const scenarios=[
 ['Molerski radovi','Krečenje zidova','ON_SITE',true],
 ['Krečenje zidova','Gletovanje zidova','ON_SITE',false],
 ['Krečenje zidova','Molerski radovi','ON_SITE',false],
 ['Molerski radovi','Postavljanje zidnih pločica','ON_SITE',false],
 ['Završni građevinski radovi','Krečenje zidova','ON_SITE',false],
 ['Matematika za osnovnu školu','Matematika za fakultet','REMOTE',false],
 ['Časovi matematike','Matematika za fakultet','REMOTE',true],
 ['Časovi engleskog jezika','Konverzacijski engleski','REMOTE',true],
 ['Časovi engleskog jezika','Časovi francuskog jezika','REMOTE',false],
 ['Utovar i istovar','Pomoć pri sortiranju i pakovanju robe','ON_SITE',false],
 ['Fizička pomoć','Pomoć pri slaganju robe na police','ON_SITE',false],
 ['Pomoć pri nošenju stvari','Pomoć pri slaganju robe na police','ON_SITE',false],
 ['Automatizacija poslovnih procesa','Automatizacija poslovnih procesa uz AI','REMOTE',true],
 ['Obuka za korišćenje AI alata','Izrada AI asistenata','REMOTE',false],
 ['Fotografija','Fotografisanje proizvoda','ON_SITE',false],
 ['Servis računara','Servis laptopova','ON_SITE',true],
 ['Servis laptopova','Servis računara','ON_SITE',false],
 ['Čuvanje pasa','Čuvanje kunića','ON_SITE',false]
 ];
 for(const [worker,task,mode,expected] of scenarios){
  const result=catalogServiceAncestorsV2(tree,find(task).id,mode).some(x=>x.categoryId===find(worker).id&&x.modeSupported);
  assert.equal(result,expected,worker+' -> '+task);
 }
 assert.throws(()=>catalogServiceAncestorsV2(tree,find('Popravka i krpljenje pneumatika').id,'REMOTE'),/SERVICE_SCOPE_INVALID/);
});
test('AI-13.10 expanded source seed covers actual work without catch-all, keeping reviewed IDs',()=>{
 for(const label of ["Pomoć pri sortiranju i pakovanju robe","Pomoć pri slaganju robe na police","Pomoć pri radu u plasteniku","Sortiranje i pakovanje poljoprivrednih proizvoda","Okopavanje i održavanje useva","Pomoć pri popunjavanju obrazaca","Pomoć pri zakazivanju termina","Časovi mađarskog jezika","Časovi slovačkog jezika","Časovi kineskog jezika","Časovi elektrotehnike","Časovi statistike","Časovi harmonike","Obuka za korišćenje AI alata","Izrada AI asistenata","Integracija AI funkcija u softver","Automatizacija poslovnih procesa uz AI","Deljenje promotivnog materijala","Prevođenje tekstova između srpskog i italijanskog","Prevođenje tekstova između srpskog i španskog","Prevođenje tekstova između srpskog i ruskog","Prevođenje tekstova između srpskog i mađarskog","Prevođenje tekstova između srpskog i slovačkog","Usmeno prevođenje između srpskog i engleskog","Usmeno prevođenje između srpskog i nemačkog","Usmeno prevođenje između srpskog i francuskog","Usmeno prevođenje između srpskog i mađarskog","Usmeno prevođenje između srpskog i ruskog","Servis mašina za sušenje veša","Popravka i krpljenje pneumatika","Oblikovanje obrva","Čuvanje kunića"])assert.equal(find(label).kind,'SERVICE');
 assert.equal(validateCatalogProposalV2(tree,{version:seed.version,action:'REUSE_EXISTING',categoryId:find('Utovar i istovar').id,mode:'ON_SITE'}).categoryId,find('Utovar i istovar').id);
});

test('organizational parents reflect the work without creating new capability inheritance',()=>{
 for(const label of ['Popločavanje dvorišta','Čišćenje snega','Održavanje bazena']){
  const service=find(label);
  assert.equal(service.parentId,find('Dvorište, bašta i poljoprivreda').id);
  assert.deepEqual(catalogServiceAncestorsV2(tree,service.id,'ON_SITE').map(x=>x.categoryId),[service.id]);
 }
 assert.equal(find('Usmeno prevođenje').parentId,find('Pisanje, jezici i poslovna podrška').id);
 assert.equal(find('Prevođenje tekstova').parentId,find('Pisanje, jezici i poslovna podrška').id);
 assert.equal(find('Pisanje i obrada tekstova').parentId,find('Pisanje, jezici i poslovna podrška').id);
 assert.equal(find('Usmeno prevođenje').kind,'GROUP');
 assert.equal(find('Podešavanje i održavanje veb-hostinga').parentId,find('Tehnička podrška').id);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Podešavanje i održavanje veb-hostinga').id,'REMOTE').map(x=>x.categoryId),[find('Podešavanje i održavanje veb-hostinga').id]);
 assert.equal(find('Restauracija predmeta').parentId,find('Lične usluge i zanati').id);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Restauracija predmeta').id,'ON_SITE').map(x=>x.categoryId),[find('Restauracija predmeta').id]);
 assert.equal(find('Izrada tehničkih crteža i CAD dokumentacije').parentId,find('Tehničko planiranje').id);
 assert.ok(!catalogServiceAncestorsV2(tree,find('Izrada tehničkih crteža i CAD dokumentacije').id,'REMOTE').some(x=>x.categoryId===find('Tehničko crtanje').id));
});

test('V2 object-only leaves resolve to the retained capability while narrower skills stay narrow',()=>{
 const furniture=find('Sastavljanje nameštaja');
 const upholstery=find('Dubinsko čišćenje nameštaja i dušeka');
 assert.deepEqual(furniture.modes,['ON_SITE']);
 assert.deepEqual(upholstery.modes,['ON_SITE']);
 for(const label of ['Sastavljanje ormara','Sastavljanje kreveta','Sastavljanje stolova','Sastavljanje komoda','Dubinsko čišćenje sofa','Dubinsko čišćenje dušeka'])
  assert.ok(!seed.nodes.some(n=>n.label===label),label);
 for(const parent of [furniture,upholstery])
  assert.equal(validateCatalogProposalV2(tree,{version:seed.version,action:'REUSE_EXISTING',categoryId:parent.id,mode:'ON_SITE'}).categoryId,parent.id);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Rastavljanje nameštaja').id,'ON_SITE').map(x=>x.categoryId),[find('Rastavljanje nameštaja').id]);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Pranje tepiha').id,'ON_SITE').map(x=>x.categoryId),[find('Pranje tepiha').id]);
});

test('residential cleaning scope and furniture objects reuse capabilities without widening separate trades',()=>{
 const cleaning=find('Čišćenje stambenog prostora');
 const carrying=find('Pomoć pri nošenju stvari');
 for(const label of ['Redovno čišćenje stana','Generalno čišćenje stana','Čišćenje nakon selidbe','Pomoć pri premeštanju nameštaja'])
  assert.ok(!seed.nodes.some(n=>n.label===label),label);
 for(const node of [cleaning,carrying]){
  assert.deepEqual(node.modes,['ON_SITE']);
  assert.equal(validateCatalogProposalV2(tree,{version:seed.version,action:'REUSE_EXISTING',categoryId:node.id,mode:'ON_SITE'}).categoryId,node.id);
 }
 assert.equal(find('Čišćenje nakon renoviranja').parentId,find('Čišćenje i održavanje').id);
 assert.equal(find('Dubinsko čišćenje nameštaja i dušeka').parentId,find('Čišćenje i održavanje').id);
 assert.equal(find('Utovar i istovar').parentId,find('Fizička pomoć').id);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Čišćenje nakon renoviranja').id,'ON_SITE').map(x=>x.categoryId),[find('Čišćenje nakon renoviranja').id]);
 assert.deepEqual(catalogServiceAncestorsV2(tree,find('Utovar i istovar').id,'ON_SITE').map(x=>x.categoryId),[find('Utovar i istovar').id]);
});

test('form filling belongs to administrative support, retaining its existing identity and both modes',()=>{
 const support=find('Administrativna podrška');
 const forms=find('Pomoć pri popunjavanju obrazaca');
 assert.equal(forms.parentId,support.id);
 assert.deepEqual(forms.modes,['ON_SITE','REMOTE']);
 for(const mode of forms.modes)assert.deepEqual(catalogServiceAncestorsV2(tree,forms.id,mode).map(x=>x.categoryId),[forms.id,support.id]);
 assert.equal(find('Pomoć pri zakazivanju termina').parentId,find('Pomoć ljudima i domaćinstvu').id);
});

test('curated digital service coverage preserves semantic boundaries, modes and existing identity',()=>{
 for(const [label,parent,mode] of [
  ['Retuširanje fotografija','Obrada fotografija','REMOTE'],
  ['Digitalna restauracija fotografija','Obrada fotografija','REMOTE'],
  ['Digitalizacija štampanih fotografija','Fotografija','ON_SITE'],
  ['Dizajn i redizajn prezentacija','Izrada prezentacija','REMOTE'],
  ['Formatiranje dokumenata','Administracija i poslovanje','REMOTE'],
  ['Konverzija formata dokumenata','Administracija i poslovanje','REMOTE'],
  ['Sređivanje tabela i formula','Administracija i poslovanje','REMOTE'],
  ['Uređivanje i preoblikovanje tekstova','Pisanje i obrada tekstova','REMOTE'],
  ['Izrada tehničkih crteža i CAD dokumentacije','Tehničko planiranje','REMOTE'],
  ['Podešavanje i održavanje veb-hostinga','Tehnička podrška','REMOTE']
 ]){
  const service=find(label),p=find(parent);
  assert.equal(service.kind,'SERVICE');assert.equal(service.parentId,p.id);assert.deepEqual(service.modes,[mode]);
  assert.equal(validateCatalogProposalV2(tree,{version:seed.version,action:'REUSE_EXISTING',categoryId:service.id,mode}).categoryId,service.id);
  assert.deepEqual(catalogServiceAncestorsV2(tree,service.id,mode).map(x=>x.categoryId),p.kind==='SERVICE'?[service.id,p.id]:[service.id]);
 }
 for(const [worker,task,mode] of [
  ['Retuširanje fotografija','Digitalna restauracija fotografija','REMOTE'],
  ['Obrada fotografija','Digitalizacija štampanih fotografija','ON_SITE'],
  ['Lektura tekstova','Uređivanje i preoblikovanje tekstova','REMOTE'],
  ['Izrada tabela i obrazaca','Sređivanje tabela i formula','REMOTE'],
  ['Grafički dizajn','Izrada tehničkih crteža i CAD dokumentacije','REMOTE'],
  ['Izrada veb-sajtova','Podešavanje i održavanje veb-hostinga','REMOTE']
 ])assert.ok(!catalogServiceAncestorsV2(tree,find(task).id,mode).some(x=>x.categoryId===find(worker).id));
});
