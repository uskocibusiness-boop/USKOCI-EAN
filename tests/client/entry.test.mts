import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { entryLayout } from '../../src/entry/layout.ts'
import { introAccountInterrupted, introDestination } from '../../src/entry/launch-policy.ts'
import { INTRO_ORDER, INTRO_DURATION, INTRO_COVER_END, artworkTime, introArtwork, introCoverOpacity,
  introFrame, introPlacement, placementTime, winkScale } from '../../src/entry/timeline.ts'

test('the original eleven R53 layers enter, join, smile, wink and resolve to one wordmark', () => {
  // Ordered fingerprint of the original R53 website layers, not screen captures.
  const hash = createHash('sha256')
  for (const layer of INTRO_ORDER)
    hash.update(readFileSync(new URL('../../assets/brand/intro/'+layer+'.webp',import.meta.url)))
  assert.equal(hash.digest('hex'),'34e942e0bc6a17c42fd59a3c40cdebd046bae15b22479564bc9310e7a8b64cf0')
  const at = (time:number) => introFrame(time,390,844,{left:66,top:90,width:258})
  assert.equal(at(0).layers['green-head'].opacity,0)
  assert.ok(at(210).layers['green-head'].tx < 0)
  assert.ok(at(210).layers['orange-head'].tx > 0)
  assert.equal(at(460).joined,0)
  assert.equal(at(1150).joined,1)
  assert.equal(at(1450).smile,0)
  assert.equal(at(1800).smile,1)
  assert.equal(at(2000).layers['green-head'].sy,.25)
  assert.equal(at(2000).layers['orange-head'].sy,1)
  assert.equal(at(2180).layers['green-head'].sy,1)
  assert.equal(at(3030).layers.full.opacity,1)
  assert.equal(at(3030).layers.joined.opacity,0)
})

test('the intro stays opaque until all four edges match the persistent entry logo', () => {
  for (const [width,height] of [[320,568],[360,640],[390,844],[430,932],[800,360],[800,1150]]) {
    const {logo,margin} = entryLayout(width,height,1)
    assert.equal(entryLayout(width,height,1.7).logo,logo)
    assert.ok(logo <= width - margin*2)
    const x = (width-logo)/2
    const target = introDestination(width,height,{x:5,y:9},{left:x+5,top:94,width:logo})
    const near = (a:number,b:number) => assert.ok(Math.abs(a-b)<1e-6)
    let previous = 1
    for (let ms=0;ms<=INTRO_COVER_END;ms+=5) {
      const opacity = introCoverOpacity(ms)
      assert.ok(opacity <= previous && opacity>=0)
      previous = opacity
      if (ms <= INTRO_DURATION) { assert.equal(opacity,1); continue }
      const frame = introFrame(ms,width,height,target)
      near(frame.x,x)
      near(frame.y,85)
      near(frame.x+2322*frame.scale,x+logo)
      near(frame.y+724*frame.scale,85+logo*724/2322)
    }
    assert.equal(introCoverOpacity(INTRO_COVER_END),0)
  }
})

test('the wink immediately reverses at the minimum without moving or repainting its siblings', () => {
  const target = {left:71,top:95,width:248}
  assert.equal(winkScale(1880),1)
  assert.equal(winkScale(2000),.25)
  assert.equal(winkScale(2180),1)
  // The old minimum was held from 1970 through 2020 ms.
  assert.ok(winkScale(1970)>winkScale(1999))
  assert.ok(winkScale(2001)<winkScale(2020))
  for (const hz of [60,90,120]) {
    const step = 1000/hz
    for (let i=0;i*step<550;i++) {
      const ms = 1800+i*step
      assert.equal(artworkTime(ms),1800)
      if (ms >= 1880 && ms + step <= 2000) assert.ok(winkScale(ms) > winkScale(ms+step))
      if (ms >= 2000 && ms + step <= 2180) assert.ok(winkScale(ms) < winkScale(ms+step))
      const isolated = introFrame(artworkTime(ms),390,844,target)
      isolated.layers['green-head'].sy = winkScale(ms)
      assert.deepEqual(isolated,introFrame(ms,390,844,target))
    }
  }
})

test('bad measurements stay centered and a changed account always retires the cover', () => {
  const center = introDestination(375,800,{x:0,y:0},null)
  for (const invalid of [{left:-80,top:0,width:200},{left:0,top:NaN,width:200},{left:0,top:5,width:0}])
    assert.deepEqual(introDestination(375,800,{x:0,y:0},invalid),center)
  assert.equal(introAccountInterrupted(null,true,null),false)
  assert.equal(introAccountInterrupted({value:null},true,null),false)
  assert.equal(introAccountInterrupted({value:null},true,'signed-in'),true)
  assert.equal(introAccountInterrupted({value:'signed-in'},false,null),true)
})

test('signup reserves a separate action only with enough room and never relocates the brand',()=>{
  const ordinary=entryLayout(360,740,1)
  assert.equal(ordinary.dockSignup,true)
  for (const layout of [entryLayout(360,420,1),entryLayout(360,740,1.6)]) {
    assert.equal(layout.dockSignup,false)
    assert.equal(layout.logo,ordinary.logo)
    assert.equal(layout.space,ordinary.space)
  }
  assert.equal(entryLayout(812,380,1).dockSignup,false)
  assert.equal(entryLayout(300,620,1).dockSignup,false)
})

test('isolated artwork, wink and placement clocks match every full frame through the handoff',()=>{
  const target={left:61,top:62,width:238}
  for (const hz of [60,90,120]) {
    const step=1000/hz
    for (let i=0;i*step<=INTRO_COVER_END;++i) {
      const ms=i*step
      const art=introArtwork(artworkTime(ms),360)
      if (ms<3030) art.layers['green-head'].sy=winkScale(ms)
      const position=introPlacement(placementTime(ms),360,740,target)
      assert.deepEqual({...position,...art,done:ms>=INTRO_DURATION},introFrame(ms,360,740,target))
      if (ms>=3030) assert.equal(artworkTime(ms),3030)
      if (ms<=2350) assert.equal(placementTime(ms),2350)
      if (ms>=4020) assert.equal(placementTime(ms),4020)
    }
  }
})
