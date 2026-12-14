'use strict';
// WI-52 / F-265 (owner, 05.12.2026: „B da“): Dogovori history is one list without outcome filters; each closed task card says one quiet
// word of how it ended ("Završen", "Otkazan", "Završen · 1 otkazan"). An active card says nothing of its closed siblings.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness, mount, unmount } = require('./ux-component-harness.cjs');

const party = (viSte, uloga, ime) => ({ viSte, uloga, ime, profilId: null, accountId: ime, inicijali: ime[0] });
const item = (id, stanje) => ({ id, stanje, naslov: 'Selidba', cena: { prikaz: '5.000 RSD' }, osnovaCene: 'TOTAL', rezim: 'NA_LOKACIJI',
  putanjaTekst: 'Novi Sad', vremeTekst: '24. sep · 14:00', pokrivenost: { ukupno: 2, popunjeno: 1 }, izvor: { zadatakId: 'n1' },
  ucesnici: [party(true, 'narucilac', 'Ana'), party(false, 'uskocer', 'Marko' + id)], ocenaMoguca: false });
const group = (...states) => ({ key: 'n1', items: states.map((s, i) => item(String(i), s)) });

function load() {
  const h = createHarness();
  const H = n => h.host(n);
  Object.assign(h.stubs, {
    'react-native-reanimated': { __esModule: true, default: { View: 'AnimatedView' } },
    'expo-image': { Image: H('Image') },
    'src/ui/Text.tsx': { T: H('T') }, 'src/ui/Press.tsx': { Press: H('Press') }, 'src/ui/system/Surface.tsx': { Surface: H('Surface') },
    'src/ui/system/FactArt.tsx': { FactArt: H('FactArt') }, 'src/ui/system/FactRow.tsx': { FACT_ROW_ART: 24, FactRow: H('FactRow') },
    'src/ui/system/Avatar.tsx': { Avatar: H('Avatar') }, 'src/ui/system/Glyph.tsx': { Glyph: H('Glyph') },
    'src/ui/system/Appear.tsx': { Appear: H('Appear') }, 'src/ui/media/ContextPhotos.tsx': { ProfilePhoto: H('ProfilePhoto') },
    'src/ui/system/usePressLift.ts': { usePressLift: () => ({ style: {}, give() {}, settle() {} }) },
    'assets/illustrations/natural-v1/users.webp': 1,
  });
  delete h.stubs['src/ui/agreements/AgreementTaskCard.tsx'];
  return { model: h.load('src/ui/agreements/agreementTaskModel.ts'), Card: h.load('src/ui/agreements/AgreementTaskCard.tsx').AgreementTaskCard };
}

test('F-265: the outcome word of a closed task', () => {
  const { model } = load();
  assert.equal(model.agreementOutcomeText(group('COMPLETED')), 'Završen');
  assert.equal(model.agreementOutcomeText(group('CANCELLED')), 'Otkazan');
  assert.equal(model.agreementOutcomeText(group('COMPLETED', 'CANCELLED')), 'Završen · 1 otkazan');
  assert.equal(model.agreementOutcomeText(group('COMPLETED', 'CANCELLED', 'CANCELLED')), 'Završen · 2 otkazana');
  assert.equal(model.agreementOutcomeText(group('CONFIRMED', 'CANCELLED')), null);
});

test('F-265: a history card shows the word, an active card does not', async () => {
  const { Card } = load();
  const shown = async g => { const r = await mount(Card, { group: g, index: 0, animate: false, onOpen() {} });
    const text = JSON.stringify(r.toJSON()); await unmount(r); return text; };
  assert.match(await shown(group('COMPLETED', 'CANCELLED')), /"testID":"agreement-outcome"[^]*Završen · 1 otkazan/);
  assert.doesNotMatch(await shown(group('CONFIRMED', 'CANCELLED')), /agreement-outcome/);
});

test('V17 cancelled-only history keeps its actual counterparties instead of an empty active-state message', async () => {
  const { Card } = load();
  const r = await mount(Card, { group: group('CANCELLED'), index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(r.toJSON()); await unmount(r);
  assert.match(text, /Marko0/);
  assert.doesNotMatch(text, /Nema aktivnih Dogovora/);
});

test('V17 retained history does not revive counterparty profile art or identity in the card foot', async () => {
  const { Card } = load();
  const retained = group('COMPLETED');
  retained.items[0].coreRetention = { coveredSlots: 1 };
  const r = await mount(Card, { group: retained, index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(r.toJSON()); await unmount(r);
  assert.doesNotMatch(text, /Marko0|ProfilePhoto/);
  assert.match(text, /Osnovna evidencija saradnje je sačuvana/);
});

// F-264 / F-266: the newest row of a task may be a cancelled Dogovor while the worker was chosen again (an allowed reselection).
const reselected = () => {
  const cancelled = { ...item('old', 'CANCELLED'), cena: { prikaz: '9.000 RSD' }, vremeTekst: 'Juče 10:00',
    ucesnici: [party(true, 'uskocer', 'Ja'), party(false, 'narucilac', 'Stari')] };
  const live = { ...item('new', 'CONFIRMED'), cena: { prikaz: '5.000 RSD' }, vremeTekst: 'Sutra 14:00',
    ucesnici: [party(true, 'uskocer', 'Ja'), party(false, 'narucilac', 'Ana')] };
  return { key: 'n1', items: [cancelled, live] };
};

test('F-266: the task owner a worker sees is bound to the live Dogovor, not the newest cancelled one', () => {
  const { model } = load();
  const summary = model.agreementTaskSummary(reselected());
  assert.equal(summary.owner.agreementId ?? summary.owner.agreement.id, 'new');
  assert.equal(summary.whenText, 'Sutra 14:00');
});

test('F-264: the drawn price is the price of the same live Dogovor the spoken line names', async () => {
  const { Card } = load();
  const r = await mount(Card, { group: reselected(), index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(r.toJSON()); await unmount(r);
  assert.match(text, /5\.000 RSD/);
  assert.doesNotMatch(text, /9\.000 RSD/);
});

test('a Dogovor without a confirmed amount does not invent an agreed-price mode', async () => {
  const { model, Card } = load();
  const withoutAmount = { key: 'n1', items: [{ ...item('missing', 'CONFIRMED'), cena: { prikaz: null }, osnovaCene: null }] };
  assert.equal(model.agreementTaskSummary(withoutAmount).priceText, 'Iznos nije sačuvan');
  const view = await mount(Card, { group: withoutAmount, index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(view.toJSON()); await unmount(view);
  assert.match(text, /Iznos nije sačuvan/);
  assert.doesNotMatch(text, /Cena po dogovoru/);
});

test('a task card with one missing amount says so instead of borrowing the other Dogovor price', async () => {
  const { Card } = load();
  const partial = { key: 'n1', items: [item('priced', 'CONFIRMED'),
    { ...item('missing', 'CONFIRMED'), cena: { prikaz: null }, osnovaCene: null }] };
  const view = await mount(Card, { group: partial, index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(view.toJSON()); await unmount(view);
  assert.match(text, /Cena nije sačuvana za sve Dogovore/);
  assert.doesNotMatch(text, /5\.000 RSD/);
});

test('a task card with total and hourly agreements does not call their different prices per-person prices', async () => {
  const { Card } = load();
  const mixed = { key: 'n1', items: [item('total', 'CONFIRMED'),
    { ...item('hourly', 'CONFIRMED'), cena: { prikaz: '1.200 RSD' }, osnovaCene: 'HOURLY', rezim: 'DALJINSKI' }] };
  const view = await mount(Card, { group: mixed, index: 0, animate: false, onOpen() {} });
  const text = JSON.stringify(view.toJSON()); await unmount(view);
  assert.match(text, /Različite cene po Dogovorima/);
  assert.doesNotMatch(text, /Različite cene po osobi/);
});

test('only the task owner sees task-wide occupancy; a worker cannot infer other accepted people', async () => {
  const { model, Card } = load();
  const accepted = { ...item('a', 'CONFIRMED'), pokrivenost: { ukupno: 3, popunjeno: 1 } };
  const ownerGroup = { key: 'n1', items: [accepted, { ...item('b', 'CONFIRMED'), pokrivenost: { ukupno: 3, popunjeno: 1 } }] };
  const workerGroup = { key: 'n1', items: [{ ...accepted, ucesnici: [
    party(false, 'narucilac', 'Ana'), party(true, 'uskocer', 'Marko'),
  ] }] };
  assert.equal(model.agreementTaskSummary(ownerGroup).total, 3);
  assert.equal(model.agreementTaskSummary(ownerGroup).filled, 2);
  assert.equal(model.agreementTaskSummary(workerGroup).total, null,
    'the accepted total is not a count of the other workers who were selected');
  const owner = await mount(Card, { group: ownerGroup, index: 0, animate: false, onOpen() {} });
  const worker = await mount(Card, { group: workerGroup, index: 0, animate: false, onOpen() {} });
  try {
    assert.match(JSON.stringify(owner.toJSON()), /2\/3/);
    assert.doesNotMatch(JSON.stringify(worker.toJSON()), /1\/3|popunjeno/);
  } finally { await unmount(owner); await unmount(worker); }
});
