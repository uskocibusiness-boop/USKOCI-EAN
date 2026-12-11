'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const C = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
const receivedPage = (items, hasMore = false, nextAfter = null) => ({ ok: true, podatak: {
  mode: 'COMMENTED_ONLY', items, hasMore, nextAfter, totalCount: items.length, notListedCount: 0,
} });

test('received reviews keep a ready page during refresh and never show a retired account answer', async () => {
  let session = { user: { id: A }, accountRevision: 1 };
  let view, revision = 0;
  const fresh = deferred(), stale = deferred();
  const calls = [];
  const service = { receivedReviews: (_page, owner) => {
    calls.push(owner);
    return calls.length === 1 ? Promise.resolve(receivedPage([{ reviewId: 'first' }]))
      : calls.length === 2 ? stale.promise : fresh.promise;
  } };
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session },
    'src/data/workTrustClientService.ts': { RECEIVED_REVIEWS_PAGE_SIZE: 20, workTrustClientService: service },
  });
  const { useReceivedReviews } = h.load('src/ui/reviews/useReceivedReviews.ts');
  function Probe() { view = useReceivedReviews(revision); return null; }
  const r = await mount(Probe, {});
  try {
    assert.equal(view.state.phase, 'ready');
    assert.deepEqual(view.state.items.map(item => item.reviewId), ['first']);
    revision++;
    await RTR.act(async () => r.update(React.createElement(Probe)));
    assert.equal(view.state.phase, 'ready');
    assert.deepEqual(view.state.items.map(item => item.reviewId), ['first']);
    session = { user: { id: B }, accountRevision: 2 };
    await RTR.act(async () => r.update(React.createElement(Probe)));
    assert.equal(view.state.scope, `${B}:2`);
    assert.equal(view.state.phase, 'loading');
    assert.deepEqual(view.state.items, []);
    await RTR.act(async () => stale.resolve(receivedPage([{ reviewId: 'stale' }])));
    assert.equal(view.state.phase, 'loading');
    await RTR.act(async () => fresh.resolve(receivedPage([{ reviewId: 'new' }])));
    assert.deepEqual(view.state.items.map(item => item.reviewId), ['new']);
    assert.deepEqual(calls.map(owner => owner.accountId), [A, A, B]);
  } finally { await unmount(r); }
});

test('received reviews restart the first page when its listing mode changes between pages', async () => {
  const session = { user: { id: A }, accountRevision: 1 };
  const calls = [];
  const starOnly = { reviewId: 'star-only', comment: null };
  const commented = { reviewId: 'commented', comment: 'Thanks' };
  const page = (mode, items, hasMore, nextAfter, notListedCount) => ({ ok: true, podatak: {
    mode, items, hasMore, nextAfter, totalCount: 2, notListedCount,
  } });
  const responses = [
    page('ALL', [starOnly], true, 'old-cursor', 0),
    page('COMMENTED_ONLY', [], false, null, 1),
    page('COMMENTED_ONLY', [commented], false, null, 1),
  ];
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session },
    'src/data/workTrustClientService.ts': { RECEIVED_REVIEWS_PAGE_SIZE: 20, workTrustClientService: {
      receivedReviews: (options, owner) => { calls.push({ options, owner }); return Promise.resolve(responses[calls.length - 1]); },
    } },
  });
  const { useReceivedReviews } = h.load('src/ui/reviews/useReceivedReviews.ts');
  let view;
  const r = await mount(() => { view = useReceivedReviews(); return null; }, {});
  try {
    assert.equal(view.state.mode, 'ALL');
    assert.deepEqual(view.state.items.map(item => item.reviewId), ['star-only']);
    await RTR.act(async () => { await view.loadMore(); });
    assert.deepEqual(calls.map(call => call.options.after ?? null), [null, 'old-cursor', null], 'a changed mode requires a fresh first page');
    assert.equal(view.state.mode, 'COMMENTED_ONLY');
    assert.deepEqual(view.state.items.map(item => item.reviewId), ['commented'], 'the old ALL-only item must be retired');
    assert.equal(view.state.notListedCount, 1);
    assert.ok(calls.every(call => call.owner.accountId === A && call.owner.accountRevision === 1));
  } finally { await unmount(r); }
});

test('public comments hide an account-scoped list immediately and discard its late page', async () => {
  let session = { user: { id: A }, accountRevision: 1 };
  const first = deferred(), second = deferred();
  const calls = [];
  const h = createHarness({
    'src/store/sesija.ts': { useSesija: () => session },
    'src/data/reviewCommentsClientService.ts': { reviewCommentsClientService: { list: (_profile, _page, owner) => {
      calls.push(owner); return calls.length === 1 ? first.promise : second.promise;
    } } },
    'src/data/reviewCommentText.ts': { REVIEW_COMMENT_PAGE_SIZE: 20 },
    'src/ui/reviews/ReviewCommentText.tsx': { ReviewCommentText: () => null },
  });
  const { ReviewCommentsSection } = h.load('src/ui/reviews/ReviewCommentsSection.tsx');
  const props = { profileId: 'profile' };
  const r = await mount(ReviewCommentsSection, props);
  const heading = () => r.root.findAllByProps({ children: 'Komentari' }).length;
  try {
    assert.equal(calls.length, 1);
    assert.equal(heading(), 1);
    session = { user: { id: B }, accountRevision: 2 };
    await RTR.act(async () => r.update(React.createElement(ReviewCommentsSection, props)));
    assert.equal(calls.length, 2);
    await RTR.act(async () => first.resolve({ ok: true, podatak: { items: [{ reviewId: 'stale' }], hasMore: false, nextAfter: null } }));
    assert.equal(r.root.findAllByProps({ children: 'stale' }).length, 0);
    await RTR.act(async () => second.resolve({ ok: true, podatak: null }));
    assert.equal(heading(), 0, 'a privacy-null response hides the whole section');
    assert.deepEqual(calls.map(owner => owner.accountId), [A, B]);
  } finally { await unmount(r); }
});

test('review header follows the current target while its participant read is pending', async () => {
  const old = deferred(), next = deferred();
  let target = B, reads = 0;
  const workspace = { data: null, loading: false, busy: false, error: null, uncertain: false, saved: false,
    refresh: async () => {}, save: async () => {} };
  const host = props => React.createElement('ReviewPresentation', props);
  const h = createHarness({
    'react-native': { AppState: { addEventListener: () => ({ remove: () => {} }) } },
    'expo-router': { router: { canGoBack: () => false, replace: () => {} } },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: () => workspace },
    'src/data/reviewCommentsClientService.ts': { reviewCommentsClientService: {} },
    'src/data/needDetailPresentation.ts': { readableTitle: value => value },
    'src/data/serverReceipt.ts': { failure: () => ({ ok: false }) },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => 'request' },
    'src/ui/reviews/AgreementReviewPresentation.tsx': { AgreementReviewPresentation: host },
  });
  const { AgreementReviewScreen } = h.load('src/ui/reviews/AgreementReviewScreen.tsx');
  const readAgreement = () => ++reads === 1 ? old.promise : next.promise;
  const props = { agreementId: 'agreement', accountId: A, accountRevision: 1, readAgreement };
  const person = id => ({ id, viSte: false, ime: id === B ? 'Old person' : 'New person', inicijali: 'P', profilId: null });
  const agreement = id => ({ naslov: 'Task', ucesnici: [person(id)] });
  workspace.data = { targetAccountId: target, eligible: false, review: null, commentPolicy: null };
  const r = await mount(AgreementReviewScreen, props);
  const displayed = () => r.root.findByType('ReviewPresentation').props.person;
  try {
    await RTR.act(async () => old.resolve(agreement(B)));
    assert.equal(displayed().name, 'Old person');
    target = C;
    workspace.data = { ...workspace.data, targetAccountId: target };
    await RTR.act(async () => r.update(React.createElement(AgreementReviewScreen, props)));
    assert.equal(displayed(), null, 'the old participant is hidden as soon as the target changes');
    await RTR.act(async () => next.resolve(agreement(C)));
    assert.equal(displayed().name, 'New person');
  } finally { await unmount(r); }
});

test('review screen refreshes after a real background return, not duplicate active signals', async () => {
  let onState, reads = 0;
  const workspace = { data: { eligible: false, review: null, targetAccountId: B, commentPolicy: null }, loading: false,
    busy: false, error: null, uncertain: false, saved: false, refresh: async () => { reads++; }, save: async () => {} };
  const h = createHarness({
    'react-native': { AppState: { addEventListener: (_event, callback) => { onState = callback; return { remove: () => {} }; } } },
    'expo-router': { router: { canGoBack: () => false, replace: () => {} } },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: () => workspace },
    'src/data/reviewCommentsClientService.ts': { reviewCommentsClientService: {} },
    'src/data/needDetailPresentation.ts': { readableTitle: value => value },
    'src/data/serverReceipt.ts': { failure: () => ({ ok: false }) },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => 'request' },
    'src/ui/reviews/AgreementReviewPresentation.tsx': { AgreementReviewPresentation: props => React.createElement('ReviewPresentation', props) },
  });
  const { AgreementReviewScreen } = h.load('src/ui/reviews/AgreementReviewScreen.tsx');
  const r = await mount(AgreementReviewScreen, { agreementId: 'agreement', accountId: A, accountRevision: 1 });
  try {
    await RTR.act(async () => onState('active'));
    await RTR.act(async () => onState('active'));
    assert.equal(reads, 0, 'the unchanged foreground must not repeat the context RPC');
    await RTR.act(async () => onState('background'));
    await RTR.act(async () => onState('active'));
    assert.equal(reads, 1, 'a real return checks the current review authority');
  } finally { await unmount(r); }
});
