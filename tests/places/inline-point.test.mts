import assert from 'node:assert/strict'
import test from 'node:test'
import type { Confirmed, Draft, Turn } from '../../src/interview/models.ts'
import { automaticStop, choosePoint, inlinePointTurn, mapQuestionAt, routeOffer, shouldPresentPoint, pointName, pointProgress, samePin, visibleAfterMap } from '../../src/interview/point-flow.ts'
import { confirmPin, movedPin, startingPin } from '../../src/interview/geo.ts'

const at = '2026-12-20T09:00:00Z'
const turn = (requestId: string, text: string, extras?: Partial<Turn>): Turn => ({
  requestId, text, state: 'DONE', reply: 'U redu.', at, ...extras,
})
const make = (locations?: string[], turns: Turn[] = [turn('a', 'Treba mi krečenje na Detelinari')]): Draft => ({
  id: 'example', role: 'NEED', market: 'RS', version: 1, stage: 'ASK', updatedAt: at, resultId: null,
  facts: { services: [{ id: 'paint', label: 'Krečenje', modes: ['ON_SITE'] }], locations },
  baseProfileVersion: null, missing: ['price'], points: [], pointHints: [], mediaIds: [], turns,
})
const pin: Confirmed = { placeId: 'gn:3194360', latitude: 45.261, longitude: 19.814, confirmed: true }
const other: Confirmed = { ...pin, longitude: 19.8, city: 'Нови Сад', area: 'Југовићево',
  resolutionId: 'proof', note: 'privatna beleška' }

test('one location card follows the relevant answered pair while price, timing and failed turns remain separate', () => {
  const d = make(['Detelinara'])
  assert.equal(inlinePointTurn(d), 'a')
  d.turns.push(turn('b', 'Za 3.000 dinara.'), turn('c', 'Сутра после 18 часова.'))
  assert.equal(inlinePointTurn(d), 'a')
  d.turns.push(turn('d', 'На Детелинари', { state: 'FAILED' }), turn('e', 'Detelinara', { state: 'SENT', reply: null }))
  assert.equal(inlinePointTurn(d), 'a')
  d.turns.push(turn('f', 'Ипак на Југовићеву.', {placesChanged:true}), turn('g', 'Cena 4.000 dinara.'))
  d.facts.locations = ['Jugovićevo']
  assert.equal(inlinePointTurn(d), 'f')
  d.turns.push(turn('h', 'Neka bude tamo.', { placesChanged:true, focus: { field: 'places', placeIndex: 0 } }))
  assert.equal(inlinePointTurn({ ...d, stage: 'READY' }), 'h')
  d.turns.push(turn('i', 'Jugovićevo', { focus: { field: 'title' } }))
  assert.equal(inlinePointTurn(d), 'h')
})

test('a city can become actionable after a later service answer, without a second place change', () => {
  const d = make(['Novi Sad'], [turn('city','U Novom Sadu.',{placesChanged:true})])
  const services = d.facts.services
  d.facts.services = []
  const before = inlinePointTurn(d)
  assert.equal(before, undefined)
  d.facts.services = services
  d.turns.push(turn('job','Krečenje dnevne sobe.'))
  const anchor = inlinePointTurn(d)
  assert.equal(anchor,'city')
  assert.equal(shouldPresentPoint(before,anchor,'job','job'),true)
  assert.equal(shouldPresentPoint(before,anchor,'job',undefined),false) // restore
  assert.equal(shouldPresentPoint(anchor,anchor,'cost','cost'),false)
  assert.equal(shouldPresentPoint(anchor,'change','change','change'),true)
  assert.equal(shouldPresentPoint(anchor,'change','change','previous'),false)
  assert.equal(shouldPresentPoint(anchor,undefined,'remote','remote'),false)
})

test('a city or district is enough for a manual choice right beside the question, never a default pin',()=>{
  for (const label of ['Novi Sad','Детелинара, Нови Сад','Novi Sad, Jugovićevo']) {
    const d=make([label],[
      turn('city',label,{placesChanged:true}),turn('question','Krečenje.',{reply:'Ima li neki orijentir?'}),
      turn('failed','',{state:'FAILED'}),turn('pending','',{state:'SENT',reply:null}),
    ])
    d.missing=['address','payment']
    assert.equal(inlinePointTurn(d),'question')
    const district=label!=='Novi Sad'
    assert.equal(automaticStop(d,[null]),district?0:undefined)
    assert.equal(!!routeOffer(d,'question',false),district)
    const flow=pointProgress(d)
    assert.deepEqual(flow.points,[null])
    assert.equal(choosePoint(d,flow,pin),undefined)
    const camera=startingPin(label,'RS',false,null)!
    assert.equal(confirmPin(camera,false,''),'CITY')
    const choice=confirmPin(movedPin(camera,{...camera.pin,longitude:camera.pin.longitude+0.001}),false,'')
    assert.ok(typeof choice==='object')
    assert.deepEqual(choosePoint(d,{...flow,index:0},choice)?.save,[choice])
    assert.deepEqual(d.points,[])
  }
})

test('an inconclusive search leaves a manual path even when the original location turn left history',()=>{
  const d=make(['Novi Sad'],[turn('older',''),turn('latest',''),turn('failed','',{state:'FAILED'})])
  for (const outcome of ['missing','several'] as const) {
    d.facts.mapRequest={turnId:'cropped',queries:['Primer'],suggestions:[outcome]}
    for (const stage of ['ASK','READY'] as const) {
      d.stage=stage
      d.missing=stage==='ASK'?['address']:[]
      assert.equal(inlinePointTurn(d),'latest')
      assert.equal(shouldPresentPoint(undefined,'latest','latest',undefined),false)
      assert.equal(automaticStop(d,[null]),undefined)
      const flow=pointProgress(d)
      assert.deepEqual(choosePoint(d,{...flow,index:0},pin)?.save,[pin])
    }
  }
  delete d.facts.mapRequest
  d.stage='ASK'
  d.missing=['pin']
  d.facts.locationChange={turnId:'cropped',stops:[1]}
  assert.equal(inlinePointTurn(d),'latest')
  d.turns.push(turn('manual','Sam ću označiti.',{placesChanged:true}))
  d.facts.locationChange.turnId='manual'
  assert.equal(inlinePointTurn(d),'manual')
  assert.equal(shouldPresentPoint('latest',inlinePointTurn(d),'manual','manual'),true)
  assert.equal(automaticStop(d,[null]),0)
  assert.equal(visibleAfterMap(d,false),undefined)
})

test('a real map proposal still takes precedence over an address marked missing before lookup',()=>{
  const {draft}=suggestedRoute()
  draft.missing=['address']
  assert.equal(automaticStop(draft,[null,null]),0)
  assert.equal(automaticStop(draft,[null,pin]),0)
  assert.equal(automaticStop(draft,[other,pin]),undefined)
})

test('an absent, remote, incomplete or non-task location never mounts a card in the chat', () => {
  assert.equal(inlinePointTurn(), undefined)
  for (const labels of [undefined, [], ['  '], ['Novi Sad', '']]) {
    assert.equal(inlinePointTurn(make(labels)), undefined)
  }
  const d = make(['Detelinara'])
  for (const stage of ['EMPTY', 'BLOCK', 'REVIEW', 'PUBLISHED'] as const) {
    assert.equal(inlinePointTurn({ ...d, stage }), undefined)
  }
  assert.equal(inlinePointTurn({ ...d, role: 'WORKER' }), undefined)
  assert.equal(inlinePointTurn({ ...d, missing: ['locations'] }), undefined)
  assert.equal(inlinePointTurn(make(['Novi Sad'], [turn('n', 'Novi Sad', { state: 'STARTED' })])), undefined)
  for (const modes of [['REMOTE'], ['REMOTE', 'ON_SITE']] as const) {
    d.facts.services[0]!.modes = [...modes]
    assert.equal(inlinePointTurn(d), undefined)
  }
})

test('ambiguous names open search and never assume the first city or copy an address into the card', () => {
  for (const label of ['Novi', 'Ulica Primer 128', 'Detelinara ili Telep']) {
    assert.equal(pointName(label, null, 'sr-Latn'), '')
    assert.equal(startingPin(label, 'RS', false, null), null)
    assert.equal(inlinePointTurn(make([label], [turn('q', label)])), 'q')
  }
  assert.equal(pointName('na Novoj Detelinari', null, 'sr-Cyrl'), 'Нова Детелинара, Нови Сад')
  assert.equal(pointName('Liman 2', null, 'sr-Latn'), 'Liman II, Novi Sad')
  const title = pointName('Detelinara', other, 'sr-Latn')
  assert.equal(title, 'Jugovićevo, Novi Sad')
  assert.equal(title.includes(other.note!), false)
  assert.equal(pointName('Jugovićevo', pin, 'sr-Latn'), 'Novi Sad')
  assert.equal(startingPin('Detelinara', 'RS', false, other)?.pin.longitude, other.longitude)
})

test('different stops form one ordered versioned save, never a partial update or a repeat of unchanged points', () => {
  const d = make(['Detelinara', 'Jugovićevo'])
  const start = pointProgress(d)
  const a = choosePoint(d, { ...start, index: 1 }, other)!
  assert.equal(a.next.index, 0)
  assert.equal(a.save, undefined)
  const b = choosePoint(d, a.next, pin)!
  assert.deepEqual(b.save, [pin, other])
  assert.equal(b.next.index, undefined)
  assert.deepEqual(d.points, [])
  const confirmed = { ...d, points: b.save!, version: 2 }
  const saved = pointProgress(confirmed, b.next)
  const noChange = choosePoint(confirmed, { ...saved, index: 0 }, { ...pin })!
  assert.equal(noChange.save, undefined)
  assert.ok(samePin({ ...other }, other))
  assert.ok(!samePin({ ...other, resolutionId: 'new' }, other))
  assert.ok(!samePin({ ...other, note: 'novo' }, other))
  const move = choosePoint(confirmed, { ...saved, index: 0 }, { ...pin, latitude: 45.26 })!
  assert.deepEqual(move.save?.[1], other)
  assert.equal(move.save?.[0]?.latitude, 45.26)
})

test('only an unchanged route retains a partial local choice through a price answer, newer server pins take priority', () => {
  const d = make(['Detelinara', 'Jugovićevo'])
  const staged = choosePoint(d, { ...pointProgress(d), index: 0 }, pin)!.next
  const updated = { ...d, version: d.version + 1, facts: { ...d.facts, priceMode: 'OFFERS' as const } }
  assert.equal(choosePoint(updated, staged, other), undefined)
  assert.deepEqual(pointProgress(updated, staged).points, [pin, null])
  assert.deepEqual(pointProgress({ ...updated, id: 'different' }, staged).points, [null, null])
  const changed = { ...updated, facts: { ...updated.facts, locations: ['Liman', 'Jugovićevo'] } }
  assert.deepEqual(pointProgress(changed, staged).points, [null, null])
  assert.deepEqual(pointProgress({ ...updated, points: [other, pin] }, staged).points, [other, pin])
  const hints = pointProgress({ ...updated, pointHints: [other, null] })
  assert.deepEqual(hints.points, [other, null])
  assert.deepEqual(choosePoint(updated, { ...hints, index: 1 }, pin)?.save, [other, pin])
  assert.equal(choosePoint(updated, { ...hints, index: 2 }, pin), undefined)
  for (const invalid of [{ ...pin, latitude: NaN }, { ...pin, placeId: 'unknown' }]) {
    assert.equal(choosePoint(updated, { ...hints, index: 1 }, invalid), undefined)
    assert.deepEqual(pointProgress({ ...updated, points: [invalid] }).points, [null, null])
  }
})

test('city abbreviations attach to their own answer, not an unrelated weight or negation', () => {
  for (const [city, answer, later] of [
    ['Kragujevac', 'KG', 'Dva paketa od 40 kg'], ['Novi Sad', 'NS', 'U petak.'],
    ['Niš', 'u Nišu', 'Nisu potrebni pomoćnici.'],
  ]) {
    const d = make([city], [turn('a', answer), turn('b', later)])
    assert.equal(inlinePointTurn(d), 'a')
  }
})

test('a long route advances to the next missing stop, with no duplicate submit or proof copied to another stop', () => {
  const stops = Array.from({ length: 12 }, (_, i) => 'Stanica ' + (i + 1))
  const d = make(stops)
  const data = stops.map((_, i) => ({ ...pin, longitude: pin.longitude + i / 1_000,
    resolutionId: 'proof-' + i, note: 'ulaz ' + i }))
  let progress = { ...pointProgress(d), index: 0 as number | undefined }
  for (let i = 0; i < data.length; i++) {
    assert.equal(progress.index, i)
    const choice = choosePoint(d, progress, data[i]!)!
    assert.deepEqual(choice.save, i === data.length - 1 ? data : undefined)
    progress = { ...choice.next, index: choice.next.index }
  }
  assert.equal(progress.index, undefined)
  assert.equal(choosePoint(d, progress, pin), undefined)
  assert.equal(inlinePointTurn(make([...stops, 'Višak'])), undefined)
})

test('a supplied server change marker takes priority over a later incidental mention of a place', () => {
  const edit = { ...turn('changed', 'Tamo gde smo rekli.'), placesChanged: true }
  const d = make(['Novi Sad'], [turn('first', 'Novi Sad'), edit, turn('later', 'Novi Sad je u nazivu.')])
  assert.equal(inlinePointTurn(d), 'changed')
})

function suggestedRoute() {
  const draft = make(['Jugovićevo', 'Detelinara'])
  const suggestion = { ...other, resolutionId: 'proof', city: 'Novi Sad', area: 'Jugovićevo', privateLabel: 'Primer 2' }
  const request = { turnId: 'a', queries: ['Primer 2', null], suggestions: [suggestion, null], expiresAt: Date.now() + 120_000 }
  draft.facts.mapRequest = request
  return { draft, request }
}

test('expiry between two stops prevents a stale save and allows a fresh manual choice', () => {
  const { draft, request } = suggestedRoute()
  const initial = { ...pointProgress(draft), index: 0 }
  const staged = choosePoint(draft, initial, other)!.next
  request.expiresAt = Date.now() - 1
  assert.equal(choosePoint(draft, initial, other), undefined)
  const after = choosePoint(draft, staged, pin)!
  assert.equal(after.save, undefined)
  assert.deepEqual(after.next.points, [null, pin])
  assert.equal(after.next.index, 0)
  const renewed = { ...other, resolutionId: 'renewed' }
  assert.deepEqual(choosePoint(draft, after.next, renewed)?.save, [renewed, pin])
})

test('a read without the old request invalidates its proof even with an unchanged version', () => {
  const { draft } = suggestedRoute()
  const initial = pointProgress(draft)
  const fromProposal = choosePoint(draft, { ...initial, index: 0 }, other)!.next
  const manual = choosePoint(draft, { ...initial, index: 1 }, pin)!.next
  delete draft.facts.mapRequest
  assert.equal(choosePoint(draft, fromProposal, pin), undefined)
  assert.deepEqual(pointProgress(draft, fromProposal).points, [null, null])
  assert.deepEqual(pointProgress(draft, manual).points, [null, pin])
})

test('an expired search never revokes a confirmed pin or a retained route stop', () => {
  const { draft, request } = suggestedRoute()
  request.expiresAt = Date.now() - 1
  draft.pointHints = [other, null]
  const hints = pointProgress(draft)
  assert.deepEqual(hints.points, [other, null])
  assert.deepEqual(choosePoint(draft, { ...hints, index: 1 }, pin)?.save, [other, pin])
  draft.points = [other, pin]
  draft.pointHints = []
  const confirmed = pointProgress(draft)
  const edit = { ...other, note: 'ulaz levo' }
  assert.deepEqual(choosePoint(draft, { ...confirmed, index: 0 }, edit)?.save, [edit, pin])
})

test('an unanswered follow-up waits for confirmation and stays hidden through a pin correction and retry',()=>{
  const d=make(['Novi Sad','Novi Sad'])
  const message={turnId:'a',reply:'Kada Vam odgovara prevoz?'}
  d.facts.afterMap=message
  d.pointHints=[pin,null]
  const pending={kind:'change' as const,op:'drafts.points' as const,draftId:d.id,requestId:'update',body:{id:d.id}}
  assert.equal(visibleAfterMap(d,false),undefined)
  d.points=[pin,other]
  assert.equal(visibleAfterMap(d,false,pending),undefined)
  assert.deepEqual(visibleAfterMap(d,false),message)
  assert.equal(visibleAfterMap(d,true),undefined)
  assert.deepEqual(visibleAfterMap(d,false),message) // cancelled change
  const moved={...other,longitude:19.86,resolutionId:'second'}
  const next=choosePoint(d,{...pointProgress(d),index:1},moved)!
  assert.deepEqual(next.save,[pin,moved])
  assert.equal(visibleAfterMap(d,false,pending),undefined)
  const saved={...d,version:d.version+1,points:next.save!}
  assert.equal(visibleAfterMap(saved,false,pending),undefined)
  assert.deepEqual(visibleAfterMap(saved,false),message)
  assert.deepEqual(visibleAfterMap(structuredClone(saved),false),message)
  const answered={...message,answered:true as const}
  saved.facts={...saved.facts,afterMap:answered}
  assert.deepEqual(visibleAfterMap(saved,true,pending),answered)
  assert.deepEqual(visibleAfterMap({...saved,points:[]},true),answered)
  assert.equal(visibleAfterMap({...saved,facts:{...saved.facts,afterMap:undefined}},false),undefined)
})

test('reopened map questions stay on their own turns without reviving an earlier map or revealing a pending question',()=>{
  const old='Kada Vam odgovara prevoz?'
  const active='Koji je budžet?'
  const d=make(['Novi Sad','Novi Sad'],[
    turn('a','Prevoz kroz Novi Sad',{placesChanged:true,afterMapReply:old}),
    turn('b','U petak.'),
    turn('c','Promenite drugu stanicu.',{placesChanged:true}),
  ])
  d.facts.afterMap={turnId:'c',reply:active}
  d.pointHints=[pin,null]
  const questions=(draft:Draft,editing=false)=>{
    const shown=visibleAfterMap(draft,editing)
    return draft.turns.map(t=>mapQuestionAt(draft,t,shown))
  }
  assert.equal(inlinePointTurn(d),'c')
  assert.deepEqual(questions(d),[old,undefined,undefined])
  d.turns[2]!.afterMapReply=active // an obsolete projection must not bypass the active guard
  assert.deepEqual(questions(d),[old,undefined,undefined])
  d.points=[pin,other]
  assert.deepEqual(questions(d,true),[old,undefined,undefined])
  const reopened=structuredClone(d)
  assert.equal(inlinePointTurn(reopened),'c')
  assert.deepEqual(questions(reopened),[old,undefined,active])
  delete reopened.facts.afterMap
  reopened.points=[]
  delete reopened.facts.locations
  assert.equal(inlinePointTurn(reopened),undefined)
  assert.deepEqual(questions(reopened),[old,undefined,active])
  assert.deepEqual(questions({...reopened,role:'WORKER'}),[undefined,undefined,undefined])
  assert.equal(mapQuestionAt(d,turn('a','Pokušaj',{state:'FAILED',afterMapReply:old}),undefined),undefined)
})
