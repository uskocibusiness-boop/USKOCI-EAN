import assert from 'node:assert/strict'
import test from 'node:test'
import { reviewVoice, voiceGesture } from '../../src/dictation/gesture.ts'
import type { Phase, Session } from '../../src/dictation/session.ts'

function session(phase: Phase) {
  const stops: (boolean|undefined)[] = []
  const current: Session = {
    phase: () => phase, stop: now => stops.push(now),
    cancel: () => assert.fail('unexpected cancellation'), begin: async () => {},
  }
  return { current, stops }
}

test('an explicit stop only requests an editable draft, including confirmed and partial text', () => {
  for (const phase of ['capture','device','confirmed','partial'] as const) {
    const {current,stops} = session(phase)
    reviewVoice(current,phase,true)
    assert.deepEqual(stops,[false])
  }
})

test('preparing the microphone, a missing permission and waiting for a transcript have no stop action', () => {
  for (const phase of ['permission','speechPermission','checking','starting','waiting','device',
    'denied','speechDenied','unavailable','connection','incomplete'] as const) {
    const {current,stops} = session(phase)
    reviewVoice(current,phase,false)
    assert.deepEqual(stops,[])
  }
})

test('late events cannot confirm a changed transcript or a closed session', () => {
  const {current,stops} = session('partial')
  reviewVoice(current,'capture',true)
  reviewVoice(null,'partial',true)
  assert.deepEqual(stops,[])
})

const point=(at:number,x=100,y=200,id=1)=>({at,x,y,id})

test('short first press latches, the next real release sends once, even if held',()=>{
  for (const delay of [40,399]) {
    const g=voiceGesture()
    const {current,stops}=session('capture')
    g.press(current,point(0),true,true)
    g.release(point(delay),0,true,true)
    assert.deepEqual(stops,[])
    g.press(current,point(500),true,true)
    assert.deepEqual(stops,[])
    g.release(point(1000),0,true,true)
    g.release(point(1000),0,true,true)
    assert.deepEqual(stops,[true])
  }
})

test('400 ms starts hold mode, including native final arriving during a pause',()=>{
  for (const p of ['device','capture','confirmed'] as const) {
    const {current,stops}=session(p)
    const g=voiceGesture()
    g.press(current,point(41),true,true)
    g.move(point(80,108,209),1)
    g.release(point(441,108,209),0,true,true)
    assert.deepEqual(stops,[true])
  }
})

test('no implicit send for accessible, held review, photo or changed eligibility',()=>{
  for (const mode of ['switch','before','after','tap-and-review','blocked-second-touch']) {
    const {current,stops}=session('capture')
    const g=voiceGesture()
    if (mode==='switch') {
      g.accessible(current,true)
      g.accessible(current,true)
    } else {
      g.press(current,point(1),true,mode!=='before')
      if(mode==='tap-and-review'){
        g.release(point(5),0,true,true)
        g.accessible(current,true)
      } else if(mode==='blocked-second-touch'){
        g.release(point(30),0,true,true)
        g.press(current,point(505),true,false)
        g.release(point(600),0,true,true)
      } else g.release(point(600),0,true,mode!=='after')
    }
    assert.deepEqual(stops,[false],mode)
  }
})

test('a sustained press released before readiness aborts instead of opening the microphone later',()=>{
  for (const p of ['checking','permission','speechPermission','starting','device','partial'] as const) {
    for (const second of [false,true]){
      const {current,stops}=session(p)
      let canceled=0
      current.cancel=()=>{canceled++}
      const g=voiceGesture()
      g.press(current,point(2),false,true)
      if(second){
        g.release(point(52),0,false,true)
        g.press(current,point(102),false,true)
      }
      g.release(point(650),0,false,true)
      assert.equal(canceled,1)
      assert.deepEqual(stops,[])
    }
  }
})

test('dragging away, responder loss or changing contacts never finish a take',()=>{
  for (const action of ['slide','side','outside','multi','other','termination','invalid','extra']) {
    const {current,stops}=session('capture')
    let canceled=0
    current.cancel=()=>{canceled++}
    const g=voiceGesture()
    g.press(current,point(10),true,true)
    if (action==='slide')g.move(point(150,100,95),1)
    if (action==='side')g.move(point(150,205),1)
    if (action==='outside')g.release(point(700,100,301),0,true,true)
    if (action==='multi')g.move(point(150),2)
    if (action==='other')g.move(point(150,100,200,2),1)
    if (action==='termination')g.cancel()
    if (action==='invalid')g.move(point(150,NaN),1)
    if (action==='extra')g.release(point(150),1,true,true)
    g.release(point(710),0,true,true)
    assert.deepEqual(stops,[],action)
    assert.equal(canceled,1,action)
  }
})

test('outdated lift cannot complete another take that happens to reuse the pointer',()=>{
  const g=voiceGesture()
  const old=session('capture'),active=session('capture')
  g.press(old.current,point(140),true,true)
  g.reset()
  g.press(active.current,point(950),true,true)
  g.release(point(609),0,true,true)
  assert.deepEqual(old.stops,[])
  assert.deepEqual(active.stops,[])
  g.release(point(1490),0,true,true)
  assert.deepEqual(active.stops,[true])
})
