'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('two immediate taps on a candidate read the public profile once', async () => {
  const profile = deferred(); let reads = 0;
  const h = createHarness({
    'src/data/needDetailPresentation.ts': { readableTitle: value => value },
    'src/data/candidateRating.ts': { candidateRatingValue: () => null },
    'src/lib/novac.ts': { novac: String, udeoPoOsobi: () => null },
    'src/ui/product/ProductDetails.tsx': { ProductHeader: 'ProductHeader' },
    'src/ui/system/Glyph.tsx': { Glyph: 'Glyph' },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/ui/product/ProductSheet.tsx': { ProductSheet: ({ children }) => React.createElement('ProductSheet', null, children()) },
    'src/ui/system/PublicProfileSheet.tsx': { PublicProfileSheet: 'PublicProfileSheet' },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ ask() {}, close() {}, sheet: null }) },
    'src/ui/v2/CandidateFace.tsx': {
      CandidatePerson: 'CandidatePerson', CandidateCard: 'CandidateCard', CandidateCompareCard: 'CandidateCompareCard',
      UNPRICED: 'Cena nije navedena', candidateCapacityLabel: () => null, candidateExecutionLabel: () => null,
      candidateChip: () => 'OPEN', candidateStatus: () => null, candidateTime: () => null,
      candidateValue: () => ({ kind: 'unpriced' }),
    },
    'src/ui/v2/PrijavaCard.tsx': { PrijavaState: 'PrijavaState' },
    'src/ui/v2/detail/TaskCapacity.tsx': { TaskCapacity: 'TaskCapacity' },
    'src/ui/v2/offer/ChoiceRow.tsx': { ChoiceRow: 'ChoiceRow' },
    'src/ui/v2/DogovorenoMoment.tsx': { DogovorenoMoment: 'DogovorenoMoment' },
    'src/ui/v2/ApplicationComposerPresentation.tsx': { ApplicationComposerPresentation: 'ApplicationComposerPresentation', splitFirstSentence: () => [] },
    'src/ui/system/MoneySummary.tsx': { MoneySummary: 'MoneySummary' },
    'src/ui/system/StateView.tsx': { StateView: 'StateView' },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: 'QuietReadState' },
    'src/ui/system/Surface.tsx': { Surface: 'Surface' },
    'src/ui/system/Section.tsx': { Section: 'Section' },
    'src/ui/system/FactRow.tsx': { FactRow: 'FactRow' },
    'src/ui/v2/V2Action.tsx': { V2Action: 'V2Action' },
  });
  const C = h.load('src/ui/v2/ApplicationSelectionPresentation.tsx').CandidateSelectionPresentation;
  const candidate = { radnikProfilId: 'profile-a', prijavaId: 'application-a', verzija: 1, hash: 'hash', stanje: 'OPEN',
    mozeIzabrati: true, pokrivaMesta: 1, cena: null, napomena: '', ime: 'Milan' };
  const r = await mount(C, { need: { id: 'need-a', revizija: 1, naslov: 'Časovi', vremeTekst: 'Fleksibilno' }, candidate,
    back() {}, publicProfile: () => { reads++; return profile.promise; }, choose() {}, busy: false, pending: false,
    uncertain: false, refresh() {}, error: null, confirmed: false, openAgreement() {}, readAgreement: async () => ({ ok: false }),
    openLinkedAgreement() {} });
  try {
    const person = nodes(r, n => n.type === 'CandidatePerson')[0];
    assert.ok(person);
    await RTR.act(async () => { person.props.onPress(); person.props.onPress(); });
    assert.equal(reads, 1, 'a pending profile read must be shared by repeated taps');
    await RTR.act(async () => { nodes(r, n => n.type === 'PublicProfileSheet')[0].props.onClose(); });
    await RTR.act(async () => { nodes(r, n => n.type === 'CandidatePerson')[0].props.onPress(); });
    assert.equal(reads, 2, 'closing the sheet retires the old read and allows a new attempt');
  } finally { profile.resolve(null); await unmount(r); }
});
