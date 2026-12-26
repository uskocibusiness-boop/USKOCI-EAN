import assert from 'node:assert/strict'
import test from 'node:test'
import * as navigation from '../../src/discovery/navigation.ts'
import { audienceSize, audienceThumb, listEndSpace, mapShortcutOpacity, pullDestination,
  quickLayout, settledLevel, startsOnGrip, tabOffset, tabSpace, toolbarSize } from '../../src/discovery/navigation.ts'
import { heights } from '../../src/discovery/results.ts'

test('the toolbar stacks for compact devices and large text, long filters remain bounded', () => {
  assert.equal(toolbarSize(320, 1).stacked, true)
  assert.equal(toolbarSize(360, 1).stacked, false)
  assert.equal(toolbarSize(390, 1.5).stacked, true)
  for (const width of [280, 320, 360, 390, 480, 768]) {
    assert.ok(toolbarSize(width, 1.5).chipLimit <= width - 60)
    assert.ok(toolbarSize(width, 1.5).chipLimit <= 360)
  }
})

test('a measured column leaves room for both the map and scrollable selection without changing the phone layout', () => {
  const { discoveryLayout } = navigation
  assert.equal(typeof discoveryLayout,'function')
  for (const width of [390, 539, 540, 552, 640, 779, 780, 960, 1280]) {
    for (const height of [216, 296, 336, 375, 576, 696, 820]) for (const scale of [1, 2]) {
      const bar = scale === 1 ? 95 : 104
      const top = (height - bar < 330 ? [56,63] : [105,128])[scale-1]
      const size = {width,height}
      const {pane,compact,peekHeight,mapTop,toolsWidth,overlay} = discoveryLayout(size,bar,top,false)
      assert.equal(!!pane,width>=780 || (compact && width>=540))
      assert.equal(pane,discoveryLayout(size,bar,0,false).pane)
      assert.equal(discoveryLayout(size,bar,top,true).pane,0)
      assert.ok(peekHeight >= 48 && peekHeight+top+bar <= height)
      if (pane) {
        assert.ok(pane>=280 && pane<=480)
        assert.ok(width-pane >= (width>=780 ? 420 : 260))
        assert.equal(mapTop,toolsWidth?0:top)
        assert.ok(height-bar-mapTop >= 112)
        assert.equal(overlay,false)
      } else if (!overlay) {
        assert.ok(height-bar-mapTop-peekHeight >= 48)
      }
    }
  }
  const phone = discoveryLayout({width:390,height:820},95,57,false)
  assert.equal(phone.compact,false)
  assert.equal(phone.peekHeight,820-95-57-125)
})

test('the column is fixed and a narrow low window has only a map and a full list', () => {
  assert.equal(settledLevel(0,[0],false),-1)
  for (const busy of [false,true]) {
    assert.equal(settledLevel(197,[197,56],busy), busy ? -1 : 0)
    assert.equal(settledLevel(56,[197,56],busy), busy ? -1 : 2)
    assert.equal(settledLevel(115,[197,56],busy),-1)
  }
  assert.equal(mapShortcutOpacity(quickLayout(56,0,56,0,false,52)),0)
  assert.equal(mapShortcutOpacity(quickLayout(56,0,56,40,false,52)),1)
  assert.equal(mapShortcutOpacity(quickLayout(56,0,197,40,false,52)),0)
})

test('very large Serbian labels keep whole words on narrow screens without widening the audience rail', () => {
  for (const [width,scale] of [[320,1], [320,1.3], [360,1.2], [390,1.55], [480,2]]) {
    assert.equal(toolbarSize(width,scale).rows,false)
  }
  for (const [width,scale] of [[280,1.2],[320,1.4],[360,1.7]]) {
    assert.equal(toolbarSize(width,scale).rows, true)
  }
  for (const width of [320,360]) {
    assert.equal(toolbarSize(width,2).rows,true)
    const {all,mine,radius}=audienceSize(width,2,3)
    assert.ok(all-14>=29*2 && mine-14>=65*2)
    assert.ok(all+mine+10<=width-42)
    assert.ok(radius*2>=19*2+8)
  }
  assert.deepEqual(audienceSize(320,1,3),{all:48,mine:83,radius:18})
})

test('a paused scroll never leaves a translucent map control or a dead button at the top', () => {
  for (const offset of [-1,0,.25,2,6,6.1,7,19,26,48,910,910,4,.25,0,125,0]) {
    for (const y of [56.9,57,57.9,58,58.5]) {
      const layout=quickLayout(105,48,y,offset,false,52)
      assert.equal(layout.joined,1)
      assert.equal(mapShortcutOpacity(layout),Number(offset>0))
    }
    for (const position of [59,61,86,104,311,564]) {
      assert.equal(mapShortcutOpacity(quickLayout(105,48,position,offset,false,52)),0)
    }
  }
})

test('the map count docks where the quick rail ends, preserving every card position and hit boundary', () => {
  assert.equal(listEndSpace,66)
  for(const [width,scale] of [[360,1],[390,1],[360,1.5],[390,1.6]]) {
    assert.equal(toolbarSize(width,scale).rows,false)
    for(const [rail,summary] of [[48,52],[56,65],[71.5,83.5]]) {
      const top=57+rail
      for(const y of [57,57.25,58.49,top,372]) for(const offset of
        [0,.25,rail-.25,rail,rail+.25,rail+summary,800,89,30,0]) {
        const old=quickLayout(top,rail,y,offset,false,summary)
        const frame=quickLayout(top,rail,y,offset,false,summary,true)
        assert.deepEqual(frame,{...old,summary:Math.max(0,old.summary)})
        const first=frame.list+rail+summary+5-offset
        assert.equal(first,old.list+rail+summary+5-offset)
        if(old.summary>=0)assert.ok(Math.abs(first-frame.summary-summary-5)<.001)
        assert.ok(startsOnGrip(frame.summary+.5,0,frame.summary,summary))
        assert.ok(!startsOnGrip(frame.summary+summary,0,frame.summary,summary))
        assert.deepEqual(quickLayout(top,rail,y,offset,true,summary,true),
          quickLayout(top,rail,y,offset,true,summary))
      }
    }
  }
})

test('quick rail meets the count continuously, parking cards immediately below it at every height', () => {
  for (const [height, fixed, rail, summary] of [[740, 57, 48, 52], [498, 88, 66, 80], [1000, 78, 72, 86]]) {
    const top = fixed + rail
    const [low, middle, high] = heights(height, top, summary, 70, 250, rail)
    assert.equal(height - high, fixed)
    assert.ok(height - middle > top)
    assert.equal(low, summary)
    for (let y = top; y >= fixed; y--) {
      const frame = quickLayout(top, rail, y, 0, false, summary)
      assert.equal(y + frame.summary, top)
      assert.equal(rail + frame.list, frame.summary)
    }
    for (const remote of [true, false]) for (const offset of [0, 1, 14, rail - 1, rail, rail + 1,
      rail + summary - 1, rail + summary, 450, rail + 12, rail, 2, 0]) {
      const frame = quickLayout(top, rail, remote ? -1 : fixed, offset, remote, summary)
      assert.equal(frame.summary, Math.max(-summary, rail - offset))
      assert.equal(frame.hidden, Math.min(offset, rail))
      assert.equal(frame.list, 0)
      if (offset <= rail) assert.equal(top - frame.hidden, fixed + frame.summary)
      if (offset <= rail + summary) assert.equal(fixed + rail + summary - offset, fixed + frame.summary + summary)
    }
  }
})

test('fractional display pixels cannot leave a seam between the modes and the fully raised list', () => {
  for (const scale of [1.5, 2.625, 2.75, 3, 3.5]) {
    const height = 1757 / scale, top = 297 / scale, rail = 125 / scale, summary = 137 / scale
    const [low, half, full] = heights(height, top, summary, 71, 235, rail)
    const y = height - full
    assert.equal(Math.round(y * scale), 172)
    assert.ok(Math.abs(height - low + summary - height) < .001)
    assert.equal(quickLayout(top, rail, y, 0, false, summary).joined, 1)
    assert.equal(quickLayout(top, rail, height - half, 0, false, summary).joined, 0)
    for (const offset of [0, 1, rail / 2, rail, rail + summary / 2, rail + summary, 1000]) {
      const frame = quickLayout(top, rail, y, offset, false, summary)
      assert.ok(Math.abs(y + frame.summary - Math.max(y - summary, top - offset)) < .001)
      assert.equal(frame.collapsed, offset >= rail)
    }
  }
})

test('lifting or lowering the sheet never separates the visible grip from the first card', () => {
  const fixed = 57, rail = 48, top = fixed + rail, summary = 52
  for (const y of [715, 372, top, 95.75, 69, fixed + 1.51, fixed + 1.5, fixed, fixed - .2]) {
    for (const offset of [0, 3.25, 24, 47.75, 48, 50, 88, 100, 133, 99, 42, 1, 0]) {
      const frame = quickLayout(top, rail, y, offset, false, summary)
      const countEnd = frame.summary + summary
      const cardTop = frame.list + rail + summary + 5 - offset
      assert.ok(countEnd >= 0)
      if (countEnd > 0) assert.ok(Math.abs(cardTop - countEnd - 5) < .001)
      else assert.ok(cardTop <= 5)
      assert.equal(startsOnGrip(Math.max(0,cardTop), 0, frame.summary, summary), false)
    }
  }
})

test('only actual pull past the top counts, with a fast or deep pull reaching the map', () => {
  const stops = [680, 347, 57]
  assert.equal(pullDestination(57, 57, 2800, stops), 57)
  assert.equal(pullDestination(57, 65, 1400, stops), 57)
  assert.equal(pullDestination(57, 93, 130, stops), 347)
  assert.equal(pullDestination(57, 93, 1200, stops), 680)
  assert.equal(pullDestination(57, 352, 50, stops), 680)
  assert.equal(pullDestination(57, 170, -520, stops), 57)
  assert.equal(pullDestination(347, 405, 1050, stops), undefined)
  assert.equal(pullDestination(57, 93, 240, []), undefined)
})

test('only the visible part of the moving grip owns a drag, cards pass only the excess pull', () => {
  const stops = [680, 347, 57]
  for (const offset of [0, 12, 48, 69, 99, 100, 385, 900, 95, 48, 0]) {
    const barY = quickLayout(105, 48, 57, offset, false, 52).summary
    for (const firstDelta of [-8, 0, 13]) {
      const visibleStart = Math.max(0, barY)
      assert.equal(startsOnGrip(visibleStart + firstDelta, firstDelta, barY, 52), offset < 100)
      assert.ok(!startsOnGrip(barY + 52 + firstDelta, firstDelta, barY, 52))
    }
    const end = (dy: number, speed: number, grip = false) =>
      pullDestination(57, 57 + Math.max(0, dy - (grip ? 0 : offset)), speed, stops)
    assert.equal(end(offset, 1200), 57)
    assert.equal(end(offset + 15, 0), 57)
    assert.equal(end(offset + 35, 130), 347)
    assert.equal(end(offset + 85, 1500), 680)
    if (offset < 100) assert.equal(end(75, 150, true), 347)
  }
})

test('the navigation follows the moving edge on compact, regular and enlarged layouts', () => {
  for (const [height, top, summary, inset, nav] of [
    [752, 124, 72, 24, 95], [550, 168, 105, 0, 80], [412, 179, 96, 36, 122], [872, 189, 126, 24, 131],
  ]) {
    const { safe, bar, extra } = tabSpace(inset, nav)
    assert.equal(bar, safe + extra)
    const sheet = height - safe
    const [low, split, full] = heights(sheet, top, summary)
    const floor = sheet - low
    const half = sheet - split
    const topEdge = sheet - full
    assert.equal(floor + summary + safe, height)
    assert.equal(topEdge, top)
    assert.equal(topEdge + (full - extra) + bar, height)
    const at = (y: number) => tabOffset(y, floor, half, bar)
    assert.equal(at(floor), 1)
    assert.equal(at(floor + 10), 1)
    assert.equal(at(half), 0)
    assert.equal(at(topEdge), 0)
    assert.equal(at(floor - Math.min(bar, floor - half) / 2), .5)
    for (let y = half; y < floor; y++) assert.ok(at(y) <= at(y + 1))
  }
})

test('the audience pill stays inside its track in both directions without moving the labels or tap targets',()=>{
  for (const width of [280,320,360,390,768]) for (const scale of [1,1.4,2]) for (const chars of [3,4,8]) {
    const {all,mine} = audienceSize(width,scale,chars)
    assert.ok(all>=48 && mine>=48 && all+mine+10<=width-42)
    assert.deepEqual(audienceThumb(all,mine,0),{offset:0,width:all})
    assert.deepEqual(audienceThumb(all,mine,1),{offset:all,width:mine})
    for (const value of [0,.25,.63,.31,.83,1,.5,0]) {
      const thumb = audienceThumb(all,mine,value)
      assert.ok(thumb.offset>=0 && thumb.width>=48 && thumb.offset+thumb.width<=all+mine)
      assert.equal(thumb.offset-all*value,0)
    }
    if (width>=320 && scale<=1.4) {
      assert.ok(mine-14>=65*scale)
      assert.ok(all-14>=(chars===3?29:chars===4?43:65)*scale)
    }
  }
})

test('a pan clamped exactly at either endpoint reports the visible level even without a trailing animation', () => {
  const stops = [845.25,476.5,56.75]
  for (const pos of stops) assert.equal(settledLevel(pos,stops,true),-1)
  assert.equal(settledLevel(56.75,stops,false),2)
  assert.equal(settledLevel(56.76,stops,false),2)
  assert.equal(settledLevel(57.9,stops,false),2)
  assert.equal(settledLevel(58.5,stops,false),-1)
  assert.equal(settledLevel(476.5,stops,false),1)
  assert.equal(settledLevel(845.25,stops,false),0)
  assert.equal(settledLevel(321,stops,false),-1)
  assert.equal(settledLevel(0,undefined,false),-1)
  assert.equal(settledLevel(0,[0,0,0],false),-1)
  assert.equal(settledLevel(.00582,[.00582,.00582,.00582],false),-1)
  const short=[360,360,58]
  assert.equal(settledLevel(360,short,false),0)
  assert.equal(settledLevel(58,short,false),2)
  assert.equal(settledLevel(207,short,false),-1)
  assert.equal(settledLevel(58,short,true),-1)
  assert.equal(pullDestination(58,109,170,short),undefined)
  const frame=quickLayout(104.75,48,56.75,202,false,52)
  assert.equal(mapShortcutOpacity(frame),1)
  assert.equal(mapShortcutOpacity(quickLayout(104.75,48,56.75,0,false,52)),0)
})
