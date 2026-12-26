import assert from 'node:assert/strict'
import test from 'node:test'
import {
  openingNote, type Thread, compactTime, contextLink, dayLabel, delivery, grouping, joinHistory, needsRefresh, postSelection,
  postTime, threadLink, unreadStart, type Conversation, type Post,
} from '../../src/messages/models.ts'
import { languages } from '../../src/region/index.ts'

function at(minute:number) { return new Date(2026,5,12,14,minute).toISOString() }
function post(position:number, changes:Partial<Post>={}):Post {
  return {id:'m'+position,position,mine:false,kind:'TEXT',text:'ok',at:at(position),durationMs:null,mediaId:null,
    author:{id:'other',name:'A',avatarId:null,rating:null,reviews:0},...changes}
}
const row:Conversation={id:'room',taskId:'job',title:'Title',owner:true,writable:true,kind:'APPLICATION',
  partner:null,applicationId:'offer',agreementId:null,last:post(6),unread:3,readThrough:3,canOpenTask:true,otherReadThrough:null}

test('runs preserve one sender label and a single portrait at their end',()=>{
  const [a,b,c]=[post(1),post(2),post(3)]
  assert.deepEqual(grouping(a,undefined,b),{day:true,start:true,end:false})
  assert.deepEqual(grouping(b,a,c),{day:false,start:false,end:false})
  assert.deepEqual(grouping(c,b),{day:false,start:false,end:true})
  assert.equal(grouping(c,{...b,author:{...b.author,id:'third'}}).start,true)
  assert.equal(grouping(c,{...b,mine:true}).start,true)
})

test('a time gap, local midnight or unread marker always splits a run',()=>{
  assert.equal(grouping(post(6),post(1)).start,false)
  assert.equal(grouping(post(7),post(1)).start,true)
  const late=post(1,{at:new Date(2026,5,12,23,59).toISOString()})
  const early=post(2,{at:new Date(2026,5,13,0,1).toISOString()})
  assert.deepEqual(grouping(early,late),{day:true,start:true,end:true})
  assert.equal(grouping(late,undefined,early).end,true)
  assert.equal(grouping(post(2),post(1),post(3),true).start,true)
  assert.equal(grouping(post(2),post(1),post(3),false,true).end,true)
})

test('only an actual read position from a direct conversation confirms reading',()=>{
  const ours=post(4,{mine:true})
  assert.equal(delivery(ours,false,3),'sent')
  assert.equal(delivery(ours,false,null),'sent')
  assert.equal(delivery(ours,false,4),'read')
  assert.equal(delivery(ours,false,8),'read')
  assert.equal(delivery(ours,true,8),'sent')
  assert.equal(delivery(post(4),false,8),null)
})

test('the unread boundary excludes own posts and waits for missing pages',()=>{
  const rows=[post(6),post(5),post(4,{mine:true}),post(3)]
  assert.equal(unreadStart(rows,3,true),'m5')
  assert.equal(unreadStart(rows,2,true),'m3')
  assert.equal(unreadStart(rows,0,true),undefined)
  assert.equal(unreadStart(rows,0,false),'m3')
  assert.equal(unreadStart(rows,6,false),undefined)
  assert.equal(unreadStart([],0,false),undefined)
})

test('an overlapping older page cannot overwrite a current redaction or duplicate a row',()=>{
  const changed=post(4,{text:null,mediaId:null})
  const rows=joinHistory([[changed,post(5)],[post(4),post(1),post(3)]])
  assert.deepEqual(rows.map(p=>p.position),[5,4,3,1])
  assert.equal(rows[1],changed)
})

test('selection follows authorized rows and is unavailable after withdrawal',()=>{
  const photo=post(1,{kind:'MESSAGE_PHOTO',mediaId:'original',text:null})
  assert.equal(postSelection([photo],photo.id)?.picture,'original')
  assert.equal(postSelection([{...photo,mediaId:'new'}],photo.id)?.picture,'new')
  assert.equal(postSelection([],photo.id),undefined)
  assert.equal(postSelection([post(2)],photo.id),undefined)
  assert.equal(postSelection([{...photo,mine:true}],photo.id)?.picture,'original')
  assert.equal(postSelection([post(1,{mine:true})],photo.id),undefined)
  assert.equal(postSelection([post(1,{kind:'MESSAGE_VOICE'})],photo.id)?.picture,null)
})

test('a catch-up fetch is needed only when the server receipt is newer than our snapshot',()=>{
  assert.equal(needsRefresh(12,11),true)
  assert.equal(needsRefresh(12,12),false)
  assert.equal(needsRefresh(12,13),false)
  assert.equal(needsRefresh(NaN,0),false)
})

test('localized separators respect local calendar days across the year boundary',()=>{
  const today=new Date(2027,0,1,0,2)
  const previous=new Date(2026,11,31,0,1).toISOString()
  for (const locale of languages) {
    assert.equal(dayLabel(today.toISOString(),locale,'today','yesterday',today),'today')
    assert.equal(dayLabel(previous,locale,'today','yesterday',today),'yesterday')
    assert.equal(compactTime(today.toISOString(),locale,today),postTime(today.toISOString(),locale))
    assert.ok(dayLabel(at(1),locale,'today','yesterday',today).includes('2026'))
  }
  assert.equal(today.getDate(),1)
})

test('conversation navigation keeps the correct application, agreement or restricted context',()=>{
  assert.equal(threadLink(row),'/razgovor/room')
  assert.equal(contextLink(row),'/zadatak/job?tab=applications&applicationId=offer')
  assert.equal(contextLink({...row,owner:false}),'/zadatak/job')
  assert.equal(contextLink({...row,canOpenTask:false}),undefined)
  assert.equal(contextLink({...row,canOpenTask:false,agreementId:'contract'}),'/dogovor/contract')
})

test('a closed application chat cannot point to a withdrawn queue row or reuse an old application',()=>{
  const old={...row,writable:false,waitingForOwner:false}
  assert.equal(contextLink(old),'/zadatak/job')
  assert.equal(contextLink({...old,owner:false}),'/zadatak/job?from=application')
  assert.equal(contextLink({...old,owner:false,waitingForOwner:true}),'/zadatak/job')
  assert.equal(contextLink({...old,owner:false,canOpenTask:false}),undefined)
  assert.equal(contextLink({...old,kind:'GROUP',owner:false,applicationId:null}),'/zadatak/job')
  assert.equal(contextLink({...old,kind:'AGREEMENT',agreementId:'deal'}),'/dogovor/deal')
})

test('only the oldest authorized page provides the application note, never a first post',()=>{
  const note={text:'Termini pre podne.',at:at(0)}
  const empty:Thread={...row,applicationId:'room',posts:[],members:null,last:null,
    partner:post(1).author,readThrough:0,unread:0,applicationNote:note}
  for(const owner of [true,false]) for(const kind of ['APPLICATION','AGREEMENT'] as const) {
    const page={...empty,owner,kind,agreementId:kind==='AGREEMENT'?'active':null}
    assert.equal(openingNote('room',page,page,false),note)
    assert.equal(postSelection(page.posts,'room',true),undefined)
    const full={...page,applicationNote:undefined,posts:Array.from({length:40},(_,i)=>post(41-i))}
    assert.equal(openingNote('room',full,page,true),undefined)
    assert.equal(openingNote('room',full,{...page,posts:[post(1)]},false),note)
    assert.equal(openingNote('room',full,page,false),note)
    assert.equal(openingNote('room',full,full,false),undefined)
    assert.equal(openingNote('room',undefined,page,false),undefined)
    assert.equal(openingNote('room',page,undefined,false),undefined)
    for (const changed of [
      {partner:null},{id:'next'},{owner:!owner},{applicationId:null},{restricted:true},
      {kind:'GROUP' as const},{partner:{...post(1).author,id:'next'}},
    ]) {
      assert.equal(openingNote('room',{...page,...changed},page,false),undefined)
      assert.equal(openingNote('room',page,{...page,...changed},false),undefined)
    }
    for(const invalid of [{text:'  '},{at:'bad'}])
      assert.equal(openingNote('room',page,{...page,applicationNote:{...note,...invalid}},false),undefined)
  }
})
