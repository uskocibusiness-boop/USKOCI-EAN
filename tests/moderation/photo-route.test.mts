import assert from 'node:assert/strict'
import test from 'node:test'
import { photoAction, runPhotoReview, type PhotoService } from '../../supabase/functions/photo-review/handler.ts'
import { photoLimit } from '../../supabase/functions/media/format.ts'

const mediaId = '5db57fa0-7461-4cdf-b7de-579356e160aa'
const other = '8027ada4-7b3d-4116-8751-98ac2cb3599d'
const requestId = '5305aa16-102b-4e3e-856e-d350b1d61c28'
const lease = 'a3082158-a4be-4272-8f62-58da6498c152'
const policy = 'photo.1'
const review = { op: 'review',mediaId,requestId,confirm: true,describe: true }
const clean = { decision: 'ALLOW',contact: 'NONE',personalData: 'NONE',people: 'NONE',
  content: 'CLEAR',instructions: 'NONE',quality: 'CLEAR',subject: 'WALL' }
const usage = { promptTokenCount: 400,candidatesTokenCount: 60,thoughtsTokenCount: 0,totalTokenCount: 460 }
const response = (overrides = {}) => Response.json({
  candidates: [{ finishReason: 'STOP',content: { role: 'model',parts: [{ text: JSON.stringify(clean) }] } }],
  usageMetadata: usage,...overrides,
})
const fresh = { mediaId,policy,language: 'sr-Latn',state: 'UNREVIEWED',reason: null,subject: null,retryAfter: null }
const retry = { ...fresh,state: 'RETRY',reason: 'UNCONFIRMED',retryAfter: 30 }
const approved = { ...fresh,state: 'ALLOW',reason: 'OK',subject: 'WALL' }
const image = (() => {
  const table = [1,...Array(16).fill(0)]
  const segment = (n: number,...values: number[]) => [255,n,0,values.length+2,...values]
  return new Uint8Array([255,216,...segment(219,0,...Array(64).fill(1)),...segment(192,8,0,1,0,1,1,1,17,0),
    ...segment(196,0,...table),...segment(196,16,...table),...segment(218,1,1,0,0,63,0),63,255,217])
})()
const digest = async (bytes: Uint8Array<ArrayBuffer>) =>
  Buffer.from(await crypto.subtle.digest('SHA-256',bytes)).toString('hex')
const jpeg = (bytes: Uint8Array<ArrayBuffer> = image) =>
  new Response(bytes,{ headers: { 'Content-Type': 'image/jpeg' } })

async function setup() {
  const metadata = {
    state: 'ACQUIRED',mediaId,kind: 'TASK_PHOTO',language: 'sr-Latn',lease,policy,
    sha256: await digest(image),bytes: image.length,
  }
  const calls: { step: string; args: Record<string,unknown> }[] = []
  const fetches: { url: string; init?: RequestInit }[] = []
  const db: Record<string,unknown> = {
    begin: metadata,reserve: { allowed: true },finish: approved,abort: retry,status: fresh,statuses: { items: [fresh] },
  }
  const network = {
    storage: async () => jpeg(),
    model: async () => response(),
  }
  // Fake hostnames, inert test markers and a local in-memory transport.
  const config: PhotoService = {
    base: 'https://test-project.supabase.co',service: 'synthetic-service',flag: 'enabled',
    model: 'gemini-fixture',key: 'synthetic-provider',
    step: async (step,args) => {
      calls.push({ step,args })
      return db[step]
    },
    send: async (url,init) => {
      fetches.push({ url: String(url),init })
      return String(url).startsWith(config.base) ? network.storage() : network.model()
    },
  }
  function run(input: unknown = review,signal = new AbortController().signal) {
    const action = photoAction(input)
    if (!action) throw new Error('Invalid fixture')
    return runPhotoReview(action,config,signal)
  }
  return { run,config,calls,fetches,db,network,metadata }
}

test('an upload id cannot imply permission, override model settings or pass image bytes', () => {
  assert.deepEqual(photoAction(review),review)
  for (const input of [
    null,[],{ op: 'review',mediaId,requestId },{ ...review,confirm: false },{ ...review,confirm: 'true' },
    { ...review,requestId: 'wrong' },{ ...review,describe: 1 },{ ...review,mediaId: '../path' },
    ...['image','jpeg','sha256','userId','url','key','model','body','role','lease','policy','decision']
      .map(name => ({ ...review,[name]: 'forged' })),
    { op: 'status',mediaId,confirm: true },{ op: 'statuses',mediaIds: [] },
    { op: 'statuses',mediaIds: [mediaId,mediaId.toUpperCase()] },
    { op: 'statuses',mediaIds: Array.from({ length: 7 },() => crypto.randomUUID()) },
  ]) assert.equal(photoAction(input),undefined)
})

test('the one-shot route sends only verified server bytes and closed codes to each destination', async () => {
  const { calls,fetches,run,metadata } = await setup()
  const value = await run()
  assert.deepEqual(value,{
    mediaId,policy,state: 'ALLOW',reason: 'OK',retryAfter: null,
    reply: 'Fotografija je prošla proveru.',description: 'Izgleda da je na fotografiji zid.',
  })
  assert.deepEqual(calls.map(c => c.step),['begin','reserve','finish'])
  const claim = { mediaId,policy,requestId,lease,sha256: metadata.sha256 }
  assert.deepEqual(calls[0]?.args,{ mediaId,policy,requestId,confirm: true,describe: true,model: 'gemini-fixture' })
  assert.deepEqual(calls[1]?.args,{ ...claim,model: 'gemini-fixture' })
  assert.deepEqual(calls[2]?.args,{ ...claim,decision: 'ALLOW',reason: 'OK',subject: 'WALL',usage })
  assert.equal(fetches.length,2)
  const storage = fetches[0]!
  const provider = fetches[1]!
  assert.equal(storage.url,'https://test-project.supabase.co/storage/v1/object/uskoci-media/' + mediaId + '.jpg')
  assert.equal(storage.init?.method,'GET')
  assert.equal(new Headers(storage.init?.headers).get('authorization'),'Bearer synthetic-service')
  assert.equal(provider.url,'https://generativelanguage.googleapis.com/v1beta/models/gemini-fixture:generateContent')
  assert.equal(provider.init?.method,'POST')
  assert.equal(new Headers(provider.init?.headers).get('x-goog-api-key'),'synthetic-provider')
  assert.equal(new Headers(provider.init?.headers).get('authorization'),null)
  assert.equal(provider.init?.redirect,'error')
  const sent = String(provider.init?.body)
  assert.equal(JSON.parse(sent).contents[0].parts[0].inlineData.data,Buffer.from(image).toString('base64'))
  assert.ok(!sent.includes(mediaId))
  for (const secret of [requestId,lease,metadata.sha256,'synthetic-provider','synthetic-service']) {
    assert.ok(!sent.includes(secret) && !JSON.stringify(value).includes(secret))
  }
})

test('no Storage or provider access on status, batch, active lease, replay or disabled budget', async () => {
  const { db,calls,fetches,run,config } = await setup()
  await run({ op: 'status',mediaId })
  const value = await run({ op: 'statuses',mediaIds: [other,mediaId] })
  assert.deepEqual(value,{ items: [{ mediaId,policy,state: 'UNREVIEWED',reason: null,
    reply: null,description: null,retryAfter: null }] })
  db.begin = { ...fresh,state: 'PENDING',retryAfter: 3 }
  assert.equal((await run() as { state: string }).state,'PENDING')
  db.begin = { ...approved,language: 'en' }
  assert.equal((await run() as { description: string }).description,'The photo appears to show a wall.')
  db.begin = retry
  for (const change of [
    { flag: undefined },{ base: 'http://127.0.0.1:57521' },{ key: '' },{ model: 'model/..' },{ service: '' },
    { base: 'https://not-supabase.example' },{ base: 'https://unsafe.supabase.co/other' },
  ]) {
    const saved = { ...config }
    Object.assign(config,change)
    await run()
    assert.equal(calls.at(-1)?.args.model,'')
    Object.assign(config,saved)
  }
  assert.equal(fetches.length,0)
  assert.ok(!calls.some(item => item.step === 'reserve'))
})

test('ownership, public kind, request binding and output schema are verified before disclosure', async () => {
  const { db,run,fetches,metadata } = await setup()
  for (const change of [
    { kind: 'MESSAGE_PHOTO' },{ kind: 'SUPPORT_PHOTO' },{ kind: 'AVATAR' },{ language: 'bad' },
    { bytes: photoLimit + 1 },{ bytes: -2 },{ lease: null },{ sha256: 'x' },{ mediaId: other },{ policy: 'different' },
  ]) {
    db.begin = { ...metadata,...change }
    await assert.rejects(run())
  }
  for (const change of [
    { state: 'ALLOW',reason: 'UNCONFIRMED' },{ subject: 'untrusted free text' },{ mediaId: other },
    { retryAfter: -1 },{ policy: 'different' },{ reason: 'OK' },
  ]) {
    db.status = { ...fresh,...change }
    await assert.rejects(run({ op: 'status',mediaId }))
  }
  db.statuses = { items: [{ ...fresh,mediaId: other }] }
  await assert.rejects(run({ op: 'statuses',mediaIds: [mediaId] }))
  assert.equal(fetches.length,0)
})

test('unreadable, truncated, altered, wrongly typed or oversized storage is rejected before reservation', async () => {
  for (const storage of [
    async () => new Response(null,{ status: 404 }),
    async () => new Response(image),
    async () => jpeg(image.slice(1)),
    async () => jpeg(new Uint8Array(image.length)),
    async () => jpeg(new Uint8Array([...image,0])),
    async () => new Response(image,{ headers: { 'Content-Type': 'image/jpeg','Content-Length': '12' } }),
  ]) {
    const { network,run,calls,fetches } = await setup()
    network.storage = storage
    assert.equal((await run() as { state: string }).state,'RETRY')
    assert.deepEqual(calls.map(c => c.step),['begin','abort'])
    assert.equal(fetches.length,1)
  }
  const { network,metadata,run,calls,fetches } = await setup()
  const invalid = new Uint8Array(image.length)
  metadata.sha256 = await digest(invalid)
  network.storage = async () => jpeg(invalid)
  await run()
  assert.equal(calls.at(-1)?.args.reason,'INVALID_MEDIA')
  assert.deepEqual(calls.map(c => c.step),['begin','abort'])
  assert.equal(fetches.length,1)
})

test('a refused, missing or interrupted reservation cannot invoke the model', async () => {
  const { calls,db,run,fetches,config } = await setup()
  db.reserve = { allowed: false }
  db.status = retry
  await run()
  assert.deepEqual(calls.map(c => c.step),['begin','reserve','status'])
  assert.equal(fetches.length,1)
  db.reserve = undefined
  await assert.rejects(run())
  const step = config.step
  config.step = async (name,args) => {
    if (name === 'reserve') throw new Error('SESSION_EXPIRED')
    return step(name,args)
  }
  await assert.rejects(run(),/SESSION_EXPIRED/)
  assert.equal(fetches.filter(item => item.init?.method === 'POST').length,0)
})

test('interrupted and uncertain provider calls do not retry or publish', async () => {
  for (const model of [
    async () => Response.json({ error: 'redacted' },{ status: 429 }),
    async () => new Response('a'.repeat(41_000)),
    async () => { throw new Error('redacted') },
  ]) {
    const { network,run,fetches,calls } = await setup()
    network.model = model
    const result = await run()
    assert.deepEqual(calls.map(c => c.step),['begin','reserve','abort'])
    assert.equal(fetches.length,2)
    assert.doesNotMatch(JSON.stringify(result),/redacted/)
    assert.equal((result as { state: string }).state,'RETRY')
  }
  const { network,db,calls,run } = await setup()
  network.model = async () => response({ promptFeedback: { blockReason: 'SAFETY' } })
  db.finish = { ...fresh,state: 'REVIEW',reason: 'UNCONFIRMED' }
  const finalReview = await run()
  assert.match((finalReview as { reply: string }).reply,/podršci/)
  assert.equal(calls.at(-1)?.args.decision,'REVIEW')
  assert.equal(calls.at(-1)?.args.subject,undefined)
})

test('caller cancellation and lost finish receipts never cause another send', async () => {
  const { network,run,fetches,calls,config } = await setup()
  const controller = new AbortController()
  network.storage = async () => {
    controller.abort()
    return jpeg()
  }
  await assert.rejects(run(review,controller.signal))
  assert.deepEqual(calls.map(c => c.step),['begin'])
  network.storage = async () => jpeg()
  const step = config.step
  config.step = async (name,args) => {
    if (name === 'finish') throw new Error('UNAVAILABLE')
    return step(name,args)
  }
  await assert.rejects(run(),/UNAVAILABLE/)
  assert.equal(fetches.filter(item => item.init?.method === 'POST').length,1)
  assert.ok(!calls.some(item => item.step === 'abort'))
})

test('only the configured Flash classifier receives a reduced thinking level', async () => {
  for (const model of ['gemini-3.6-flash','gemini-fixture']) {
    const {config,run,fetches}=await setup()
    config.model=model
    await run()
    assert.equal(fetches.length,2)
    const payload=JSON.parse(String(fetches[1]?.init?.body))
    assert.deepEqual(payload.generationConfig.thinkingConfig,model==='gemini-3.6-flash'?{thinkingLevel:'low'}:undefined)
    assert.match(payload.systemInstruction.parts[0].text,/BLOCK and PHONE/)
    assert.equal(payload.generationConfig.candidateCount,1)
  }
})
