'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const ACCOUNT_A = id(1), ACCOUNT_B = id(2), NEED = id(3), PROFILE = id(4);

test('application composer retires an old account read and renders only the new account draft', async () => {
  let account = ACCOUNT_A, revision = 1;
  const listeners = new Set(), firstOpportunity = deferred(), navigation = [], reads = [], memories = [], saved = [], submitted = [];
  const notify = () => { for (const listener of listeners) listener(); };
  const session = () => ({ user: { id: account }, accountRevision: revision });
  const need = { id: NEED, revizija: 3, rezimCene: 'MY_PRICE', osnovaCene: 'TOTAL',
    naslov: 'Posao', podrucjeTekst: 'Grad', vremeTekst: 'Po dogovoru', pokrivenost: { preostalo: 2 } };
  const source = {
    prilika: async () => { const owner = account; reads.push(owner); if (owner === ACCOUNT_A) await firstOpportunity.promise;
      return { id: NEED, primaNovePrijave: true }; },
    potreba: async () => need,
    mojRadnikProfil: async () => ({ id: PROFILE, stanje: 'ACTIVE' }),
    mojePrijave: async () => [],
    podnesiPrijavu: async command => { submitted.push(command); return { ok: true,
      podatak: { prijavaId: id(5), verzija: 1, hash: 'a'.repeat(64), osnovaCene: 'TOTAL' } }; },
  };
  const router = { canGoBack: () => false, back: () => navigation.push('back'),
    replace: route => navigation.push(route), push: route => navigation.push(route) };
  const h = createHarness({
    'src/store/sesija.ts': { sesijaSada: session,
      useSesija: () => React.useSyncExternalStore(fn => { listeners.add(fn); return () => listeners.delete(fn); }, sessionSnapshot, sessionSnapshot) },
    'src/store/uloga.ts': { useIzvor: () => source },
    'expo-router': { useLocalSearchParams: () => ({ id: NEED }),
      useRouter: () => router,
      useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/data/applicationCommandJournal.ts': { applicationCommandJournal: {
      load: async () => ({ state: 'ABSENT' }), save: async (record, current) => { assert.ok(current()); saved.push(record); },
      clear: async () => true } },
    'src/data/applicationSelectionClientService.ts': {
      applicationRefusalGuidance: () => null, boundedApplicationSelectionRead: value => value,
      conclusiveApplicationRefusal: () => false, readApplicationSubmitResult: async () => ({ ok: false }),
      readApplicationCapacity: async () => ({ ok: true, podatak: { capacity: 'PRIVATE', revision: 1 } }),
    },
    'src/data/applicationComposerDraftMemory.ts': {
      applicationComposerDraftMemory: { read: scope => { memories.push(scope.accountId); return { price: '100', people: '1', note: scope.accountId === ACCOUNT_A ? 'A note' : 'B note', start: null, end: null }; },
        remember: () => {}, clear: () => {} },
      reconcileApplicationCapacityDraft: draft => draft, reconcileApplicationExecutionDraft: draft => draft,
    },
    'src/data/needDetailPresentation.ts': { fixedApplicationPrice: () => 100 },
    'src/data/applicationServiceOfferGate.ts': { applicationScopeV2Built: () => false, APPLICATION_SCOPE_V2_UNAVAILABLE_MESSAGE: 'Unavailable' },
    'src/data/aiCorrectionIntent.ts': { rememberApplicationServiceSuggestion: () => null },
    'src/ui/workerProfile/ApplicationServiceOffer.tsx': { ApplicationReceiptServiceOffer: () => null },
  });
  let snapshot = session();
  function sessionSnapshot() { return snapshot; }
  h.stubs['src/ui/v2/ApplicationComposerPresentation.tsx'] = {
    ApplicationComposerPresentation: h.host('ApplicationComposerPresentation'), ComposerUnavailable: h.host('ComposerUnavailable') };
  const Route = h.load('src/app/(app)/prilike/[id]/prijava.tsx').default;
  const composer = tree => tree.root.findAllByType(h.host('ApplicationComposerPresentation'));
  const tree = await mount(Route);
  assert.deepEqual(reads, [ACCOUNT_A]);
  assert.equal(composer(tree).length, 0);

  await RTR.act(async () => { account = ACCOUNT_B; revision = 2; snapshot = session(); notify(); });
  assert.equal(composer(tree).length, 1);
  assert.equal(composer(tree)[0].props.draft.note, 'B note');
  assert.deepEqual(memories, [ACCOUNT_B], 'A read never reaches draft memory after the account changes');
  await RTR.act(async () => firstOpportunity.resolve());
  assert.equal(composer(tree)[0].props.draft.note, 'B note');
  assert.deepEqual(navigation, []);
  await RTR.act(async () => { await composer(tree)[0].props.submit(); });
  assert.equal(saved.length, 1, 'the command is journaled before dispatch');
  assert.equal(saved[0].accountId, ACCOUNT_B);
  assert.equal(submitted.length, 1);
  assert.equal(submitted[0].napomena, 'B note');
  assert.equal(composer(tree)[0].props.confirmed, true);
  const offer = composer(tree)[0].props.afterConfirmation;
  assert.equal(offer.props.input.accountId, ACCOUNT_B, 'fresh receipt offer belongs to B');
  await RTR.act(async () => offer.props.onDismiss());
  assert.equal(composer(tree)[0].props.afterConfirmation, undefined, 'receipt offer is one-use');
  assert.deepEqual(navigation, []);
  await unmount(tree);
});
