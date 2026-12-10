'use strict';
// WI-53 / O-03 (owner, 05.12.2026): variant C — the Zadaci tab draws ListChecks; choosing a tab only turns it green, with no
// heavier line and no pop, so the visible size never changes.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const read = f => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');

test('Zadaci tab uses the ListChecks symbol; the map keeps MapTrifold', () => {
  const glyph = read('src/ui/system/Glyph.tsx'), tab = read('src/ui/system/TabBarItem.tsx');
  assert.match(glyph, /\btasks: ListChecks\b/);
  assert.match(glyph, /\bmap: MapTrifold\b/);
  assert.match(tab, /map: 'tasks'/);
  assert.match(tab, /home: 'home'.*agreements: 'agreements', chat: 'messages'/);
});

test('a chosen tab only changes colour: no pop, no bold, same drawing in both states', () => {
  const tab = read('src/ui/system/TabBarItem.tsx');
  const glyph = tab.slice(tab.indexOf('export function TabGlyph'), tab.indexOf('export function TabLabel'));
  assert.doesNotMatch(tab, /TAB_POP/);
  assert.doesNotMatch(glyph, /scale|strong|Animated|weight/);
  assert.match(glyph, /tone=\{selected \? 'green' : 'muted'\}/);
  const label = tab.slice(tab.indexOf('export function TabLabel'));
  assert.doesNotMatch(label.slice(0, label.indexOf('</T>')), /fontWeight|bold|Strong/);
});
