'use strict';
// WI-16 (Dopuna 10 t.29): after a pin move the review says when the title or description still names the replaced place.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createHarness } = require('./ux-component-harness.cjs');
const { stalePlaceMention } = createHarness({}).load('src/ui/location/publicPlaceCheck.ts');
const before = { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Grbavica' } };
const after = { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Novo naselje' } };

test('the replaced neighbourhood still in the text is named with the new place', () => {
  assert.deepEqual(stalePlaceMention(before, after, 'Krečenje stana na Grbavici? Ne: Krečenje stana, Grbavica.'),
    { old: 'Grbavica', now: 'Novo naselje, Novi Sad' });
});
test('whole words only, nothing when the text no longer names it or already names the new place', () => {
  assert.equal(stalePlaceMention(before, after, 'Krečenje stana u Grbavicama'), null);
  assert.equal(stalePlaceMention(before, after, 'Krečenje stana u Novom Sadu'), null);
  assert.equal(stalePlaceMention(before, after, 'Novo naselje, nekad Grbavica'), null);
  assert.equal(stalePlaceMention(before, before, 'Grbavica'), null);
});
test('a changed city is found; a remote task or a route point that did not move is not', () => {
  const c = { mode: 'STATIONARY', start: { city: 'Beograd' } };
  assert.deepEqual(stalePlaceMention({ mode: 'STATIONARY', start: { city: 'Novi Sad' } }, c, 'Selidba u Novi Sad'), { old: 'Novi Sad', now: 'Beograd' });
  assert.equal(stalePlaceMention({ mode: 'REMOTE' }, { mode: 'REMOTE' }, 'Grbavica'), null);
  const a = { mode: 'POINT_TO_POINT', start: { city: 'Novi Sad', area: 'Liman' }, end: { city: 'Novi Sad', area: 'Grbavica' } };
  const b = { mode: 'POINT_TO_POINT', start: { city: 'Novi Sad', area: 'Detelinara' }, end: { city: 'Novi Sad', area: 'Grbavica' } };
  assert.deepEqual(stalePlaceMention(a, b, 'Prevoz od Limana? ne — prevoz Liman – Grbavica'), { old: 'Liman', now: 'Detelinara, Novi Sad' });
});
test('the review shows the note with the existing conversation route and never rewrites the text', () => {
  const screen = fs.readFileSync(path.join(__dirname, '../src/app/(app)/pregled-zadatka.tsx'), 'utf8');
  assert.match(screen, /stalePlaceMention\(placeMove\.before, placeMove\.after, reviewText\)/);
  assert.match(screen, /onPress=\{\(\) => editInConversation\('task\.details'\)\}/);
});
