'use strict';
// WI-52 / FA-106: when the offers were read against another revision of the task than the one on screen, the screen shows its
// stale-review state instead of the offer, so neither a tap nor a notification's target may open that offer or mark it viewed.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const route = fs.readFileSync(path.join(__dirname, '..', 'src/app/(app)/potrebe/[id]/kandidati.tsx'), 'utf8');
const body = name => { const start = route.indexOf(name); assert.ok(start >= 0, name); return route.slice(start, start + 1400); };

test('FA-106: openOffer admits only an offer read against the task revision on screen, before it marks anything', () => {
  const open = body('const openOffer = (k: KandidatProjekcija) => {');
  const guard = open.indexOf('k.potrebaRevizija !== data.need.revizija) return;');
  const viewed = open.indexOf('markViewed(k)');
  assert.ok(guard > 0 && viewed > guard, 'the revision guard precedes the viewed write');
  assert.ok(open.indexOf('setOpened(') > guard, 'the revision guard precedes opening');
});

test('FA-106: a notification target waits for one coherent snapshot and is not consumed meanwhile', () => {
  const derived = body('const autoCandidate = focusId');
  assert.ok(derived.includes('!session.targetHandled') && derived.includes('shownRows.every(row => row.potrebaRevizija === data.need!.revizija)'));
  assert.ok(derived.includes("row.stanje !== 'WITHDRAWN'"));
});
