import assert from 'node:assert/strict'
import test from 'node:test'
import { createGuidePolicy } from '../../src/entry/guide-policy.ts'
import { guideStep } from '../../src/entry/guide-steps.ts'
import { introOrdinaryLaunch } from '../../src/entry/launch-policy.ts'

const first = 'guide.test.first'
const other = 'guide.test.other'

test('a deliberate swipe changes only one guide step, without wrapping or closing', () => {
  assert.equal(guideStep(0,4,420,-260,-400,false),1)
  assert.equal(guideStep(2,4,320,49,80,false),1)
  assert.equal(guideStep(2,4,420,18,600,false),1)
  assert.equal(guideStep(0,4,420,100,800,false),0)
  assert.equal(guideStep(3,4,420,-120,-770,false),3)
})

test('short, reversed and canceled gestures leave the guide on the same step', () => {
  assert.equal(guideStep(2,4,420,34,205,false),2)
  assert.equal(guideStep(2,4,420,-12,-770,false),2)
  assert.equal(guideStep(2,4,420,-21,650,false),2)
  assert.equal(guideStep(2,4,420,-109,-770,true),2)
})

function local() {
  const values = new Map<string,string>()
  const store = {
    async getItem(key: string) { return values.get(key) ?? null },
    async setItem(key: string, value: string) { values.set(key,value) },
  }
  return { values, store }
}

test('the invitation waits for both a normal launch and this account’s local flag', async () => {
  const {store,values} = local()
  for (const probeFirst of [true,false]) {
    const policy = createGuidePolicy(store)
    if (probeFirst) policy.origin(true)
    else await policy.check(first)
    assert.equal(policy.offered(first),false)
    if (probeFirst) await policy.check(first)
    else policy.origin(true)
    assert.equal(policy.offered(first),true)
    assert.equal(policy.offered(null),false)
    assert.equal(policy.offered(other),false)
  }
  assert.equal(values.size,0)
})

test('deep links and notification launches skip the offer without marking the guide as read', async () => {
  const {store,values} = local()
  for (const [url,response] of [['uskoci://zadaci',false],['uskoci://',false],[null,true]] as const) {
    const policy = createGuidePolicy(store)
    policy.origin(introOrdinaryLaunch(url,response))
    await policy.check(first)
    assert.equal(policy.offered(first),false)
    policy.origin(true)
    assert.equal(policy.offered(first),false)
  }
  assert.equal(values.size,0)
})

test('links received during sign-in or after a direct launch take precedence over a late initial result', async () => {
  for (const alreadyVisible of [false,true]) {
    const policy = createGuidePolicy(local().store)
    await policy.check(first)
    if (alreadyVisible) policy.origin(true)
    assert.equal(policy.offered(first),alreadyVisible)
    policy.origin(false)
    policy.origin(true)
    assert.equal(policy.offered(first),false)
  }
})

test('a dismissal survives restart, only for that account and on that device', async () => {
  const {store,values} = local()
  const policy = createGuidePolicy(store)
  policy.origin(true)
  await policy.check(first)
  const events: boolean[] = []
  const leave = policy.subscribe(() => events.push(policy.offered(first)))
  const saved = policy.dismiss(first)
  assert.equal(policy.offered(first),false)
  leave()
  await saved
  await policy.check(other)
  assert.deepEqual(events,[false])
  assert.deepEqual([...values],[[first,'1']])
  assert.equal(policy.offered(other),true)
  const restarted = createGuidePolicy(store)
  restarted.origin(true)
  await restarted.check(first)
  assert.equal(restarted.offered(first),false)
  const secondDevice = createGuidePolicy(local().store)
  secondDevice.origin(true)
  await secondDevice.check(first)
  assert.equal(secondDevice.offered(first),true)
})

test('closing the Settings guide wins over an unfinished Home preference read', async () => {
  let finish!: (value: null) => void
  const policy = createGuidePolicy({
    getItem: () => new Promise<null>(resolve => { finish = resolve }),
    setItem: async () => {},
  })
  policy.origin(true)
  const pending = policy.check(first)
  await policy.dismiss(first)
  finish(null)
  await pending
  assert.equal(policy.offered(first),false)
})

test('local storage problems never force a prompt or undo an in-memory dismissal', async () => {
  const policy = createGuidePolicy({
    async getItem(key) { if (key === first) throw Error('unavailable'); return null },
    async setItem() { throw Error('unavailable') },
  })
  policy.origin(true)
  await policy.check(first)
  assert.equal(policy.offered(first),false)
  await policy.check(other)
  assert.equal(policy.offered(other),true)
  await policy.dismiss(other)
  await policy.check(other)
  assert.equal(policy.offered(other),false)
})
