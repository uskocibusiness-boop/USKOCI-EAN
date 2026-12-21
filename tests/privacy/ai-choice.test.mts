import assert from 'node:assert/strict'
import test from 'node:test'
import { aiChoices } from '../../src/privacy/ai-state.ts'
import { chunkedStorage } from '../../src/data/secure-storage.ts'

function phone() {
  const memory=new Map<string,string>()
  const vault=chunkedStorage({
    getItem:key=>Promise.resolve(memory.get(key)??null),
    setItem:(key,value)=>{memory.set(key,value);return Promise.resolve()},
    removeItem:key=>{memory.delete(key);return Promise.resolve()},
  })
  return {vault,memory}
}

test('grants are isolated by account and installation and contain only the selected purposes',async()=>{
  const first=phone(),second=phone()
  const owner=aiChoices(first.vault,'A')
  assert.equal(await owner.change('assistant',true),false)
  await owner.load()
  assert.deepEqual(owner.snapshot().grants,[])
  assert.equal(await owner.change('assistant',true),true)
  assert.equal(owner.allowed('voice'),false)
  assert.equal(await owner.change('questions',true),true)
  const back=aiChoices(first.vault,'A')
  const other=aiChoices(first.vault,'B')
  const elsewhere=aiChoices(second.vault,'A')
  await Promise.all([back.load(),other.load(),elsewhere.load()])
  assert.deepEqual(back.snapshot().grants,['assistant','questions'])
  assert.deepEqual(other.snapshot().grants,[])
  assert.deepEqual(elsewhere.snapshot().grants,[])
  assert.deepEqual([...first.memory.values()].filter(part=>!/^[01]\.\d+$/.test(part)),['["assistant","questions"]'])
})

test('voice-first grants both stages, withdrawal is immediate, and unrelated choices survive',async()=>{
  const {vault}=phone()
  const member=aiChoices(vault,'member')
  await member.load()
  await member.change('voice',true)
  assert.deepEqual(member.snapshot().grants,['assistant','voice'])
  await member.change('voice',false)
  assert.deepEqual(member.snapshot().grants,['assistant'])
  await member.change('voice',true)
  await member.change('photos',true)
  const revoke=member.change('assistant',false)
  assert.equal(member.allowed('assistant'),false)
  assert.equal(member.allowed('voice'),false)
  assert.equal(member.allowed('photos'),true)
  assert.equal(await member.change('voice',true),false)
  assert.equal(await revoke,true)
  const restart=aiChoices(vault,'member')
  await restart.load()
  assert.deepEqual(restart.snapshot().grants,['photos'])
})

test('cancellation during a slow secure write rolls the grant back and suppresses a second tap',async()=>{
  const {vault}=phone()
  const member=aiChoices(vault,'owner')
  await member.load()
  await member.change('photos',true)
  let active=true
  const approval=member.change('voice',true,()=>active)
  assert.equal(member.allowed('voice'),false)
  assert.equal(await member.change('voice',true),false)
  active=false
  assert.equal(await approval,false)
  const restored=aiChoices(vault,'owner')
  await restored.load()
  assert.deepEqual(restored.snapshot().grants,['photos'])
})

test('malformed storage or a failed grant never gives permission',async()=>{
  for (const stored of ['broken','["voice"]','["assistant","future"]','{"assistant":true}']) {
    const app=aiChoices({...phone().vault,getItem:()=>Promise.resolve(stored),
      setItem:()=>Promise.reject(Error('unavailable'))},'A')
    await app.load()
    assert.deepEqual(app.snapshot().grants,[])
    assert.equal(await app.change('assistant',true),false)
    assert.equal(app.allowed('assistant'),false)
    assert.equal(app.snapshot().failed,true)
  }
})

test('a failed withdrawal stays closed and a later retry removes the stale device record',async()=>{
  const {vault,memory}=phone()
  let broken=false
  const member=aiChoices({...vault,removeItem:async key=>{
    if (broken) throw Error('locked')
    await vault.removeItem(key)
  }},'member')
  await member.load()
  await member.change('voice',true)
  broken=true
  assert.equal(await member.change('assistant',false),false)
  await member.load()
  assert.equal(member.snapshot().failed,true)
  assert.deepEqual(member.snapshot().grants,[])
  broken=false
  await member.load()
  assert.equal(member.snapshot().failed,false)
  assert.deepEqual(member.snapshot().grants,[])
  assert.equal(memory.size,0)
})
