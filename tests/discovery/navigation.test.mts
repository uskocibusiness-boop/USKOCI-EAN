import assert from 'node:assert/strict'
import test from 'node:test'
import { tabOffset, tabSpace, toolbarSize } from '../../src/discovery/navigation.ts'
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
