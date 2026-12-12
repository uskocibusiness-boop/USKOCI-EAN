'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createReviewFixture}=require('./r08-blind-reviews-fixture.cjs');

const candidate=fs.readFileSync(path.join(__dirname,'sql/r09_agreement_groups_20261108.sql'),'utf8');
const forward=fs.readFileSync(path.join(__dirname,'lab/agreement-task-group-filter-20261212/forward.sql'),'utf8');
const definition=forward.match(/CREATE OR REPLACE FUNCTION public\.rpc_list_my_agreement_groups_page\([\s\S]*?\$function\$\s*;/)?.[0];
const fix=fs.readFileSync(path.join(__dirname,'lab/agreement-task-group-uuid-fix-20261212/forward.sql'),'utf8');
const fixedDefinition=fix.match(/CREATE OR REPLACE FUNCTION public\.rpc_list_my_agreement_groups_page\([\s\S]*?\$function\$\s*;/)?.[0];
const base={section:'active',role:'narucilac',outcome:'all',confirmationOnly:false,query:''};

test('task agreement group reader filters by owned need identity without changing the ordinary list',async()=>{
 assert.ok(definition && fixedDefinition);
 const f=await createReviewFixture();
 try{
  await f.db.exec(f.ratingCandidate);
  await f.db.exec(candidate);
  await f.db.exec(definition);
  await f.db.exec(fixedDefinition);
  await f.actor(f.REQUESTER);
  const first=await f.agreement();
  const sibling=await f.agreement({need:first.need});
  const other=await f.agreement();
  const read=view=>f.value('SELECT public.rpc_list_my_agreement_groups_page($1,20,NULL) AS value',[view]);
  const ordinary=await read(base);
  assert.equal(ordinary.groups.length,2);
  const exact=await read({...base,needId:first.need});
  assert.equal(exact.groups.length,1);
  assert.equal(exact.groups[0].needId,first.need);
  assert.deepEqual(new Set(exact.groups[0].items.map(item=>item.id)),new Set([first.id,sibling.id]));
  assert.equal(exact.counts.matching,1);
  assert.equal((await read({...base,needId:other.need})).groups[0].needId,other.need);
  await f.actor(f.FOREIGN);
  assert.equal((await read({...base,needId:first.need})).groups.length,0);
  await f.fails(()=>read({...base,needId:'not-a-uuid'}),'INVALID_VIEW');
 }finally{await f.db.close();}
});
