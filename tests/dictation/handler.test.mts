import assert from 'node:assert/strict'
import test from 'node:test'
import { handleDictation } from '../../supabase/functions/dictation/handler.ts'
import { maxBytes, validLength, waveBytes, rates } from '../../supabase/functions/dictation/pcm.ts'

const requestId = '16607735-f9d7-4800-a587-ab9bfb21956f'
const valid = new RegExp('^' + requestId + '$')
const config = { origin: 'https://example.supabase.co', flag: 'enabled', key: 'synthetic', model: 'gemini-test' }
const trace = { promptTokenCount: 500, candidatesTokenCount: 20, thoughtsTokenCount: 0, totalTokenCount: 520 }
const base = 'https://local.invalid'
const meta = () => new Request(base,{ method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })

function audio(size = 32000, headers: Record<string,string> = {}, sample = 34) {
  return new Request(base,{ method: 'POST', headers: {
    'Content-Type': 'application/octet-stream', 'x-dictation-request': requestId,
    'x-dictation-language': 'sr-Latn', 'x-dictation-hz': '16000', ...headers,
  }, body: new Uint8Array(size).fill(sample) })
}
function response(text: string, finishReason = 'STOP') {
  return { candidates: [{ finishReason, content: { parts: [{ text }] } }], usageMetadata: trace }
}
const never = async () => { throw Error('unexpected external call') }

test('unconfigured, local and invalid configurations are inert even before session validation', async () => {
  for (const patch of [{ key: '' },{ flag: '' },{ origin: 'http://kong:8000' },
    { model: 'remote/invalid' }, { origin: 'https://example.supabase.co.invalid' }]) {
    assert.deepEqual(await handleDictation(meta(), { ...config, ...patch },valid,never,never),{ available: false })
    assert.deepEqual(await handleDictation(audio(), { ...config, ...patch },valid,never,never),{ error: 'DICTATION_UNAVAILABLE' })
  }
  assert.deepEqual(await handleDictation(new Request(base),config,valid,never,never),{ error: 'METHOD' })
})

test('only bounded little-endian mono PCM produces a metadata-free WAV', () => {
  for (const hz of rates) {
    const pcm = new Uint8Array(hz * 2).fill(122)
    const wav = waveBytes(pcm,hz)
    const view = new DataView(wav.buffer)
    assert.equal(wav.length,44 + pcm.length)
    assert.equal(new TextDecoder().decode(wav.subarray(0,4)),'RIFF')
    assert.equal(view.getUint16(20,true),1)
    assert.equal(view.getUint16(22,true),1)
    assert.equal(view.getUint32(24,true),hz)
    assert.equal(view.getUint16(34,true),16)
    assert.equal(view.getUint32(40,true),pcm.length)
    assert.deepEqual(wav.subarray(44),pcm)
    assert.equal(validLength(maxBytes(hz),hz),true)
    assert.equal(validLength(maxBytes(hz) + 2,hz),false)
  }
  assert.throws(() => waveBytes(new Uint8Array(31999),16000),/INVALID_AUDIO/)
})

test('invalid language, format, sample rate, payload envelope and silence cannot reach the provider', async () => {
  for (const req of [
    audio(300), audio(32001), audio(maxBytes(16000)+2), audio(32000,{},0),
    audio(32000,{ 'content-length': '31000' }), audio(32000,{ 'x-dictation-hz': '96000' }),
    audio(32000,{ 'x-dictation-language': 'xx' }), audio(32000,{ 'x-dictation-request': 'missing' }),
    audio(32000,{ 'Content-Type': 'audio/wav' }),
  ]) assert.deepEqual(await handleDictation(req,config,valid,async () => never,never),{ error: 'INVALID_AUDIO' })
})

test('the availability probe has no audio, a refused reservation produces no call', async () => {
  const phases: string[] = []
  const auth = async () => async (phase: string, args: Record<string,unknown>) => {
    phases.push(phase)
    assert.deepEqual(args,phase === 'check' ? { model: config.model } : { model: config.model,requestId,seconds: 2 })
    return { allowed: phase === 'check' }
  }
  assert.deepEqual(await handleDictation(meta(),config,valid,auth,never),{ available: true })
  assert.deepEqual(await handleDictation(audio(32002),config,valid,auth,never),{ error: 'DICTATION_UNAVAILABLE' })
  assert.deepEqual(phases,['check','reserve'])
})

test('a valid response returns a draft string only, and the database gets metering only', async () => {
  const steps: unknown[] = []
  let providerBody = ''
  const output = await handleDictation(audio(),config,valid,async () => async (phase,args) => {
    steps.push([phase,args])
    return phase === 'reserve' ? { allowed: true } : { finished: true }
  }, async body => {
    providerBody = body
    return response('{"text":"  Ne u petak, nego u subotu. "}')
  })
  assert.deepEqual(output,{ text: 'Ne u petak, nego u subotu.' })
  assert.deepEqual(steps,[['reserve',{ model: config.model,requestId,seconds: 1 }],['finish',{ requestId, usage: trace }]])
  assert.ok(!providerBody.includes(requestId))
  assert.ok(!providerBody.includes(config.key))
  const payload = JSON.parse(providerBody)
  assert.equal(payload.contents[0].parts[0].inlineData.mimeType,'audio/wav')
  const wav = Buffer.from(payload.contents[0].parts[0].inlineData.data,'base64')
  assert.equal(wav.byteLength,32044)
  assert.ok(wav.subarray(44).every(value => value === 34))
  assert.equal(payload.generationConfig.maxOutputTokens,512)
})

test('unknown outcomes are never retried and output is suppressed if the final authorization changed', async () => {
  for (const reply of [
    null, response('{"text":""}'),response('{"text":"ignored","action":"send"}'),
    response('{"text":"truncated"}','MAX_TOKENS'),response('{"text":"unsafe"}','SAFETY'),
    response(JSON.stringify({ text: 'x'.repeat(2049) })),response('broken'),
  ]) {
    let calls = 0
    const steps: unknown[] = []
    const result = await handleDictation(audio(),config,valid,async () => async (phase,args) => {
      steps.push([phase,args])
      return phase === 'reserve' ? { allowed: true } : { finished: true }
    },async () => {
      calls++
      if (!reply) throw Error('offline')
      return reply
    })
    assert.equal(calls,1)
    assert.deepEqual(result,{ error: 'DICTATION_INCOMPLETE' })
    assert.deepEqual(steps[1],['finish', reply ? { requestId, usage: trace } : { requestId }])
  }
  const denied = await handleDictation(audio(),config,valid,async () => async () => ({ allowed: true, finished: false }),
    async () => response('{"text":"Moj tekst"}'))
  assert.deepEqual(denied,{ error: 'DICTATION_UNAVAILABLE' })
})
