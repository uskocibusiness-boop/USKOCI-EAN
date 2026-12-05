'use strict';
// WI-52 / FA-005 (owner, 05.12.2026: „da“): on my own published task with nobody chosen, "0/6 izabrano" stays beside the sentence;
// only a single place ("0/1") is left out, as decided on 26.11.2026.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, unmount } = require('./ux-component-harness.cjs');

function card(next) {
  const h = createHarness();
  const H = n => h.host(n);
  Object.assign(h.stubs, {
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' } },
    'src/data/ownTaskStanding.ts': { ownTaskStanding: () => ({ chip: null, next, toApplications: false }) },
    'src/ui/system/FactRow.tsx': { FactRow: H('FactRow') }, 'src/ui/system/StatusChip.tsx': { STATUS_CHIPS: {}, StatusChip: H('StatusChip') },
    'src/ui/system/Surface.tsx': { Surface: H('Surface') }, 'src/ui/system/usePressLift.ts': { usePressLift: () => ({ style: {}, give() {}, settle() {} }) },
    'src/ui/Press.tsx': { Press: H('Press') }, 'src/ui/Text.tsx': { T: H('T') },
    'src/ui/v2/NeedUrgencyBadge.tsx': { NeedUrgencyBadge: H('NeedUrgencyBadge'), useUrgencyClock: () => 0 },
    'src/ui/v2/detail/TaskDecision.tsx': { TaskDecisionValue: H('TaskDecisionValue') },
    'src/ui/v2/offer/RecordParts.tsx': { RecordFoot: H('RecordFoot'), recordBody: {}, recordFlush: {} },
    'src/ui/v2/TaskFace.tsx': { taskPlace: () => ({ text: 'Novi Sad', remote: false }), taskSpoken: () => '', taskValue: () => ({ kind: 'offers' }) },
    'assets/illustrations/natural-v1/users_clay_3d.png': 1,
  });
  delete h.stubs['src/ui/v2/OwnTaskCard.tsx']; // the harness draws it as a host elsewhere; here it is the subject
  return h.load('src/ui/v2/OwnTaskCard.tsx').OwnTaskCard;
}
const need = places => ({ id: 'n1', naslov: 'Selidba', stanje: 'OBJAVLJENA', pokrivenost: { ukupno: places, popunjeno: 0 }, urgency: null,
  schedule: null, vremeTekst: 'Fleksibilno', taskTimezone: 'Europe/Belgrade' });
const shown = async (C, places) => { const r = await mount(C, { item: need(places), onOpen() {} });
  const text = JSON.stringify(r.toJSON()); await unmount(r); return text; };

test('FA-005: 0/6 stays beside "Još nema prijava"; 0/1 is still left out', async () => {
  const C = card('Još nema prijava');
  assert.match(await shown(C, 6), /0\/6 izabrano/);
  assert.doesNotMatch(await shown(C, 1), /0\/1 izabrano/);
});
