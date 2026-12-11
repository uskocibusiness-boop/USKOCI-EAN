'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, unmount } = require('./ux-component-harness.cjs');

const uuid = n => '00000000-0000-4000-8000-' + String(n).padStart(12, '0');
const first = uuid(2), second = uuid(3), accountId = uuid(1), otherAccountId = uuid(7), assetId = uuid(4);
const ref = { agreementId: first, agreementVersion: 1, clientRequestId: uuid(5) };
const receipt = { ...ref, accountId, assetId, state: 'READY', attachedMessageId: null };

test('a new agreement render never exposes the previous agreement photo, even before focus effects run', async () => {
  const session = { user: { id: accountId }, accountRevision: 1 };
  const rendered = [];
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/agreementPhotoClientService.ts': { agreementPhotoClientService: {
      list: async (agreementId, identity) => ({ ok: true, podatak: agreementId === first && identity.accountId === accountId ? [receipt] : [] }),
      read: async () => ({ ok: true, podatak: receipt }),
    } },
    'src/data/agreementPhotoJournal.ts': { agreementPhotoJournal: {
      load: async (account, agreementId) => agreementId === first && account === accountId ? [ref] : [],
      clear: async () => {}, save: async () => {},
    } },
    'src/features/media/nativePhotoPicker.ts': { pickPreparedPhoto: async () => null, photoSelectionMessage: () => '' },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => uuid(6) },
  });
  const { useAgreementPhotos } = h.load('src/hooks/useAgreementPhotos.ts');
  const outbox = { getSnapshot: () => ({ capturing: false, entries: [] }) };
  function Host({ agreementId, viewerId }) {
    const photos = useAgreementPhotos(viewerId, agreementId, 1, true, outbox, outbox.getSnapshot());
    rendered.push({ agreementId, viewerId, assets: photos.selected.map(item => item.receipt?.assetId),
      saved: photos.saved.map(item => item.assetId) });
    return null;
  }
  const r = await mount(Host, { agreementId: first, viewerId: accountId });
  try {
    assert.ok(rendered.some(value => value.agreementId === first && value.assets.includes(assetId)));
    await RTR.act(async () => { r.update(React.createElement(Host, { agreementId: second, viewerId: accountId })); });
    assert.ok(rendered.some(value => value.agreementId === second));
    assert.ok(rendered.filter(value => value.agreementId === second).every(value =>
      !value.assets.includes(assetId) && !value.saved.includes(assetId)),
    'every render of the second agreement must hide the first agreement inventory');
    await RTR.act(async () => { r.update(React.createElement(Host, { agreementId: first, viewerId: accountId })); });
    rendered.length = 0;
    session.user.id = otherAccountId; session.accountRevision++;
    await RTR.act(async () => { r.update(React.createElement(Host, { agreementId: first, viewerId: otherAccountId })); });
    assert.ok(rendered.some(value => value.viewerId === otherAccountId));
    assert.ok(rendered.every(value => !value.assets.includes(assetId) && !value.saved.includes(assetId)),
      'every render of the next account must hide the prior account inventory');
  } finally { await unmount(r); }
});
