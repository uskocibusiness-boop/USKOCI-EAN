// Only for the file just encoded by Android. Never use picker originals.
// Its SDR image may be followed by an Ultra HDR gain map. Android 16
// preserves that map through a PNG conversion as well as through resizing.
// Leave unfamiliar inputs intact so the single-image checker rejects them.
function contains(data: Uint8Array, start: number, end: number, tag: string) {
  for (let at=start; at<=end-tag.length; at++) {
    if (data[at] !== tag.charCodeAt(0)) continue
    let n=1
    while (n<tag.length && data[at+n] === tag.charCodeAt(n)) n++
    if (n === tag.length) return true
  }
  return false
}

export function androidBaseImage(data: Uint8Array): Uint8Array {
  const size=data.length
  if (data[0]!==255 || data[1]!==216 || data[size-2]!==255 || data[size-1]!==217) return data
  let multi=false, gain=false
  let at=2
  for (let n=0; n<128 && at+4<size; n++) {
    if (data[at]!==255) break
    const type=data[at+1]
    const end=at+2+data[at+2]*256+data[at+3]
    if (end<at+4 || end>size) break
    if (type===226) {
      multi ||= contains(data,at+4,Math.min(at+8,end),'MPF\0')
      gain ||= contains(data,at+4,end,'urn:iso:std:iso:ts:21496:-1\0')
    } else if (type===225) {
      gain ||= contains(data,at+4,end,'http://ns.adobe.com/hdr-gain-map/')
    } else if (type===218) {
      if (!multi || !gain) break
      // Skip all segment payloads (including EXIF thumbnails). Only the
      // scan's EOI immediately followed by a new JPEG starts the gain map.
      for (let i=end; i+5<size; i++) {
        if (data[i]!==255 || data[i+1]!==217) continue
        if (data[i+2]===255 && data[i+3]===216) return data.subarray(0,i+2)
        break
      }
      break
    }
    at=end
  }
  return data
}
