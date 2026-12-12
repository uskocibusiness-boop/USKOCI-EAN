'use strict';
// WI-55: the latest ROOT contract exposes the aggregate completed-agreement count, not individual task history.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

function sheet() {
  const h = createHarness({ 'src/ui/reviews/ReviewCommentsSection.tsx': { ReviewCommentsSection: () => null } });
  h.stubs['src/ui/product/ProductSheet.tsx'] = { ProductSheet: ({ children }) => React.createElement('Sheet', null, children()) };
  // Inert drawing parts: this test reads what the sheet chooses to show, not how each part draws.
  h.stubs['src/ui/Text.tsx'] = { T: h.host('T') };
  h.stubs['src/ui/system/Avatar.tsx'] = { Avatar: h.host('Avatar'), FaceEdge: h.host('FaceEdge') };
  for (const [file, name] of [['FactArt', 'FactArt'], ['FactRow', 'FactRow'], ['ListRow', 'ListRow'], ['StateView', 'StateView']])
    h.stubs[`src/ui/system/${file}.tsx`] = { [name]: h.host(name) };
  h.stubs['src/ui/v2/QuietReadState.tsx'] = { QuietReadState: h.host('QuietReadState') };
  h.stubs['src/ui/system/layout.ts'] = { layout: {} };
  h.stubs['src/ui/profile/ProfileFigures.tsx'] = { FigureRow: h.host('FigureRow'), FigureCell: h.host('FigureCell'),
    NEW_RATING: { value: 'Nova ocena' }, ratingFigure: (average, count) => ({ value: String(average).replace('.', ','), count }) };
  return h.load('src/ui/system/PublicProfileSheet.tsx').PublicProfileSheet;
}
const profile = {
  profilId: 'p1', uloga: 'RADNIK', ime: 'Marko P.', avatarPutanja: null, grad: 'Novi Beograd', naslov: 'Sitne popravke u stanu',
  biografija: 'Radim uredno i dogovoreno.',
  poverenje: { ocenaProsek: 4.8, brojRecenzija: 23, zavrseniBroj: 41, identitetVerifikovan: true, ocenaDostupna: true, recenzijeDostupne: true,
    verifikacijaIdentitetaDostupna: true },
};
const trust = { kind: 'VISIBLE', agreedCount: 12, completedCount: 41, reliability: { kind: 'percent', percent: 96 }, memberSince: '2026-10-01' };
const text = r => { const out = []; const walk = n => { if (typeof n === 'string') out.push(n); else if (n) {
  if (typeof n.props?.value === 'string') out.push(n.props.value); (Array.isArray(n) ? n : n.children ?? []).forEach(walk); } };
  walk(r.toJSON()); return out.join(' | '); };

test('public profile: name, description, rating and completed count; no city or task history', async () => {
  const C = sheet();
  const r = await mount(C, { state: { loading: false, data: profile }, onClose() {}, onRetry() {}, trust });
  const all = text(r);
  assert.match(all, /Sitne popravke u stanu/);
  assert.match(all, /Radim uredno i dogovoreno\./);
  assert.equal(nodes(r, n => n.props?.testID === 'public-profile-figure-rating').length, 1);
  assert.equal(nodes(r, n => n.props?.testID === 'public-profile-figure-finished').length, 1);
  assert.doesNotMatch(all, /Novi Beograd/, 'no city');
  for (const id of ['public-profile-figure-reliability', 'public-profile-fact-agreed'])
    assert.equal(nodes(r, n => n.props?.testID === id).length, 0, id);
  assert.doesNotMatch(all, /Dogovoreno \d/i);
  assert.equal(nodes(r, n => n.props?.testID === 'public-profile-figure-finished')[0].props.figure.label, 'završen Dogovor');
  await unmount(r);
});

test('an unrated profile still says "Nova ocena", never a false zero average', async () => {
  const C = sheet();
  const fresh = { ...profile, poverenje: { ...profile.poverenje, ocenaProsek: null, brojRecenzija: 0 } };
  const r = await mount(C, { state: { loading: false, data: fresh }, onClose() {}, onRetry() {} });
  assert.equal(nodes(r, n => n.props?.testID === 'public-profile-figure-rating').length, 1);
  assert.doesNotMatch(text(r), /\b0,0\b/);
  await unmount(r);
});
