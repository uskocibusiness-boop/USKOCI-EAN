// Shared by the device and Edge. No dependencies or environment reads.
// Accept only the narrow baseline JPEG and single-track AAC formats we produce.
export type PhotoKind = 'AVATAR' | 'TASK_PHOTO' | 'MESSAGE_PHOTO' | 'SUPPORT_PHOTO'
export type MediaKind = PhotoKind | 'MESSAGE_VOICE'
export const photoLimit = 5 * 1024 * 1024
export const voiceLimit = 4 * 1024 * 1024
export const durationLimit = 120_000

function check(ok: unknown): asserts ok {
  if (!ok) throw new Error('INVALID_MEDIA')
}

// Strip all APP segments including embedded thumbnails, EXIF, XMP and ICC,
// and every comment. The server rejects a client that skipped this step.
export function cleanPhoto(data: Uint8Array, avatar = false, strict = false): Uint8Array<ArrayBuffer> {
  check(data.length >= 16 && data.length <= photoLimit && data[0] === 255 && data[1] === 216)
  const out = new Uint8Array(data.length)
  out.set(data.subarray(0, 2))
  let at = 2
  let offset = 2
  let quantization = false
  let huffman = false
  let components = 0
  let markerCount = 0
  while (at + 4 < data.length && ++markerCount <= 128) {
    const start = at
    check(data[at++] === 255)
    const marker = data[at++]
    const len = data[at] * 256 + data[at + 1]
    const end = at + len
    check(len >= 2 && end <= data.length)
    at += 2
    if ((marker >= 224 && marker <= 239) || marker === 254) {
      check(!strict)
      at = end
      continue
    }
    if (marker === 192) {
      check(!components && data[at] === 8)
      const height = data[at + 1] * 256 + data[at + 2]
      const width = data[at + 3] * 256 + data[at + 4]
      components = data[at + 5]
      check((components === 1 || components === 3) && len === 8 + 3 * components)
      check(width && height && Math.max(width, height) <= (avatar ? 768 : 2048))
    } else if (marker === 219) {
      check(len >= 67)
      quantization = true
    } else if (marker === 196) {
      check(len >= 20)
      huffman = true
    } else if (marker === 218) {
      check(components && quantization && huffman && len === 6 + 2 * components && data[at] === components)
      check(end + 2 < data.length && data[data.length - 2] === 255 && data[data.length - 1] === 217)
      for (let i = end; i < data.length - 2; i++) {
        if (data[i] !== 255) continue
        const next = data[++i]
        check(next === 0 || (next >= 208 && next <= 215))
      }
      out.set(data.subarray(start), offset)
      return out.subarray(0, offset + data.length - start)
    } else check(marker === 221 && len === 4) // DRI
    out.set(data.subarray(start, end), offset)
    offset += end - start
    at = end
  }
  throw new Error('INVALID_MEDIA')
}

type Box = { at: number; end: number }

// Keep chunk offsets valid by turning metadata boxes into zero-filled 'free'
// boxes in place. Duration is checked against both audio samples and clocks.
export function cleanVoice(input: Uint8Array, strict = false) {
  check(input.byteLength >= 64 && input.byteLength <= voiceLimit)
  const audio = new Uint8Array(input)
  const view = new DataView(audio.buffer)
  const u16 = (at: number) => view.getUint16(at)
  const u32 = (at: number) => view.getUint32(at)
  const u64 = (at: number) => {
    const n = u32(at) * 4294967296 + u32(at + 4)
    check(Number.isSafeInteger(n))
    return n
  }
  const tag = (at: number) => String.fromCharCode(...audio.subarray(at, at + 4))
  let budget = 160
  function boxes(parent: Box, allowed: string[], skip = 0) {
    const all = new Map<string,Box>()
    let pos = parent.at + skip
    while (pos < parent.end) {
      check(--budget > 0 && pos + 8 <= parent.end)
      const size = u32(pos)
      const name = tag(pos + 4)
      const at = pos + (size === 1 ? 16 : 8)
      const end = pos + (size === 1 ? u64(pos + 8) : size)
      check(at <= end && end <= parent.end)
      if (['free','skip','wide','udta','meta','uuid'].includes(name)) {
        if (strict) check(name === 'free' && !audio.subarray(at,end).some(Boolean))
        audio.set([102,114,101,101],pos + 4)
        audio.fill(0,at,end)
      } else {
        check(allowed.includes(name) && !all.has(name))
        all.set(name,{ at,end })
      }
      pos = end
    }
    const get = (name: string, min = 0) => {
      const item = all.get(name)
      check(item && item.end - item.at >= min)
      return item
    }
    get.has = (name: string) => all.has(name)
    return get
  }
  function clock(box: Box) {
    const v = audio[box.at]
    const offset = box.at + (v === 1 ? 20 : 12)
    check(v <= 1 && offset + (v === 1 ? 12 : 8) <= box.end)
    const scale = u32(offset)
    const duration = v === 1 ? u64(offset + 4) : u32(offset + 4)
    check(scale && duration && duration * 1000 <= scale * durationLimit)
    return { scale, duration }
  }
  const top = boxes({ at: 0, end: audio.length },['ftyp','moov','mdat'])
  const brand = top('ftyp',8)
  check(tag(4) === 'ftyp' && ['M4A ','isom','mp41','mp42','iso2','3gp4','3gp6'].includes(tag(brand.at)))
  const payload = top('mdat',1)
  const movie = boxes(top('moov'),['mvhd','trak'])
  const movieClock = clock(movie('mvhd'))
  const track = boxes(movie('trak'),['tkhd','edts','mdia'])
  const tkhd = track('tkhd',24)
  const long = audio[tkhd.at] === 1
  check(audio[tkhd.at] <= 1 && (!long || tkhd.end >= tkhd.at + 36))
  const trackLength = long ? u64(tkhd.at + 28) : u32(tkhd.at + 20)
  check(trackLength > 0 && trackLength * 1000 <= movieClock.scale * durationLimit)
  if (track.has('edts')) {
    const edits = boxes(track('edts'),['elst'])('elst',20)
    const large = audio[edits.at] === 1
    const count = u32(edits.at + 4)
    const size = large ? 20 : 12
    check(audio[edits.at] <= 1 && count <= 2 && edits.at + 8 + size * count === edits.end)
    let length = 0
    for (let at = edits.at + 8; at < edits.end; at += size) {
      length += large ? u64(at) : u32(at)
      check(u32(at + size - 4) === 65536)
    }
    check(length * 1000 <= movieClock.scale * durationLimit)
  }
  const media = boxes(track('mdia'),['mdhd','hdlr','minf'])
  check(tag(media('hdlr',24).at + 8) === 'soun')
  const { scale, duration } = clock(media('mdhd'))
  check(scale === 44100 || scale === 48000)
  const info = boxes(media('minf'),['dinf','smhd','stbl'])
  info('smhd',8)
  const refs = boxes(info('dinf'),['dref'])('dref',20)
  check(u32(refs.at + 4) === 1 && u32(refs.at + 8) === 12
    && tag(refs.at + 12) === 'url ' && u32(refs.at + 16) === 1)
  const table = boxes(info('stbl'),['stsd','stts','stsc','stsz','stco','co64','sgpd','sbgp'])
  const descriptions = table('stsd',8)
  check(u32(descriptions.at + 4) === 1)
  const sample = boxes(descriptions,['mp4a'],8)('mp4a',28)
  check(u16(sample.at + 6) === 1 && [1,2].includes(u16(sample.at + 16))
    && u16(sample.at + 18) === 16 && u16(sample.at + 24) === scale)
  const esds = boxes(sample,['esds','btrt'],28)('esds',8)

  // ISO/IEC 14496-1 descriptor lengths may occupy one to four bytes.
  function descriptor(position: number, name: number, limit: number): Box {
    check(audio[position++] === name)
    let size = 0
    for (let n = 0; n < 4; ++n) {
      check(position < limit)
      const part = audio[position++]
      size = size * 128 + (part & 127)
      if (!(part & 128)) {
        check(position + size <= limit)
        return { at: position, end: position + size }
      }
    }
    throw new Error('INVALID_MEDIA')
  }
  const es = descriptor(esds.at + 4,3,esds.end)
  check(es.at + 3 <= es.end && !(audio[es.at + 2] & 224))
  const decoder = descriptor(es.at + 3,4,es.end)
  check(decoder.at + 13 < decoder.end && audio[decoder.at] === 64 && audio[decoder.at + 1] >> 2 === 5)
  const asc = descriptor(decoder.at + 13,5,decoder.end)
  check(asc.at + 2 <= asc.end)
  const config = u16(asc.at)
  check(config >> 11 === 2 && ((config >> 7) & 15) === (scale === 44100 ? 4 : 3)
    && ((config >> 3) & 15) === 1)

  const sizes = table('stsz',12)
  const fixed = u32(sizes.at + 4)
  const frames = u32(sizes.at + 8)
  check(frames > 0 && frames * 1024 * 1000 <= scale * durationLimit)
  check(sizes.at + 12 + (fixed ? 0 : frames * 4) === sizes.end)
  // Only a self-contained single track is supported. Every byte outside
  // referenced samples is padding and must not carry private metadata.
  const large = table.has('co64')
  check(large !== table.has('stco'))
  const offsets = table(large ? 'co64' : 'stco',12)
  const chunks = u32(offsets.at + 4)
  check(chunks && chunks <= frames && offsets.at + 8 + chunks * (large ? 8 : 4) === offsets.end)
  const groups = table('stsc',20)
  const entries = u32(groups.at + 4)
  check(entries && entries <= chunks && groups.at + 8 + 12 * entries === groups.end)
  let cursor = payload.at
  function zeroPadding(to: number) {
    check(to >= cursor && to <= payload.end)
    if (strict) check(!audio.subarray(cursor,to).some(Boolean))
    audio.fill(0,cursor,to)
    cursor = to
  }
  let frame = 0
  let entry = groups.at + 8
  check(u32(entry) === 1)
  for (let n = 0; n < chunks; ++n) {
    if (entry + 12 < groups.end && u32(entry + 12) === n + 1) entry += 12
    const count = u32(entry + 4)
    check(u32(entry + 8) === 1 && count && count <= frames - frame)
    zeroPadding(large ? u64(offsets.at + 8 + n * 8) : u32(offsets.at + 8 + n * 4))
    for (let i = 0; i < count; ++i) {
      const length = fixed || u32(sizes.at + 12 + frame * 4)
      check(length > 0 && length <= 8192)
      cursor += length
      ++frame
    }
  }
  check(entry + 12 === groups.end && frame === frames)
  zeroPadding(payload.end)
  const times = table('stts',16)
  const changes = u32(times.at + 4)
  check(changes > 0 && changes <= frames && times.at + 8 + 8 * changes === times.end)
  let samples = 0
  let ticks = 0
  for (let i = times.at + 8; i < times.end; i += 8) {
    const count = u32(i)
    const delta = u32(i + 4)
    check(count > 0 && count <= frames && delta > 0 && delta <= 2048)
    samples += count
    ticks += count * delta
  }
  check(samples === frames && Math.abs(ticks - duration) <= 1024 && Math.abs(frames * 1024 - duration) <= 4096
    && ticks * 1000 <= scale * durationLimit)
  const durationMs = Math.ceil(Math.max(duration,ticks) * 1000 / scale)
  return { bytes: audio, durationMs }
}
