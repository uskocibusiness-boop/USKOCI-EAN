import test from 'node:test'
import assert from 'node:assert/strict'
import { postSelection, type Post } from '../../src/messages/models.ts'
import { originalPost, replyPayload, resolveReply, targetFor, voiceTime, type LinkedPost } from '../../src/messages/reply.ts'

const text:Post={id:'first',position:1,kind:'TEXT',mine:false,text:'Izvorna poruka',at:'2026-12-20T10:00:00Z',
  author:{id:'a',name:'A',avatarId:null,rating:null,reviews:0},mediaId:null,durationMs:null}
const photo:Post={...text,id:'second',position:2,kind:'MESSAGE_PHOTO',mediaId:'old-picture',text:null}
const voice:Post={...text,id:'third',position:3,kind:'MESSAGE_VOICE',mediaId:'old-audio',text:null,durationMs:65000}
const missing={available:false}
function link(post:Post):LinkedPost {
  const source=resolveReply([post],targetFor(post),true)
  assert.ok(source?.available)
  return source
}

test('both participants can open direct media and their own text without opening group replies',()=>{
  for (const item of [text,photo,voice]) {
    const own={...item,mine:true}
    assert.equal(postSelection([own],own.id,true)?.post.id,own.id)
    assert.equal(postSelection([item],item.id,true)?.post.id,item.id)
    assert.deepEqual(resolveReply([item],targetFor(item),false),missing)
    assert.equal(resolveReply([item],undefined,true),undefined)
  }
  assert.equal(postSelection([{...text,mine:true}],text.id),undefined)
  assert.equal(postSelection([{...voice,mine:true}],voice.id),undefined)
})

test('send only the original ID. Source text, file, author and nested links are never copied',()=>{
  for (const item of [text,photo,voice]) {
    const content=link({...item,reply:link(text)})
    assert.equal('reply' in content,false)
    assert.equal('author' in content,false)
    assert.deepEqual(replyPayload('room',{kind:'TEXT',text:'Da.'},content),
      {id:'room',kind:'TEXT',text:'Da.',replyTo:item.id})
    for (const kind of ['MESSAGE_PHOTO','MESSAGE_VOICE'] as const) {
      assert.deepEqual(replyPayload('room',{kind,mediaId:'new'},content),
        {id:'room',kind,mediaId:'new',replyTo:item.id})
    }
  }
})

test('a revoked or replaced source disables send until the author removes the quote',()=>{
  const ref=targetFor(photo)
  const pending={kind:'MESSAGE_VOICE' as const,mediaId:'new-audio'}
  for (const pages of [[],[voice],[{...photo,mediaId:'different'}],[{...photo,position:9}]]) {
    const current=resolveReply(pages,ref,true)
    assert.deepEqual(current,missing)
    assert.equal(replyPayload('room',pending,current),undefined)
  }
  assert.deepEqual(replyPayload('room',pending),{id:'room',...pending})
  assert.equal('text' in targetFor(text),false)
})

test('opening an older source uses the current visible parent and closes after redaction',()=>{
  const parent={...voice,reply:link(photo)}
  const via=targetFor(photo,parent.id)
  assert.deepEqual(resolveReply([parent],via,true),parent.reply)
  assert.equal(originalPost(parent.reply,{available:true,post:photo}),photo)
  assert.equal(originalPost(parent.reply,{available:true,post:text}),undefined)
  assert.equal(originalPost(parent.reply,{available:false}),undefined)
  assert.equal(originalPost({available:false},{available:true,post:photo}),undefined)
  assert.equal(originalPost(parent.reply,{available:true,post:{...photo,mediaId:'changed'}}),undefined)
  assert.deepEqual(resolveReply([{...parent,reply:{available:false}},photo],via,true),missing)
  assert.deepEqual(resolveReply([photo],via,true),missing)
  assert.deepEqual(resolveReply([],via,true),missing)
})

test('voice label is bounded by the actual duration and never fabricates a missing one',()=>{
  assert.equal(voiceTime(65000),'1:05')
  assert.equal(voiceTime(120000),'2:00')
  assert.equal(voiceTime(50),'0:01')
  assert.equal(voiceTime(null),'')
  assert.equal(voiceTime(-1),'')
})
