import assert from 'node:assert/strict'
import test from 'node:test'
import { project, worldSize } from '../../src/map/geometry.ts'
import { markerData, markerGroups, pinDelta, pinHit, pinPixels, type PinFrame } from '../../src/map/markers.ts'
import { browseGroups, browseTarget } from '../../src/map/spread.ts'
import type { MapMarker, MapPoint } from '../../src/map/types.ts'

const center = { longitude: 0, latitude: 45 }
const frame = { width: 360, height: 550, center }
function at(x: number, y: number, zoom = 14, point: MapPoint = center) {
  const p = project(point), scale = worldSize(zoom)
  return {
    longitude: ((p.x + x / scale) * 360 + 360) % 360 - 180,
    latitude: Math.atan(Math.sinh((1 - 2 * (p.y + y / scale)) * Math.PI)) * 180 / Math.PI,
  }
}

function threeAndOne(x: number, y = 0, origin: MapPoint = center): MapMarker[] {
  return [
    { ...at(x,y,14,origin), id: 'a', price: '3100 RSD' },
    ...['b','c','d'].map(id => ({ ...origin, id, price: '5100 RSD' })),
  ]
}

test('two shared tasks and two adjacent public cells open as four jobs in one tap',()=>{
  const site = (x: number, id: string): MapMarker => ({ ...at(x*80.5,-1.2*x,16),id,price:'5100 RSD' })
  const jobs = [site(0,'a'),site(0,'b'),site(1,'c'),site(-1,'d')]
  assert.deepEqual(markerGroups(jobs,12.5,null).map(g=>g.count),[3,1])
  for (const width of [320,360,414]) {
    const view={...frame,width}
    const groups=browseGroups(jobs,12.5,null,view)
    assert.deepEqual(groups.map(g=>g.count),[4])
    const one=groups[0]!, rendered=markerData(groups)
    const data=JSON.parse(rendered.data).features
    assert.equal(data.length,1)
    assert.equal(data[0].properties.label,'4')
    assert.equal(data[0].properties.price,undefined)
    assert.equal(pinHit(rendered.byKey,[...rendered.byKey.keys()],at(10.5,-34,12.5),12.5,view),one)
    assert.equal(rendered.data,markerData(browseGroups(jobs.toReversed(),12.5,null,view)).data)
    const target=browseTarget(one,12.5,view,jobs)!
    assert.ok(target.zoom>=16 && target.zoom<=20)
    const settled={...view,center:target.center}
    const after=browseGroups(jobs,target.zoom,null,settled)
    assert.deepEqual(after.map(g=>g.count),[1,1,1,1])
    assert.deepEqual(after.flatMap(g=>g.ids).toSorted(),jobs.map(j=>j.id))
    const hits=markerData(after), keys=[...hits.byKey.keys()].toReversed()
    for(const g of after){
      const delta=pinDelta(g.anchor,project(target.center),pinPixels(target.zoom,settled))
      const x=delta.x+(g.layout?.x??0), y=delta.y+(g.layout?.y??0)
      assert.ok(Math.abs(x)+20<=width/2 && y>=56-view.height/2 && y<=view.height/2)
      assert.equal(pinHit(hits.byKey,keys,at(x,y-24,target.zoom,target.center),target.zoom,settled),g)
      const job=jobs.find(m=>m.id===g.ids[0])!
      assert.deepEqual(g.anchor,{longitude:job.longitude,latitude:job.latitude})
      assert.equal(g.price,job.price)
    }
  }
})

test('overlap uses the drawn icon size across neighbouring cells and the date line',()=>{
  for(const origin of [center,{...center,longitude:179.99995}]) {
    const local={...frame,center:origin}
    for(const [x,y] of [[-46,0],[46,0],[0,-53],[0,46],[21,21]] as const){
      const rows=threeAndOne(x,y,origin)
      const groups=browseGroups([...rows,rows[0]!],14,null,local)
      assert.deepEqual(groups.map(g=>g.count),[4])
      const all=groups[0]!
      assert.deepEqual(all.anchor,origin)
      assert.equal(all.price,null)
      for(const [i,id] of all.ids.entries()){
        const row=rows.find(r=>r.id===id)!
        assert.deepEqual(all.points[i],{latitude:row.latitude,longitude:row.longitude})
      }
      assert.equal(markerData(groups).data,markerData(browseGroups(rows.toReversed(),14,null,local)).data)
    }
    for(const [x,y] of [[-47,0],[47,0],[0,-55],[0,47]] as const){
      assert.deepEqual(browseGroups(threeAndOne(x,y,origin),14,null,local).map(g=>g.count),[1,3])
    }
  }
  const a=at(-frame.width/2,-frame.height/2),b=at(frame.width/2,frame.height/2)
  const custom:PinFrame={...frame,width:frame.width*1.25,bounds:{west:a.longitude,east:b.longitude,north:a.latitude,south:b.latitude}}
  const rows=threeAndOne(40)
  assert.equal(browseGroups(rows,14,null,frame).length,1)
  assert.equal(browseGroups(rows,14,null,custom).length,2)
})

test('a selected job, two standalone tasks, a route and a real weighted bucket retain their identities',()=>{
  const jobs=threeAndOne(20), snapshot=JSON.stringify(jobs)
  assert.deepEqual(browseGroups(jobs.slice(0,2),14,null,frame).map(g=>g.count),[1,1])
  assert.equal(markerGroups(jobs,14,null,true).length,4)
  const selected=browseGroups(jobs,14,'a',frame)
  assert.equal(selected.find(g=>g.selected)?.ids[0],'a')
  assert.equal(selected.find(g=>g.selected)?.price,'3100 RSD')
  assert.equal(JSON.stringify(jobs),snapshot)
  const rows=[jobs[0]!,{...center,id:'grid-6-3',count:82}]
  const combined=browseGroups(rows,14,null,frame)
  assert.equal(combined.length,1)
  assert.equal(combined[0]?.count,83)
  assert.deepEqual(combined[0]?.ids.toSorted(),['a','grid-6-3'])
  const split=browseGroups(rows,16,null,frame)
  assert.deepEqual(split.map(g=>g.count),[1,82])
  assert.deepEqual(split[1]?.ids,['grid-6-3'])
  assert.equal(browseTarget(split[1]!,16,frame,rows),null)
})

test('quick successive frames cannot duplicate a job or keep an old group after zooming',()=>{
  const rows=threeAndOne(20), old=JSON.stringify(rows)
  for(let i=0;i<80;i++){
    const zoom=[13.5,14,15.9999999,16.3,15.9,14,13.5,16][i%8]!
    const view={...frame,center:at(i%17-8,i%13-6,zoom)}
    const groups=browseGroups(i%2?rows:rows.toReversed(),zoom,null,view)
    assert.deepEqual(groups.flatMap(g=>g.ids).toSorted(),['a','b','c','d'])
    assert.equal(groups.reduce((s,g)=>s+g.count,0),4)
    if(zoom<=14)assert.deepEqual(groups.map(g=>g.count),[4])
    if(zoom>=15.9999999)assert.deepEqual(groups.map(g=>g.count),[1,1,1,1])
  }
  assert.equal(JSON.stringify(rows),old)
})
