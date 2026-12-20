import assert from 'node:assert/strict'
import test from 'node:test'
import { nextMarkedDay, planDay } from '../../src/schedule/day-plan.ts'
import { privateThread, type Entry, type Scheduled } from '../../src/schedule/models.ts'

const day = '2026-12-20'
const at = (clock: string) => day + 'T' + clock + ':00+01:00'
const now = Date.parse(at('09:00'))

function task(id: string, start: string | null = null, end: string | null = null): Scheduled {
  return {
    id, version: 1, owner: false, state: 'ACTIVE', restricted: false, title: 'Selidba',
    person: null, avatarId: null, placeId: null, placeName: null, mode: 'ON_SITE',
    basis: 'TOTAL', amount: 12000, currency: 'RSD', covers: 1, zone: 'Europe/Belgrade',
    startsAt: start, endsAt: end, flexibleDate: null, entry: null,
  }
}
function entry(start: string | null, end: string | null = null): Entry {
  return { id:'personal', version: 1, date: day, note: 'Privatno', startsAt:start, endsAt:end,
    remindAt:null, processedAt:null, notifiedAt:null }
}

test('Prvo dolazi tekući posao, zatim sledeći. Istekli termini ostaju dostupni bez lažne potvrde.', () => {
  const items: Scheduled[] = [
    task('early',at('07:00'),at('09:00')),
    task('later',at('15:00'),at('16:00')),
    { ...task('done',at('09:05'),at('12:00')),state:'DONE' },
    task('now',at('09:00'),at('10:00')),
    task('next',at('10:00'),at('11:00')),
  ]
  const before = structuredClone(items)
  const plan = planDay(items,day,now)
  assert.deepEqual(plan.rows.map(({item}) => item.id),['now','next','later','early','done'])
  assert.deepEqual(plan.rows.map(r => r.focus),['NOW','NEXT',undefined,undefined,undefined])
  assert.equal(plan.refreshAt,Date.parse(at('10:00')))
  assert.ok(plan.rows.every(r => !r.overlap))
  assert.deepEqual(items,before)
  assert.equal(planDay(items,day,now,false).rows.some(r => r.focus === 'NEXT'),false)
  const after = planDay(items,day,Date.parse(at('10:00')))
  assert.equal(after.rows[0]?.item.id,'next')
  assert.equal(after.rows[0]?.focus,'NOW')
  assert.equal(after.rows[1]?.focus,'NEXT')
})

test('Privatan termin drugog dana ne zaklanja potvrđeni. Beleška bez vremena nikad ne zauzima sat.', () => {
  const fixed = task('A',at('11:00'),at('12:00'))
  const entryAt = '2026-12-21T07:00:00+01:00'
  const copy = { ...fixed,entry:{ ...entry(entryAt),date:'2026-12-21' } }
  assert.equal(planDay([copy],day,now).rows[0]?.primary,'fixed')
  assert.equal(planDay([copy],'2026-12-21',Date.parse('2026-12-21T02:00:00Z')).rows[0]?.primary,'personal')
  const note = { ...task('B'),entry:entry(null),flexibleDate:day }
  const only = planDay([note],day,now)
  assert.equal(only.upcoming,false)
  assert.equal(only.rows[0]?.focus,undefined)
  assert.equal(only.refreshAt,undefined)
  assert.equal(planDay([copy,note],day,now).rows.some(row => row.overlap),false)
})

test('Jedan dogovor i njegov unos ne preklapaju se sami sa sobom. Poredi se stvarno vreme.', () => {
  const a = task('A',at('10:00'),at('13:00'))
  const same = { ...a,entry:entry(a.startsAt,a.endsAt) }
  assert.equal(planDay([same],day,now).rows[0]?.overlap,false)
  const plan = planDay([
    same, task('B',at('10:30'),at('11:00')),task('C',at('12:00'),at('13:00')),
    task('D',at('13:00'),at('14:00')),
    { ...task('E'),entry:entry(at('11:05')) },
  ],day,now)
  assert.deepEqual(plan.rows.filter(r => r.overlap).map(r => r.item.id),['A','B','E','C'])
  const points = planDay([{ ...task('A'),entry:entry(at('10:00')) },
    { ...task('B'),entry:entry(at('10:00')) }],day,now)
  assert.ok(points.rows.every(r => r.overlap && r.focus === 'NEXT'))
})

test('Dva pojavljivanja istog sata na jesen ne znače isti termin. Ponoć je isključiva granica.', () => {
  const first = task('first','2027-10-31T02:15:00+02:00','2027-10-31T02:55:00+02:00')
  const second = task('second','2027-10-31T02:15:00+01:00','2027-10-31T02:55:00+01:00')
  const dayOfFold = planDay([second,first],'2027-10-31',Date.parse('2027-10-31T00:25:00Z'))
  assert.deepEqual(dayOfFold.rows.map(r => r.focus),['NOW','NEXT'])
  assert.ok(dayOfFold.rows.every(r => !r.overlap))
  const overnight = task('night',at('22:00'),'2026-12-21T00:00:00+01:00')
  assert.equal(planDay([overnight],'2026-12-21',now).upcoming,false)
})

test('Pregled 42 dana navodi samo naredni datum sa unosom i ne izmišlja sate', () => {
  const mark = { fixed:1,personal:0,owner:1,worker:0 }
  const days = { '2026-12-18':mark, '2027-01-03':mark, '2026-12-21':{ ...mark,fixed:0 },
    '2026-12-22':{ ...mark, fixed:0,personal:1 },'2026-12-32':mark }
  assert.equal(nextMarkedDay(days,day),'2026-12-22')
  assert.equal(nextMarkedDay(days,'2026-12-22'),'2027-01-03')
  assert.equal(nextMarkedDay(days,'2027-01-03'),undefined)
  assert.equal(nextMarkedDay(undefined,day),undefined)
})

test('Otvara se samo privatni razgovor iz dostupne prijave za isti dogovor i istu ulogu', () => {
  const applicationId = '12345678-1234-4234-9234-123456789abc'
  for (const owner of [false,true]) {
    const item = { ...task('agreement'),person:'Primer',owner }
    const detail = { id:item.id,owner,restricted:false,applicationId }
    assert.equal(privateThread(item,detail,[item]),'/razgovor/'+applicationId)
    assert.equal(privateThread(item,{ ...detail,owner:!owner },[item]),undefined)
    assert.equal(privateThread(item,{ ...detail,id:'other' },[item]),undefined)
    assert.equal(privateThread(item,{ ...detail,restricted:true },[item]),undefined)
    assert.equal(privateThread(item,{ ...detail,applicationId:'../profil' },[item]),undefined)
    assert.equal(privateThread({ ...item,restricted:true },detail,[item]),undefined)
    assert.equal(privateThread({ ...item,person:null },detail,[item]),undefined)
    assert.equal(privateThread(item, detail, []), undefined)
    assert.equal(privateThread(item, detail, [{ ...item, restricted: true }]), undefined)
    assert.equal(privateThread(item, detail, [{ ...item, version: item.version + 1 }]), undefined)
    assert.equal(privateThread(item, detail, [{ ...item, id: 'other' }]), undefined)
  }
})

test('Lični unos pre termina ne skriva kasniju obavezu kad se završi', () => {
  const first = { ...task('A', at('11:00'), at('12:00')), entry: entry(at('08:00'), at('09:30')) }
  const second = task('B', at('10:00'), at('10:45'))
  const live = planDay([first, second], day, now)
  assert.equal(live.rows[0]?.primary, 'personal')
  assert.equal(live.rows[0]?.focus, 'NOW')
  assert.equal(live.refreshAt, Date.parse(at('09:30')))
  const after = planDay([first, second], day, Date.parse(at('09:30')))
  assert.deepEqual(after.rows.map(x => [x.item.id, x.primary, x.focus]), [
    ['B', 'fixed', 'NEXT'], ['A', 'fixed', undefined],
  ])
})

test('Završeni i otkazani termini ne pokazuju aktivna preklapanja ni sledeću obavezu', () => {
  const items: Scheduled[] = [
    { ...task('A', at('10:00'), at('13:00')), state: 'CANCELLED', entry: entry(at('10:00')) },
    { ...task('B', at('10:00'), at('13:00')), state: 'DONE' },
    task('C', at('11:00'), at('12:00')),
  ]
  const plan = planDay(items, day, now)
  assert.equal(plan.rows[0]?.item.id, 'C')
  assert.equal(plan.rows[0]?.focus, 'NEXT')
  assert.equal(plan.refreshAt, Date.parse(at('11:00')))
  assert.ok(plan.rows.every(x => !x.overlap))
  assert.equal(planDay(items, day, Date.parse(at('13:00'))).upcoming, false)
})

test('Prelaz preko ponoći pripada obema stranama sve do stvarnog završetka', () => {
  const today = '2026-12-21'
  const afterMidnight = (clock: string) => today + 'T' + clock + ':00+01:00'
  const a = task('A', at('23:15'), afterMidnight('01:00'))
  const b = task('B', afterMidnight('00:30'), afterMidnight('02:00'))
  const c = { ...task('C'), entry: entry(at('23:40'), afterMidnight('00:15')) }
  const plan = planDay([b, c, a], today, Date.parse(afterMidnight('00:05')))
  assert.deepEqual(plan.rows.map(r => [r.item.id, r.focus, r.primary]), [
    ['A', 'NOW', 'fixed'], ['C', 'NOW', 'personal'], ['B', 'NEXT', 'fixed'],
  ])
  assert.equal(plan.refreshAt, Date.parse(afterMidnight('00:15')))
  assert.ok(plan.rows.every(row => row.overlap))
  const after = planDay([b, c, a], today, Date.parse(afterMidnight('01:00')))
  assert.equal(after.rows[0]?.item.id, 'B')
  assert.equal(after.rows[0]?.focus, 'NOW')
  assert.ok(after.rows.every(row => !row.overlap))
})
