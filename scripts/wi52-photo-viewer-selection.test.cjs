'use strict';
// WI-52 FA-092: the shared photo viewer keeps the photo that was opened (by its asset), not its position. A list change keeps the same
// photo open; a removed photo closes the viewer and is not opened again if it comes back.
const test = require('node:test');
const assert = require('node:assert/strict');
const { React, RTR, createHarness, mount, nodes, unmount } = require('./ux-component-harness.cjs');

function hook() {
  const h = createHarness();
  h.stubs['src/ui/media/PhotoViewer.tsx'] = { PhotoViewer: h.host('PhotoViewer'), PhotoPages: h.host('PhotoPages') };
  // Inert drawing parts: this test reads which photo the viewer is handed.
  h.stubs['src/ui/media/AuthorizedPhoto.tsx'] = { AuthorizedPhoto: h.host('AuthorizedPhoto') };
  h.stubs['src/ui/Press.tsx'] = { Press: h.host('Press') };
  h.stubs['src/ui/Text.tsx'] = { T: h.host('T') };
  h.stubs['src/ui/system/FactArt.tsx'] = { FactArt: h.host('FactArt') };
  h.stubs['src/ui/system/Glyph.tsx'] = { Glyph: h.host('Glyph') };
  h.stubs['src/ui/media/jpegDataUri.ts'] = { jpegDataUri: () => '' };
  return h.load('src/ui/media/PhotoAttachTiles.tsx').usePhotoViewer;
}
const tile = id => ({ key: id, state: { kind: 'READY', assetId: id } });

test('the opened photo stays open through reorder and insert, and closes when removed', async () => {
  const usePhotoViewer = hook();
  let api;
  function Probe({ tiles }) { api = usePhotoViewer(tiles, {}, 'Fotografije'); return api.viewer; }
  const r = await mount(Probe, { tiles: [tile('a'), tile('b'), tile('c')] });
  const shown = () => { const v = nodes(r, n => n.type === 'PhotoViewer')[0]; return v ? v.props.photos[v.props.index].assetId : null; };
  await RTR.act(async () => api.openFor(tile('b'))());
  assert.equal(shown(), 'b');
  await RTR.act(async () => r.update(React.createElement(Probe, { tiles: [tile('x'), tile('c'), tile('a'), tile('b')] })));
  assert.equal(shown(), 'b', 'a new photo in front and a reorder keep the same photo open');
  await RTR.act(async () => r.update(React.createElement(Probe, { tiles: [tile('x'), tile('c'), tile('a')] })));
  assert.equal(shown(), null, 'the open photo was removed: the viewer closes, it does not show its neighbour');
  await RTR.act(async () => r.update(React.createElement(Probe, { tiles: [tile('b'), tile('c')] })));
  assert.equal(shown(), null, 'it does not reopen by itself when the photo comes back');
  await RTR.act(async () => api.openFor(tile('c'))());
  const v = nodes(r, n => n.type === 'PhotoViewer')[0];
  await RTR.act(async () => v.props.onIndex(0));
  assert.equal(shown(), 'b', 'paging moves to the photo at that place');
  await unmount(r);
});
