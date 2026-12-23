import { cleanPhoto, photoLimit } from '../../media/format.ts'
import { bounded } from '../deadline.ts'
import { hostedProject } from '../interview/transport.ts'
import { isPlain } from '../moderation/normalize.ts'
import { base64 } from './base64.ts'

type Storage = { base: string; service: string; send: typeof fetch }
type JpegFile = { mediaId: string; bytes: number; sha256: string }
type InlinePhoto = { mimeType: 'image/jpeg'; data: string }
const turnLimit = 12 * 1024 * 1024
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i
const invalid = () => new Error('INVALID_PHOTO_RESPONSE')

// Only a missing object or verified, unusable bytes require a new selection.
// An arbitrary storage exception (even one named INVALID_MEDIA) cannot opt in.
export class InvalidTurnPhoto extends Error {
  constructor() { super('INVALID_MEDIA') }
}

export function photoId(value: unknown): value is string {
  return typeof value === 'string' && uuid.test(value)
}

export function privateStorage(config: Omit<Storage,'service'> & { service?: string }): config is Storage {
  if (!hostedProject(config.base)) return false
  const origin = new URL(config.base)
  return !origin.port && origin.origin === config.base &&
    typeof config.service === 'string' && !!config.service && !/\s/.test(config.service)
}

export function jpegFile(value: unknown): value is JpegFile {
  if (!isPlain(value) || Object.keys(value).length !== 3 ||
      !['mediaId','bytes','sha256'].every(key => Object.hasOwn(value,key))) return false
  const { mediaId,bytes,sha256 } = value
  return photoId(mediaId) && typeof bytes === 'number' && Number.isSafeInteger(bytes) &&
    bytes >= 16 && bytes <= photoLimit && typeof sha256 === 'string' && /^[a-f0-9]{64}$/.test(sha256)
}

// Upper bounds apply even to chunked responses lacking Content-Length.
export async function readPhotoBytes(response: Response, limit: number, signal: AbortSignal, exact = false) {
  if (!response.ok || response.redirected) {
    void response.body?.cancel().catch(() => {})
    throw invalid()
  }
  return readBytes(response,limit,signal,exact)
}

async function readBytes(response: Response, limit: number, signal: AbortSignal, exact = false) {
  const header = response.headers.get('content-length')
  const reader = response.body?.getReader()
  if (!reader) throw invalid()
  const stop = () => { void reader.cancel().catch(() => {}) }
  signal.addEventListener('abort',stop,{ once: true })
  try {
    if (signal.aborted ||
      (header !== null && (!/^\d+$/.test(header) || Number(header) > limit ||
        (exact && Number(header) !== limit)))) throw invalid()
    let offset = 0
    const bytes = new Uint8Array(limit)
    while (!signal.aborted) {
      const { done,value } = await reader.read()
      if (done) break
      if (value.length > limit - offset) throw invalid()
      bytes.set(value,offset)
      offset += value.length
    }
    if (signal.aborted || (exact && offset !== limit) || !offset) throw invalid()
    return bytes.subarray(0,offset)
  } finally {
    signal.removeEventListener('abort',stop)
    stop()
  }
}

// Both routes receive these references exclusively from authorized database reads.
// No client URL, bucket name or path can be supplied in a reference.
export async function loadPrivateJpeg(config: Storage, file: JpegFile, signal: AbortSignal) {
  if (signal.aborted || !privateStorage(config) || !jpegFile(file)) throw invalid()
  const { mediaId,bytes,sha256 } = file
  const key = config.service
  const url = config.base + '/storage/v1/object/uskoci-media/' + mediaId.toLowerCase() + '.jpg'
  const response = await config.send(url,{
    headers: { apikey: key,Authorization: 'Bearer ' + key },
    method: 'GET',redirect: 'error',cache: 'no-store',signal,
  })
  // A 404 alone may be a missing bucket or a gateway response. Consume only
  // a bounded Storage error from this GET, never a second request or raw text.
  if (!response.redirected && (response.status === 400 || response.status === 404) &&
      response.headers.get('content-type')?.split(';')[0].trim().toLowerCase() === 'application/json') {
    const failure: unknown = JSON.parse(new TextDecoder().decode(await readBytes(response,2048,signal)))
    if (isPlain(failure) && failure.code === 'NoSuchKey') throw new InvalidTurnPhoto()
    throw invalid()
  }
  const data = await readPhotoBytes(response,bytes,signal,true)
  if (response.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'image/jpeg') throw invalid()
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256',data))
  const hex = Array.from(hash, byte => byte.toString(16).padStart(2,'0')).join('')
  if (signal.aborted || hex !== sha256) throw invalid()
  return data
}

export async function loadTurnPhotos(
  files: unknown, config: Storage, signal: AbortSignal,
): Promise<InlinePhoto[]> {
  try {
    if (!Array.isArray(files) || files.length > 6 || signal.aborted) throw invalid()
    if (!files.length) return []
    // Validate and snapshot the entire batch before the first storage read.
    const batch: JpegFile[] = []
    const ids = new Set<string>()
    let total = 0
    for (const file of files) {
      if (!jpegFile(file)) throw invalid()
      const mediaId = file.mediaId.toLowerCase()
      total += file.bytes
      if (ids.has(mediaId) || total > turnLimit) throw invalid()
      ids.add(mediaId)
      batch.push({ mediaId,bytes: file.bytes,sha256: file.sha256 })
    }
    return await bounded(signal,6500,async deadline => {
      const cancel = new AbortController()
      const active = AbortSignal.any([deadline,cancel.signal])
      const photos: InlinePhoto[] = []
      let next = 0
      async function worker() {
        while (!active.aborted && next < batch.length) {
          const index = next++
          const jpeg = await loadPrivateJpeg(config,batch[index]!,active)
          let clean: Uint8Array
          try { clean = cleanPhoto(jpeg,false,true) }
          catch (error) {
            if (error instanceof Error && error.message === 'INVALID_MEDIA') throw new InvalidTurnPhoto()
            throw error
          }
          photos[index] = { mimeType: 'image/jpeg',data: base64(clean) }
        }
      }
      try {
        await Promise.all([worker(),worker()])
        if (active.aborted) throw invalid()
        return photos
      } catch (error) {
        cancel.abort()
        throw error
      }
    })
  } catch (error) {
    // Never forward a transport exception, object identifier or partial result.
    if (!signal.aborted && error instanceof InvalidTurnPhoto) throw error
    throw new Error('INTERRUPTED')
  }
}
