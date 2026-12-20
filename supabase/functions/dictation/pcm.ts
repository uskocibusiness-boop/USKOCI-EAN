// The client sends signed 16-bit little-endian mono PCM, never a filename
// or an arbitrary container. Hardware can select a fallback rate.
export const maxSeconds = 30
export const rates = [8000,16000,22050,44100,48000] as const
export type Rate = typeof rates[number]

export function validRate(value: number): value is Rate {
  return rates.includes(value as Rate)
}
export function maxBytes(hz: Rate) { return maxSeconds * hz * 2 }
export function validLength(size: number, hz: Rate) {
  return Number.isInteger(size) && size % 2 === 0 && size >= hz * 0.6 && size <= maxBytes(hz)
}
export function cleanTranscript(text: unknown): string | undefined {
  if (typeof text !== 'string' || text.length > 2048 || /[\p{Cs}\p{Cf}\p{Cc}]/u.test(text.replace(/[\n\r\t]/g,''))) return
  const value = text.trim().replace(/\s+/gu, ' ')
  return /[\p{L}\p{N}]/u.test(value) ? value : undefined
}

/** Build our own WAV metadata. No ID, timestamp, device information or
 * location can hide in the file header. */
export function waveBytes(pcm: Uint8Array, hz: Rate): Uint8Array<ArrayBuffer> {
  if (!validRate(hz) || !validLength(pcm.length,hz)) throw Error('INVALID_AUDIO')
  const out = new Uint8Array(44 + pcm.byteLength)
  const view = new DataView(out.buffer)
  const tag = (pos: number, name: string) =>
    Array.from(name).forEach((ch,i) => view.setUint8(pos + i,ch.charCodeAt(0)))
  tag(0,'RIFF')
  view.setUint32(4,pcm.length + 36,true)
  tag(8,'WAVE')
  tag(12,'fmt ')
  view.setUint32(16,16,true)
  view.setUint16(20,1,true)
  view.setUint16(22,1,true)
  view.setUint32(24,hz,true)
  view.setUint32(28,hz * 2,true)
  view.setUint16(32,2,true)
  view.setUint16(34,16,true)
  tag(36,'data')
  view.setUint32(40,pcm.length,true)
  out.set(pcm,44)
  return out
}
