'use strict';
// Production gallery and owned read hook; native hosts only. No Android/pixel claim.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, deferred, mount, nodes, target, press, unmount } = require('./ux-component-harness.cjs');

const photos = [
  { assetId: 'portrait', width: 600, height: 1200, contentType: 'image/jpeg' },
  { assetId: 'panorama', width: 1600, height: 400, contentType: 'image/jpeg' },
];
const ok = (items = photos, needId = 'need') => ({ ok: true, podatak: { needId, photos: items, authoritative: true } });
const failure = { ok: false, kod: 'MEDIA_UNAVAILABLE', poruka: 'Fotografije nisu učitane.' };
function galleryHarness(read) {
  let session = { user: { id: 'account-a' }, accountRevision: 1 }, failedBytes = false;
  const h = createHarness({
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/mediaClientService.ts': { mediaClientService: { readNeedPhotos: id => read(id, session.user.id) } },
    'src/ui/media/ownPhotoCache.ts': { ownPhotoCache: {} },
    'src/ui/media/AuthorizedPhoto.tsx': { AuthorizedPhoto: 'AuthorizedPhoto' },
    'src/ui/media/PhotoViewer.tsx': {
      PhotoPages: p => React.createElement('PhotoPages', p, failedBytes
        ? p.photos.map(item => React.createElement(React.Fragment, { key: item.assetId }, p.unavailable(item.assetId))) : null),
      PhotoViewer: 'PhotoViewer',
    },
  });
  return { NeedPhotos: h.load('src/ui/media/ContextPhotos.tsx').NeedPhotos,
    switchAccount: () => { session = { user: { id: 'account-b' }, accountRevision: 2 }; },
    failBytes: value => { failedBytes = value; } };
}
const pages = r => nodes(r, n => n.type === 'PhotoPages');
const status = r => nodes(r, n => n.props.testID === 'task-photo-status');

test('pending metadata is explicit; authoritative no-photo result leaves no gallery or empty frame', async () => {
  const waiting = deferred(); let reads = 0;
  const { NeedPhotos } = galleryHarness(() => { reads++; return waiting.promise; });
  const r = await mount(NeedPhotos, { needId: 'need' });
  assert.equal(status(r).length, 1);
  assert.equal(nodes(r, n => n.props.accessibilityState?.busy === true).length, 1);
  assert.equal(pages(r).length, 0);
  await RTR.act(async () => waiting.resolve(ok([])));
  assert.equal(status(r).length, 0); assert.equal(pages(r).length, 0);
  assert.equal(reads, 1);
  await unmount(r);
});

test('list failure stays distinct from no photos and only explicit retry reads again', async () => {
  let reads = 0;
  const { NeedPhotos } = galleryHarness(async () => ++reads === 1 ? failure : ok());
  const r = await mount(NeedPhotos, { needId: 'need' });
  assert.equal(reads, 1); assert.equal(status(r).length, 1); assert.equal(pages(r).length, 0);
  await press(target(r, 'Pokušajte ponovo'));
  assert.equal(reads, 2); assert.equal(status(r).length, 0);
  assert.deepEqual(pages(r)[0].props.photos, photos);
  assert.deepEqual(pages(r)[0].props.context, { needId: 'need' });
  assert.equal(pages(r)[0].props.readAllForUnavailable, true, 'published gallery still checks hidden failures for removal');
  await unmount(r);
});

test('if every image fails the gallery offers compact recovery instead of a large empty frame or false absence', async () => {
  let reads = 0;
  const h = galleryHarness(async () => { reads++; return ok(); }); h.failBytes(true);
  const r = await mount(h.NeedPhotos, { needId: 'need' });
  assert.equal(status(r).length, 1); assert.equal(pages(r).length, 0);
  assert.equal(reads, 1);
  h.failBytes(false); await press(target(r, 'Pokušajte ponovo'));
  assert.equal(status(r).length, 0); assert.equal(pages(r).length, 1);
  assert.equal(reads, 1, 'retry of failed bytes does not issue a new list mutation or unrelated read');
  assert.deepEqual(pages(r)[0].props.context, { needId: 'need' });
  await unmount(r);
});

test('a failed photo in one task does not hide the same asset in the next task', async () => {
  const reads = [];
  const h = galleryHarness(async needId => { reads.push(needId); return ok([photos[0]], needId); });
  h.failBytes(true);
  const r = await mount(h.NeedPhotos, { needId: 'first-need' });
  assert.equal(status(r).length, 1, 'the first task hides its failed photo');
  h.failBytes(false);
  await RTR.act(async () => r.update(React.createElement(h.NeedPhotos, { needId: 'second-need' })));
  assert.deepEqual(reads, ['first-need', 'second-need']);
  assert.equal(status(r).length, 0);
  assert.equal(pages(r).length, 1, 'a new task must get its own image-read outcome');
  assert.equal(pages(r)[0].props.context.needId, 'second-need');
  await unmount(r);
});

test('late metadata from the previous account cannot create its gallery after account switch', async () => {
  const previous = deferred(), next = deferred(); const reads = [];
  const h = galleryHarness((id, account) => { reads.push([id, account]); return account === 'account-a' ? previous.promise : next.promise; });
  const r = await mount(h.NeedPhotos, { needId: 'need' });
  h.switchAccount();
  await RTR.act(async () => r.update(React.createElement(h.NeedPhotos, { needId: 'need' })));
  await RTR.act(async () => previous.resolve(ok()));
  assert.equal(pages(r).length, 0);
  await RTR.act(async () => next.resolve(ok([])));
  assert.equal(status(r).length, 0); assert.equal(pages(r).length, 0);
  assert.deepEqual(reads, [['need', 'account-a'], ['need', 'account-b']]);
  await unmount(r);
});

test('inline portrait and panorama preserve full content, measured pages and exact read context through resize', async () => {
  const h = createHarness({
    'src/ui/media/AuthorizedPhoto.tsx': { AuthorizedPhoto: 'AuthorizedPhoto' },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
  });
  const { PhotoPages } = h.load('src/ui/media/PhotoViewer.tsx');
  const context = { needId: 'need' }, chosen = [], opened = [];
  const r = await mount(PhotoPages, { context, photos, index: 1, onIndex: i => chosen.push(i), onOpen: i => opened.push(i) });
  const viewport = () => nodes(r, n => n.props.testID === 'task-photo-viewport')[0];
  await RTR.act(async () => viewport().props.onLayout({ nativeEvent: { layout: { width: 320, height: 240 } } }));
  const images = () => nodes(r, n => n.type === 'AuthorizedPhoto');
  assert.equal(images().length, 1, 'only the chosen page reads before a swipe');
  for (const item of images()) {
    assert.equal(item.props.contentFit, 'contain'); assert.equal(item.props.needId, 'need');
    assert.deepEqual(item.props.style, { width: 320, height: 240, aspectRatio: undefined, borderRadius: 0 });
  }
  await RTR.act(async () => images()[0].props.open.onPress()); assert.deepEqual(opened, [1]);
  await RTR.act(async () => viewport().props.onLayout({ nativeEvent: { layout: { width: 430, height: 322.5 } } }));
  const pager = nodes(r, n => n.props.testID === 'task-photo-pages')[0];
  assert.equal(pager.props.contentOffset.x, 430, 'resize retains selected photo');
  for (const item of images()) assert.equal(item.props.style.width, 430);
  await RTR.act(async () => pager.props.onScroll({ nativeEvent: { contentOffset: { x: 215 } } }));
  assert.equal(images().length, 2, 'both partly visible pages may read during a swipe');
  await RTR.act(async () => pager.props.onMomentumScrollEnd({ nativeEvent: { contentOffset: { x: 9999 } } }));
  assert.deepEqual(chosen, [1], 'settled page is clamped to existing photos');
  await unmount(r);
});

test('message viewer reads only visible pages and releases a page after it leaves the viewport', async () => {
  const mounted = [], released = [];
  function TrackedPhoto(p) {
    React.useEffect(() => { mounted.push(p.assetId); return () => released.push(p.assetId); }, [p.assetId]);
    return React.createElement('AuthorizedPhoto', p);
  }
  const h = createHarness({
    'src/ui/media/AuthorizedPhoto.tsx': { AuthorizedPhoto: TrackedPhoto },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
  }); h.native.Modal = 'Modal';
  const { PhotoViewer } = h.load('src/ui/media/PhotoViewer.tsx');
  const gallery = [...photos, { assetId: 'third' }];
  function Probe() {
    const [index, setIndex] = React.useState(0);
    return React.createElement(PhotoViewer, { context: { agreementId: 'agreement', messageId: 'message' },
      photos: gallery, index, onIndex: setIndex, onClose() {} });
  }
  const r = await mount(Probe);
  const viewport = () => nodes(r, n => n.props.testID === 'task-photo-viewer-viewport')[0];
  const pager = () => nodes(r, n => n.props.testID === 'task-photo-viewer-pages')[0];
  await RTR.act(async () => viewport().props.onLayout({ nativeEvent: { layout: { width: 320, height: 600 } } }));
  assert.deepEqual(mounted, ['portrait']);
  await RTR.act(async () => pager().props.onScroll({ nativeEvent: { contentOffset: { x: 80 } } }));
  assert.deepEqual(mounted, ['portrait', 'panorama'], 'a second page starts reading as it becomes visible');
  assert.deepEqual(released, []);
  await RTR.act(async () => pager().props.onMomentumScrollEnd({ nativeEvent: { contentOffset: { x: 320 } } }));
  assert.deepEqual(released, ['portrait'], 'unmount lets AuthorizedPhoto abort its old visit');
  assert.equal(nodes(r, n => n.type === 'AuthorizedPhoto').length, 1);
  assert.equal(nodes(r, n => n.type === 'AuthorizedPhoto')[0].props.messageId, 'message');
  await unmount(r);
  assert.deepEqual(released, ['portrait', 'panorama']);
  assert.equal(mounted.includes('third'), false, 'hidden third photo never starts a read');
});

test('published task can still check hidden photos so failed pages leave the gallery', async () => {
  const h = createHarness({
    'src/ui/media/AuthorizedPhoto.tsx': { AuthorizedPhoto: 'AuthorizedPhoto' },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
  });
  const { PhotoPages } = h.load('src/ui/media/PhotoViewer.tsx');
  const gallery = [...photos, { assetId: 'third' }];
  const r = await mount(PhotoPages, { context: { needId: 'need' }, photos: gallery, index: 0, onIndex() {},
    readAllForUnavailable: true, unavailable: assetId => React.createElement('Lost', { assetId }) });
  const viewport = nodes(r, n => n.props.testID === 'task-photo-viewport')[0];
  await RTR.act(async () => viewport.props.onLayout({ nativeEvent: { layout: { width: 320, height: 240 } } }));
  const images = nodes(r, n => n.type === 'AuthorizedPhoto');
  assert.deepEqual(images.map(image => image.props.assetId), gallery.map(photo => photo.assetId));
  assert.deepEqual(images.map(image => image.props.unavailable.props.assetId), gallery.map(photo => photo.assetId));
  await unmount(r);
});

test('full viewer retains private context, uses Reduce Motion and closes through Android Back', async () => {
  const h = createHarness({
    'src/ui/media/AuthorizedPhoto.tsx': { AuthorizedPhoto: 'AuthorizedPhoto' },
    'react-native-safe-area-context': { SafeAreaView: 'SafeAreaView' },
    'src/ui/system/ScreenChrome.tsx': { ChromeIconButton: 'ChromeIconButton' },
    'src/ui/system/motion.ts': { useReducedMotion: () => true },
  }); h.native.Modal = 'Modal';
  const { PhotoViewer } = h.load('src/ui/media/PhotoViewer.tsx');
  const context = { agreementId: 'agreement', messageId: 'message' }; let closed = 0;
  const r = await mount(PhotoViewer, { context, photos, index: 1, onIndex() {}, onClose() { closed++; } });
  const viewport = nodes(r, n => n.props.testID === 'task-photo-viewer-viewport')[0];
  await RTR.act(async () => viewport.props.onLayout({ nativeEvent: { layout: { width: 360, height: 640 } } }));
  for (const item of nodes(r, n => n.type === 'AuthorizedPhoto')) {
    assert.equal(item.props.contentFit, 'contain'); assert.equal(item.props.agreementId, 'agreement');
    assert.equal(item.props.messageId, 'message'); assert.equal(item.props.open, undefined);
  }
  const modal = nodes(r, n => n.type === 'Modal')[0]; assert.equal(modal.props.animationType, 'none');
  await RTR.act(async () => modal.props.onRequestClose()); assert.equal(closed, 1);
  await unmount(r);
});

test('task upload memory is scoped to account incarnation and draft without deleting an old journal', async () => {
  let session = { user: { id: 'account-a' }, accountRevision: 1 };
  const oldId = '00000000-0000-4000-8000-000000000001';
  const oldKey = 'uskoci:media-upload:account-a:TASK:draft-a';
  const journal = new Map([[oldKey, oldId]]);
  const commands = [], reads = [], renders = [];
  const h = createHarness({
    'react-native': { AppState: { currentState: 'active', addEventListener: () => ({ remove() {} }) } },
    'expo-router': { useFocusEffect: cb => React.useEffect(cb, [cb]) },
    '@react-native-async-storage/async-storage': {
      getItem: async key => journal.get(key) ?? null,
      setItem: async (key, value) => { journal.set(key, value); },
      removeItem: async key => { journal.delete(key); },
    },
    'src/store/sesija.ts': { useSesija: () => session, sesijaSada: () => session },
    'src/data/serverReceipt.ts': { uuid: value => value === oldId },
    'src/lib/idempotencija.ts': { noviUuidZahtevId: () => { throw Error('unexpected upload'); } },
    'src/features/media/nativePhotoPicker.ts': { pickPreparedPhotos: () => { throw Error('unexpected pick'); } },
    'src/data/mediaClientService.ts': { mediaClientService: {
      readUploadCommand: async id => { commands.push([session.user.id, id]); return { ok: false, kod: 'MEDIA_NOT_FOUND' }; },
      readTaskPhotos: async id => { reads.push([session.user.id, id]); return { ok: true, podatak: { photos: [] } }; },
    } },
  });
  const { useTaskPhotoUploads } = h.load('src/ui/media/useTaskPhotoUploads.ts');
  function Probe({ draft }) {
    const model = useTaskPhotoUploads(draft);
    renders.push({ draft, account: session.user.id, ids: model.items.map(x => x.requestId), unconfirmed: model.unconfirmed });
    return React.createElement('Probe', { model });
  }
  const r = await mount(Probe, { draft: 'draft-a' });
  const model = () => nodes(r, n => n.type === 'Probe')[0].props.model;
  assert.equal(model().unconfirmed, true);
  assert.deepEqual(model().items.map(x => x.requestId), [oldId]);
  await RTR.act(async () => r.update(React.createElement(Probe, { draft: 'draft-b' })));
  assert.equal(model().loaded, true); assert.equal(model().unconfirmed, false); assert.equal(model().items.length, 0);
  assert.equal(commands.length, 1);
  assert.ok(renders.filter(x => x.draft === 'draft-b').every(x => !x.ids.length && !x.unconfirmed));
  assert.equal(journal.get(oldKey), oldId);
  await RTR.act(async () => r.update(React.createElement(Probe, { draft: 'draft-a' })));
  assert.deepEqual(commands, [['account-a', oldId], ['account-a', oldId]]);
  session = { user: { id: 'account-b' }, accountRevision: 2 };
  await RTR.act(async () => r.update(React.createElement(Probe, { draft: 'draft-a' })));
  assert.equal(model().loaded, true); assert.equal(model().unconfirmed, false); assert.equal(model().items.length, 0);
  assert.ok(renders.filter(x => x.account === 'account-b').every(x => !x.ids.length && !x.unconfirmed));
  assert.equal(commands.length, 2); assert.equal(journal.get(oldKey), oldId);
  assert.deepEqual(reads, [['account-a','draft-a'],['account-a','draft-b'],['account-a','draft-a'],['account-b','draft-a']]);
  await unmount(r);
});
