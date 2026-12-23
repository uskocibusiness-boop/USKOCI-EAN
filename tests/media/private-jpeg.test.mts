import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import test from 'node:test'
import { loadTurnPhotos } from '../../supabase/functions/_shared/media/private-jpeg.ts'
import { photoLimit } from '../../supabase/functions/media/format.ts'

const base = 'https://test-project.supabase.co'
const service = 'synthetic-service'
const signal = new AbortController().signal
const rejected = { message: 'INTERRUPTED' }
const replacePhoto = { message: 'INVALID_MEDIA' }
const prefix = base + '/storage/v1/object/uskoci-media/'

// Different synthetic baseline images, including a scan spanning base64 chunks.
function jpeg(width: number,padding = 0) {
  const table = [1,...Array(16).fill(0)]
  const segment = (n: number,...values: number[]) => [255,n,0,values.length+2,...values]
  return new Uint8Array([255,216,...segment(219,0,...Array(64).fill(1)),...segment(192,8,0,1,0,width,1,1,17,0),
    ...segment(196,0,...table),...segment(196,16,...table),...segment(218,1,1,0,0,63,0),
    ...Array(padding).fill(0),63,255,217])
}

function file(bytes: Uint8Array) {
  return { mediaId: crypto.randomUUID(),bytes: bytes.length,sha256: createHash('sha256').update(bytes).digest('hex') }
}
const image = jpeg(1)
const first = file(image)
const reply = (body: Uint8Array<ArrayBuffer>) => new Response(body,{ headers: { 'Content-Type': 'image/jpeg' } })

test('validate the full SQL batch, per-item size and 12 MiB total before any request',async () => {
  let calls = 0
  const config = { base,service,send: async () => { calls++; throw new Error('private detail') } }
  assert.deepEqual(await loadTurnPhotos([],config,signal),[])
  const full = Array.from({ length: 3 },() => ({ ...file(image),bytes: 4*1024*1024 }))
  const extra = { ...first,url: 'https://example.invalid/' }
  for (const input of [
    null,undefined,'[]',first,[null],[first,null],new Array(1),[extra],[first,{ ...first,mediaId: first.mediaId.toUpperCase() }],
    Array.from({ length: 7 },() => file(image)),[...full,first],
    ...[0,15,17.5,NaN,Infinity,photoLimit+1,'32'].map(bytes => [{ ...first,bytes }]),
    ...['../other',first.mediaId+'.jpg','',42].map(mediaId => [{ ...first,mediaId }]),
    ...['x','0'.repeat(63),'G'.repeat(64),null].map(sha256 => [{ ...first,sha256 }]),
  ]) await assert.rejects(loadTurnPhotos(input,config,signal),rejected)
  assert.equal(calls,0)
  await assert.rejects(loadTurnPhotos(full,config,signal),rejected)
  assert.equal(calls,2) // Exactly 12 MiB is permitted. Failed fetches are not retried.
})

test('only a hosted project origin with a service credential can read a private object',async () => {
  let calls = 0
  const config = { base,service,send: async () => { calls++; return reply(image) } }
  for (const change of [
    { base: 'http://test-project.supabase.co' },{ base: 'https://example.invalid' },
    { base: base + '/other' },{ base: base + '?unsafe' },{ base: base + '.invalid' },
    { base: 'https://user@test-project.supabase.co' },{ base: base + ':444' },{ service: '' },{ service: ' ' },
  ]) await assert.rejects(loadTurnPhotos([first],{ ...config,...change },signal),rejected)
  await assert.rejects(loadTurnPhotos([first],config,AbortSignal.abort()),rejected)
  assert.equal(calls,0)
})

test('six verified images retain SQL order, without IDs, hashes, paths or headers in the model parts',async () => {
  const images = Array.from({ length: 6 },(_,i) => jpeg(i+1,i === 0 ? 25_001 : i))
  const files = images.map(file)
  const urls = files.map(f => prefix + f.mediaId + '.jpg')
  const calls: string[] = []
  let active = 0
  let peak = 0
  let release!: () => void
  const holdFirst = new Promise<void>(resolve => { release = resolve })
  const send: typeof fetch = async (url,init) => {
    const index = urls.indexOf(String(url))
    assert.ok(index >= 0)
    calls.push(String(url))
    assert.equal(init?.method,'GET')
    assert.equal(init?.redirect,'error')
    assert.equal(init?.cache,'no-store')
    assert.equal(init?.body,undefined)
    const headers = new Headers(init?.headers)
    assert.equal(headers.get('authorization'),'Bearer ' + service)
    assert.equal(headers.get('apikey'),service)
    peak = Math.max(peak,++active)
    if (index === 0) await holdFirst
    if (index === 2) release()
    active--
    return reply(images[index]!)
  }
  const result = loadTurnPhotos(files,{ base,service,send },signal)
  files[5]!.mediaId = crypto.randomUUID() // The validated snapshot cannot drift during the downloads.
  assert.deepEqual(await result,images.map(bytes => ({ mimeType: 'image/jpeg',data: Buffer.from(bytes).toString('base64') })))
  assert.equal(peak,2)
  assert.deepEqual(calls,urls)
})

test('a failed or inconclusive read rejects the whole turn without blaming a valid selection',async () => {
  const redirected = reply(image)
  Object.defineProperty(redirected,'redirected',{ value: true })
  for (const [metadata,response] of [
    [first,new Response(null,{ status: 403 })],[first,redirected],[first,new Response(image)],
    [first,reply(jpeg(2))],[first,reply(image.slice(1))],[first,reply(new Uint8Array([...image,0]))],
    [first,new Response(image,{ headers: { 'Content-Type': 'image/jpeg','Content-Length': '15' } })],
    [first,Response.json({code:'NoSuchBucket'},{status:404})],
    [first,Response.json({code:'NoSuchKey'},{status:503})],
    [first,new Response(null,{status:404})],
    [first,Response.json({code:'NoSuchKey',detail:'x'.repeat(2048)},{status:404})],
    [first,new Response('{',{status:404,headers:{'Content-Type':'application/json'}})],
  ] as const) {
    let calls = 0
    const send: typeof fetch = async () => { calls++; return response }
    await assert.rejects(loadTurnPhotos([metadata],{ base,service,send },signal),rejected)
    assert.equal(calls,1)
  }
})

test('only an explicit missing key or verified invalid JPEG asks for a new selection',async () => {
  const tagged = new Uint8Array([255,216,255,225,0,4,1,2,...image.subarray(2)])
  const invalid = new Uint8Array(image.length)
  for (const [metadata,response] of [
    [first,Response.json({code:'NoSuchKey'},{status:400})],
    [first,Response.json({code:'NoSuchKey'},{status:404})],
    [file(invalid),reply(invalid)],[file(tagged),reply(tagged)],
  ] as const) {
    let calls = 0
    const send: typeof fetch = async () => { calls++; return response }
    await assert.rejects(loadTurnPhotos([metadata],{ base,service,send },signal),replacePhoto)
    assert.equal(calls,1)
  }
})

test('a failed download cancels its peer, never starts a third and discloses no transport error',async () => {
  let calls = 0
  let peer: AbortSignal | undefined
  const send: typeof fetch = async (_url,init) => {
    if (++calls === 1) throw new Error('private transport detail')
    peer = init?.signal ?? undefined
    return new Response(new ReadableStream(),{ headers: { 'Content-Type': 'image/jpeg' } })
  }
  await assert.rejects(loadTurnPhotos([first,file(image),file(image)],{ base,service,send },signal),rejected)
  assert.equal(calls,2)
  assert.equal(peer?.aborted,true)
})

test('caller cancellation terminates stalled reads and prevents any further work',async () => {
  const controller = new AbortController()
  let calls = 0
  let cancelled = 0
  const send: typeof fetch = async () => {
    calls++
    return new Response(new ReadableStream({ cancel() { cancelled++ } }))
  }
  const result = loadTurnPhotos([first,file(image),file(image)],{ base,service,send },controller.signal)
  await Promise.resolve()
  controller.abort(new Error('private context'))
  await assert.rejects(result,rejected)
  assert.equal(calls,2)
  assert.equal(cancelled,2)
})
