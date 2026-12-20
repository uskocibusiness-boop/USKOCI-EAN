import test from 'node:test'
import assert from 'node:assert/strict'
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
