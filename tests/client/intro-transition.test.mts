import assert from 'node:assert/strict'
import test from 'node:test'
import { introDestination } from '../../src/entry/launch-policy.ts'
import { INTRO_COVER_END, INTRO_DURATION, INTRO_REVEAL_END, aimIntro, canAimIntro,
  introArrival, introCoverOpacity, introPhase, introRevealStyle, placementTime, winkScale } from '../../src/entry/timeline.ts'

const parts = ['title','choices','actions'] as const
const complete = { opacity: 1, transform: [{ translateY: 0 }] }

test('the measured welcome logo hands over at rest without blending two logos through white', () => {
  for (const [width,height,logo] of [[280,568,126],[360,740,238],[390,844,257],[812,380,130]]) {
    const target = {left:(width-logo)/2,top:height<480 ? 6 : 90,width:logo}
    const start = {end:introDestination(width,height,{x:0,y:0},null)}
    const aimed = aimIntro(3660,width,height,start,target)
    for (const hz of [60,90,120]) {
      const dt = 1000/hz
      let swaps = 0, previous = 1
      for (let i=0;i*dt<=INTRO_REVEAL_END;i++) {
        const ms=i*dt
        const alpha=introCoverOpacity(ms,true)
        assert.ok(alpha===1 || alpha===0)
        assert.equal(alpha+(1-alpha)**2,1)
        if (alpha!==previous) {
          swaps++
          const pose=introArrival(placementTime(ms-dt),width,height,aimed)
          assert.ok(Math.abs(pose.x-target.left)<.5 && Math.abs(pose.y-target.top)<.5)
          assert.ok(Math.abs(pose.scale*2322-target.width)<.5)
          assert.equal(pose.opacity,1)
        }
        previous=alpha
      }
      assert.equal(swaps,1)
    }
  }
})

test('the welcome content rises only after the logo lands, once per group on the same clock', () => {
  assert.equal(introPhase(INTRO_DURATION-1,true),'covered')
  assert.equal(introPhase(INTRO_DURATION,true),'reveal')
  assert.equal(introPhase(INTRO_COVER_END,true),'reveal')
  assert.equal(introPhase(INTRO_REVEAL_END-1,true),'reveal')
  assert.equal(introPhase(INTRO_REVEAL_END,true),'done')
  for (const [index,part] of parts.entries()) {
    const start=INTRO_DURATION+[30,100,170][index]
    let previous=0
    for(let ms=0;ms<=INTRO_REVEAL_END;ms+=5) {
      const {opacity,transform}=introRevealStyle(ms,part)
      assert.ok(opacity>=previous && opacity<=1)
      assert.equal(opacity===0,ms<=start)
      assert.equal(transform[0].translateY,12*(1-opacity))
      previous=opacity
    }
    assert.deepEqual(introRevealStyle(INTRO_REVEAL_END,part),complete)
  }
})

test('skips, reduced motion, disabled groups and later visits always get the final pose', () => {
  for (const part of parts) {
    assert.deepEqual(introRevealStyle(null,part),complete)
    assert.deepEqual(introRevealStyle(INTRO_REVEAL_END+500,part),complete)
  }
})

test('an unmeasured or signed-in route has no extra wait and late targets cannot restart the reveal', () => {
  assert.equal(canAimIntro(3660),true)
  assert.equal(canAimIntro(3661),false)
  const fallback={end:introDestination(360,740,{x:0,y:0},null)}
  assert.equal(aimIntro(3661,360,740,fallback,{left:60,top:80,width:240}),fallback)
  assert.equal(introPhase(INTRO_DURATION,false),'covered')
  assert.ok(introCoverOpacity(INTRO_DURATION+70,false)>0 && introCoverOpacity(INTRO_DURATION+70,false)<1)
  assert.equal(introPhase(INTRO_COVER_END,false),'done')
  assert.equal(introCoverOpacity(INTRO_COVER_END,false),0)
})

test('the R53 50 ms wink hold does not reappear during the handoff changes', () => {
  for(let ms=1970;ms<2000;ms++) assert.ok(winkScale(ms)>winkScale(ms+1))
  for(let ms=2000;ms<2020;ms++) assert.ok(winkScale(ms)<winkScale(ms+1))
  assert.equal(winkScale(2000),.25)
  assert.equal(winkScale(2180),1)
})
