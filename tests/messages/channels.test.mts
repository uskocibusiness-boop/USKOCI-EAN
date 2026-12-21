import assert from 'node:assert/strict'
import test from 'node:test'
import { agreementGroup, inboxChannels, threadLink, type Conversation } from '../../src/messages/models.ts'

const direct:Conversation={
  id:'offer',taskId:'task',title:'Prevod',owner:true,writable:true,kind:'AGREEMENT',
  partner:null,applicationId:'offer',agreementId:'contract',last:null,unread:1,readThrough:0,
  canOpenTask:true,otherReadThrough:0,
}
const group:Conversation={...direct,id:'task',kind:'GROUP',applicationId:null,agreementId:null,
  unread:4,otherReadThrough:null}

test('private application keeps its own channel on selection, separate from the task group',()=>{
  assert.equal(threadLink({...direct,kind:'APPLICATION'}),threadLink(direct))
  assert.notEqual(threadLink(group),threadLink(direct))
  assert.deepEqual(inboxChannels([direct],'task',true,false),{rows:[direct],starter:true})
  assert.deepEqual(inboxChannels([],'task',false,false),{rows:[],starter:false})
})

test('only one copy of the task group after loading a later page, cursor order left intact',()=>{
  const page=[direct,group]
  const current=inboxChannels(page,'task',true,false)
  assert.deepEqual(current,{rows:[group,direct],starter:false})
  assert.equal(current.rows[0].unread,4)
  assert.equal(page.at(-1),group)
  assert.deepEqual(inboxChannels([...page,group],'task',true,false),current)
  assert.equal(inboxChannels(page,undefined,false,false).rows,page)
})

test('search and unread stay in server order without adding a conversation',()=>{
  assert.deepEqual(inboxChannels([direct],'task',true,true),{rows:[direct],starter:false})
  assert.deepEqual(inboxChannels([direct,group],'task',true,true),{rows:[direct,group],starter:false})
  assert.deepEqual(inboxChannels([],'task',true,true),{rows:[],starter:false})
})

test('revoked group is hidden. Readable closed history remains separate from writable access',()=>{
  const closed={...group,writable:false}
  const other={...group,id:'another',taskId:'another'}
  assert.deepEqual(inboxChannels([direct,closed,other],'task',false,false),{rows:[direct],starter:false})
  assert.deepEqual(inboxChannels([direct,closed,other],'task',true,false),{rows:[closed,direct],starter:false})
  assert.deepEqual(inboxChannels([group],'task',false,true),{rows:[],starter:false})
})

test('embedded group shortcut follows the exact worker agreement, including withdrawal of access',()=>{
  const worker={...direct,owner:false}
  const route=(item:Conversation)=>agreementGroup(item,'offer','task')
  assert.equal(route(worker),threadLink(group))
  assert.equal(route({...worker,writable:false}),threadLink(group))
  assert.equal(agreementGroup(worker,'offer'),undefined)
  assert.equal(agreementGroup(worker,'another','task'),undefined)
  for (const row of [direct,group,{...worker,taskId:'another'},{...worker,applicationId:'another'},
    {...worker,agreementId:null},{...worker,restricted:true}]) assert.equal(route(row),undefined)
})
