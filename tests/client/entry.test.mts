import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { entryLayout } from '../../src/entry/layout.ts'
import { introAccountInterrupted, introDestination } from '../../src/entry/launch-policy.ts'
import { INTRO_ORDER, INTRO_DURATION, INTRO_COVER_END, aimIntro, artworkTime, introArrival, introArtwork, introCoverOpacity,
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

test('authenticated header can arrive during the flight without jumping or extending the intro', () => {
  for (const [w,h] of [[320,600],[360,740],[390,844],[820,1180]]) {
    const from={end:introDestination(w,h,{x:0,y:0},null)}
    const home={left:20,top:47,width:120}
    for(const ms of [0,1880,2100,3120,3121,3345,3500,3660]) {
      const before=introArrival(ms,w,h,from)
      const updated=aimIntro(ms,w,h,from,home)
      assert.deepEqual(introArrival(ms,w,h,updated),before)
      assert.equal(aimIntro(ms+1,w,h,updated,{...home}),updated)
      let y=introArrival(Math.max(ms,3120),w,h,updated).y
      for (let t=Math.max(ms,3120); t<=4020; t+=5) {
        const frame=introArrival(t,w,h,updated)
        assert.ok(frame.y<=y+1e-6 && frame.y>=home.top-1e-6)
        y=frame.y
        if (ms<=3120) assert.deepEqual(frame,{...introPlacement(t,w,h,home),opacity:1})
      }
      const arrived=introArrival(4020,w,h,updated)
      assert.ok(Math.abs(arrived.y-home.top)<1e-6 && Math.abs(arrived.x-home.left)<1e-6)
      assert.ok(Math.abs(arrived.scale*2322-home.width)<1e-6)
      assert.equal(arrived.opacity,1)
    }
  }
})

test('layout corrections start from the displayed position and last-frame measurements cannot snap a mark', () => {
  const fallback={end:introDestination(360,740,{x:0,y:0},null)}
  const home={left:20,top:32,width:120}
  const start=aimIntro(3000,360,740,fallback,home)
  const moved=aimIntro(3400,360,740,start,{...home,top:58})
  assert.deepEqual(introArrival(3400,360,740,start),introArrival(3400,360,740,moved))
  assert.ok(Math.abs(introArrival(4020,360,740,moved).y-58)<1e-6)
  let opacity=1
  for (let t=3661;t<=INTRO_COVER_END;t++) {
    assert.equal(aimIntro(t,360,740,fallback,home),fallback)
    const frame=introArrival(t,360,740,fallback)
    assert.ok(frame.opacity<=opacity)
    if (introCoverOpacity(t)<1) assert.equal(frame.opacity,0)
    opacity=frame.opacity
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

test('the entry screen keeps the two illustrations together across phone sizes',()=>{
  for (const [width,height] of [[274,578],[300,620],[320,568],[354,720],[360,760],[390,844],[430,932],[812,380],[1024,1200]]) {
    const layout=entryLayout(width,height,1)
    assert.equal(layout.stacked,false)
    const content=Math.min(width,470)-2*layout.margin
    assert.ok(2*layout.artwork+12<=content)
    assert.ok(layout.artwork>=50 && layout.artwork<=140)
    assert.ok(layout.slogan>=25 && layout.slogan<=36)
    assert.equal(entryLayout(width,height,1.6).stacked,true)
    assert.equal(entryLayout(width,height,1.6).logo,layout.logo)
  }
  assert.ok(entryLayout(390,844,1).artwork>entryLayout(360,640,1).artwork)
  assert.ok(entryLayout(390,844,1).slogan>entryLayout(320,640,1).slogan)
  assert.ok(entryLayout(390,844,1).slogan>=30)
  const phone=entryLayout(360,760,1)
  assert.ok(phone.logo>=220 && phone.logo<=230)
  assert.equal(phone.slogan,30)
  assert.ok(phone.leading>=36 && phone.leading<=39)
  assert.equal(phone.artwork,130)
  assert.ok(entryLayout(274,578,1).artwork>=74)
  assert.ok(entryLayout(411,923,1).space<=18)
  assert.ok(phone.choicesWidth>=phone.artwork*2+12)
  assert.equal(entryLayout(344,720,1).dockSignup,false)
})

test('normal text fits a short portrait with safe insets and a configured sign-in provider',()=>{
  for(const [w,h,chrome] of [[274,578,102],[320,568,72],[360,640,90],[390,845,100],[412,923,114]]) {
    const {space,logo,artwork,leading,gap,compact}=entryLayout(w,h,1)
    const branding=space+Math.ceil(logo*724/2322)
    const intro=2*leading+gap+artwork+6+2*(compact?20:22)
    const actions=compact?2*48+2*6+18+6+48:2*53+2*8+4+21+12+56
    assert.ok(branding+intro+actions+30<=h-chrome,'portrait '+w+'×'+h)
  }
})
