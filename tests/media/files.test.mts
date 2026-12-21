import assert from 'node:assert/strict'
import test from 'node:test'
import { cleanPhoto, cleanVoice, photoLimit, voiceLimit } from '../../supabase/functions/media/format.ts'
import { serveMedia, type MediaConfig } from '../../supabase/functions/media/server.ts'
import { inSession } from '../../src/media/session.ts'
import { uploadPrepared, uploadReceipt } from '../../src/media/upload.ts'

const id = '8a2ce4d3-00d4-43a5-b0c4-763759f27564'
function jpeg(width = 1) {
  const code = [1,...Array(16).fill(0)]
  const segment = (n: number, ...values: number[]) => [255,n,0,values.length + 2,...values]
  return new Uint8Array([
    255,216,...segment(219,0,...Array(64).fill(1)),...segment(192,8,0,1,width >> 8,width & 255,1,1,17,0),
    ...segment(196,0,...code),...segment(196,16,...code),...segment(218,1,1,0,0,63,0),63,255,217,
  ])
}

test('JPEG metadata is removed locally and rejected on the server', () => {
  const photo = jpeg()
  const dirty = new Uint8Array([255,216,255,225,0,8,69,120,105,102,0,0,255,254,0,5,71,80,83,...photo.slice(2)])
  assert.deepEqual(cleanPhoto(dirty),photo)
  assert.throws(() => cleanPhoto(dirty,false,true))
  assert.deepEqual(cleanPhoto(photo,true,true),photo)
  assert.throws(() => cleanPhoto(jpeg(769),true))
  assert.throws(() => cleanPhoto(jpeg(2049)))
  assert.throws(() => cleanPhoto(photo.slice(0,-1)))
  assert.throws(() => cleanPhoto(new Uint8Array([...photo,42])))
  assert.throws(() => cleanPhoto(new Uint8Array(photoLimit + 1)))
})

// A tiny synthetic MP4 index suffices to test the parser. The live test uses
// actual AAC emitted by the Windows media encoder.
const u32 = (n: number) => [n >>> 24,(n >>> 16) & 255,(n >>> 8) & 255,n & 255]
const tag = (name: string) => Array.from(name,s => s.charCodeAt(0))
const box = (type: string,...body: number[]) => [...u32(body.length + 8),...tag(type),...body]
function m4a(duration = 1024, mono = true, track = 'soun') {
  const brand = box('ftyp',...tag('mp42'),0,0,0,0,...tag('isom'))
  const audio = box('mdat',1,2,3)
  const clock = [...Array(12).fill(0),...u32(44100),...u32(duration)]
  const asc = [5,2,18,mono ? 8 : 16]
  const decoder = [4,13 + asc.length,64,21,...Array(11).fill(0),...asc]
  const esds = box('esds',0,0,0,0,3,3 + decoder.length,0,0,0,...decoder)
  const mp4a = box('mp4a',...Array(7).fill(0),1,...Array(8).fill(0),0,1,0,16,0,0,0,0,172,68,0,0,...esds)
  const header = [...u32(0),...u32(1)]
  const stbl = box('stbl',...box('stsd',...header,...mp4a),
    ...box('stsz',...u32(0),...u32(3),...u32(1)),...box('stts',...header,...u32(1),...u32(1024)),
    ...box('stsc',...header,...u32(1),...u32(1),...u32(1)),...box('stco',...header,...u32(brand.length + 8)))
  const minf = box('minf',...box('smhd',...Array(8).fill(0)),
    ...box('dinf',...box('dref',...header,...box('url ',...u32(1)))),...stbl)
  const mdia = box('mdia',...box('mdhd',...clock),
    ...box('hdlr',...Array(8).fill(0),...tag(track),...Array(12).fill(0)),...minf)
  const meta = box('udta',...tag('loci'),...tag('test'))
  const moov = box('moov',...box('mvhd',...clock),
    ...box('trak',...box('tkhd',...Array(20).fill(0),...u32(duration)),...mdia),...meta)
  return new Uint8Array([...brand,...audio,...moov])
}

test('voice checks the AAC track, offsets and real timing and removes locations', () => {
  const original = m4a()
  const sanitized = cleanVoice(original)
  assert.equal(sanitized.durationMs,24)
  assert.deepEqual(cleanVoice(sanitized.bytes,true),sanitized)
  assert.ok(!new TextDecoder().decode(sanitized.bytes).includes('loci'))
  assert.throws(() => cleanVoice(original,true))
  assert.throws(() => cleanVoice(m4a(120 * 44100 + 1)))
  assert.throws(() => cleanVoice(m4a(1024,false)))
  assert.throws(() => cleanVoice(m4a(1024,true,'vide')))
  assert.throws(() => cleanVoice(m4a().slice(1)))
  assert.throws(() => cleanVoice(new Uint8Array(voiceLimit + 1)))
  const forged = m4a()
  const stco = new TextDecoder().decode(forged).indexOf('stco')
  forged[stco + 15] = 0
  assert.throws(() => cleanVoice(forged))
})

function request() {
  return new Request('http://127.0.0.1:57521/functions/v1/media',{
    method: 'POST',
    headers: { Authorization: 'Bearer synthetic-user', 'x-media-op': 'download','x-media-id': id },
  })
}

function config(check: (n: number) => boolean) {
  let reads = 0
  let downloads = 0
  const env: MediaConfig = {
    base: 'http://internal.local',anon: 'synthetic-anon',service: 'synthetic-service',
    fetch: async (url,init) => {
      const auth = new Headers(init?.headers).get('Authorization')
      if (String(url).endsWith('/rest/v1/rpc/uskoci_read')) {
        assert.equal(auth,'Bearer synthetic-user')
        assert.deepEqual(JSON.parse(String(init?.body)),{ op: 'media.get',body: { mediaId: id } })
        if (!check(++reads)) return new Response(null,{ status: 403 })
        return Response.json({ id,kind: 'MESSAGE_PHOTO',state: 'ATTACHED',mime: 'image/jpeg',bytes: jpeg().length })
      }
      ++downloads
      assert.equal(auth,'Bearer synthetic-service')
      assert.equal(String(url),env.base+'/storage/v1/object/uskoci-media/'+id+'.jpg')
      return new Response(jpeg())
    },
  }
  return { env,count: () => ({ reads,downloads }) }
}

test('revocation between the two checks never returns bytes or links', async () => {
  const revoked = config(n => n === 1)
  const response = await serveMedia(request(),revoked.env)
  assert.equal(response.status,403)
  assert.equal(await response.text(),'')
  assert.deepEqual(revoked.count(),{ reads: 2,downloads: 1 })
  const denied = config(() => false)
  assert.equal((await serveMedia(request(),denied.env)).status,403)
  assert.deepEqual(denied.count(),{ reads: 1,downloads: 0 })
  const allowed = config(() => true)
  const valid = await serveMedia(request(),allowed.env)
  assert.match(valid.headers.get('Cache-Control') ?? '',/no-store/)
  assert.deepEqual(new Uint8Array(await valid.arrayBuffer()),jpeg())
  assert.deepEqual(allowed.count(),{ reads: 2,downloads: 1 })
})

test('client discards in-flight bytes after logout, account switch or interruption', async () => {
  const session = { user: { id: 'a' }, access_token: 'synthetic-a' }
  for (const next of [
    null, { user: { id: 'b' }, access_token: 'synthetic-b' }, { user: session.user, access_token: 'replacement' },
  ]) {
    let value: typeof session | null = session
    await assert.rejects(inSession(session,async () => value,new AbortController().signal,async () => {
      value = next
      return jpeg()
    }),/SESSION_EXPIRED/)
  }
  const cancel = new AbortController()
  await assert.rejects(inSession(session,async () => session,cancel.signal,async () => {
    cancel.abort()
    return jpeg()
  }),/INTERRUPTED/)
  let ran = false
  await assert.rejects(inSession(session,async () => null,new AbortController().signal,async () => {
    ran = true
  }),/SESSION_EXPIRED/)
  assert.equal(ran,false)
})

test('interrupting a stalled provider stream cancels it and never exposes partial media', { timeout: 4000 }, async () => {
  const sample = config(() => true)
  const previous = sample.env.fetch
  let cancelled = false
  sample.env.budgetMs = 200
  sample.env.fetch = async (url, init) => {
    if (!String(url).includes('/storage/')) return previous(url, init)
    return new Response(new ReadableStream<Uint8Array>({
      start(controller) { controller.enqueue(jpeg().subarray(0, 7)) },
      cancel() { cancelled = true },
    }))
  }
  const response = await serveMedia(request(), sample.env)
  assert.equal(response.status, 503)
  assert.equal(await response.text(), '')
  assert.equal(cancelled, true)
  assert.equal(sample.count().reads, 1)
})

test('late permission after caller cancellation cannot start a storage read', async () => {
  const cancel = new AbortController()
  const sample = config(() => { cancel.abort(); return true })
  const response = await serveMedia(new Request(request(), { signal: cancel.signal }), sample.env)
  assert.equal(response.status, 503)
  await new Promise(resolve => setTimeout(resolve, 0))
  assert.deepEqual(sample.count(), { reads: 1, downloads: 0 })
  assert.equal(await response.text(), '')
})

test('one JPEG or M4A object across a lost write, receipt, or both through the real media handler',async () => {
  const current = { user:{id:'sender'},access_token:'synthetic-session' }
  const lost = Error('NETWORK')
  const scope = {
    current,signal:new AbortController().signal,session:async () => current,active:() => true,
    transient:(error:unknown) => error === lost,pause:async () => {},
  }
  for (const voice of [false,true]) for (const failure of ['none','storage','receipt','both']) {
    const bytes = voice ? cleanVoice(m4a()).bytes : jpeg()
    const sha256 = Buffer.from(await crypto.subtle.digest('SHA-256',bytes)).toString('hex')
    const kind = voice ? 'MESSAGE_VOICE' as const : 'MESSAGE_PHOTO' as const
    const mime = voice ? 'audio/mp4' : 'image/jpeg'
    const file = { id,kind,mime,bytes:bytes.byteLength,sha256 }
    let ready = false, writes = 0, transfers = 0, checks = 0
    const meta = () => ({...file,state:ready ? 'READY' : 'PENDING'})
    const env:MediaConfig = {
      base:'https://mock.invalid',anon:'synthetic-anon',service:'synthetic-service',
      fetch:async (url,init) => {
        if (String(url).endsWith('/uskoci_read')) return Response.json(meta())
        if (String(url).endsWith('/uskoci_media_service')) {
          ready = true
          return Response.json({ id })
        }
        if (init?.method === 'GET') return new Response(bytes)
        if (writes) return new Response(null,{ status:409 })
        writes++
        if (failure === 'storage' || failure === 'both') return new Response(null,{ status:503 })
        return Response.json({})
      },
    }
    await uploadPrepared(scope,file,async () => {
      transfers++
      const outcome = await uploadReceipt(id,async () => {
        const result = await serveMedia(new Request('https://mock.invalid/functions/v1/media',{
          method:'POST',body:bytes,headers:{
            Authorization:'Bearer synthetic-session','x-media-id':id,'x-media-op':'upload','Content-Type':mime,
          },
        }),env)
        if (ready && (failure === 'receipt' || failure === 'both')) throw Error('Connection closed')
        return result
      })
      if (outcome === 'NETWORK') throw lost
      assert.equal(outcome,'READY')
    },async () => { checks++; return meta() })
    assert.equal(ready,true)
    assert.equal(writes,1)
    assert.equal(transfers,failure === 'storage' || failure === 'both' ? 2 : 1)
    assert.equal(checks,failure === 'none' ? 0 : failure === 'both' ? 2 : 1)
  }
})
