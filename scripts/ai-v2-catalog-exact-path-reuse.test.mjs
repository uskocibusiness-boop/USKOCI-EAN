import test from 'node:test';
import assert from 'node:assert/strict';
import { singlePassCapturePlanV2 } from '../supabase/functions/_shared/singlePassTaxonomy.mjs';

const id=i=>`00000000-0000-4000-8000-${String(i).padStart(12,'0')}`;
const n=(i,p,kind,label,modes=[])=>({id:id(i),parentId:p===null?null:id(p),kind,label,modes});
const envelope={schema:'CATALOG_TREE_V2',catalogFingerprint:'a'.repeat(64),snapshot:{version:2,rootId:id(1),nodes:[
 n(1,null,'ROOT','Kompetencije'),n(2,1,'GROUP','Podovi'),n(3,2,'SERVICE','Podopolagački radovi',['ON_SITE']),
 n(4,1,'GROUP','Obrazovanje'),n(5,4,'SERVICE','Podučavanje',['ON_SITE','REMOTE'])
]}};
const node=(kind,label,modes=[])=>({kind,label,modes});
const decision=(parentId,path,mode='ON_SITE',action='CREATE_CHILD',service='Radovi na podu')=>({service,mode,action,categoryId:'',parentId:id(parentId),path,ambiguityPrompt:''});
const run=(decisions,purpose='NEED_SERVICE',onReject)=>singlePassCapturePlanV2({envelope,purpose,
 expectedItems:decisions.map(({service,mode})=>({service,mode})),decisions,onReject});
const floor=node('SERVICE','Podopolagački radovi',['ON_SITE']);
const group=node('GROUP','Podovi');
const teaching=node('SERVICE','Podučavanje',['ON_SITE','REMOTE']);
const newFloor=node('SERVICE','Postavljanje parketa',['ON_SITE']);

test('exact child is REUSE for the same selected parent, not a new competence',()=>{
 const capture=run([decision(2,[floor])]);
 assert.equal(capture.proposals[0].action,'REUSE_EXISTING');
 assert.equal(capture.proposals[0].categoryId,id(3));
 assert.equal(capture.catalogFingerprint,envelope.catalogFingerprint);
 assert.equal(capture.proposals[0].service,'Radovi na podu');
});
test('fully existing typed branch is REUSE of its terminal service',()=>{
 assert.equal(run([decision(1,[group,floor],'ON_SITE','CREATE_NEW_BRANCH')]).proposals[0].categoryId,id(3));
});
test('existing exact prefix is retained and only the genuinely new suffix is created',()=>{
 const p=run([decision(1,[group,newFloor],'ON_SITE','CREATE_NEW_BRANCH')]).proposals[0];
 assert.equal(p.action,'CREATE_CHILD');
 assert.equal(p.parentId,id(2));
 assert.deepEqual(p.path,[newFloor]);
});
test('identical label in another branch is not a license to relocate a service',()=>{
 let rejected;
 assert.equal(run([decision(4,[floor])],'NEED_SERVICE',code=>{rejected=code;}),null);
 assert.equal(rejected,'EXISTING_CATALOG_LABEL_REQUIRES_ID');
});
test('mode mismatch does not silently grant or extend a capability',()=>{
 assert.equal(run([decision(2,[node('SERVICE',floor.label,['ON_SITE','REMOTE'])])]),null);
});
test('a duplicate from another branch after a valid prefix remains rejected',()=>{
 assert.equal(run([decision(1,[group,teaching],'ON_SITE','CREATE_NEW_BRANCH')]),null);
});
test('both task modes normalize to the same ID even with different wire actions',()=>{
 const capture=run([decision(4,[teaching],'ON_SITE','CREATE_CHILD','Časovi'),
 {service:'Časovi',mode:'REMOTE',action:'REUSE_EXISTING',categoryId:id(5),parentId:'',path:[],ambiguityPrompt:''}]);
 assert.equal(capture.proposals.length,2);
 assert.ok(capture.proposals.every(p=>p.categoryId===id(5)&&p.action==='REUSE_EXISTING'));
});
test('genuinely new valid service remains a CREATE',()=>{
 assert.equal(run([decision(2,[newFloor])]).proposals[0].action,'CREATE_CHILD');
});
test('an existing group cannot be selected as an offered service',()=>{
 assert.equal(run([decision(1,[group],'ON_SITE','CREATE_NEW_BRANCH')]),null);
});
test('a kind conflict cannot become an existing path prefix',()=>{
 assert.equal(run([decision(2,[node('GROUP',floor.label),newFloor])]),null);
});
test('worker uses the same exact path normalization without altering the offer label',()=>{
 const p=run([decision(2,[floor])],'WORKER_CAPABILITY').proposals[0];
 assert.equal(p.categoryId,id(3));
 assert.equal(p.service,'Radovi na podu');
});
test('two distinct worker offers may not be silently merged into one canonical identity',()=>{
 // The second label of the same identity stays out (named for the reply); the first offer is kept (owner, 17.12.2026).
 const plan=run([decision(2,[floor],'ON_SITE','CREATE_CHILD','Radovi na podu'),
 {service:'Druga usluga',mode:'ON_SITE',action:'REUSE_EXISTING',categoryId:id(3),parentId:'',path:[],ambiguityPrompt:''}],'WORKER_CAPABILITY');
 assert.deepEqual(plan.proposals.map(p=>p.service),['Radovi na podu']);
});
