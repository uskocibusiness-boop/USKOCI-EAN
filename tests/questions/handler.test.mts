import assert from 'node:assert/strict'
import test from 'node:test'
import { modelTransport } from '../../supabase/functions/_shared/interview/transport.ts'
import {
  parseQuestion, processQuestion, questionAIEnabled,
  type QuestionRequest,
} from '../../supabase/functions/questions/handler.ts'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const id = '116fd325-a880-428c-81cc-04e942a78051'
const ask = {
  requestId: '0090ecf0-88bb-470b-b842-0f4a70a1de11', taskId: '64903614-f576-433a-acbb-4b3687e0c3bb',
  version: 1, text: 'Ima li lifta?',
}
const reply = { ...ask, requestId: 'c812b6dc-d54b-4b1c-88ef-a714fdc006c1', questionId: id, text: 'Da, lift radi.' }
const terms = {
  title: 'Krečenje dve sobe', description: 'Prazne prostorije, 60 m2.', mode: 'ON_SITE', priceMode: 'MY_PRICE',
  price: { minor: 1400000, currency: 'RSD' }, priceBasis: 'TOTAL', people: 2, schedule: { kind: 'FLEXIBLE' },
}

function acquisition(req: QuestionRequest, question = ask.text) {
  return {
    state: 'ACQUIRED', now: '2026-12-20T11:00:00Z', market: 'RS', currency: 'RSD', language: 'sr-Latn',
    text: req.text, ...(req.questionId ? { kind: 'ANSWER', question, terms } : { kind: 'QUESTION' }),
  }
}

test('only explicit public fields, valid ids, bounded version and Unicode code points reach the gateway', () => {
  assert.deepEqual(parseQuestion({ ...ask, text: '  Ima  li \n lifta?  ' }, uuid), ask)
  assert.equal(parseQuestion({ ...ask, text: '🚲'.repeat(500) }, uuid)?.text.length, 1000)
  assert.equal(parseQuestion({ ...reply, text: 'A'.repeat(1000) }, uuid)?.text.length, 1000)
  for (const changed of [
    { requestId: 'bad' }, { taskId: null }, { questionId: null }, { questionId: 0 }, { text: ' ' },
    { text: 'A'.repeat(501) }, { questionId: id, text: 'A'.repeat(1001) }, { version: 0 },
    { version: 1.1 }, { version: 2 ** 31 }, { text: 'a\u0000b' }, { text: 'a\ud83db' },
    { actor: id }, { terms }, { result: { decision: 'ALLOW' } }, { reserve: true },
  ]) assert.equal(parseQuestion({ ...ask, ...changed }, uuid), undefined)
})

test('a local development stack cannot opt into paid checks', () => {
  for (const value of [undefined, '', 'invalid', 'http://kong:8000', 'https://localhost', 'https://127.0.0.1',
    'http://example.supabase.co', 'https://example.supabase.co.invalid']) {
    assert.equal(questionAIEnabled('enabled', value), false)
  }
  assert.equal(questionAIEnabled(undefined, 'https://example.supabase.co'), false)
  assert.equal(questionAIEnabled('enabled', 'https://example.supabase.co'), true)
})

test('plain public question and factual answer each use a single local decision, with no external calls', async () => {
  for (const req of [ask, reply, { ...ask, text: 'Pišite na test@example.invalid' },
    { ...reply, text: 'Telefon +381 64 123 4567.' }, { ...reply, text: 'Pišite na test@example.invalid' }]) {
    const phases: string[] = []
    let calls = 0
    const result = await processQuestion(req, async (phase, extra) => {
      phases.push(phase)
      if (phase === 'begin') return acquisition(req)
      assert.deepEqual(extra, { result: { decision: 'ALLOW', reason: 'OK', source: 'LOCAL' } })
      return { id, privateData: 'must not return' }
    }, () => async () => { calls++ })
    assert.deepEqual(result, { id })
    assert.deepEqual(phases, ['begin', 'finish'])
    assert.equal(calls, 0)
  }
})

test('addresses and threats, including when mixed with contacts, never reach the classification transport or the database', async () => {
  for (const [text, reason] of [
    ['Pišite na test@example.invalid. Ulica Kralja Petra 22, stan 7', 'PRIVATE_ADDRESS'],
    ['Ulica Kralja Petra 22, stan 7', 'PRIVATE_ADDRESS'],
    ['Prebiću te.', 'THREAT'],
  ] as const) {
    const result = await processQuestion({ ...reply, text }, async () => { throw Error('unexpected database call') })
    assert.deepEqual(result, { error: 'PUBLIC_' + reason })
  }
})

test('a public answer cannot introduce a new price, timing, scope, count, mode or disguised acceptance', async () => {
  for (const [text, question] of [
    ['Cena je 13000 RSD.', ask.text], ['Da.', 'Da li je cena 13000 RSD?'], ['Da.', 'Za 3 osobe?'],
    ['Sutra u 16.', ask.text], ['90 m2.', ask.text], ['Online.', ask.text],
    ['Tri sobe.', ask.text], ['Da.', 'Da li se kreče tri sobe?'], ['Ponesite svoj alat.', ask.text],
    ['Po dve hiljade.', ask.text], ['Da.', 'Ukupno 6000?'],
    ['Pored toga još treba da se pomeri ormar.', ask.text],
  ] as const) {
    const req = { ...reply, text }
    let calls = 0
    const result = await processQuestion(req, async (phase, extra) => {
      if (phase === 'begin') return acquisition(req, question)
      assert.deepEqual(extra, { result: { decision: 'BLOCK', reason: 'TERMS_CHANGE', source: 'LOCAL' } }, text)
      return { error: 'PUBLIC_TERMS_CHANGE' }
    }, () => async () => { calls++ })
    assert.deepEqual(result, { error: 'PUBLIC_TERMS_CHANGE' }, text)
    assert.equal(calls, 0)
  }
})

test('replayed receipts, pending checks and rejected attempts never repeat moderation', async () => {
  for (const receipt of [{ id }, { error: 'QUESTION_PENDING' }, { error: 'PUBLIC_TERMS_CHANGE' }]) {
    const phases: string[] = []
    const saved = await processQuestion(reply, async phase => {
      phases.push(phase)
      return receipt
    }, () => { throw Error('unneeded provider') })
    assert.deepEqual(phases, ['begin'])
    assert.deepEqual(saved, receipt)
  }
  const invalid: string[] = []
  assert.deepEqual(await processQuestion(reply, async phase => {
    invalid.push(phase)
    return { ...acquisition(reply), question: undefined }
  }), { error: 'PUBLIC_UNCONFIRMED' })
  assert.deepEqual(invalid, ['begin', 'fail'])
})

test('only an ambiguous case can reserve a single call, and a failed network response is recovered by receipt', async () => {
  const req = { ...reply, text: 'O detaljima kasnije, ostalo ćemo dogovoriti.' }
  const phases: string[] = []
  let calls = 0
  const usage = { promptTokenCount: 500, candidatesTokenCount: 18, thoughtsTokenCount: 0, totalTokenCount: 518 }
  await assert.rejects(processQuestion(req, async (phase, extra) => {
    phases.push(phase)
    if (phase === 'begin') return { ...acquisition(req), coordinates: 'SECRET_POINT', actorId: id }
    if (phase === 'reserve') {
      assert.equal(extra?.model, 'gemini-test')
      assert.ok(Number(extra?.reserve) > 500)
      return { allowed: true }
    }
    assert.deepEqual(extra, { result: { decision: 'ALLOW', reason: 'OK', source: 'GEMINI', usage } })
    throw Error('unknown commit result')
  }, reserve => modelTransport('synthetic', 'gemini-test', reserve, async (_url, init) => {
    calls++
    const body = String(init?.body)
    assert.ok(body.includes(req.text))
    for (const privateDetail of ['SECRET_POINT', id, req.requestId, req.taskId]) assert.ok(!body.includes(privateDetail))
    return Response.json({
      usageMetadata: usage, candidates: [{ finishReason: 'STOP', content: { parts: [
        { text: JSON.stringify({ decision: 'ALLOW', reason: 'OK', materialChange: false }) },
      ] } }],
    })
  })), /unknown commit result/)
  assert.deepEqual(await processQuestion(req, async phase => { phases.push(phase); return { id } }), { id })
  assert.deepEqual(phases, ['begin', 'reserve', 'finish', 'begin'])
  assert.equal(calls, 1)
})

test('missing budget or transport does not publish an ambiguous change or debit a second time', async () => {
  for (const budget of [false, true]) {
    const req = { ...reply, text: 'Detalji kasnije.' }
    const phases: string[] = []
    let calls = 0
    const saved = await processQuestion(req, async (phase, extra) => {
      phases.push(phase)
      if (phase === 'begin') return acquisition(req)
      if (phase === 'reserve') return { allowed: budget }
      assert.deepEqual(extra, { result: { decision: 'REVIEW', reason: 'UNCONFIRMED', source: 'GEMINI' } })
      return { error: 'PUBLIC_UNCONFIRMED' }
    }, reserve => modelTransport('synthetic', 'gemini-test', reserve, async () => {
      calls++
      throw Error('offline')
    }))
    assert.deepEqual(saved, { error: 'PUBLIC_UNCONFIRMED' })
    assert.deepEqual(phases, ['begin', 'reserve', 'finish'])
    assert.equal(calls, budget ? 1 : 0)
  }
  const req = { ...reply, text: 'Detalji kasnije.' }
  assert.deepEqual(await processQuestion(req, async phase => phase === 'begin' ? acquisition(req) : { error: 'PUBLIC_CONTEXT' }),
    { error: 'PUBLIC_CONTEXT' })
})
