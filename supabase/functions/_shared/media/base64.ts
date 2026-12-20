export function base64(bytes: Uint8Array): string {
  const parts: string[] = []
  // Full chunks end at a multiple of three bytes, so only the last can have padding.
  for (let i = 0; i < bytes.length; i += 12_288) {
    parts.push(btoa(String.fromCharCode(...bytes.subarray(i,i + 12_288))))
  }
  return parts.join('')
}
