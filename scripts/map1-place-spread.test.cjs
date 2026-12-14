'use strict';
// MAP-1 (owner, 06.12.2026): tasks sharing one public point stand side by side on the map once it is close enough. Presentation only:
// each spread pin keeps its real task, the shared public point and no private data; the offset is a drawing offset in dp.
const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const {createHarness}=require('./ux-component-harness.cjs');
const h=createHarness();
const m=h.load('src/data/discoveryV1ServerMarkerPresentation.ts');
const spread=m.discoveryV1PlaceSpread;
const P={lat:45.25,lng:19.84};
const id=n=>`00000000-0000-4000-8000-00000000000${n}`;
const item=(n,point=P)=>({id:id(n),rezimLokacije:'STATIONARY',priblizno:{...point},rezimCene:'OFFERS',
  detalji:{rezimLokacije:'STATIONARY',tacnaAdresa:'Privatna 7'}});
const place=(count,point=P)=>({kind:'PLACE',key:`place:${point.lat},${point.lng}`,point:{...point},taskCount:count});

test('two tasks on one point stand left and right, each keeping its own task',()=>{
  const pins=spread([place(2)],[item(2),item(1)]);
  assert.deepEqual(pins.map(p=>p.marker.taskId),[id(1),id(2)]);
  assert.deepEqual(pins.map(p=>p.offset),[[-64,0],[64,0]]);
  for(const p of pins){
    assert.equal(p.placeKey,'place:45.25,19.84');
    assert.deepEqual(p.marker,{kind:'TASK',key:`task:${p.marker.taskId}`,point:P,taskId:p.marker.taskId,taskCount:1});
  }
});

test('the layout is stable: list order and repeated reads give the same offsets',()=>{
  const a=spread([place(4)],[item(1),item(2),item(3),item(4)]);
  const b=spread([place(4)],[item(4),item(2),item(3),item(1)]);
  assert.deepEqual(a,b);
  assert.deepEqual(a.map(p=>p.offset),[[0,-64],[64,0],[0,64],[-64,0]]);
  // Distinct, all on the same radius, none on the shared point itself.
  assert.equal(new Set(a.map(p=>p.offset.join())).size,4);
  for(const p of a)assert.ok(Math.abs(Math.hypot(...p.offset)-m.DISCOVERY_V1_SPREAD_RADIUS)<0.2);
});

test('V17 task artwork has room for six neighbours including the larger selected pin',()=>{
  const pins=spread([place(6)],[1,2,3,4,5,6].map(n=>item(n)));
  for(let i=0;i<pins.length;i++)for(let j=0;j<pins.length;j++)if(i!==j){
    const [x,y]=pins[i].offset,[otherX,otherY]=pins[j].offset;
    // One selected 46 × 64 bottom-anchored sprite and one ordinary 40 × 56 sprite.
    const overlapX=Math.min(x+23,otherX+20)-Math.max(x-23,otherX-20);
    const overlapY=Math.min(y,otherY)-Math.max(y-64,otherY-56);
    assert.ok(overlapX<=0||overlapY<=0,`${i}/${j} remain distinct`);
  }
});

test('a place is spread only when all its tasks are known, at most six, and never twice',()=>{
  assert.deepEqual(spread([place(3)],[item(1),item(2)]),[],'a partial place stays a place');
  assert.deepEqual(spread([place(7)],[1,2,3,4,5,6,7].map(n=>item(n))),[],'a crowded place stays a place');
  assert.deepEqual(spread([place(1)],[item(1)]),[]);
  assert.deepEqual(spread([place(2),{kind:'TASK',key:`task:${id(1)}`,point:P,taskId:id(1),taskCount:1}],[item(1),item(2)]),[]);
  assert.deepEqual(spread([{kind:'CLUSTER',key:'c',point:P,taskCount:2}],[item(1),item(2)]),[]);
  assert.deepEqual(spread([place(2)],[item(1),item(2,{lat:44.8,lng:20.4})]),[],'another point is another place');
  assert.equal(spread([place(6)],[1,2,3,4,5,6].map(n=>item(n))).length,6);
});

test('no private field and no moved coordinate reaches a spread pin',()=>{
  const text=JSON.stringify(spread([place(3)],[item(1),item(2),item(3)]));
  assert.doesNotMatch(text,/Privatna|tacnaAdresa/);
  for(const p of spread([place(3)],[item(1),item(2),item(3)]))assert.deepEqual(p.marker.point,P);
});

test('the map layer draws spread pins only from the spread zoom on, and a press selects the real task',()=>{
  const src=fs.readFileSync('src/ui/v2/discovery/DiscoveryV1ServerMarkerLayer.tsx','utf8');
  assert.match(src,/id="p6-place-far"[^>]*maxzoom=\{DISCOVERY_V1_SPREAD_ZOOM\}/);
  assert.match(src,/id="p6-place-spread"[^>]*minzoom=\{DISCOVERY_V1_SPREAD_ZOOM\}/);
  assert.match(src,/id="p6-pins"[^>]*\['!', \['has', 'spreadPlace'\]\], \['!', \['has', 'spreadTask'\]\]/);
  assert.match(src,/\.\.\.spread\.map\(pin => pin\.marker\)/,'spread tasks are in the press lookup');
  assert.match(src,/coordinates: \[pin\.marker\.point\.lng, pin\.marker\.point\.lat\]/,'geometry stays the public point');
});
