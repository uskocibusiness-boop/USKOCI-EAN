'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, unmount } = require('./ux-component-harness.cjs');

const noop = () => {};
const shown = (r, type) => nodes(r, n => n.type === type)[0];
const redraw = (r, C) => RTR.act(async () => r.update(React.createElement(C)));

test('own public profile sheet belongs to the account visit that opened it', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  const pending = [];
  const source = { mojRadnikProfil: async () => null };
  const h = createHarness({
    'expo-router': { router: {}, useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source },
    'src/data/ownProfileClientService.ts': { ownProfileClientService: { read: async accountId => ({ accountId, profileId: `${accountId}-profile`, kind: 'REQUESTER', ime: accountId, grad: null, stanje: 'ACTIVE' }) } },
    'src/data/publicProfileClientService.ts': { publicProfileClientService: { javniProfil: profileId => { const read = deferred(); pending.push({ profileId, read }); return read.promise; } } },
    'src/data/authClientService.ts': { authClientService: {} },
    'src/ui/system/ConfirmSheet.tsx': { useConfirmSheet: () => ({ close: noop, sheet: null }) },
    'src/hooks/useWorkerExecutionModes.ts': { useWorkerExecutionModes: () => ({ view: null }) },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove: noop }) };
  for (const [file, name] of [
    ['src/ui/profile/ProfileHubPresentation.tsx', 'ProfileHub'],
    ['src/ui/system/PublicProfileSheet.tsx', 'PublicProfileSheet'],
    ['src/ui/media/ContextPhotos.tsx', 'ProfilePhoto'],
    ['src/ui/profile/ProfileWorkSummary.tsx', 'ProfileWorkSummary'],
    ['src/ui/reviews/AccountReputation.tsx', 'AccountReputation'],
  ]) h.stubs[file] = { [name]: h.host(name), PROFILE_AVATAR: 48 };
  const C = h.load('src/app/(app)/profil.tsx').default;
  const r = await mount(C, {});
  try {
    await RTR.act(async () => shown(r, 'ProfileHub').props.onViewPublic());
    assert.equal(pending[0].profileId, 'account-a-profile');
    assert.equal(shown(r, 'ProfileHub').props.sheet.props.state.loading, true);
    session.user = { id: 'account-b' }; session.accountRevision = 2;
    await redraw(r, C);
    assert.equal(shown(r, 'ProfileHub').props.sheet, undefined);
    await RTR.act(async () => pending[0].read.resolve({ profilId: 'account-a-profile' }));
    assert.equal(shown(r, 'ProfileHub').props.sheet, undefined, 'late account A read stays hidden');
    await RTR.act(async () => shown(r, 'ProfileHub').props.onViewPublic());
    assert.equal(pending[1].profileId, 'account-b-profile');
    await RTR.act(async () => pending[1].read.resolve({ profilId: 'account-b-profile' }));
    assert.equal(shown(r, 'ProfileHub').props.sheet.props.state.data.profilId, 'account-b-profile');
    await RTR.act(async () => shown(r, 'ProfileHub').props.sheet.props.onClose());
    await RTR.act(async () => shown(r, 'ProfileHub').props.onViewPublic());
    await RTR.act(async () => pending[2].read.reject(new Error('OFFLINE')));
    assert.deepEqual(shown(r, 'ProfileHub').props.sheet.props.state, { loading: false, data: null }, 'failed read stays retryable');
  } finally { await unmount(r); }
});

test('task poster sheet follows the displayed task and account, not a late profile read', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  let taskId = 'task-a';
  const taskData = Object.fromEntries(['task-a', 'task-b'].map(id => [id, { prilika: { id, narucilacProfilId: `${id}-poster`, narucilacIme: id, priblizno: null, primaNovePrijave: true }, request: 0, relation: { kind: 'NONE' } }]));
  const pending = [];
  let safety = { onPress: noop, busy: false, error: null };
  const source = { javniProfil: profileId => { const read = deferred(); pending.push({ profileId, read }); return read.promise; } };
  const h = createHarness({
    'react-native': { Share: { share: async () => {} } },
    'expo-router': { useLocalSearchParams: () => ({ id: taskId }), useRouter: () => ({}), useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source },
    'src/hooks/useFocusedResource.ts': { useFocusedResource: () => ({ loading: false, error: null,
      data: taskData[taskId], refresh: async () => {} }) },
    'src/ui/v2/detail/useTaskFit.ts': { useTaskFit: () => null },
    'src/ui/qa/useTaskQaInline.ts': { useTaskQaInline: () => ({ state: { phase: 'idle' }, retry: noop }) },
    'src/ui/safety/useSafetyEntry.ts': { useSafetyEntry: () => safety },
    'src/ui/media/ContextPhotos.tsx': { NeedPhotos: () => null, ProfilePhoto: () => null },
    'src/ui/location/LocationMapPreview.tsx': { LocationMapPreview: () => null },
    'src/ui/qa/TaskQaInline.tsx': { TaskQaInline: () => null },
    'src/ui/v2/PublicNeedPresentation.tsx': { PublicNeedPresentation: null },
  });
  h.stubs['src/ui/v2/PublicNeedPresentation.tsx'].PublicNeedPresentation = h.host('PublicNeedPresentation');
  const C = h.load('src/app/(app)/prilike/[id].tsx').default;
  const r = await mount(C, {});
  try {
    const oldOpen = shown(r, 'PublicNeedPresentation').props.onRequesterProfile;
    await RTR.act(async () => oldOpen());
    assert.equal(pending[0].profileId, 'task-a-poster');
    assert.equal(shown(r, 'PublicNeedPresentation').props.requesterProfile.loading, true);
    taskId = 'task-b';
    await redraw(r, C);
    assert.equal(shown(r, 'PublicNeedPresentation').props.requesterProfile, null);
    await RTR.act(async () => pending[0].read.resolve({ profilId: 'task-a-poster' }));
    assert.equal(shown(r, 'PublicNeedPresentation').props.requesterProfile, null);
    await RTR.act(async () => oldOpen());
    assert.equal(pending.length, 1, 'retired task press cannot start another read');
    await RTR.act(async () => shown(r, 'PublicNeedPresentation').props.onRequesterProfile());
    assert.equal(pending[1].profileId, 'task-b-poster');
    await RTR.act(async () => pending[1].read.resolve({ profilId: 'task-b-poster' }));
    assert.equal(shown(r, 'PublicNeedPresentation').props.requesterProfile.data.profilId, 'task-b-poster');
    await RTR.act(async () => shown(r, 'PublicNeedPresentation').props.onCloseRequesterProfile());
    await RTR.act(async () => shown(r, 'PublicNeedPresentation').props.onRequesterProfile());
    await RTR.act(async () => pending[2].read.reject(new Error('OFFLINE')));
    assert.deepEqual(shown(r, 'PublicNeedPresentation').props.requesterProfile, { loading: false, data: null }, 'task poster read can recover');
    safety = { onPress: noop, busy: true, error: null };
    await redraw(r, C);
    safety = { onPress: noop, busy: false, error: 'Old task safety lookup failed' };
    await redraw(r, C);
    assert.equal(shown(r, 'PublicNeedPresentation').props.safety.error, 'Old task safety lookup failed');
    taskId = 'task-a';
    safety = { onPress: noop, busy: false, error: null };
    await redraw(r, C);
    assert.equal(shown(r, 'PublicNeedPresentation').props.safety.error, null,
      'new task cannot show the prior task\'s failed safety action');
    session.user = { id: 'account-b' }; session.accountRevision = 2;
    await redraw(r, C);
    assert.equal(shown(r, 'PublicNeedPresentation').props.requesterProfile, null);
  } finally { await unmount(r); }
});

test('public task renders before the private relation and retry reads only the missing relation', async () => {
  const session = { user: { id: 'account-a' }, accountRevision: 1 };
  let taskId = 'a';
  const tasks = [], roles = [], actions = [];
  const source = {
    prilika: async id => { tasks.push(id); return { id, narucilacProfilId: id + '-poster', primaNovePrijave: true }; },
    odnosiPremaZadacima: ([id], options) => {
      const read = deferred(); roles.push({ id, read, signal: options?.signal }); return read.promise;
    },
  };
  const h = createHarness({
    'expo-router': { useLocalSearchParams: () => ({ id: taskId }), useRouter: () => ({ navigate: arg => actions.push(arg) }),
      useFocusEffect: fn => React.useEffect(fn, [fn]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/store/uloga.ts': { useIzvor: () => source },
    'src/ui/v2/detail/useTaskFit.ts': { useTaskFit: () => null },
    'src/ui/qa/useTaskQaInline.ts': { useTaskQaInline: () => ({ state: { phase: 'idle' }, retry: noop }) },
    'src/ui/safety/useSafetyEntry.ts': { useSafetyEntry: noop },
    'src/ui/media/ContextPhotos.tsx': { NeedPhotos: () => null, ProfilePhoto: () => null },
    'src/ui/location/LocationMapPreview.tsx': { LocationMapPreview: () => null },
    'src/ui/qa/TaskQaInline.tsx': { TaskQaInline: () => null },
  });
  h.native.AppState = { currentState: 'active', addEventListener: () => ({ remove: noop }) };
  h.stubs['src/ui/v2/PublicNeedPresentation.tsx'] = { PublicNeedPresentation: h.host('PublicNeedPresentation') };
  const C = h.load('src/app/(app)/prilike/[id].tsx').default;
  const r = await mount(C, {});
  const view = () => shown(r, 'PublicNeedPresentation').props;
  try {
    assert.equal(view().need.id, 'a');
    assert.equal(view().relationPending, true);
    assert.equal(view().canApply, false);
    taskId = 'b';
    await redraw(r, C);
    assert.equal(roles[0].signal.aborted, true);
    await RTR.act(async () => roles[0].read.resolve({ relation: () => ({ kind: 'NONE' }) }));
    assert.equal(view().need.id, 'b');
    assert.equal(view().relationPending, true);
    await RTR.act(async () => roles[1].read.reject(Error('OFFLINE')));
    assert.equal(view().relationPending, false);
    assert.equal(view().relation.kind, 'UNKNOWN');
    await RTR.act(async () => view().apply());
    assert.equal(actions.length, 0);
    await RTR.act(async () => view().retry());
    assert.deepEqual(tasks, ['a', 'b']);
    assert.equal(roles[2].id, 'b');
    await RTR.act(async () => roles[2].read.resolve({ relation: () => ({ kind: 'NONE' }) }));
    assert.equal(view().canApply, true);
    await RTR.act(async () => view().apply());
    assert.deepEqual(actions, [{ pathname: '/prilike/[id]/prijava', params: { id: 'b' } }]);
  } finally { await unmount(r); }
});
