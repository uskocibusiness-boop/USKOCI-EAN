'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

test('declining an unresolved moved pin in final review keeps that pin for the same conversation', async () => {
  let decision = null;
  const h = createHarness({
    'src/lib/location.ts': { normalizeNeedLocation: value => value, locationSlots: () => ['start'] },
    'src/hooks/useDrawFence.ts': { useDrawFence: () => ({ current: () => true, retire: () => {} }) },
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: 'account' }, accountRevision: 7 }) },
    'src/ui/location/CountryField.tsx': { countryName: () => 'Srbija', selectableCountry: () => true,
      useCountryOptions: () => ({ loading: false, error: false, countries: ['RS'] }) },
    'src/ui/location/LocationControls.tsx': { LocationChoice: 'LocationChoice', LocationDetails: 'LocationDetails' },
    'src/ui/location/LocationPointEditor.tsx': { LocationPointEditor: 'LocationPointEditor' },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask: next => { decision = next; }, sheet: null }) },
    'src/ui/system/FlowFooter.tsx': { FlowFooter: props => React.createElement('FlowFooter', props, props.children) },
  });
  const { NeedLocationForm } = h.load('src/ui/location/NeedLocationForm.tsx');
  const { heldDeclinedPoint, releaseDeclinedPoints } = h.load('src/ui/location/publicPlaceCheck.ts');
  const scope = 'account:7:conversation';
  const oldPoint = { slot: 'start', latitudeE6: 45200000, longitudeE6: 19800000,
    origin: { kind: 'MANUAL_PIN' }, address: 'Stara ulica 1' };
  const moved = { ...oldPoint, latitudeE6: 45250000, longitudeE6: 19850000, address: 'Nova ulica 2' };
  const geography = { mode: 'STATIONARY', start: { city: 'Novi Sad', area: 'Grbavica' } };
  const review = { accountId: 'account', conversationId: 'conversation', revision: 'review-1', editable: true,
    value: { taskCountryCode: 'RS', geography, exactAddress: oldPoint.address,
      resolvedLocation: { version: 1, points: [oldPoint], binding: { taskCountryCode: 'RS', geography, exactAddress: oldPoint.address } } } };
  let returned = 0;
  const r = await mount(NeedLocationForm, { review, busy: false, uncertain: false, onSave: () => {},
    onEditInConversation: () => { returned++; }, countries: { loading: false, error: false, countries: ['RS'] } });
  try {
    const editor = r.root.findByType('LocationPointEditor');
    await RTR.act(async () => editor.props.onConfirm(moved));
    assert.equal(decision?.title, 'Da li je mesto isto?');
    await RTR.act(async () => decision.onCancel());
    assert.equal(returned, 1);
    assert.deepEqual(heldDeclinedPoint(scope, 'start'), moved,
      'the changed point must remain unconfirmed for the corrected conversation');
    const source = fs.readFileSync(path.join(__dirname, '../src/ui/location/ConversationPointAsk.tsx'), 'utf8');
    assert.match(source, /heldDeclinedPoint\(holdScope, activeSlot\)/);
    assert.match(source, /point=\{heldPoint \? undefined : points\.find\(point => point\.slot === activeSlot\)\}/,
      'a held correction must win over an older saved point in the editor');
  } finally {
    releaseDeclinedPoints(scope);
    await unmount(r);
  }
});
