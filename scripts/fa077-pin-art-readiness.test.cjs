'use strict';
// WI-52 / FA-077: the drag of the location pin waited for a hidden, unrelated image, and that image's failure failed the whole map.
// Drag readiness now follows the pin art the person sees; its failure only withholds the drag (a tap still chooses), never the map.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'src/ui/location/ResolvedPinMap.tsx'), 'utf8');

test('FA-077: no hidden art gates the pin', () => {
  assert.doesNotMatch(source, /resolved-location-pin\.png/);
  assert.doesNotMatch(source, /hiddenImage/);
});

test('FA-077: an image failure never fails the map', () => {
  for (const handler of source.match(/onError=\{[^\n]*\}/g) ?? []) assert.doesNotMatch(handler, /mark\('failed'\)/, handler);
});

test('FA-077: drag readiness is the visible pin art, reported by ModernMapPin', () => {
  assert.match(source, /<ModernMapPin[^>]*onLoad=\{\(\) => \{ if \(owns\(\)\) setPinArt\(true\); \}\}/);
  assert.match(source, /const canDrag = \(\) => [^;]*pinArt/);
  assert.match(source, /source=\{spec\.source\}[\s\S]{0,160}onLoad=\{onLoad\}[\s\S]{0,40}onError=\{onError\}/);
});

test('FA-077: the instruction speaks with Vi', () => {
  assert.match(source, /prevucite oznaku/);
  assert.doesNotMatch(source, /prevuci oznaku/);
});
