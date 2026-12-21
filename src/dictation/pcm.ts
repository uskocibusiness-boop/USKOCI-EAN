export const liveSeconds = 120
export const liveRate = 16_000
const block = 1_600 // 100 ms of mono PCM16
const radius = 24
const phases = 160 // exact phase grid for 44.1 kHz to 16 kHz
export type Frame = { data: ArrayBuffer; channels: number; sampleRate: number }

// Windowed sinc with a low-pass cutoff before decimation. Coefficients depend
// only on the hardware rate, and phase and history survive native frame edges.
function weights(rate: number, phase: number) {
  const taps = new Float32Array(radius * 2)
  const cutoff = .9 * Math.min(1, liveRate / rate)
  let total = 0
  for (let i = 0; i < taps.length; i++) {
    const x = i - radius + 1 - phase / phases
    const t = Math.PI * x * cutoff
    taps[i] = (t === 0 ? 1 : Math.sin(t) / t) * (.5 + .5 * Math.cos(Math.PI * x / radius))
    total += taps[i]
  }
  for (let i = 0; i < taps.length; i++) taps[i] /= total
  return taps
}

export function livePCM(emit: (bytes: ArrayBuffer) => void) {
  const history = new Float32Array(64)
  const filters: Float32Array[] = []
  let rate = 0, channels = 0, read = 0, written = 0, size = 0
  let first = 0, last = 0, done = false, audible = false
  let view = new DataView(new ArrayBuffer(block * 2))

  function flush() {
    if (!size) return
    const packet = size === block ? view.buffer : view.buffer.slice(0,size * 2)
    if (size !== block) new Uint8Array(view.buffer).fill(0)
    view = new DataView(new ArrayBuffer(block * 2))
    size = 0
    emit(packet)
  }
  function output(value: number) {
    const sample = Math.max(-32768, Math.min(32767, Math.round(value)))
    audible ||= sample !== 0
    view.setInt16(size * 2,sample,true)
    written++
    if (++size === block) flush()
  }
  function resample(final: boolean) {
    while (!done && written * rate < read * liveRate) {
      const pos = written * rate / liveRate
      const center = Math.floor(pos)
      if (!final && center + radius >= read) break
      const phase = Math.round((pos - center) * phases)
      const taps = filters[phase] ??= weights(rate,phase)
      let value = 0
      for (let i = 0; i < taps.length; i++) {
        const n = center - radius + i + 1
        value += taps[i] * (n < 0 ? first : n >= read ? last : history[n & 63])
      }
      output(value)
    }
  }
  function clear() {
    done = true
    new Uint8Array(view.buffer).fill(0)
    history.fill(0)
    first = last = size = 0
  }
  function push(frame: Frame) {
    if (done) return false
    const {sampleRate: hz,channels: count,data} = frame
    if (!Number.isInteger(hz) || hz < 8_000 || hz > 192_000 || (count !== 1 && count !== 2) ||
        !(data instanceof ArrayBuffer) || data.byteLength % (2 * count) ||
        (rate && (rate !== hz || channels !== count))) throw Error('AUDIO_FORMAT')
    rate = hz
    channels = count
    const input = new DataView(data)
    for (let i = 0; !done && i < data.byteLength && read < liveSeconds * rate; i += 2 * channels) {
      const left = input.getInt16(i,true)
      last = channels === 1 ? left : (left + input.getInt16(i + 2,true)) / 2
      if (!read) first = last
      history[read++ & 63] = last
      if (rate === liveRate) output(last)
      else resample(false)
    }
    return read >= liveSeconds * rate
  }
  function finish(minSamples = 0) {
    if (done) return false
    if (rate && rate !== liveRate) resample(true)
    if (written < minSamples) {
      clear()
      return false
    }
    flush()
    clear()
    return audible
  }
  return { push, finish, clear }
}
