// WI-35 / FA-019: four archived FFmpeg AAC-LC fixtures plus a synthetic AOSP mdta
// layout. No fixture here claims to be a recording from a physical phone. The
// pre-WI-35 parser rejected the four originals (VOICE_FORMAT_UNSUPPORTED).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { inspectVoiceM4a } from '../supabase/functions/_shared/voiceM4a.mjs';
import androidFixture from './fixtures/voice-m4a/android-mdta-fixture.cjs';
const { appendAndroidMdta } = androidFixture;

const DIR = path.join(path.dirname(fileURLToPath(import.meta.url)), 'fixtures', 'voice-m4a');
const FIXTURES = {
  'v1_44k_faststart.m4a': ['c02d9f19a03cbb539104f6a2db6e772598dfe613d40815043f9f68d3f09eb396', 1000],
  'v2_16k_default.m4a': ['6d8efa401d324d08e8fd16f356b38a43042e797ec853bfe2b583e358a3b41b7d', 1000],
  'v3_48k_bitexact.m4a': ['e2a078f0b724dff6e51a1a9af3202f3a051090ea54ec305633ee23667e1c9b85', 1500],
  'v4_22k_noedit.m4a': ['d0707ebcf0597d259fc47613e7106a440b2046e3b255af1c77962ab2149dfaac', 1046],
  'v5_android_mdta_synthetic.m4a': ['3d73a7d8dd19ed1b90fd68055680503c869929e84eeb02849b6f9f938645a4b6', 1000],
};
const load = name => {
  const bytes = new Uint8Array(fs.readFileSync(path.join(DIR, name)));
  assert.equal(createHash('sha256').update(bytes).digest('hex'), FIXTURES[name][0], `${name} is the archived fixture`);
  return bytes;
};
const find = (bytes, type, from = 0) => {
  for (let i = from; i + 8 <= bytes.length; i++) {
    if (String.fromCharCode(...bytes.subarray(i + 4, i + 8)) === type) return i;
  }
  throw new Error(`no ${type}`);
};
const put32 = (b, o, v) => { b[o] = v >>> 24; b[o + 1] = (v >>> 16) & 255; b[o + 2] = (v >>> 8) & 255; b[o + 3] = v & 255; };
const get32 = (b, o) => ((b[o] << 24) >>> 0) + (b[o + 1] << 16) + (b[o + 2] << 8) + b[o + 3];
const code = bytes => { try { inspectVoiceM4a(bytes); return 'ACCEPTED'; } catch (e) { return e.code; } };

test('four archived AAC-LC fixtures and one synthetic Android metadata layout retain presented duration', () => {
  for (const [name, [, ms]] of Object.entries(FIXTURES)) {
    const result = inspectVoiceM4a(load(name));
    assert.equal(result.contentType, 'audio/mp4');
    assert.equal(result.durationMs, ms, name);
  }
});

test('AOSP-style mdta metadata is admitted without changing the existing audio sample bytes', () => {
  const base = load('v2_16k_default.m4a'), generated = appendAndroidMdta(base);
  assert.deepEqual(generated, load('v5_android_mdta_synthetic.m4a'), 'fixture is reproducible from the archived audio');
  const mdat = find(base, 'mdat'), end = mdat + get32(base, mdat);
  assert.deepEqual(generated.subarray(mdat, end), base.subarray(mdat, end), 'all AAC bytes and offsets are unchanged');
  const numeric = appendAndroidMdta(base, [
    { key: 'com.android.version', value: '15' }, { key: 'com.android.manufacturer', value: 'Synthetic' },
    { key: 'com.android.capture.fps', kind: 23, value: 0x41f00000 },
    { key: 'synthetic.signed', kind: 67, value: 0xffffffff }, { key: 'synthetic.unsigned', kind: 77, value: 32 },
  ]);
  assert.equal(code(numeric), 'ACCEPTED', 'the exact four AOSP scalar data types are bounded and ignored');
  const result = inspectVoiceM4a(generated);
  assert.equal(result.byteSize, generated.length); assert.equal(result.durationMs, 1000);
});

test('Android metadata cannot introduce another handler, bad indexes, extra values or unbounded payload', () => {
  const original = load('v2_16k_default.m4a'), base = appendAndroidMdta(original, [
    { key: 'com.android.version', value: '15' }, { key: 'com.android.model', value: 'Synthetic' },
  ]);
  const meta = original.length, hdlr = find(base, 'hdlr', meta), keys = find(base, 'keys', meta);
  const ilst = find(base, 'ilst', meta), data = find(base, 'data', meta), item2 = ilst + 8 + get32(base, ilst + 8);
  const handler = base.slice(); handler.set(Buffer.from('soun'), hdlr + 16);
  assert.equal(code(handler), 'VOICE_FORMAT_UNSUPPORTED', 'only the metadata handler is allowed');
  const namespace = base.slice(); namespace.set(Buffer.from('url '), keys + 20);
  assert.equal(code(namespace), 'VOICE_FORMAT_UNSUPPORTED', 'no external namespace');
  const count = base.slice(); put32(count, keys + 12, 3);
  assert.equal(code(count), 'VOICE_CONTAINER_INVALID', 'keys must exactly cover their declared entries');
  const index = base.slice(); put32(index, ilst + 12, 3);
  assert.equal(code(index), 'VOICE_CONTAINER_INVALID', 'value cannot point outside the keys table');
  const duplicate = base.slice(); put32(duplicate, item2 + 4, 1);
  assert.equal(code(duplicate), 'VOICE_CONTAINER_INVALID', 'a key has exactly one value');
  const size = base.slice(); put32(size, ilst + 8, get32(base, ilst) + 1);
  assert.equal(code(size), 'VOICE_CONTAINER_INVALID', 'nested entry cannot escape its parent');
  const kind = base.slice(); put32(kind, data + 8, 13);
  assert.equal(code(kind), 'VOICE_FORMAT_UNSUPPORTED', 'images or opaque blobs are not mdta scalar data');
  const locale = base.slice(); put32(locale, data + 12, 1);
  assert.equal(code(locale), 'VOICE_FORMAT_UNSUPPORTED', 'only the writer locale is supported');
  const malformed = base.slice(); malformed[data + 16] = 0xff;
  assert.equal(code(malformed), 'VOICE_CONTAINER_INVALID', 'declared UTF-8 must be valid');
  assert.equal(code(appendAndroidMdta(original, [{ key: 'com.android.version', value: 'x'.repeat(513) }])),
    'VOICE_FORMAT_UNSUPPORTED', 'each ignored value is bounded');
  assert.equal(code(appendAndroidMdta(original, Array.from({ length: 17 }, (_, i) => ({ key: `key.${i}`, value: '15' })))),
    'VOICE_FORMAT_UNSUPPORTED', 'metadata table count is bounded');
  assert.equal(code(appendAndroidMdta(original, [{ key: 'same', value: '15' }, { key: 'same', value: '16' }])),
    'VOICE_CONTAINER_INVALID', 'key names are unique');
  assert.equal(code(appendAndroidMdta(original, Array.from({ length: 16 }, (_, i) => ({ key: `key.${i}`, value: 'x'.repeat(256) })))),
    'VOICE_FORMAT_UNSUPPORTED', 'whole metadata box remains below 4 KiB');
  assert.equal(code(base.slice(0, -1)), 'VOICE_CONTAINER_INVALID', 'truncated metadata is never accepted');
});

test('edit lists other than a priming trim are rejected', () => {
  const base = load('v2_16k_default.m4a'), elst = find(base, 'elst'), entry = elst + 16;
  const rate = base.slice(); put32(rate, entry + 8, 0x20000);
  assert.equal(code(rate), 'VOICE_FORMAT_UNSUPPORTED', 'media rate 2.0');
  const empty = base.slice(); put32(empty, entry + 4, 0xffffffff);
  assert.equal(code(empty), 'VOICE_FORMAT_UNSUPPORTED', 'empty edit');
  const skip = base.slice(); put32(skip, entry + 4, 8000);
  assert.equal(code(skip), 'VOICE_FORMAT_UNSUPPORTED', 'half-second skip is not priming');
  const short = base.slice(); put32(short, entry, get32(base, entry) - 100);
  assert.equal(code(short), 'VOICE_CONTAINER_INVALID', 'segment shorter than the movie');
  const two = base.slice(); put32(two, elst + 12, 2);
  assert.equal(code(two), 'VOICE_FORMAT_UNSUPPORTED', 'more than one edit');
});

test('sample groups other than consistent AAC roll groups are rejected', () => {
  const base = load('v1_44k_faststart.m4a'), sgpd = find(base, 'sgpd'), sbgp = find(base, 'sbgp');
  const kind = base.slice(); kind.set([0x72, 0x61, 0x70, 0x20], sgpd + 12);
  assert.equal(code(kind), 'VOICE_FORMAT_UNSUPPORTED', "non-'roll' grouping");
  const roll = base.slice(); roll[sgpd + 24] = 0; roll[sgpd + 25] = 5;
  assert.equal(code(roll), 'VOICE_FORMAT_UNSUPPORTED', 'forward roll distance');
  const over = base.slice(); put32(over, sbgp + 20, get32(base, sbgp + 20) + 1);
  assert.equal(code(over), 'VOICE_CONTAINER_INVALID', 'grouping covers more samples than exist');
  const index = base.slice(); put32(index, sbgp + 24, 2);
  assert.equal(code(index), 'VOICE_CONTAINER_INVALID', 'group index past the description table');
  const alone = base.slice(); alone.set([0x66, 0x72, 0x65, 0x65], sbgp + 4);
  assert.equal(code(alone), 'VOICE_FORMAT_UNSUPPORTED', 'unknown box in the sample table');
});

test('AAC config extensions other than the SBR-absent sync extension are rejected', () => {
  const base = load('v3_48k_bitexact.m4a'), at = find(base, 'esds');
  const config = base.indexOf(0x56, at + 30);
  assert.deepEqual([...base.subarray(config, config + 3)], [0x56, 0xe5, 0x00]);
  const sbr = base.slice(); sbr[config + 2] = 0x80;
  assert.equal(code(sbr), 'VOICE_FORMAT_UNSUPPORTED', 'SBR present');
  const other = base.slice(); other[config] = 0x55;
  assert.equal(code(other), 'VOICE_FORMAT_UNSUPPORTED', 'other sync extension');
});

test('metadata stays opaque, small and only in moov; structure damage is still invalid', () => {
  const base = load('v2_16k_default.m4a'), moov = find(base, 'moov'), udta = find(base, 'udta', moov);
  assert.equal(get32(base, moov) + moov, base.length, 'moov is last');
  assert.equal(get32(base, udta) + udta, base.length, 'udta is last in moov');
  const big = new Uint8Array(base.length + 4096); big.set(base);
  put32(big, moov, get32(base, moov) + 4096); put32(big, udta, get32(base, udta) + 4096);
  assert.equal(code(big), 'VOICE_FORMAT_UNSUPPORTED', 'udta over 4 KiB');
  const fits = new Uint8Array(base.length + 64); fits.set(base);
  put32(fits, moov, get32(base, moov) + 64); put32(fits, udta, get32(base, udta) + 64);
  assert.equal(code(fits), 'ACCEPTED', 'opaque padding inside a small udta');
  const twice = base.slice(); twice.set([0x75, 0x64, 0x74, 0x61], find(base, 'edts') + 4);
  assert.equal(code(twice), 'VOICE_FORMAT_UNSUPPORTED', 'udta inside trak');
  assert.equal(code(base.slice(0, base.length - 10)), 'VOICE_CONTAINER_INVALID', 'truncated');
  const stereo = load('v4_22k_noedit.m4a'), es = find(stereo, 'esds'), cfg = stereo.indexOf(0x56, es + 30) - 2;
  const st = stereo.slice(); st[cfg + 1] = (st[cfg + 1] & ~0x78) | (2 << 3);
  assert.equal(code(st), 'VOICE_FORMAT_UNSUPPORTED', 'stereo');
});
