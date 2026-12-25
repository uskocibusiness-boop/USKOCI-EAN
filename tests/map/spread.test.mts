import assert from 'node:assert/strict'
import test from 'node:test'
import { browseGroups, browseTarget } from '../../src/map/spread.ts'
import { markerData, markerGroups, pinHit, type PinFrame, type PinGroup } from '../../src/map/markers.ts'
import { project, worldSize } from '../../src/map/geometry.ts'
import type { MapMarker, MapPoint } from '../../src/map/types.ts'

const center = { longitude: 0, latitude: 0 }
const square = { width: 320, height: 320, center }
const short = { ...square, height: 140 }
const epsilon = 0.00001
function at(x: number, y: number, zoom = 16, origin: MapPoint = center, factor = 1) {
  const a = project(origin), scale = worldSize(zoom) * factor
  const longitude = ((a.x + x / scale) * 360 + 360) % 360 - 180
  return { longitude, latitude: Math.atan(Math.sinh((1 - 2 * (a.y + y / scale)) * Math.PI)) * 180 / Math.PI }
}
function pins(n: number, origin = center): MapMarker[] {
  return Array.from({length:n}, (_, i) => ({...origin, id: 'p' + String(i).padStart(2, '0'), price: '120 RSD'}))
}
type Box = { l: number; t: number; r: number; b: number }
function distinct(box: Box, other: Box) {
  return box.l + epsilon >= other.r || box.r <= other.l + epsilon || box.t + epsilon >= other.b || box.b <= other.t + epsilon
}
type Feature = { properties: { key: string; image: string; price?: string; pinOffset?: number[]; priceOffset?: number[] };
  geometry: { coordinates: number[] } }

// Test against the full, reversed candidate set. Native layers normally return fewer hits.
function verify(markers: readonly MapMarker[], groups: PinGroup[], frame: PinFrame, zoom: number, factor = 1) {
  const { data, byKey } = markerData(groups)
  const features: Feature[] = JSON.parse(data).features
  const keys = [...byKey.keys()].toReversed()
  const candidates = [null, 'missing', ...keys, ...keys]
  const seen: Box[] = []
  const scale = worldSize(zoom) * factor
  const origin = project(frame.center)
  const rect = (box: Box) => {
    assert.ok(box.l >= -frame.width / 2 - epsilon && box.r <= frame.width / 2 + epsilon &&
      box.t >= -frame.height / 2 - epsilon && box.b <= frame.height / 2 + epsilon, 'fully visible')
    assert.ok(seen.every(other => distinct(box, other)), 'icons and reserved label bounds cannot overlap')
    seen.push(box)
  }
  assert.equal(features.length, markers.length)
  for (const feature of features) {
    const { key, image, price, pinOffset, priceOffset } = feature.properties
    const pin = byKey.get(key)!
    const id = pin.ids[0]!
    const marker = markers.find(m => m.id === id)!
    assert.equal(pin.count, 1)
    assert.deepEqual(pin.ids, [marker.id])
    assert.deepEqual(feature.geometry.coordinates, [marker.longitude, marker.latitude])
    assert.equal(image, pin.selected ? 'selected' : 'pin')
    const tip = project(marker)
    const x = (tip.x - origin.x - Math.round(tip.x - origin.x)) * scale + (pin.layout?.x ?? 0)
    const y = (tip.y - origin.y) * scale + (pin.layout?.y ?? 0)
    const hit = (dx: number, dy: number) =>
      assert.equal(pinHit(byKey, candidates, at(x + dx, y + dy, zoom, frame.center, factor), zoom, frame)?.ids[0],
        id, id + ' at ' + [x, y, dx, dy].join('/'))
    if (pin.layout?.x || pin.layout?.y) {
      const k = pin.selected ? 40 / 138 : 33 / 120
      assert.ok(pinOffset && Math.abs(pinOffset[0]! * k - pin.layout.x) < epsilon &&
        Math.abs(pinOffset[1]! * k - pin.layout.y) < epsilon)
    }
    rect({l:x - 20, r:x + 20, t:y - 56, b:y})
    hit(0, 0)
    hit(0, -23)
    hit(-14, -25)
    hit(14, -25)
    hit(0, -42)
    const label = pin.layout?.label
    if (!label) {
      assert.equal(price, undefined)
      assert.equal(priceOffset, undefined)
      continue
    }
    assert.equal(price, marker.price)
    if (pinOffset) {
      const k = pin.selected ? 14 : 12.5
      assert.ok(priceOffset && Math.abs(priceOffset[0]! * k - pin.layout!.x) < epsilon &&
        Math.abs((priceOffset[1]! - (pin.selected ? .4 : .35)) * k - pin.layout!.y) < epsilon)
    }
    rect({l:x - label.width / 2, r:x + label.width / 2, t:y + 3, b:y + label.height})
    hit(0, 13)
    hit(-label.width / 2 + 3, 13)
    hit(label.width / 2 - 3, 13)
    if (label.height > 34) hit(0, 34)
  }
}

test('2 through 12 public jobs split stably regardless of selection and server order', () => {
  for (const zoom of [16, 17.5, 20]) for (const frame of [square, short]) for (let n = 2; n <= 12; n++) {
    const markers = pins(n).map(m => Object.freeze(m))
    const original = browseGroups(markers, zoom, null, frame)
    assert.equal(original.length, n, [n, frame.height, zoom].join('/'))
    assert.ok(original.every(g => g.layout))
    if (frame === square) assert.ok(original.every(g => g.layout?.label))
    if (frame === short && n >= 5) assert.ok(original.every(g => !g.layout?.label))
    assert.equal(markerData(original).data, markerData(browseGroups(markers.toReversed(), zoom, null, frame)).data)
    for (const id of [null, ...markers.map(m => m.id)]) {
      const groups = browseGroups(markers.toReversed(), zoom, id, frame)
      assert.deepEqual(groups.map(g => g.layout), original.map(g => g.layout))
      assert.deepEqual(groups.filter(g => g.selected).map(g => g.ids[0]), id ? [id] : [])
      verify(markers, groups, frame, zoom)
    }
  }
})

test('neighbour beside a shared public point can occupy a spare slot without stealing a hit', () => {
  for (let n = 2; n <= 12; n++) for (const side of [-95, -52, -20, 20, 52, 80, 110]) {
    const markers = [...pins(n), { ...at(side, 0), id: 'neighbour', price: '8.000 RSD' }]
    for (const id of ['p00', 'neighbour', null]) {
      const groups = browseGroups(markers, 16, id, square)
      assert.equal(groups.length, n + 1, [n, side, id].join('/'))
      const next = groups.find(g => g.ids[0] === 'neighbour')!
      assert.equal(next.layout?.x, 0)
      assert.equal(next.layout?.y, 0)
      verify(markers, groups, square, 16)
    }
  }
})

test('short price, two-line price, oversized labels and scarce height use the same pin targets', () => {
  const pair = [{ ...pins(2)[0]!, price: '1.000 RSD po satu po osobi' }, { ...pins(2)[1]!, price: 'X'.repeat(64) }]
  const frame = { ...square, width: 412 }
  const groups = browseGroups(pair, 16, 'p00', frame)
  assert.equal(groups[0]?.layout?.label?.height, 44)
  assert.equal(groups[1]?.layout?.label, undefined)
  verify(pair, groups, frame, 16)
  const many = pins(12)
  const compact = browseGroups(many, 16, 'p02', short)
  assert.ok(compact.every(g => !g.layout?.label))
  assert.deepEqual([...new Set(compact.map(g => g.layout!.y))], [-9, 63])
  verify(many, compact, short, 16)
})

test('a tight gap, large list or real server bucket keeps one complete count and a usable list', () => {
  const tiny = { ...square, width: 85, height: 68 }
  const scene = pins(6)
  for (const frame of [undefined, null, tiny]) {
    const base = browseGroups(scene, 20, 'p02', frame)
    assert.equal(base.length, 1)
    assert.equal(base[0]!.count, 6)
    assert.deepEqual(base[0]!.ids, scene.map(m => m.id))
    assert.equal(browseTarget(base[0]!, 20, tiny), null)
  }
  const bucket = { ...center, id: 'grid-1-2', count: 40 }
  for (const entries of [[bucket, ...scene], [bucket], pins(13), pins(300)]) {
    const shown = browseGroups(entries, 20, 'p00', square)
    assert.equal(shown.length, 1)
    assert.equal(shown[0]!.count, entries.reduce((t, m) => t + (m.count ?? 1), 0))
    assert.equal(shown[0]!.layout, undefined)
    assert.equal(shown[0]!.price, null)
    assert.equal(browseTarget(shown[0]!, 11, square), null)
    assert.deepEqual(shown[0]!.ids.toSorted(), entries.map(m => m.id).toSorted())
  }
  const normal = browseGroups(scene, 15.999, null, square)
  assert.deepEqual(normal, markerGroups(scene, 15.999, null))
  assert.deepEqual(browseTarget(normal[0]!, 15.999, square), {center, zoom:16})
  assert.equal(browseTarget(normal[0]!, 15.999, tiny), null)
})

test('native bounds, an off-centre pin and a wrapped longitude use the same screen scale for hits', () => {
  const zoom = 17
  const origin = { longitude: 179.99998, latitude: 35 }
  const pinsAcross = pins(5, at(10, 9, zoom, origin))
  const crossing = { ...square, center:origin }
  verify(pinsAcross, browseGroups(pinsAcross, zoom, 'p03', crossing), crossing, zoom)
  const a = at(-160, -160, zoom, center, 1.25), b = at(160, 160, zoom, center, 1.25)
  const calibrated = { ...square, bounds: { west:a.longitude, east:b.longitude, north:a.latitude, south:b.latitude } }
  const custom = pins(5, at(-65, 40, zoom, center, 1.25))
  verify(custom, browseGroups(custom, zoom, 'p01', calibrated), calibrated, zoom, 1.25)
  const nearEdge = pins(2, at(-151, -135))
  verify(nearEdge, browseGroups(nearEdge, 16, null, square), square, 16)
  const outside = pins(2, at(-170, 0))
  assert.equal(browseGroups(outside, 16, null, square).length, 1)
})

test('preview, invalid duplicates and extra private fields never create extra public targets', () => {
  const markers = pins(2)
  const hidden = { ...markers[0]!, extra: 'private value', privatePoint: { latitude: 18, longitude: 25 } }
  const groups = browseGroups([hidden, ...markers, { ...markers[0]!, id:'bad', count:-1 }], 16, null, square)
  assert.equal(groups.length, 2)
  assert.ok(!markerData(groups).data.includes('private'))
  const preview = markerGroups([{...markers[0]!,role:'start'}, {...markers[1]!,role:'end'}], 20, null, true)
  assert.deepEqual(preview.map(g => [g.role, g.layout]), [['start',undefined],['end',undefined]])
})

test('neighbouring server symbol retains its own count, hit area and list', () => {
  const scene = [...pins(6), {...at(74, 0), id:'grid-2-7', count:52}]
  for (const selected of [null, 'p01']) {
    const groups = browseGroups(scene, 16, selected, square)
    assert.equal(groups.length, 7)
    const all = markerData(groups)
    const bucket = groups.find(g => g.count === 52)!
    assert.deepEqual(bucket.ids, ['grid-2-7'])
    assert.equal(browseTarget(bucket, 16, square), null)
    const keys = [...all.byKey.keys()].toReversed()
    for (const [dx, dy] of [[0,0], [-12,-34], [10.5,-34], [-28,-34], [28,-34], [0,-51], [0,-12]] as const)
      assert.equal(pinHit(all.byKey, keys, at(74 + dx, dy), 16, square), bucket, [dx,dy].join('/'))
    for (const g of groups.filter(g => g.count === 1)) {
      const p = g.layout!
      assert.equal(pinHit(all.byKey, keys, at(p.x, p.y - 20), 16, square), g)
      assert.equal(pinHit(all.byKey, keys, at(p.x, p.y), 16, square), g)
    }
    assert.equal(groups.reduce((n, g) => n + g.count, 0), 58)
  }
})

test('two complete sites never overlap and no inaccessible job is fabricated at high zoom', () => {
  const second = pins(4,at(80, 0)).map(m => ({...m, id:'second-' + m.id}))
  const scene = [...pins(3,at(-80,0)), ...second]
  const frame = { ...square, width:412 }
  const groups = browseGroups(scene, 16, null, frame)
  verify(scene, groups, frame, 16)
  const blocked = [...pins(12), { ...at(75, 0), id:'side' }]
  const shown = browseGroups(blocked, 16, 'p08', short)
  assert.deepEqual(shown.map(g => g.count), [12,1])
  assert.equal(browseTarget(shown[0]!, 16, short), null)
  assert.equal(new Set(shown.flatMap(g => g.ids)).size, blocked.length)
})

test('the edge of a server group beats the hitbox of an adjacent spread marker', () => {
  for (const side of [8, 12, 16, 59, 84]) for (const top of [-50, -25, 0, 25]) {
    const scene = [...pins(2), { ...at(side, top), id:'grid-5-6', count:17 }]
    const groups = browseGroups(scene, 16, 'p00', square)
    assert.equal(groups.length, 3)
    const { byKey } = markerData(groups)
    for (const dir of [-1,1]) for (let i = -2; i <= 2; i++) {
      const angle = i * Math.PI / 4
      const tap = at(side + dir * (10 + 17 * Math.cos(angle)), top - 34 + 17 * Math.sin(angle))
      assert.equal(pinHit(byKey, [...byKey.keys()], tap, 16, square)?.count, 17, [side, top, dir, i].join('/'))
    }
  }
})

test('competing prices give priority to the selected job without moving either artwork', () => {
  const scene = pins(2).map(m => ({ ...m, price:'25.000 RSD' }))
  const first = browseGroups(scene, 16, 'p00', square)
  const second = browseGroups(scene, 16, 'p01', square)
  const positions = (groups: PinGroup[]) => groups.map(g => [g.layout!.x, g.layout!.y])
  assert.deepEqual(positions(first), positions(second))
  assert.deepEqual(first.map(g => !!g.layout?.label), [true, false])
  assert.deepEqual(second.map(g => !!g.layout?.label), [false, true])
  verify(scene, first, square, 16)
  verify(scene, second, square, 16)
})

test('a wider group can occupy four slots without needlessly hiding 11 or 12 individual jobs', () => {
  for (const n of [11,12]) for (const [x,y] of [[10,-30], [25,0], [80,10]] as const) {
    const scene = [...pins(n), { ...at(x,y), id:'grid-2-7', count:52 }]
    const groups = browseGroups(scene, 16, 'p00', square)
    assert.equal(groups.length, n+1)
    const {byKey}=markerData(groups)
    const keys=[...byKey.keys()].toReversed()
    for(const g of groups.filter(g => g.count === 1)) {
      const tip = g.layout!
      assert.ok(distinct({l:x-30,t:y-54,r:x+30,b:y}, {l:tip.x-20,t:tip.y-56,r:tip.x+20,b:tip.y}))
      assert.equal(pinHit(byKey, keys, at(tip.x,tip.y-20),16,square),g)
    }
    assert.equal(pinHit(byKey,keys,at(x+10.5,y-34),16,square)?.count,52)
  }
})

test('a settled camera inside its native zoom tolerance never keeps a pair stuck at 16',()=>{
  const pair=pins(2)
  const first=browseGroups(pair,13,null,square)[0]!
  const target=browseTarget(first,13,square,pair)!
  assert.equal(target.zoom,16)
  const actual=target.zoom-1e-7
  const after=browseGroups(pair,actual,null,square)
  assert.equal(after.length,2)
  verify(pair,after,square,actual)
  assert.equal(browseGroups(pair,15.999,null,square).length,1)
})

test('a selected task on a shared point does not cover its neighbours on a direct link or zoom out',()=>{
  for(const n of [2,12,13,300])for(const zoom of [13.5,15.8]){
    const same=pins(n)
    const after=browseGroups(same,zoom,'p00',square)
    if(n<=12){
      assert.equal(after.length,n)
      assert.equal(after.filter(g=>g.selected).length,1)
      verify(same,after,square,zoom)
    }else{
      assert.equal(after.length,1)
      assert.equal(after[0]?.count,n)
    }
    assert.equal(browseGroups(same,zoom,null,square).length,1)
  }
})

test('the map still shows a complete team in the 125 dp above a selected card',()=>{
  const frame={...square,height:125}
  for(let n=2;n<=12;n++){
    const same=pins(n)
    const after=browseGroups(same,16,'p00',frame)
    assert.equal(after.length,n)
    assert.equal(after.filter(g=>g.selected).length,1)
    verify(same,after,frame,16)
  }
})

test('a press in a crowded grid centres and separates the requested pair in one move',()=>{
  for(const distance of [76,80.5,86]){
    const all=Array.from({length:50},(_,i)=>{
      const j=Math.floor(i/2)
      return {...at((j%5-2)*distance,(Math.floor(j/5)-2)*distance),id:'p'+String(i).padStart(2,'0')}
    })
    const wanted=browseGroups(all,14,null,square).find(g=>g.ids.includes('p24'))!
    assert.equal(wanted.count,2)
    const next=browseTarget(wanted,14,square,all)!
    assert.ok(next.zoom>=16 && next.zoom<=20)
    assert.deepEqual(next.center,wanted.anchor)
    const after=browseGroups(all,next.zoom,null,{...square,center:next.center})
    assert.equal(after.find(g=>g.ids.includes('p24'))?.count,1)
    assert.equal(after.find(g=>g.ids.includes('p25'))?.count,1)
    assert.deepEqual(after.flatMap(g=>g.ids).toSorted(),all.map(m=>m.id))
  }
})

test('a crowded pair already at detail zoom gets one higher stop when it will really split',()=>{
  const frame={...square,width:360,height:550}
  const all=Array.from({length:50},(_,i)=>{
    const j=Math.floor(i/2)
    return {...at((j%5-2)*80.5,(Math.floor(j/5)-2)*80.5),id:'p'+String(i).padStart(2,'0')}
  })
  for(const zoom of [15.9999999,16,16.2]){
    const pair=browseGroups(all,zoom,null,frame).find(g=>g.ids.includes('p24'))!
    assert.equal(pair.count,2)
    const next=browseTarget(pair,zoom,frame,all)
    assert.deepEqual(next,{center:pair.anchor,zoom:17})
    const after=browseGroups(all,next!.zoom,null,{...frame,center:next!.center})
    assert.equal(after.filter(g=>g.count===1 && pair.ids.includes(g.ids[0]!)).length,2)
    assert.deepEqual(after.flatMap(g=>g.ids).toSorted(),all.map(m=>m.id))
    assert.equal(browseTarget(pair,zoom,frame),null)
    assert.equal(browseTarget(pair,zoom,frame,all.filter(p=>p.id!=='p25')),null)
  }
})

test('a last useful stop can be 20, but blocked slots at the limit always open the list',()=>{
  const frame={...square,width:360,height:550}
  for(const blocked of [false,true]){
    const all=Array.from({length:50},(_,i)=>{
      const j=Math.floor(i/2)
      return {...at((j%5-2)*80.5,(Math.floor(j/5)-2)*80.5,blocked?20:19),id:'p'+String(i).padStart(2,'0')}
    })
    const zoom=blocked ? 19.9 : 19
    const pair=browseGroups(all,zoom,null,frame).find(g=>g.ids.includes('p24'))!
    assert.equal(pair.count,2)
    const actual=browseGroups(all,20,null,frame).find(g=>g.ids.includes('p24'))!
    assert.equal(actual.count,blocked?2:1)
    assert.deepEqual(browseTarget(pair,zoom,frame,all),blocked?null:{center:pair.anchor,zoom:20})
    assert.equal(browseTarget(pair,19.9999999,frame,all),null)
    assert.equal(browseTarget(pair,20,frame,all),null)
    assert.equal(browseTarget(pair,zoom,{width:92,height:80},all),null)
  }
})

test('crowded group counts and pin tips do not depend on the order of map hits',()=>{
  const all=Array.from({length:50},(_,i)=>{
    const j=Math.floor(i/2)
    return {...at((j%5-2)*80.5,(Math.floor(j/5)-2)*80.5),id:'p'+String(i).padStart(2,'0')}
  })
  for(const zoom of [13.5,14,14.5,15,15.5]){
    const groups=browseGroups(all,zoom,null,square)
    assert.equal(groups.length,25)
    const {byKey}=markerData(groups)
    const keys=[...byKey.keys()]
    for(const candidates of [keys,keys.toReversed()]) for(const g of groups){
      for(const [x,y] of [[0,0],[10.5,-34],[7.5,-34],[13.5,-34],[10.5,-31],[10.5,-37]] as const){
        const where=at(x,y,zoom,g.anchor)
        assert.equal(pinHit(byKey,candidates,where,zoom,square),g,[zoom,g.ids[0],x,y].join('/'))
      }
    }
  }
})
