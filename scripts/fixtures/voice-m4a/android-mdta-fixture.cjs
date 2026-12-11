'use strict';
// Synthetic container fixture, not an Android recording. The AAC sample bytes
// stay those of v2_16k_default.m4a; only moov metadata is appended. Layout follows
// AOSP MPEG4Writer::writeMoovLevelMetaBox/writeHdlr/writeKeys/writeIlst:
// https://android.googlesource.com/platform/frameworks/av/+/master/media/libstagefright/MPEG4Writer.cpp
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const u32 = n => { const b = Buffer.alloc(4); b.writeUInt32BE(n); return b; };
const atom = (type, ...parts) => {
  const data = Buffer.concat(parts), name = typeof type === 'number' ? u32(type) : Buffer.from(type, 'ascii');
  assert.equal(name.length, 4); return Buffer.concat([u32(data.length + 8), name, data]);
};
function appendAndroidMdta(base, entries = [{ key: 'com.android.version', value: '15' }]) {
  const bytes = Buffer.from(base); let moov = -1;
  for (let at = 0; at < bytes.length;) {
    const size = bytes.readUInt32BE(at);
    assert.ok(size >= 8 && at + size <= bytes.length);
    if (bytes.toString('ascii', at + 4, at + 8) === 'moov') moov = at;
    at += size;
  }
  assert.ok(moov >= 0);
  assert.equal(moov + bytes.readUInt32BE(moov), bytes.length, 'append after existing moov leaves all media offsets unchanged');
  const keys = entries.map(e => atom('mdta', Buffer.from(e.key, 'utf8')));
  const values = entries.map((e, i) => atom(i + 1, atom('data', u32(e.kind ?? 1), u32(0),
    e.kind && e.kind !== 1 ? u32(e.value) : Buffer.from(e.value, 'utf8'))));
  const meta = atom('meta', atom('hdlr', u32(0), u32(0), Buffer.from('mdta'), Buffer.alloc(13)),
    atom('keys', u32(0), u32(entries.length), ...keys), atom('ilst', ...values));
  const result = Buffer.concat([bytes, meta]);
  result.writeUInt32BE(bytes.readUInt32BE(moov) + meta.length, moov);
  return new Uint8Array(result);
}
module.exports = { appendAndroidMdta };
if (require.main === module) {
  fs.writeFileSync(path.join(__dirname, 'v5_android_mdta_synthetic.m4a'),
    appendAndroidMdta(fs.readFileSync(path.join(__dirname, 'v2_16k_default.m4a'))));
}
