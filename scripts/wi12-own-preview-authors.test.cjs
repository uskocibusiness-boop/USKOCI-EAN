'use strict';
// WI-12 / FA-080: on the owner's own public preview, only the owner's face is owned media with the owner's letters.
// A review author is read as someone else's photo, with that author's own stand-in.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { React, createHarness, ROOT } = require('./ux-component-harness.cjs');
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const OWN = id(1), AUTHOR = id(2);
const ProfilePhoto = props => React.createElement('ProfilePhoto', props);
const h = createHarness({ 'src/ui/media/ContextPhotos.tsx': { ProfilePhoto } });
const { ownPreviewPhoto } = h.load('src/ui/profile/ownPreviewPhoto.tsx');
const read = rel => fs.readFileSync(path.join(ROOT, rel), 'utf8');

test('owner face: owned media with the owner letters', () => {
  const el = ownPreviewPhoto(OWN, 'Marko Marković')(OWN, 72);
  assert.equal(el.props.own, true); assert.equal(el.props.initial, 'Marko Marković'); assert.equal(el.props.profileId, OWN);
});

test('review author: never owned media, never the owner letters, keeps the author stand-in', () => {
  const stand = React.createElement('Avatar', { initials: 'AN' });
  const el = ownPreviewPhoto(OWN, 'Marko Marković')(AUTHOR, 40, stand);
  assert.notEqual(el.props.own, true); assert.equal(el.props.initial, undefined);
  assert.equal(el.props.fallback, stand); assert.equal(el.props.profileId, AUTHOR);
});

test('no own profile id known: nobody is treated as the owner', () => {
  for (const own of [null, undefined, '']) assert.notEqual(ownPreviewPhoto(own, 'Marko')(AUTHOR, 40).props.own, true);
});

test('wiring: the profile route uses the helper, and the sheet forwards the author stand-in to the drawer', () => {
  const route = read('src/app/(app)/profil.tsx');
  assert.match(route, /photo=\{ownPreviewPhoto\(publicView\.data\?\.profilId, identity\?\.ime\)\}/);
  assert.doesNotMatch(route, /photo=\{\(profileId, size\) => <ProfilePhoto[^}]*own \/>\}/, 'the old drawer marked every face as own');
  const sheet = read('src/ui/system/PublicProfileSheet.tsx');
  assert.match(sheet, /photo\(authorProfileId, size, fallback\) \?\? fallback/);
});
