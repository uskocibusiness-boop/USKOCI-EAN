'use strict';
// WI-36 / F-076: a small file that declares a huge canvas is refused before any native decode.
// Real nativePhotoPicker; expo picker, manipulator and file system are inert substitutes. Not a device test.
const test = require('node:test');
const assert = require('node:assert/strict');
const { createHarness } = require('./ux-component-harness.cjs');

function harness(assets) {
  const files = new Map(), decoded = [], deleted = [];
  for (const a of assets) files.set(a.uri, 2_000_000);
  class File {
    constructor(uri) { this.uri = uri; }
    get exists() { return files.has(this.uri); }
    get size() { return files.get(this.uri) ?? 0; }
    delete() { deleted.push(this.uri); files.delete(this.uri); }
    async arrayBuffer() { return new ArrayBuffer(this.size); }
  }
  const h = createHarness({
    'expo-image-picker': { launchImageLibraryAsync: async () => ({ canceled: false, assets }), launchCameraAsync: async () => ({ canceled: true }) },
    'expo-image-manipulator': { SaveFormat: { JPEG: 'jpeg' }, ImageManipulator: { manipulate: uri => {
      decoded.push(uri); let size = null;
      return { resize(s) { size = s; }, release() {}, async renderAsync() { return { release() {}, async saveAsync() {
        const out = 'file:///cache/out-' + decoded.length + '.jpg'; files.set(out, 300_000);
        return { uri: out, width: size?.width ?? 1200, height: size?.height ?? 1200 }; } }; } };
    } } },
    'expo-file-system': { File, Paths: { cache: { uri: 'file:///cache/' } } },
    'src/ui/permissions/permissionAsk.ts': { askInContext: async () => 'allow' },
  });
  return { picker: h.load('src/features/media/nativePhotoPicker.ts'), decoded, deleted };
}
const asset = (n, width, height) => ({ uri: `file:///cache/ImagePicker/p${n}.jpg`, width, height, fileSize: 2_000_000 });

test('huge declared canvas is refused before decode; ordinary and 50 MP photos still prepare', async () => {
  const bomb = asset(1, 30_000, 30_000), tall = asset(2, 200, 20_000), fifty = asset(3, 8160, 6120), normal = asset(4, 4000, 3000);
  const h = harness([bomb, tall, fifty, normal]);
  const selection = await h.picker.pickPreparedPhotos('LIBRARY', () => true, { limit: 4 });
  assert.equal(selection.photos.length, 2); assert.equal(selection.rejected, 2);
  assert.equal(selection.firstError.code, 'DIMENSIONS');
  assert.deepEqual(h.decoded, [fifty.uri, normal.uri], 'the oversized canvases never reach the native decoder');
  for (const a of [bomb, tall]) assert.ok(h.deleted.includes(a.uri), 'their picker cache copies are removed');
  assert.equal(h.picker.photoSelectionSkipped(selection.rejected, selection.firstError), '2 fotografije nisu dodate. Fotografija ima previše piksela; izaberite manju.');
  assert.equal(h.picker.photoSelectionMessage(selection.firstError), 'Fotografija ima previše piksela za pripremu na telefonu. Izaberite manju fotografiju.');
});

test('limits are explicit and formal copy is used for every picker message', () => {
  const { picker } = harness([]);
  assert.equal(picker.photoDimensionsDecodable(8160, 6120), true);
  assert.equal(picker.photoDimensionsDecodable(8160, 6400), false, 'over 52 MP');
  assert.equal(picker.photoDimensionsDecodable(16_385, 100), false, 'edge limit');
  assert.equal(picker.photoDimensionsDecodable(0, 100), false);
  assert.equal(picker.photoDimensionsDecodable(1.5, 100), false);
  for (const code of ['PERMISSION', 'SIZE', 'DIMENSIONS', 'PROCESSING']) {
    const text = picker.photoSelectionMessage(new picker.PhotoSelectionError(code)) + ' ' + picker.photoSelectionSkipped(1, new picker.PhotoSelectionError(code));
    assert.doesNotMatch(text, /\b(?:Pokušaj|izaberi|tvoj|ti)\b/, code);
  }
});
