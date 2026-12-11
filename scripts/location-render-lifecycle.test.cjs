'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, unmount } = require('./ux-component-harness.cjs');

const focus = { useFocusEffect: effect => React.useEffect(effect, [effect]) };
const candidate = { label: 'Novi Sad', countryCode: 'RS', position: { latitude: 45.25113, longitude: 19.83429 }, origin: { kind: 'PROVIDER_CANDIDATE' } };
const action = (r, label) => r.root.findAllByType('V2Action').find(node => node.props.label === label);

test('Worker area disable retires a pending read and selection emits only a coarse point', async () => {
  const old = deferred();
  let calls = 0, cancelled = 0;
  const chosen = [];
  const resolver = { cancel: () => { cancelled++; }, search: () => ++calls === 1 ? old.promise
    : Promise.resolve({ status: 'PROPOSALS', candidates: [candidate] }) };
  const h = createHarness({
    'expo-router': focus,
    'src/data/productionLocationResolver.ts': { createProductionLocationResolver: () => resolver },
    'src/ui/location/LocationControls.tsx': { locationStyles: { section: {} } },
  });
  h.stubs['react-native'].Linking = { openURL: async () => {} };
  const { WorkerAreaSearch } = h.load('src/ui/location/WorkerAreaSearch.tsx');
  const props = { city: 'Novi Sad', countryCode: 'RS', scopeKey: 'account:1', disabled: false, resolver,
    onChoose: point => chosen.push(point) };
  const r = await mount(WorkerAreaSearch, props);
  try {
    await RTR.act(async () => { action(r, 'Pronađite područje za uneti grad').props.onPress(); });
    assert.equal(calls, 1);
    await RTR.act(async () => r.update(React.createElement(WorkerAreaSearch, { ...props, disabled: true })));
    await RTR.act(async () => old.resolve({ status: 'PROPOSALS', candidates: [candidate] }));
    assert.equal(r.root.findAllByProps({ label: 'Izaberite područje: Novi Sad' }).length, 0);
    await RTR.act(async () => r.update(React.createElement(WorkerAreaSearch, props)));
    assert.ok(cancelled >= 1);
    await RTR.act(async () => action(r, 'Pronađite područje za uneti grad').props.onPress());
    assert.equal(action(r, 'Izaberite područje: Novi Sad')?.props.label, 'Izaberite područje: Novi Sad');
    await RTR.act(async () => action(r, 'Izaberite područje: Novi Sad').props.onPress());
    assert.deepEqual(chosen, [{ latitude: 45.252, longitude: 19.834 }]);
  } finally { await unmount(r); }
});

test('disabling the point editor restores a confirmed pin, retains form text, and retires geocoder results', async () => {
  const pending = deferred();
  let cancelled = 0;
  const resolver = { cancel: () => { cancelled++; }, search: () => pending.promise,
    reverse: async () => ({ status: 'PROPOSALS', candidates: [] }) };
  const h = createHarness({
    'expo-router': focus,
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/data/configuredLocationResolver.ts': { createConfiguredLocationResolver: () => resolver },
    'src/data/nativeCurrentLocation.ts': { captureCurrentLocation: async () => ({ kind: 'CANCELLED' }) },
    'src/ui/permissions/locationPermission.ts': { askForLocation: async () => 'later' },
    'src/store/sesija.ts': { sesijaSada: () => ({ user: { id: 'account' }, accountRevision: 1 }) },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: (() => { let id = 0; return () => `id-${++id}`; })() },
    'src/lib/location.ts': { locationPrivateText: value => value },
    'src/ui/location/LocationControls.tsx': { LocationField: props => React.createElement('LocationField', props),
      LocationDetails: props => React.createElement('LocationDetails', props, props.children) },
    'src/ui/location/ResolvedPinMap.tsx': { ResolvedPinMap: props => React.createElement('ResolvedPinMap', props) },
    'src/ui/system/FlowFooter.tsx': { FlowFooter: props => React.createElement('FlowFooter', props, props.children) },
  });
  Object.assign(h.stubs['react-native'], { Modal: 'Modal', Linking: { openURL: async () => {} } });
  h.stubs['src/ui/system/tokens.ts'].sys.elevation = { soft: {} };
  const { LocationPointEditor } = h.load('src/ui/location/LocationPointEditor.tsx');
  const point = { slot: 'start', latitudeE6: 45250000, longitudeE6: 19830000, origin: { kind: 'MANUAL_PIN' }, address: 'Saved address' };
  const props = { slot: 'start', title: 'Polazak', point, scopeKey: 'account:1', disabled: false, countryCode: 'RS',
    initialQuery: 'Novi Sad', resolver, onInvalidate: () => {}, onConfirm: () => {} };
  const r = await mount(LocationPointEditor, props);
  const field = label => r.root.findAllByType('LocationField').find(node => node.props.label === label);
  const map = () => r.root.findAllByType('ResolvedPinMap')[0];
  try {
    await RTR.act(async () => field('Polazak — privatna adresa (opciono)').props.onChangeText('Typed address'));
    await RTR.act(async () => map().props.onChoose({ latitude: 45.31, longitude: 19.91 }));
    assert.deepEqual(map().props.position, { latitude: 45.31, longitude: 19.91 });
    await RTR.act(async () => { action(r, 'Pronađite na mapi').props.onPress(); });
    await RTR.act(async () => r.update(React.createElement(LocationPointEditor, { ...props, disabled: true })));
    assert.deepEqual(map().props.position, { latitude: 45.25, longitude: 19.83 });
    assert.equal(field('Polazak — privatna adresa (opciono)').props.value, 'Typed address');
    await RTR.act(async () => pending.resolve({ status: 'PROPOSALS', candidates: [candidate] }));
    assert.deepEqual(map().props.position, { latitude: 45.25, longitude: 19.83 });
    assert.ok(cancelled >= 1);
  } finally { await unmount(r); }
});
