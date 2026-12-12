'use strict';
// Real presentation/screen React branches and real receipt services. Native
// widgets, session and transport are substituted; this is not pixel/native QA.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const ts = require('typescript');
const React = require('react');
const { act, create } = require('react-test-renderer');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const ROOT = path.resolve(__dirname, '..');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACCOUNT = id(1), AGREEMENT = id(2), TARGET = id(3), REQUEST = id(4), REVIEW = id(5);
const TAGS = ['AS_AGREED', 'CAREFUL', 'CLEAR_COMMUNICATION', 'ON_TIME', 'RELIABLE', 'RESPECTFUL'];
const command = () => ({ agreementId: AGREEMENT, targetAccountId: TARGET, rating: 5, tags: ['AS_AGREED'], clientRequestId: REQUEST });
const receipt = extra => ({ ...command(), reviewId: REVIEW, reviewerAccountId: ACCOUNT,
  createdAt: '2026-11-07T12:00:00Z', idempotentReplay: false, authoritative: true, ...extra });
const context = extra => ({ accountId: ACCOUNT, agreementId: AGREEMENT, targetAccountId: TARGET, eligible: true,
  review: null, authoritative: true, tagCatalog: { version: 'PRE_V3_REVIEW_TAGS_V1', maxTags: 3, tags: TAGS }, ...extra });

function loader(overrides) {
  const cache = new Map();
  function load(relative) {
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    const filename = ['', '.ts', '.tsx', '.js', '.mjs', '/index.ts'].map(ext => path.resolve(ROOT, relative + ext))
      .find(file => fs.existsSync(file) && fs.statSync(file).isFile());
    assert.ok(filename, 'Real module exists: ' + relative);
    relative = path.relative(ROOT, filename).replaceAll(path.sep, '/');
    if (Object.hasOwn(overrides, relative)) return overrides[relative];
    if (cache.has(relative)) return cache.get(relative).exports;
    const source = fs.readFileSync(filename, 'utf8');
    const compiled = ts.transpileModule(source, { fileName: filename.endsWith('.mjs') ? filename + '.ts' : filename,
      reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } });
    assert.deepEqual((compiled.diagnostics ?? []).filter(row => row.category === ts.DiagnosticCategory.Error), []);
    const module = { exports: {} }; cache.set(relative, module);
    const localRequire = name => name.startsWith('.') ? load(path.relative(ROOT, path.resolve(path.dirname(filename), name)).replaceAll(path.sep, '/'))
      : Object.hasOwn(overrides, name) ? overrides[name] : require(name);
    new Function('require', 'module', 'exports', compiled.outputText)(localRequire, module, module.exports);
    return module.exports;
  }
  return load;
}

function serviceHarness(reply) {
  const session = { user: { id: ACCOUNT }, accountRevision: 1 }, calls = [];
  const load = loader({
    'src/store/sesija.ts': { sesijaSada: () => session, onAccountChange: () => () => {} },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: async (name, args) => {
      calls.push({ name, args }); return reply(name, args);
    } }) },
  });
  const api = load('src/data/reviewCommentsClientService.ts').reviewCommentsClientService;
  return { api, session, calls, load };
}


function taskReviewHarness(reply) {
  const session = { user: { id: ACCOUNT }, accountRevision: 1 }, calls = [];
  const load = loader({
    'src/store/sesija.ts': { sesijaSada: () => session },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => ({ rpc: async (name, args) => {
      calls.push({ name, args }); return reply(name, args);
    } }) },
  });
  return { api: load('src/data/aiTaskReviewClientService.ts').aiTaskReviewClientService,
    decode: load('src/data/aiTaskReviewClientService.ts').decodeAiTaskReview, session, calls };
}
const taskReplacementReview = extra => {
  const sourceNeedId = id(31), targetNeedId = id(32);
  return { reviewId: id(33), accountId: ACCOUNT, conversationId: id(34), schemaVersion: 'NEED_FACT_V2',
    draftId: sourceNeedId, draftRevision: 5, displayedContentDigest: 'a'.repeat(64), factsRevision: 'b'.repeat(64),
    sourceTurnRevision: 8, geographyRevision: 'c'.repeat(64), expiresAt: '2026-11-20T12:00:00Z',
    responseDeadline: null, publicProjection: [], ownerPrivateProjection: [],
    location: { taskCountryCode: 'RS', geography: { mode: 'REMOTE' }, exactAddress: null, accessNotes: null, resolvedLocation: null },
    missingRequired: [], canAccept: true, safety: 'ALLOW', replacement: { version: 'TASK_REPLACEMENT_V1', sourceNeedId,
      sourceRevision: 5, sourceFingerprint: 'd'.repeat(64), targetNeedId, targetBaseRevision: 0 }, ...extra };
};

test('task replacement review binds the new target task id and first revision, never the source task', async () => {
  const review = taskReplacementReview();
  const targetNeedId = review.replacement.targetNeedId;
  const command = { reviewId: review.reviewId, clientRequestId: id(35), needId: targetNeedId,
    needRevision: 1, state: 'ACCEPTED', evaluation: null, published: null, authoritative: true };
  const h = taskReviewHarness(async () => ({ data: { review, command }, error: null }));
  const result = await h.api.read(review.reviewId);
  assert.equal(result.ok, true, result.kod);
  assert.equal(result.podatak.review.replacement.sourceNeedId, review.replacement.sourceNeedId);
  assert.equal(result.podatak.command.needId, targetNeedId);
  assert.equal(result.podatak.command.needRevision, 1);
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].name, 'rpc_read_ai_task_review');
});

test('an existing replacement target advances from its own base revision, not the source revision', async () => {
  const base = taskReplacementReview();
  const review = taskReplacementReview({ draftId: base.replacement.targetNeedId, draftRevision: 2,
    replacement: { ...base.replacement, targetBaseRevision: 2 } });
  const command = { reviewId: review.reviewId, clientRequestId: id(37), needId: review.replacement.targetNeedId,
    needRevision: 3, state: 'ACCEPTED', evaluation: null, published: null, authoritative: true };
  const h = taskReviewHarness(async () => ({ data: { review, command }, error: null }));
  const result = await h.api.read(review.reviewId);
  assert.equal(result.ok, true, result.kod);
  assert.equal(result.podatak.command.needId, review.replacement.targetNeedId);
  assert.equal(result.podatak.command.needRevision, 3);
});

test('replacement review rejects a target base revision paired with the source draft identity', () => {
  const review = taskReplacementReview();
  const invalid = { ...review, replacement: { ...review.replacement, targetBaseRevision: 2 } };
  const h = taskReviewHarness(async () => { throw new Error('NO_RPC_EXPECTED'); });
  assert.equal(h.decode(invalid, ACCOUNT), null);
  assert.equal(h.calls.length, 0);
});

test('task replacement rejects a command that points back to the old source task', async () => {
  const review = taskReplacementReview();
  const command = { reviewId: review.reviewId, clientRequestId: id(36), needId: review.replacement.sourceNeedId,
    needRevision: review.replacement.sourceRevision + 1, state: 'ACCEPTED', evaluation: null, published: null, authoritative: true };
  const h = taskReviewHarness(async () => ({ data: { review, command }, error: null }));
  const result = await h.api.read(review.reviewId);
  assert.equal(result.ok, false);
  assert.equal(result.kod, 'TASK_REVIEW_INVALID_RESPONSE');
  assert.equal(h.calls.length, 1);
});

test('14-day refusal maps to the known explanation in the canonical review writer', async () => {
  const h = serviceHarness(async () => ({ data: null, error: { code: 'P0001', message: 'REVIEW_WINDOW_CLOSED' } }));
  const result = await h.api.submit(command());
  assert.equal(result.ok, false); assert.equal(result.kod, 'REVIEW_WINDOW_CLOSED');
  assert.equal(result.poruka, 'Istekao je rok od 14 dana za ocenjivanje ove saradnje.');
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].name, 'rpc_submit_agreement_review_v2');
});

test('own saved review stays readable while an expired empty context remains unavailable without invented publication fields', () => {
  const h = serviceHarness(async () => { throw new Error('NO_REQUEST_EXPECTED'); });
  const decode = h.load('src/data/reviewsClientService.ts').decodeReviewContext;
  const expired = decode(context({ eligible: false }), ACCOUNT, AGREEMENT);
  assert.ok(expired); assert.equal(expired.eligible, false); assert.equal(expired.review, null);
  const saved = decode(context({ eligible: false, review: receipt() }), ACCOUNT, AGREEMENT);
  assert.equal(saved.review.reviewId, REVIEW); assert.equal(saved.review.rating, 5);
  assert.equal(Object.hasOwn(saved.review, 'published'), false);
  assert.equal(decode(context({ eligible: true, review: receipt() }), ACCOUNT, AGREEMENT), null);
  assert.equal(decode(context({ accountId: TARGET }), ACCOUNT, AGREEMENT), null);
  assert.equal(h.calls.length, 0);
});

test('completed Agreement rating enrichment reads the canonical D12 context', async () => {
  const h = serviceHarness(async () => ({ data: context({ commentPolicy: { supported: true, maxLength: 500, version: 'REVIEW_COMMENT_V1' } }), error: null }));
  const rows = [{ id: AGREEMENT, stanje: 'COMPLETED' }];
  const result = await h.load('src/data/agreementRatingsRead.ts').withAgreementRatings(rows, { accountId: ACCOUNT, accountRevision: 1 });
  assert.equal(result[0].stanjeProvereOcene, 'DUE');
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].name, 'rpc_get_my_agreement_review_v2');
  assert.deepEqual(h.calls[0].args, { p_agreement_id: AGREEMENT });
});

test('exact same-key review replay preserves the authoritative own receipt', async () => {
  const h = serviceHarness(async () => ({ data: receipt({ idempotentReplay: true, comment: null }), error: null }));
  const result = await h.api.submit(command());
  assert.equal(result.ok, true, result.kod);
  assert.equal(result.podatak.idempotentReplay, true);
  assert.equal(result.podatak.clientRequestId, REQUEST);
  assert.equal(result.podatak.reviewerAccountId, ACCOUNT);
  assert.equal(h.calls.length, 1);
  assert.equal(h.calls[0].args.p_client_request_id, REQUEST);
});

test('mismatched review identity, value or authority never becomes saved success', async () => {
  for (const patch of [{ clientRequestId: id(8) }, { targetAccountId: id(9) }, { reviewerAccountId: TARGET },
    { authoritative: false }, { rating: 4 }, { tags: ['ON_TIME'] }]) {
    const h = serviceHarness(async () => ({ data: receipt({ comment: null, ...patch }), error: null }));
    const result = await h.api.submit(command());
    assert.equal(result.ok, false); assert.equal(result.kod, 'REVIEW_INVALID_RECEIPT');
    assert.equal(h.calls.length, 1);
  }
});

test('a lost review answer stays unknown and does not replay to another writer', async () => {
  const h = serviceHarness(async () => { throw new Error('Synthetic transport loss'); });
  const result = await h.api.submit(command());
  assert.equal(result.ok, false); assert.equal(result.kod, 'REVIEW_OUTCOME_UNKNOWN');
  await Promise.resolve(); assert.equal(h.calls.length, 1);
});

test('a late review receipt cannot cross a changed account generation', async () => {
  let finish;
  const h = serviceHarness(() => new Promise(resolve => { finish = resolve; }));
  const pending = h.api.submit(command());
  await new Promise(resolve => setImmediate(resolve));
  h.session.accountRevision += 1;
  finish({ data: receipt({ comment: null }), error: null });
  const result = await pending;
  assert.equal(result.ok, false); assert.equal(result.kod, 'AUTH_ACCOUNT_CHANGED');
  assert.equal(h.calls.length, 1);
});

const host = name => props => React.createElement(name, props, props.children);
function presentationLoader() {
  const components = {
    'src/ui/Press.tsx': { Press: host('Press') },
    'src/ui/Text.tsx': { T: host('Text') },
    'src/ui/system/Avatar.tsx': { Avatar: host('Avatar'), FaceEdge: host('FaceEdge') },
    'src/ui/system/DetailTopBar.tsx': { DetailTopBar: host('DetailTopBar') },
    'src/ui/system/FlowFooter.tsx': { FlowFooter: host('FlowFooter') },
    'src/ui/system/Glyph.tsx': { Glyph: host('Glyph') },
    'src/ui/system/Pecat.tsx': { PECAT_FALL_MS: 0, Pecat: host('Pecat') },
    'src/ui/system/Section.tsx': { Section: host('Section') },
    'src/ui/system/StateView.tsx': { StateView: host('StateView') },
    'src/ui/system/Surface.tsx': { Surface: host('Surface') },
    'src/ui/system/Screen.tsx': { Screen: props => React.createElement('Screen', props, props.header, props.children, props.footer) },
    'src/ui/system/layout.ts': { layout: { touch: 48 } },
    'src/ui/system/tokens.ts': { brandAction: {}, sys: { color: {}, space: { xs: 4, sm: 8, md: 16, base: 16 }, radius: { pill: 999 } } },
    'src/ui/v2/V2Action.tsx': { V2Action: host('Action') },
    'src/ui/v2/QuietReadState.tsx': { QuietReadState: host('QuietReadState') },
    'src/ui/reviews/RatingStar.tsx': { RatingStar: host('RatingStar'), StarGlow: host('StarGlow'), STARS_WIDTH: 272, STAR_SLOT: 48 },
    'src/ui/reviews/ReviewCommentField.tsx': { ReviewCommentField: host('ReviewCommentField') },
    'src/ui/reviews/ReviewCommentText.tsx': { ReviewCommentText: host('ReviewCommentText') },
  };
  return loader({ ...components, 'react-native': { View: 'View', StyleSheet: { create: value => value } } });
}
const noop = () => {};
const presentationProps = view => ({ view, person: null, notice: null, backLabel: 'Nazad na Dogovor', onBack: noop,
  retry: { label: 'Proverite sačuvanu ocenu', disabled: false, onPress: noop } });
const eligible = extra => ({ kind: 'eligible', catalog: { maxTags: 3, tags: TAGS }, rating: 5, tags: [], editable: true,
  attempt: false, onRate: noop, onToggleTag: noop,
  save: { label: 'Sačuvajte ocenu', loading: false, disabled: false, reason: null, onPress: noop }, ...extra });

test('actual eligible renderer explains blind publication and the 14-day window once before saving', async () => {
  const module = presentationLoader()('src/ui/reviews/AgreementReviewPresentation.tsx');
  let rendered;
  await act(async () => { rendered = create(React.createElement(module.AgreementReviewPresentation, presentationProps(eligible()))); });
  const warning = rendered.root.findByProps({ testID: 'review-save-warning' });
  assert.equal(warning.props.children, module.SAVE_WARNING);
  assert.match(warning.props.children, /obe strane ocene/); assert.match(warning.props.children, /14 dana/);
  assert.doesNotMatch(warning.props.children, /ne možeš/);
  assert.equal(rendered.root.findAllByType('Action').filter(row => row.props.label === 'Sačuvajte ocenu').length, 1);
  await act(async () => rendered.unmount());
});

test('actual saved renderer keeps confirmed stars and publication explanation through a failed later read', async () => {
  const module = presentationLoader()('src/ui/reviews/AgreementReviewPresentation.tsx');
  const props = { ...presentationProps({ kind: 'saved', rating: 5, tags: ['AS_AGREED'], fresh: false }), notice: 'Provera nije uspela.' };
  let rendered;
  await act(async () => { rendered = create(React.createElement(module.AgreementReviewPresentation, props)); });
  const text = rendered.root.findAllByType('Text').map(row => row.props.children).filter(value => typeof value === 'string');
  assert.ok(text.includes('Ocena je sačuvana.'));
  assert.ok(text.includes('Vaša ocena: 5 od 5'));
  assert.ok(text.includes(module.SACUVANO_NOTE));
  assert.match(module.SACUVANO_NOTE, /obe strane ocene.*14 dana/);
  const actions = rendered.root.findAllByType('Action').map(row => row.props.label);
  assert.deepEqual(actions, ['Nazad na Dogovor', 'Proverite sačuvanu ocenu']);
  assert.equal(rendered.root.findAllByType('Press').length, 0);
  await act(async () => rendered.unmount());
});

test('actual unavailable renderer does not imply an expired review will later become eligible', async () => {
  const module = presentationLoader()('src/ui/reviews/AgreementReviewPresentation.tsx');
  let rendered;
  await act(async () => { rendered = create(React.createElement(module.AgreementReviewPresentation, presentationProps({ kind: 'unavailable' }))); });
  const state = rendered.root.findByType('StateView');
  assert.equal(state.props.title, 'Ocena nije dostupna');
  assert.match(state.props.body, /nakon završetka Dogovora, u roku od 14 dana/);
  assert.doesNotMatch(state.props.title, /još/);
  assert.equal(rendered.root.findAllByType('Action').length, 0);
  assert.equal(state.props.primary.label, 'Nazad na Dogovor');
  await act(async () => rendered.unmount());
});

test('actual screen checks an unknown outcome without sending, then an explicit retry retains the original immutable request', async () => {
  const writes = [], pending = [], listeners = new Set();
  let checks = 0, minted = 0, saved = false;
  const workspace = { data: context(), loading: false, busy: false, error: null, uncertain: false, saved: false,
    refresh: async () => { checks += 1; workspace.error = null; workspace.uncertain = false; },
    save: fn => {
      const work = (async () => {
        const result = await fn();
        if (result.ok) { workspace.data = result.podatak; workspace.saved = true; }
        else { workspace.error = result.poruka; workspace.uncertain = true; }
        return result;
      })();
      pending.push(work); return work;
    } };
  const load = loader({
    'react-native': { AppState: { addEventListener: (_type, fn) => { listeners.add(fn); return { remove: () => listeners.delete(fn) }; } } },
    'expo-router': { router: { canGoBack: () => false, replace: noop } },
    'src/data/needDetailPresentation.ts': { readableTitle: value => value },
    'src/hooks/useOwnedEditor.ts': { useOwnedEditor: () => workspace },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => { minted += 1; return REQUEST; } },
    'src/ui/reviews/AgreementReviewPresentation.tsx': { AgreementReviewPresentation: host('ReviewPresentation') },
    'src/data/reviewCommentsClientService.ts': { reviewCommentsClientService: {
      context: async () => ({ ok: true, podatak: context(saved ? { eligible: false, review: receipt() } : {}) }),
      submit: async input => { writes.push(structuredClone(input));
        if (writes.length === 1) return { ok: false, kod: 'REVIEW_OUTCOME_UNKNOWN', poruka: 'Ishod ocene nije potvrđen.' };
        saved = true; return { ok: true, podatak: receipt({ idempotentReplay: true }) };
      },
    } },
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: ACCOUNT }, accountRevision: 1 }) },
    'src/data/supabaseClient.ts': { supabaseKlijent: () => { throw new Error('NO_NETWORK'); } },
  });
  const Screen = load('src/ui/reviews/AgreementReviewScreen.tsx').AgreementReviewScreen;
  const props = { agreementId: AGREEMENT, accountId: ACCOUNT, accountRevision: 1 };
  let rendered;
  const current = () => rendered.root.findByType('ReviewPresentation').props;
  await act(async () => { rendered = create(React.createElement(Screen, props)); });
  await act(async () => current().view.onRate(5));
  await act(async () => { current().view.save.onPress(); await Promise.all(pending); });
  await act(async () => rendered.update(React.createElement(Screen, props)));
  assert.equal(writes.length, 1); assert.equal(current().view.attempt, true);
  assert.equal(current().view.editable, false); assert.equal(current().view.save.disabled, true);
  assert.equal(current().retry.label, 'Proverite sačuvanu ocenu');
  await act(async () => current().retry.onPress());
  await act(async () => rendered.update(React.createElement(Screen, props)));
  assert.equal(checks, 1); assert.equal(writes.length, 1, 'Check is read-only');
  assert.equal(current().view.save.label, 'Sačuvajte ocenu ponovo');
  await act(async () => { current().view.onRate(2); current().view.onToggleTag('ON_TIME'); });
  assert.equal(current().view.rating, 5, 'Unknown saved command stays immutable');
  await act(async () => { current().view.save.onPress(); await Promise.all(pending); });
  await act(async () => rendered.update(React.createElement(Screen, props)));
  assert.equal(writes.length, 2); assert.deepEqual(writes[1], writes[0]); assert.equal(minted, 1);
  assert.equal(current().view.kind, 'saved'); assert.equal(current().view.rating, 5);
  await act(async () => rendered.unmount());
});

test('mixed task review preserves both options with one category, a physical map binding and visible remote handoff', () => {
  const h = taskReviewHarness(async () => { throw new Error('NO_RPC_EXPECTED'); });
  const geography = { mode: 'STATIONARY', start: { city: 'Novi Sad' }, acceptsRemote: true };
  const handoff = { required: false };
  const fact = (key, value) => ({ id: null, key, value, displayValue: key, privacyClass: 'PUBLIC', source: 'EXPLICIT_USER_ANSWER', status: 'CONFIRMED' });
  const item = { action: 'REUSE_EXISTING', service: 'Časovi francuskog', mode: 'ON_SITE', categoryId: id(50), catalogVersion: 1, reason: 'Ista usluga' };
  const review = taskReplacementReview({
    publicProjection: [fact('need.category', item.service), fact('need.task_geography', geography), fact('need.handoff', handoff)],
    location: { taskCountryCode: 'RS', geography, exactAddress: null, accessNotes: null, resolvedLocation: { version: 1,
      binding: { taskCountryCode: 'RS', geography, exactAddress: null },
      points: [{ slot: 'start', latitudeE6: 45000000, longitudeE6: 19000000, origin: { kind: 'MANUAL_PIN' } }] } },
    classificationState: 'READY', classificationCandidates: [item, { ...item, mode: 'REMOTE', handoff }],
    classificationCatalogVersion: 1, classificationCatalogFingerprint: 'a'.repeat(32), reviewedServiceModes: [],
  });
  const decoded = h.decode(review, ACCOUNT);
  assert.ok(decoded);
  assert.equal(decoded.location.geography.acceptsRemote, true);
  assert.deepEqual(decoded.classificationCandidates.map(c => c.mode), ['ON_SITE', 'REMOTE']);
  const reject = patch => assert.equal(h.decode({ ...review, ...patch }, ACCOUNT), null);
  reject({ classificationCandidates: [item] });
  reject({ classificationCandidates: [item, item] });
  reject({ classificationCandidates: [item, { ...item, mode: 'REMOTE', handoff, categoryId: id(51) }] });
  reject({ classificationCandidates: [item, { ...item, mode: 'REMOTE' }] });
  reject({ publicProjection: review.publicProjection.filter(f => f.key !== 'need.handoff') });
  reject({ publicProjection: review.publicProjection.map(f => f.key === 'need.task_geography' ? { ...f, value: { mode: 'STATIONARY', start: { city: 'Novi Sad' } } } : f) });
  reject({ location: { ...review.location, resolvedLocation: { ...review.location.resolvedLocation,
    binding: { ...review.location.resolvedLocation.binding, geography: { mode: 'STATIONARY', start: { city: 'Novi Sad' } } } } } });
  const { classificationState, classificationCandidates, classificationCatalogVersion, classificationCatalogFingerprint, reviewedServiceModes, ...legacy } = review;
  assert.equal(h.decode(legacy, ACCOUNT), null);
});

test('typed Need review preserves the actual signed proposal, explicit mode and public handoff',()=>{
 const h=taskReviewHarness(async()=>{throw new Error('NO_RPC_EXPECTED')});
 const service='Časovi engleskog',fp='d'.repeat(64),handoff={required:false};
 const fact=(key,value)=>({id:id(80),key,value,displayValue:'Dogovoreno',privacyClass:'PUBLIC',source:'EXPLICIT_USER_ANSWER',status:'CONFIRMED'});
 const proposal={schema:'CATALOG_PROPOSAL_V2',version:3,catalogFingerprint:fp,action:'REUSE_EXISTING',service,mode:'REMOTE',categoryId:id(81),handoff};
 const review=taskReplacementReview({classificationCatalogSchema:'CATALOG_TREE_V2',classificationState:'READY',
  classificationCatalogVersion:3,classificationCatalogFingerprint:fp,classificationCandidates:[proposal],
  reviewedServiceModes:[{service,mode:'REMOTE'}],
  publicProjection:[fact('need.category',service),{...fact('need.handoff',handoff),id:id(82)}]});
 const decoded=h.decode(review,ACCOUNT);
 assert.ok(decoded);assert.deepEqual(decoded.classificationCandidates,[proposal]);assert.deepEqual(decoded.reviewedServiceModes,review.reviewedServiceModes);
 assert.deepEqual(h.decode(decoded,ACCOUNT),decoded,'the existing re-decode before confirmation retains the signed wire');
 for(const patch of [{classificationCatalogFingerprint:'d'.repeat(32)},{reviewedServiceModes:[]},{classificationCandidates:[{...proposal,mode:'ON_SITE'}]},{classificationCandidates:[{...proposal,handoff:{required:true}}]}])assert.equal(h.decode({...review,...patch},ACCOUNT),null);
 assert.equal(h.calls.length,0);
});
