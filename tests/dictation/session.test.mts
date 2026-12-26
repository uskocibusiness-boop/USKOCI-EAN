import assert from 'node:assert/strict'
import test from 'node:test'
import { dictationSession, type LocalSpeech, type Phase } from '../../src/dictation/session.ts'
import { shouldCancel, waitForForeground } from '../../src/dictation/foreground.ts'
import { maxSeconds } from '../../supabase/functions/dictation/pcm.ts'

function pendingValue<T>() {
  let resolve!: (value: T) => void
  const promise = new Promise<T>(done => { resolve = done })
  return { promise,resolve }
}
type Ports = Parameters<typeof dictationSession>[0]
const id = '727da84e-b756-4a64-8d55-b3eb55500752'
function harness(overrides: Partial<Ports> = {}) {
  const states: Phase[] = []
  const texts: (string|undefined)[] = []
  let permission = 0
  const local: LocalSpeech = {
    available: async () => ({ state: 'AVAILABLE' }),
    listen: async () => ({ state: 'OK', text: '  Treba mi   krečenje. ' }),
    stop: async () => {}, cancel: async () => {},
  }
  const session = dictationSession({
    id, language: 'sr-Latn', local, render: phase => { states.push(phase) }, close: text => { texts.push(text) },
    permission: async () => { permission++; return true },
    ...overrides,
  })
  return { session, states, texts, counts: () => ({permission}) }
}

test('supported device returns one editable string without network or recording', async () => {
  const { session, states, texts, counts } = harness()
  await Promise.all([session.begin(),session.begin()])
  session.cancel()
  assert.deepEqual(states,['checking','permission','device'])
  assert.deepEqual(texts,['Treba mi krečenje.'])
  assert.deepEqual(counts(),{ permission: 1 })
})

test('a pause can produce a final transcript before release, but never submits by itself', async () => {
  for (const action of ['send','edit','cancel'] as const) {
    const preview: string[] = []
    const delivered: [string | undefined,boolean | undefined][] = []
    const { session, counts } = harness({
      confirmed: text => preview.push(text),
      close: (text,sendNow) => { delivered.push([text,sendNow]) },
    })
    await session.begin()
    assert.equal(session.phase(),'confirmed')
    assert.deepEqual(preview,['Treba mi krečenje.'])
    assert.deepEqual(delivered,[])
    if (action === 'cancel') session.cancel()
    else session.stop(action === 'send')
    session.stop(true)
    session.cancel()
    assert.deepEqual(delivered,[[action === 'cancel' ? undefined : preview[0],action === 'send']])
    assert.equal(counts().permission,1)
  }
})

test('a held release waits for a valid final answer and does not submit partial or interrupted text', async () => {
  for (const action of ['valid','cancel','empty','failed','duplicate'] as const) {
    const opening = pendingValue<void>()
    const reply = pendingValue<Awaited<ReturnType<LocalSpeech['listen']>>>()
    const deliveries: string[] = []
    let stops = 0
    const { session, counts } = harness({
      local: apple({
        listen: () => { opening.resolve(); return reply.promise },
        stop: async () => { stops++ },
      }),
      confirmed: () => assert.fail('not an early result'),
      close: (text,sendNow) => { if (text && sendNow) deliveries.push(text) },
    })
    const start = session.begin()
    await opening.promise
    session.stop(true)
    assert.equal(session.phase(),'waiting')
    assert.deepEqual(deliveries,[])
    if (action === 'cancel') session.cancel()
    if (action === 'duplicate') session.stop(false)
    reply.resolve({ state:action === 'failed' ? 'NO_SPEECH' : 'OK', text:action === 'empty' ? '  ' : 'Dobar dan' })
    await start
    assert.deepEqual(deliveries,action === 'valid' || action === 'duplicate' ? ['Dobar dan'] : [])
    assert.equal(stops,1)
    assert.equal(counts().permission,1)
  }
})

test('a time limit can preserve editable text, never an authorization to send it', async context => {
  context.mock.timers.enable({ apis: ['setTimeout'] })
  const opening = pendingValue<void>()
  const reply = pendingValue<{state:'OK'; text:string}>()
  const deliveries: unknown[] = []
  const { session } = harness({
    local: apple({ listen: () => { opening.resolve(); return reply.promise } }),
    confirmed: () => assert.fail('the time limit already stopped the recognizer'),
    close: (text,sendNow) => { deliveries.push([text,sendNow]) },
  })
  const start = session.begin()
  await opening.promise
  context.mock.timers.tick(maxSeconds * 1000)
  session.stop(true)
  reply.resolve({state:'OK',text:'Nedovršeno'})
  await start
  assert.deepEqual(deliveries,[['Nedovršeno',false]])
})

test('missing native module on a local build gives keyboard guidance without permission or capture', async () => {
  const { session, counts, texts } = harness({ local: undefined })
  await session.begin()
  assert.equal(session.phase(),'unavailable')
  assert.equal(counts().permission,0)
  session.cancel()
  assert.deepEqual(texts,[undefined])
})

function apple(overrides: Partial<LocalSpeech> = {}): LocalSpeech {
  return {
    available: async () => ({ state: 'AVAILABLE' }),
    authorizeSpeech: async () => ({ state: 'AVAILABLE' }),
    listen: async () => ({ state: 'OK', text: 'Uređivanje teksta.' }),
    stop: async () => {}, cancel: async () => {}, ...overrides,
  }
}

test('iOS checks the selected locale, then speech authorization, microphone and final text once', async () => {
  for (const [language,tag] of [
    ['sr-Latn','sr-RS'], ['sr-Cyrl','sr-RS'], ['bs','bs-BA'], ['hr','hr-HR'],
    ['sl','sl-SI'], ['mk','mk-MK'], ['sq','sq-AL'], ['en','en-US'],
  ] as const) {
    const events: string[] = []
    const { session, states, texts } = harness({
      language,
      local: apple({
        available: async (key,locale) => { events.push(key + locale); return { state: 'AVAILABLE' } },
        authorizeSpeech: async (key,locale) => { events.push('speech:' + key + locale); return { state: 'AVAILABLE' } },
        listen: async (key,locale) => { events.push('listen:' + key + locale); return { state: 'OK', text: 'Tekst' } },
      }),
      permission: async () => { events.push('microphone'); return true },
      foreground: async () => { events.push('active'); return true },
    })
    await Promise.all([session.begin(),session.begin()])
    assert.deepEqual(events,[id + tag,'speech:' + id + tag,'active','microphone','active','listen:' + id + tag])
    assert.deepEqual(states,['checking','speechPermission','permission','device'])
    assert.deepEqual(texts,['Tekst'])
  }
})

test('iOS denied or restricted speech cannot prompt for the microphone or suggest external processing', async () => {
  for (const stage of ['available','authorizeSpeech'] as const) {
    const local = apple({ [stage]: async () => ({ state: 'SPEECH_DENIED' }) })
    const { session, states, counts, texts } = harness({ local })
    await session.begin()
    assert.equal(session.phase(),'speechDenied')
    assert.equal(states.includes('device'),false)
    assert.deepEqual(counts(),{ permission: 0 })
    assert.deepEqual(texts,[])
  }
  const denied = harness({ local: apple(), permission: async () => false })
  await denied.session.begin()
  assert.equal(denied.session.phase(),'denied')
  assert.equal(denied.states.includes('device'),false)
  assert.equal(denied.states.includes('device'),false)
})

test('a local build with no Apple locale stays offline without asking permission', async () => {
  const local = apple({ available: async () => ({ state: 'UNAVAILABLE' }) })
  const offline = harness({ local })
  await offline.session.begin()
  assert.equal(offline.session.phase(),'unavailable')
  assert.equal(offline.counts().permission,0)
})

test('leaving during speech authorization settles only the matching iOS request and discards late permission', async () => {
  const prompted = pendingValue<void>()
  const permission = pendingValue<{ state: 'AVAILABLE' }>()
  const cancellations: string[] = []
  const { session, counts, texts } = harness({ local: apple({
    authorizeSpeech: async () => { prompted.resolve(); return permission.promise },
    cancel: async key => { cancellations.push(key) },
  }) })
  const started = session.begin()
  await prompted.promise
  session.cancel()
  permission.resolve({ state: 'AVAILABLE' })
  await started
  assert.deepEqual(cancellations,[id])
  assert.deepEqual(texts,[undefined])
  assert.deepEqual(counts(),{ permission: 0 })
})

test('a system dialog can temporarily deactivate iOS, but no recording starts after backgrounding or abort', async () => {
  for (const phase of ['speechPermission','permission'] as const) {
    assert.equal(shouldCancel('inactive',phase,true),false)
    assert.equal(shouldCancel('background',phase,true),true)
  }
  assert.equal(shouldCancel('inactive','device',true),true)
  assert.equal(shouldCancel('background','permission',false),false)
  for (const next of ['active','background','abort']) {
    const callbacks = new Set<(state: string) => void>()
    const source = {
      currentState: 'inactive',
      addEventListener(_event: 'change',fn: (value: string) => void) {
        callbacks.add(fn)
        return { remove: () => { callbacks.delete(fn) } }
      },
    }
    const pending = pendingValue<void>()
    const { session, texts, counts } = harness({ local: apple(), foreground: signal => {
      pending.resolve()
      return waitForForeground(source,signal,true)
    } })
    const started = session.begin()
    await pending.promise
    assert.equal(callbacks.size,1)
    assert.equal(counts().permission,0)
    if (next === 'abort') session.cancel()
    else {
      source.currentState = next
      callbacks.forEach(fn => fn(next))
    }
    await started
    assert.equal(callbacks.size,0)
    assert.deepEqual(texts,[next === 'active' ? 'Uređivanje teksta.' : undefined])
    assert.equal(counts().permission,next === 'active' ? 1 : 0)
  }
})

test('an interrupted iOS recognition cannot reuse local audio for a hosted transcription', async () => {
  for (const state of ['CANCELLED','NO_SPEECH','SPEECH_DENIED'] as const) {
    const { session, counts, texts } = harness({ local: apple({ listen: async () => ({ state }) }) })
    await session.begin()
    assert.equal(counts().permission,1)
    assert.deepEqual(texts,state === 'CANCELLED' ? [undefined] : [])
  }
})

test('iOS requests one native stop at the common time limit while awaiting the final result', async context => {
  context.mock.timers.enable({ apis: ['setTimeout'] })
  const active = pendingValue<void>()
  const pending = pendingValue<{ state: 'OK'; text: string }>()
  const stops: string[] = []
  const { session, counts, texts } = harness({ local: apple({
    listen: async () => { active.resolve(); return pending.promise },
    stop: async key => { stops.push(key) },
  }) })
  const started = session.begin()
  await active.promise
  context.mock.timers.tick(maxSeconds * 1000 - 1)
  assert.equal(session.phase(),'device')
  assert.deepEqual(stops,[])
  context.mock.timers.tick(1)
  assert.equal(session.phase(),'waiting')
  session.stop()
  assert.deepEqual(stops,[id])
  pending.resolve({ state: 'OK', text: 'Tekst za proveru' })
  await started
  assert.deepEqual(texts,['Tekst za proveru'])
  assert.equal(counts().permission,1)
})

test('navigation while listening invalidates late local results and cancels the precise native session', async () => {
  const pending = pendingValue<Awaited<ReturnType<LocalSpeech['listen']>>>()
  const active = pendingValue<void>()
  const actions: string[] = []
  const { session, texts } = harness({ local: {
    available: async () => ({ state: 'AVAILABLE' }),
    listen: async (sessionId,lang) => { assert.equal(sessionId,id); assert.equal(lang,'sr-RS'); active.resolve(); return pending.promise },
    stop: async sessionId => { actions.push('stop:' + sessionId) },
    cancel: async sessionId => { actions.push('cancel:' + sessionId) },
  } })
  const started = session.begin()
  await active.promise
  session.stop()
  session.cancel()
  pending.resolve({ state: 'OK', text: 'Zakasneli rezultat' })
  await started
  assert.deepEqual(actions,['stop:' + id,'cancel:' + id])
  assert.deepEqual(texts,[undefined])
})

test('granting the microphone is not a recording gesture on local devices',async()=>{
  let starts=0
  const {session,texts}=harness({
    permission:async()=> 'prompted',
    local:apple({listen:async()=>{starts++;return {state:'OK',text:'unwanted'}}}),
  })
  await session.begin()
  assert.equal(starts,0)
  assert.deepEqual(texts,[undefined])
})
test('a late release after an early native final can only return editable text',async t=>{
  const now=t.mock.method(performance,'now',()=>100)
  const close:Array<[string|undefined,boolean|undefined]>=[]
  const {session}=harness({confirmed:()=>{},close:(text,auto)=>close.push([text,auto])})
  await session.begin()
  now.mock.mockImplementation(()=>100+maxSeconds*1000)
  session.stop(true)
  assert.deepEqual(close,[['Treba mi krečenje.',false]])
})
