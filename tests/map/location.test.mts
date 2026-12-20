import assert from 'node:assert/strict'
import test from 'node:test'
import { readOnce } from '../../src/map/location.ts'

function fake() {
  const calls: string[] = []
  const reader = {
    permission: async () => { calls.push('check'); return { granted: false, canAskAgain: true } },
    request: async () => { calls.push('request'); return { granted: true, canAskAgain: true } },
    enabled: async () => { calls.push('services'); return true },
    locate: async () => {
      calls.push('position')
      return { coords: { latitude: 44, longitude: 20, accuracy: 31, altitude: 75, speed: 3 } }
    },
  }
  return { calls, reader }
}

test('one foreground request returns only a point and accuracy, with no implicit second read', async () => {
  const { calls, reader } = fake()
  assert.deepEqual(calls, [])
  assert.deepEqual(await readOnce(reader), { status: 'ok', point: { latitude: 44, longitude: 20 }, accuracy: 31 })
  assert.deepEqual(calls, ['check', 'request', 'services', 'position'])
})

test('denial and disabled services stop before a position request', async () => {
  const { calls, reader } = fake()
  const blocked = async () => ({ granted: false, canAskAgain: false })
  assert.deepEqual(await readOnce({ ...reader, permission: blocked }), { status: 'denied' })
  assert.deepEqual(await readOnce({ ...reader, request: blocked }), { status: 'denied' })
  assert.deepEqual(await readOnce({ ...reader, enabled: async () => false }), { status: 'disabled' })
  assert.ok(!calls.includes('position'))
  assert.equal(calls.filter(call => call === 'request').length, 1)
})

test('malformed positions, timeouts and native failures never manufacture a user position', async () => {
  const { reader } = fake()
  const invalid = async () => ({ coords: { latitude: 95, longitude: 20, accuracy: -1 } })
  assert.deepEqual(await readOnce({ ...reader, locate: invalid }), { status: 'unavailable' })
  assert.deepEqual(await readOnce({ ...reader, locate: () => new Promise(() => {}) }, 5), { status: 'unavailable' })
  assert.deepEqual(await readOnce({ ...reader, locate: async () => { throw new Error('fixture') } }), { status: 'unavailable' })
})
