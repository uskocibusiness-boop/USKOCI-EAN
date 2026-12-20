import { CryptoDigestAlgorithm, digest, getRandomValues, randomUUID } from 'expo-crypto'

// auth-js needs these two Web Crypto APIs to generate a native PKCE
// verifier and an S256 challenge on Hermes. Keep native implementations.
export function ensurePkceSupport() {
  if (!globalThis.crypto) Object.defineProperty(globalThis,'crypto',{
    value: { getRandomValues, randomUUID }, configurable:true,
  })
  if (!crypto.getRandomValues) Object.defineProperty(crypto,'getRandomValues',{ value:getRandomValues })
  if (!crypto.subtle) Object.defineProperty(crypto,'subtle',{
    configurable:true,
    value: {
      digest(algorithm: string, bytes: Uint8Array<ArrayBuffer>) {
        if (algorithm !== CryptoDigestAlgorithm.SHA256) throw new Error('UNSUPPORTED_DIGEST')
        return digest(CryptoDigestAlgorithm.SHA256,bytes)
      },
    },
  })
  if (typeof TextEncoder === 'undefined' || typeof btoa !== 'function') throw new Error('PKCE_UNAVAILABLE')
}
