import assert from 'node:assert/strict'
import test from 'node:test'
import { isPrivateMediaCacheFile } from '../../src/media/cache-name.ts'

test('local cleanup recognizes both native audio cache folders and only our generated filenames', () => {
  const base = 'uskoci-media-11111111-2222-4333-8444-555555555555'
  const voice = base+'.m4a'
  for (const relative of [voice,'Audio/'+voice,'ExpoAudio/'+voice,base+'.jpg']) {
    assert.ok(isPrivateMediaCacheFile(relative))
  }
  for (const other of [
    'ExpoAudio/'+base+'.jpg','Audio/'+base+'.jpg','ImagePicker/'+base+'.jpg',
    'ExpoAudio/recording-'+voice,'ExpoAudio/'+voice+'.bak','ExpoAudio/'+voice+'\n',
    '/'+voice,'../'+voice,'Audio/../'+voice,'ExpoAudio%2f'+voice,'file:///'+voice,
    'uskoci-media-'+ '-'.repeat(36) +'.m4a','uskoci-media-1.m4a','',
  ]) assert.equal(isPrivateMediaCacheFile(other),false)
})
