export function boundedLevel(value: number) {
  return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : 0
}

export function levelFromDB(db: number) {
  return boundedLevel((db + 60) / 60)
}

// A read-only view of the same mono int16 buffer used by the recorder.
// Convert mean power to dBFS and map the useful speech range to [0,1].
export function levelFromPCM(data: ArrayBuffer) {
  if (data.byteLength < 2 || data.byteLength % 2) return 0
  const samples = new Int16Array(data)
  let power = 0
  for (let i=0; i<samples.length; ++i) power += samples[i] * samples[i]
  const db = 10 * Math.log10(power / samples.length / (32768 ** 2))
  return levelFromDB(db)
}
