import assert from 'node:assert/strict'
import test from 'node:test'
import { dictationSession, type LocalSpeech, type Phase } from '../../src/dictation/session.ts'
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
  let started = 0, stopped = 0, permission = 0, external = 0, sent = 0
  let received: Uint8Array | undefined
  const local: LocalSpeech = {
    available: async () => ({ state: 'AVAILABLE' }),
    listen: async () => ({ state: 'OK', text: '  Treba mi   krečenje. ' }),
    stop: async () => {}, cancel: async () => {},
  }
  const session = dictationSession({
    id, language: 'sr-Latn', local, render: phase => { states.push(phase) }, close: text => { texts.push(text) },
    permission: async () => { permission++; return true },
    start: async () => { started++ }, stop: () => { stopped++ },
    remote: {
      available: async () => { external++; return true },
      transcribe: async (_id,lang,bytes,hz) => {
        sent++
        assert.equal(lang,'sr-Latn')
        assert.equal(hz,16000)
        assert.equal(bytes.byteLength,32000)
        assert.equal(bytes[0],11)
        received = bytes
        return '  Pomoć pri selidbi. '
      },
    },
    ...overrides,
  })
  return { session, states, texts, counts: () => ({ started, stopped, permission, external, sent }), bytes: () => received }
}
function buffer(bytes = 32000, sampleRate = 16000, channels = 1) {
  return { data: new Uint8Array(bytes).fill(11).buffer, sampleRate, channels }
}

test('supported device returns one editable string without network or recording', async () => {
  const { session, states, texts, counts } = harness()
  await Promise.all([session.begin(),session.begin()])
  session.cancel()
  assert.deepEqual(states,['checking','permission','device'])
  assert.deepEqual(texts,['Treba mi krečenje.'])
  assert.deepEqual(counts(),{ started: 0, stopped: 0, permission: 1, external: 0, sent: 0 })
})

test('missing native module on a local build gives keyboard guidance without permission or capture', async () => {
  const { session, counts, texts } = harness({ local: undefined, remote: undefined })
  await session.begin()
  assert.equal(session.phase(),'unavailable')
  await session.record()
  assert.equal(counts().permission,0)
  session.cancel()
  assert.deepEqual(texts,[undefined])
})

test('external fallback is opt-in twice, respects the selected language and clears transferred bytes', async () => {
  const { session, counts, texts, bytes } = harness({ local: undefined })
  await session.begin()
  assert.equal(session.phase(),'consent')
  assert.equal(counts().started,0)
  await Promise.all([session.record(),session.record()])
  assert.equal(session.phase(),'capture')
  session.buffer(buffer())
  session.stop()
  session.stop()
  assert.equal(session.phase(),'recorded')
  assert.equal(counts().sent,0)
  await Promise.all([session.send(),session.send()])
  assert.deepEqual(counts(),{ started: 1, stopped: 1, permission: 1, external: 1, sent: 1 })
  assert.ok(bytes()?.every(b => b === 0))
  assert.deepEqual(texts,['Pomoć pri selidbi.'])
})

test('permission denial, unsupported audio or cancelling before a transfer never opens another microphone', async () => {
  const denied = harness({ permission: async () => false })
  await denied.session.begin()
  assert.equal(denied.session.phase(),'denied')
  assert.equal(denied.counts().external,0)
  for (const frames of [
    [buffer(1)], [buffer(80)], [buffer(32000,16000,2)], [buffer(16000,44100),buffer(16000,48000)],
    [buffer(32000,16001)], [{ data: new ArrayBuffer(32000), channels: 1, sampleRate: 16000 }],
  ]) {
    const { session, counts } = harness({ local: undefined })
    await session.begin()
    await session.record()
    frames.forEach(session.buffer)
    session.stop()
    assert.equal(session.phase(),'incomplete')
    session.cancel()
    await session.send()
    assert.equal(counts().stopped,1)
    assert.equal(counts().sent,0)
  }
  const limit = harness({ local: undefined })
  await limit.session.begin()
  await limit.session.record()
  limit.session.buffer(buffer(32000 * (maxSeconds + 1)))
  assert.equal(limit.session.phase(),'recorded')
  limit.session.cancel()
  await limit.session.send()
  assert.equal(limit.counts().sent,0)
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

test('cancel during microphone setup releases it as soon as native setup settles', async () => {
  const pending = pendingValue<void>()
  const active = pendingValue<void>()
  const { session, counts, texts } = harness({ local: undefined, start: async () => {
    active.resolve()
    return pending.promise
  } })
  await session.begin()
  const recording = session.record()
  await active.promise
  session.cancel()
  pending.resolve()
  await recording
  assert.equal(counts().stopped,1)
  assert.deepEqual(texts,[undefined])
})

test('sign-out while transcribing aborts the request, wipes the capture and discards late text', async () => {
  let sent: Uint8Array | undefined
  let aborted = false
  const pending = pendingValue<string>()
  const { session, texts } = harness({ local: undefined, remote: {
    available: async () => true,
    transcribe: async (_id,_lang,data,_hz,signal) => {
      sent = data
      signal.addEventListener('abort',() => { aborted = true })
      return pending.promise
    },
  } })
  await session.begin()
  await session.record()
  session.buffer(buffer())
  session.stop()
  const writing = session.send()
  session.cancel()
  assert.ok(aborted)
  assert.ok(sent?.every(b => b === 0))
  pending.resolve('Novi nalog ovo ne sme da vidi.')
  await writing
  assert.deepEqual(texts,[undefined])
})
