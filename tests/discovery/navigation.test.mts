import assert from 'node:assert/strict'
import test from 'node:test'
import { audienceSize, audienceThumb, pullDestination, quickLayout, startsOnGrip, tabOffset, tabSpace, toolbarSize } from '../../src/discovery/navigation.ts'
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

test('quick rail meets the count continuously, parking cards immediately below it at every height', () => {
  for (const [height, fixed, rail, summary] of [[740, 57, 48, 52], [498, 88, 66, 80], [1000, 78, 72, 86]]) {
    const top = fixed + rail
    const [low, middle, high] = heights(height, top, summary, 70, 250, rail)
    assert.equal(height - high, fixed)
    assert.ok(height - middle > top)
    assert.equal(low, summary)
    for (let y = top; y >= fixed; y--) {
      const frame = quickLayout(top, rail, y, 0, false)
      assert.equal(y + frame.summary, top)
      assert.equal(rail + frame.list, frame.summary)
    }
    for (const remote of [true, false]) for (const offset of [0, 1, 14, rail - 1, rail, 450, 2, 0]) {
      const frame = quickLayout(top, rail, remote ? -1 : fixed, offset, remote)
      assert.equal(top - frame.hidden, fixed + frame.summary)
      assert.equal(frame.hidden, Math.min(offset, rail))
      assert.equal(frame.list, 0)
      if (offset <= rail) assert.equal(fixed + rail + summary - offset, fixed + frame.summary + summary)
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
    assert.equal(quickLayout(top, rail, y, 0, false).joined, 1)
    assert.equal(quickLayout(top, rail, height - half, 0, false).joined, 0)
    for (const offset of [0, 1, rail / 2, rail, 1000]) {
      const frame = quickLayout(top, rail, y, offset, false)
      assert.ok(Math.abs(y + frame.summary - (top - frame.hidden)) < .001)
      assert.equal(frame.collapsed, offset >= rail)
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

test('the sticky grip owns its drag at any depth, cards only pass the excess pull to the sheet', () => {
  const stops = [680, 347, 57]
  for (const offset of [0, 12, 48, 385, 900]) {
    const barY = quickLayout(105, 48, 57, offset, false).summary
    for (const firstDelta of [-8, 0, 13]) {
      assert.ok(startsOnGrip(barY + 34 + firstDelta, firstDelta, barY, 52))
      assert.ok(!startsOnGrip(barY + 52 + firstDelta, firstDelta, barY, 52))
    }
    const end = (dy: number, speed: number, grip = false) =>
      pullDestination(57, 57 + Math.max(0, dy - (grip ? 0 : offset)), speed, stops)
    assert.equal(end(offset, 1200), 57)
    assert.equal(end(offset + 15, 0), 57)
    assert.equal(end(offset + 35, 130), 347)
    assert.equal(end(offset + 85, 1500), 680)
    assert.equal(end(75, 150, true), 347)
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
