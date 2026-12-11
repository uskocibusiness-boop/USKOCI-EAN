'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('task photo offers same-key retry only after the server confirms the command is missing', async () => {
  const id = '00000000-0000-4000-8000-000000000001';
  const journal = new Map();
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  let receiptCode = 'MEDIA_UNAVAILABLE', uploads = 0;
  const h = createHarness({
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) } },
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    '@react-native-async-storage/async-storage': {
      getItem: async key => journal.get(key) ?? null,
      setItem: async (key, value) => { journal.set(key, value); },
      removeItem: async key => { journal.delete(key); },
    },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/serverReceipt.ts': { uuid: value => value === id },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => id },
    'src/features/media/nativePhotoPicker.ts': { pickPreparedPhotos: async () => ({ photos: [{ bytes: new ArrayBuffer(64), contentType: 'image/jpeg', width: 8, height: 8 }], rejected: 0, firstError: null }) },
    'src/data/mediaClientService.ts': { mediaClientService: {
      uploadTaskPhoto: async () => { uploads++; return { ok: false, kod: 'MEDIA_UNAVAILABLE', poruka: 'Mreža nije dostupna.' }; },
      readUploadCommand: async () => ({ ok: false, kod: receiptCode, poruka: 'Proverite vezu.' }),
      readTaskPhotos: async () => ({ ok: true, podatak: { photos: [] } }),
    } },
  });
  const { useTaskPhotoUploads } = h.load('src/ui/media/useTaskPhotoUploads.ts');
  function Probe() { return React.createElement('Probe', { model: useTaskPhotoUploads('draft-a') }); }
  const tree = await mount(Probe);
  const model = () => nodes(tree, node => node.type === 'Probe')[0].props.model;
  try {
    await RTR.act(async () => model().pick('LIBRARY'));
    assert.equal(uploads, 1);
    assert.equal(model().unconfirmed, true);
    assert.equal(model().items[0].retry, null, 'unknown receipt cannot authorize another upload');
    assert.equal(model().canRetry, false);
    await RTR.act(async () => model().retry());
    assert.equal(uploads, 1, 'retry press after a read failure must not resend');
    receiptCode = 'MEDIA_NOT_FOUND';
    await RTR.act(async () => model().refresh());
    assert.equal(model().items[0].retry, 'SAME', 'a confirmed missing command can reuse its original key');
    assert.equal(model().canRetry, true);
  } finally { await unmount(tree); }
});
