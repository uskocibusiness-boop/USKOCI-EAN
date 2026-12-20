import assert from 'node:assert/strict'
import test from 'node:test'
import { releaseSheet, sheetDuration, sheetStep } from '../../src/ui/sheet-motion.ts'

test('a full slide travels the measured surface including padding on short and tall screens', () => {
  for (const height of [96, 137.25, 246, 344, 700, 990]) {
    assert.equal(sheetStep(1, -height, height), 0)
    assert.equal(sheetStep(0, height, height), 1)
    assert.equal(sheetStep(0, height / 2, height), .5)
    assert.equal(sheetStep(.5, height * 3, height), 1)
    assert.equal(sheetStep(.5, -height * 3, height), 0)
    assert.ok(Math.abs(sheetStep(0, 43, height) * height - 43) < 1e-7)
  }
})

test('a re-grab continues from the current position and either edge reverses immediately', () => {
  const duringEntrance = sheetStep(.75, 0, 400)
  assert.equal(duringEntrance, .75)
  assert.equal(sheetStep(duringEntrance, -100, 400), .5)
  assert.equal(sheetStep(.5, 50, 400), .625)
  const atTop = sheetStep(.2, -500, 400)
  assert.equal(sheetStep(atTop, 4, 400), .01)
  const atBottom = sheetStep(.7, 500, 400)
  assert.equal(sheetStep(atBottom, -4, 400), .99)
  assert.equal(sheetStep(.5, NaN, 400), .5)
  assert.equal(sheetStep(.5, 50, 0), .5)
})

test('interruptions, upward flicks and small downward adjustments never dismiss the sheet', () => {
  for (const height of [160, 420, 880]) {
    assert.equal(releaseSheet(height, .9, height * .9, 1400, true), false)
    assert.equal(releaseSheet(height, .8, height * .8, -240, false), false)
    assert.equal(releaseSheet(height, .93, 16, 600, false), false)
    assert.equal(releaseSheet(height, .8, -30, 0, false), false)
    assert.equal(releaseSheet(height, .8, 90, NaN, false), false)
    assert.equal(releaseSheet(height, .9, 18, 2000, false), false)
  }
})

test('a deliberate short flick or sustained pull works at each size, with less motion left after a drag', () => {
  for (const height of [128, 190, 400, 610, 1100]) {
    assert.equal(releaseSheet(height, .6, height * .6, 0, false), true)
    assert.equal(releaseSheet(height, 31 / height, 38, 1050, false), true)
    assert.equal(releaseSheet(height, 31 / height, 38, 45, false), false)
    assert.ok(sheetDuration(height, false) <= 280)
    assert.ok(sheetDuration(height, true) < sheetDuration(height, false))
    assert.ok(sheetDuration(height, true, .5) < sheetDuration(height, true))
    assert.ok(sheetDuration(height, true, .5, 890) <= sheetDuration(height, true, .5))
    assert.equal(sheetDuration(height, true, 1), 0)
  }
})
