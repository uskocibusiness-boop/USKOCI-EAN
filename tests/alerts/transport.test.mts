import test from 'node:test'
import assert from 'node:assert/strict'
import { alertCopy } from '../../supabase/functions/_shared/alert-copy.ts'
import { languages } from '../../supabase/functions/_shared/region/markets.ts'
import {
  envelope, transport, worker, type Receipt, type Send, type WorkerConfig,
} from '../../supabase/functions/push/transport.ts'

const send: Send = {
  eventId: '01234567-89ab-cdef-0123-456789abcdef', lease: 'fedcba98-7654-3210-fedc-ba9876543210',
  token: 'ExpoPushToken[synthetic_alpha]', priority: 0, ttl: 300, language: 'sl',
}
const receipt: Receipt = { eventId: send.eventId, lease: send.lease, ticket: 'test-ticket-01' }
const mock = (data: unknown, status = 200): typeof fetch => async () => Response.json(data,{ status })

test('transport reveals only the event id, sends one channel and localizes generic copy', () => {
  const extra = { ...send, messageText: 'do not send', name: 'hidden', phone: 'not for transport' }
  const body = envelope(extra)
  assert.deepEqual(body.data,{ eventId: send.eventId })
  assert.equal(body.tag,send.eventId)
  assert.equal(body.channelId,'activity')
  assert.equal(body.priority,'high')
  assert.equal(body.body,'Čaka vas obvestilo.')
  assert.doesNotMatch(JSON.stringify(body),/hidden|do not send|not for transport|lease/)
  const languages = ['sr-Latn','sr-Cyrl','bs','hr','sl','mk','sq','en']
  for (const language of languages) assert.ok(envelope({ ...send,language }).body)
})

const groupId = 'aabbccdd-1234-5678-abcd-0123456789ab'
const summary = {
  cue:'MESSAGE',title:'Osvežavanje zidova',amount:100001,currency:'RSD',basis:'TOTAL',byAgreement:false,
  place:'Novi Sad',text:'private message',name:'private sender',address:'hidden street',bid:765432109,
  points:[{ lat:45.25,lon:19.86 }], actorId:'hidden actor',threadId:'private thread',
}

test('only an explicit device setting can show the public task or coarse place', () => {
  const job = { ...send,language:'sr-Latn',summary,groupId }
  const generic = envelope(job)
  assert.equal(generic.body,'Nova poruka')
  assert.equal(generic.title,'USKOČI')
  assert.equal(generic.tag,groupId)
  assert.deepEqual(generic.data,{ eventId:send.eventId })
  assert.deepEqual(envelope({ ...job,preview:'SUMMARY' }),generic)
  const exact = envelope({ ...job,preview:'TASK' })
  assert.equal(exact.title,'USKOČI · Nova poruka')
  assert.equal(exact.body,'Osvežavanje zidova')
  const coarse = envelope({ ...job,preview:'PLACE' })
  assert.equal(coarse.body,exact.body + ' · Novi Sad')
  for (const notification of [generic,exact,coarse]) {
    assert.doesNotMatch(JSON.stringify(notification),/private|hidden|765432109|45\.25|19\.86|lease|token|points/)
  }
  assert.equal(envelope({ ...job,summary:{ ...summary,cue:'OFFER' } }).tag,send.eventId)
  assert.equal(envelope({ ...job,groupId:'private thread' }).tag,send.eventId)
})

test('private offers, unsafe public labels and invented event names fail closed', () => {
  const offer = alertCopy({ ...summary,cue:'OFFER',byAgreement:true },'sr-Latn','TASK')
  assert.equal(offer.detail,'Osvežavanje zidova')
  for (const cue of ['SUPPORT','ACCOUNT','UNKNOWN','__proto__','toString']) {
    const item = alertCopy({ ...summary,cue },'sr-Latn','PLACE')
    assert.equal(item.detail,'')
    assert.doesNotMatch(item.headline,/UNKNOWN|__proto__|toString/)
  }
  for (const title of ['Ulica Save', 'Булевар цара', 'Cara Lazara 15', 'https://example.test', '070000000',
    'Ulaz levo', 'Centar\n', 'Centar\u200b', 'a'.repeat(101)]) {
    assert.equal(alertCopy({ ...summary,title,place:title,amount:undefined },'en','PLACE').detail,'')
  }
  const listing = { ...summary,cue:'TASK_MATCH' }
  assert.equal(alertCopy({ ...listing,basis:'OTHER' },'en','TASK').detail,summary.title)
  assert.equal(alertCopy({ ...listing,byAgreement:undefined },'en','TASK').detail,summary.title)
  assert.equal(alertCopy({ ...listing,currency:'USD' },'en','TASK').detail,summary.title)
  assert.match(alertCopy({ ...listing,basis:'HOURLY' },'en','TASK').detail,/1,000.01 RSD per hour/)
  assert.match(alertCopy({ ...listing,basis:'PER_PERSON' },'sl','TASK').detail,/1.000,01 RSD na osebo/)
})

test('all supported events have eight localized headlines, sensitive actions stay inside the app', () => {
  const cues = [
    'MESSAGE','TASK_MATCH','APPLICATION','OFFER','SELECTION','AGREEMENT','QUESTION','ANSWER',
    'REVIEW','REMINDER','SUPPORT','ACCOUNT','DECLINED','SUBMITTED','CONFIRMED','AUTO_CONFIRMED',
    'WITHDRAWN','TASK_CANCELLED',
    'PROBLEM','CANCEL_PROPOSED','CANCEL_ACCEPTED','CANCELLED','CANCEL_DECLINED','CANCEL_EXPIRED','CANCEL_RETRACTED',
  ]
  for (const language of languages) {
    const fallback = alertCopy(undefined,language).headline
    for (const cue of cues) {
      const inbox = alertCopy({ cue },language,'PLACE',true).headline
      const locked = alertCopy({ cue },language).headline
      assert.ok(inbox && locked && inbox !== fallback && locked !== fallback,language + ' ' + cue)
      if (cue.startsWith('CANCEL') || cue === 'PROBLEM') {
        assert.equal(locked,alertCopy({ cue:'AGREEMENT' },language).headline)
        assert.notEqual(locked,inbox)
      }
      if (cue === 'DECLINED' || cue === 'WITHDRAWN' || cue === 'TASK_CANCELLED') {
        assert.notEqual(locked,inbox)
        if (language === 'sr-Latn') assert.equal(locked,'Proverite prijavu')
        else if (language === 'sr-Cyrl') assert.equal(locked,'Проверите пријаву')
        else assert.equal(locked,alertCopy({ cue:'APPLICATION' },language).headline)
      }
    }
  }
})

test('tickets, provider receipts and ambiguous responses have separate outcomes', async () => {
  const ticket = { status: 'ok',id: receipt.ticket }
  assert.deepEqual(await transport(send,'test',mock({ data: ticket })),{ result: 'TICKET',ticket: receipt.ticket })
  assert.deepEqual(await transport(receipt,'test',mock({ data: { [receipt.ticket]: { status: 'ok' } } })),
    { result: 'PROVIDER_ACCEPTED' })
  for (const response of [mock({ data: {} }),mock({},502),async () => { throw Error('offline') }]) {
    assert.equal((await transport(send,'test',response)).result,'UNCERTAIN')
    assert.equal((await transport(receipt,'test',response)).result,'PENDING')
  }
  assert.equal((await transport(send,'test',mock({},429))).result,'RATE_LIMIT')
  for (const [error,result] of Object.entries({
    DeviceNotRegistered: 'DEVICE_GONE', MessageRateExceeded: 'RATE_LIMIT',
    MessageTooBig: 'PAYLOAD', InvalidCredentials: 'CREDENTIALS', Unknown: 'REJECTED',
  })) {
    const entry = { status: 'error',details: { error } }
    assert.equal((await transport(send,'test',mock({ data: entry }))).result,result)
    assert.equal((await transport(receipt,'test',mock({ data: { [receipt.ticket]: entry } }))).result,result)
  }
})

const testKey = 'only-synthetic-job-test'.repeat(2)
const request = (secret = testKey) => new Request('http://127.0.0.1/functions/v1/push',{
  method: 'POST',headers: { 'x-uskoci-job': secret },
})
const config: WorkerConfig = {
  base: 'https://test.supabase.co', service: 'synthetic-service', secret: testKey, access: 'synthetic-access',
  enabled: true,network: async () => { throw Error('Network must remain outside these tests') },
}

test('off by default, rejects wrong secret, local endpoint and missing setup before claiming', async () => {
  let calls = 0
  const network: typeof fetch = async () => { calls++; return new Response(null) }
  for (const [opts,expected] of [
    [{ enabled: false },404],[{ access: '' },503],[{ secret: '' },403],[{ base: 'http://127.0.0.1:57521' },503],
  ] as const) {
    assert.equal((await worker(request(),{ ...config,...opts,network })).status,expected)
  }
  assert.equal((await worker(request('wrong'),{ ...config,network })).status,403)
  assert.equal(calls,0)
})

test('a lost queue acknowledgement retries only the acknowledgement', async () => {
  let count = 0
  let claimed = false
  let confirmations = 0
  const network: typeof fetch = async (url,init) => {
    const data = JSON.parse(String(init?.body))
    if (String(url) === 'https://exp.host/--/api/v2/push/send') {
      ++count
      assert.deepEqual(data,envelope(send))
      return Response.json({ data: { status: 'ok',id: receipt.ticket } })
    }
    assert.equal(String(url),config.base + '/rest/v1/rpc/uskoci_push_service')
    if (data.action === 'send' && !claimed) { claimed = true; return Response.json(send) }
    if (data.action === 'finish') {
      if (++confirmations === 1) throw Error('Acknowledgement lost')
      assert.deepEqual(data.body,{ ...receipt,result: 'TICKET' })
      return Response.json({ recorded: true })
    }
    return Response.json(null)
  }
  const response = await worker(request(),{ ...config,network })
  assert.equal(response.status,200)
  assert.equal(count,1)
  assert.equal(confirmations,2)
  assert.deepEqual(await response.json(),{ tickets: 1, receipts: 0, skipped: 0, deferred: 0 })
})

test('a stalled delivery is acknowledged once as uncertain and a receipt can still be checked',
  { timeout: 5000 }, async () => {
    let claimed = false
    let delivered = 0
    const finishes: unknown[] = []
    let stopped = false
    const network: typeof fetch = async (url, init) => {
      if (String(url).startsWith('https://exp.host/')) {
        delivered++
        init?.signal?.addEventListener('abort', () => { stopped = true })
        return new Promise<Response>(() => {})
      }
      const data = JSON.parse(String(init?.body))
      if (data.action === 'send' && !claimed) { claimed = true; return Response.json(send) }
      if (data.action === 'finish') {
        finishes.push(data.body)
        return Response.json({ recorded: true })
      }
      return Response.json(null)
    }
    const response = await worker(request(), { ...config, network, budgetMs: 1050 })
    assert.equal(response.status, 200)
    assert.equal(stopped, true)
    assert.equal(delivered, 1)
    assert.deepEqual(finishes, [{ eventId: send.eventId, lease: send.lease, result: 'UNCERTAIN' }])
    const stalled: typeof fetch = async () => new Promise<Response>(() => {})
    assert.equal((await transport(receipt, 'test', stalled, undefined, 50)).result, 'PENDING')
  })

test('scheduler cancellation before delivery never starts an Expo request', async () => {
  const cancel = new AbortController()
  let sent = 0
  const network: typeof fetch = async url => {
    if (String(url).startsWith('https://exp.host/')) sent++
    cancel.abort()
    return Response.json(send)
  }
  const response = await worker(new Request(request(), { signal: cancel.signal }), { ...config, network })
  assert.equal(response.status, 503)
  await new Promise(resolve => setTimeout(resolve, 0))
  assert.equal(sent, 0)
})

// No timers or network services. Simulate separate queues of fresh events
// and older tickets whose first check or recheck has already fallen due.
async function wave(sends: number, checks: number, refusal?: number | string) {
  const claimed = new Set<string>()
  const outcomes = new Map<string,string>()
  let calls = 0, active = 0, peak = 0, sent = 0, checked = 0, rpc = 0
  const network: typeof fetch = async (url,init) => {
    peak = Math.max(peak,++active)
    await Promise.resolve()
    active--
    const body = JSON.parse(String(init?.body))
    if (String(url).startsWith('https://exp.host/')) {
      calls++
      if (body.ids) checked++
      else sent++
      if (typeof refusal === 'number') return new Response(null,{ status:refusal })
      const entry = refusal ? { status:'error',details:{ error:refusal } }
        : { status:'ok',id:'issued-ticket-' + calls }
      return Response.json({ data:body.ids ? { [body.ids[0]]:entry } : entry })
    }
    rpc++
    if (body.action === 'finish') {
      assert.ok(claimed.has(body.body.eventId))
      assert.equal(outcomes.has(body.body.eventId),false)
      outcomes.set(body.body.eventId,body.body.result)
      return Response.json({ recorded:true })
    }
    const isSend = body.action === 'send'
    if (isSend ? !sends : !checks) return Response.json(null)
    const eventId = crypto.randomUUID()
    claimed.add(eventId)
    return Response.json(isSend ? { ...send,eventId,lease:crypto.randomUUID(),priority:--sends % 3 }
      : { ...receipt,eventId,lease:crypto.randomUUID(),ticket:'earlier-ticket-' + --checks })
  }
  const response = await worker(request(),{ ...config,network })
  assert.equal(peak <= 4,true)
  assert.equal(claimed.size,outcomes.size)
  assert.equal(claimed.size,calls)
  return { sent,checked,rpc,status:response.status,summary:await response.json(),outcomes:[...outcomes.values()] }
}

test('one wave covers every first check for a full send wave and has bounded room for rechecks',async () => {
  const mixed = await wave(12,12)
  assert.equal(mixed.status,200)
  assert.deepEqual(mixed.summary,{ tickets:12,receipts:12,skipped:0,deferred:0 })
  for (const pending of [0,40]) {
    const full = await wave(pending,40)
    assert.equal(full.sent,Math.min(12,pending))
    assert.equal(full.checked,16)
  }
  assert.equal((await wave(0,0)).rpc,4)
  assert.equal((await wave(12,0)).rpc,25)
})

test('systemic HTTP refusal stops claims, settles in-flight requests and reports only the reason',async () => {
  for (const code of [401,403,429]) for (const [pending,due] of [[12,0],[0,12],[12,12]]) {
    const result = await wave(pending,due,code)
    const stopped = code === 429 ? 'RATE_LIMIT' : 'CREDENTIALS'
    assert.equal(result.status,503)
    assert.equal(result.sent,pending ? 3 : 0)
    // Idle send lanes may already have claimed checks before the first refusal.
    assert.ok(result.checked >= (due ? 1 : 0) && result.sent + result.checked <= 4)
    assert.deepEqual(result.summary,{ tickets:0,receipts:0,skipped:0,deferred:result.sent+result.checked,stopped })
    assert.equal(result.outcomes.filter(x => x === 'PENDING').length,result.checked)
    assert.equal(result.outcomes.filter(x => x === stopped).length,result.sent)
  }
})

test('a device-specific error does not prevent other claims in the wave',async () => {
  for (const reason of ['DeviceNotRegistered','MessageRateExceeded','InvalidCredentials']) {
    const result = await wave(12,12,reason)
    assert.equal(result.status,200)
    assert.equal(result.sent,12)
    assert.equal(result.checked,12)
    assert.deepEqual(result.summary,{ tickets:0,receipts:0,skipped:0,deferred:24 })
  }
})
