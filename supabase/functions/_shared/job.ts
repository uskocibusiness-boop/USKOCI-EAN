// Independent server job credentials never enter a mobile bundle.
export async function authorized(given: string, expected: string) {
  if (expected.length < 32 || expected.length > 512 || /\s/.test(expected) || given.length > 512 || !given) return false
  const hash = async (x: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(x)))
  const [a,b] = await Promise.all([hash(given),hash(expected)])
  let changed = 0
  for (let i = 0; i < a.length; i++) changed |= a[i] ^ b[i]
  return changed === 0
}
