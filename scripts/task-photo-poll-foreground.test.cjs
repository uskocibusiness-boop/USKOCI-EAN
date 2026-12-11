'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

test('duplicate active event does not postpone an already scheduled processing-photo check', async () => {
  let nextTimer = 0, reads = 0;
  const jobs = new Map(), listeners = new Set();
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const appState = { currentState: 'active', addEventListener(_name, listener) {
    listeners.add(listener); return { remove: () => listeners.delete(listener) };
  } };
  const emitState = async state => RTR.act(async () => {
    appState.currentState = state;
    for (const listener of [...listeners]) listener(state);
  });
  const setTimeoutFake = (callback, delay) => { assert.equal(delay, 3000); const id = ++nextTimer; jobs.set(id, callback); return id; };
  const clearTimeoutFake = id => { jobs.delete(id); };
  const h = createHarness({
    'react-native': { AppState: appState },
    'expo-router': { useFocusEffect: callback => React.useEffect(callback, [callback]) },
    '@react-native-async-storage/async-storage': { getItem: async () => null },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/features/media/nativePhotoPicker.ts': { pickPreparedPhotos: () => { throw Error('unexpected picker'); } },
    'src/data/mediaClientService.ts': { mediaClientService: { readTaskPhotos: async () => {
      reads++;
      return { ok: true, podatak: { photos: [{ assetId: 'asset-a', clientRequestId: 'request-a', scope: 'TASK', conversationId: 'draft-a', state: 'PROCESSING' }] } };
    } } },
  }, { 'src/ui/media/useTaskPhotoUploads.ts': { setTimeout: setTimeoutFake, clearTimeout: clearTimeoutFake } });
  const { useTaskPhotoUploads } = h.load('src/ui/media/useTaskPhotoUploads.ts');
  function Probe() { return React.createElement('Probe', { model: useTaskPhotoUploads('draft-a') }); }
  const r = await mount(Probe);
  assert.equal(reads, 1);
  assert.equal(jobs.size, 1);
  const [originalTimer] = jobs.keys();
  await emitState('active');
  assert.deepEqual([...jobs.keys()], [originalTimer], 'a redundant active notification keeps the original deadline');
  await RTR.act(async () => { const callback = jobs.get(originalTimer); jobs.delete(originalTimer); callback(); });
  assert.equal(reads, 2, 'the original deadline still checks the server');
  assert.equal(jobs.size, 1);
  await emitState('background');
  assert.equal(jobs.size, 0, 'background cancels the check');
  await emitState('active');
  assert.equal(jobs.size, 1, 'return to foreground starts a new check');
  assert.equal(nodes(r, n => n.type === 'Probe').length, 1);
  await unmount(r);
  assert.equal(jobs.size, 0);
});
