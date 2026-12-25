import { digest, CryptoDigestAlgorithm, randomUUID } from 'expo-crypto'
import { File, Paths } from 'expo-file-system'
import { fetch } from 'expo/fetch'
import { ImageManipulator, SaveFormat, type ImageRef } from 'expo-image-manipulator'
import { launchImageLibraryAsync } from 'expo-image-picker'
import { AppState, Platform } from 'react-native'
import { backend, build } from '@/data/client'
import { commit, Failure, read } from '@/data/rpc'
import {
  cleanPhoto, cleanVoice, photoLimit, voiceLimit, type MediaKind, type PhotoKind,
} from '../../supabase/functions/media/format'
import { inSession, samePhotoSession, type MediaSession } from './session'
import { prepareUpload, uploadPrepared, uploadReceipt } from './upload'
import { prepareBatch } from './photo-batch'
import { androidBaseImage } from './android-photo'
import { isPrivateMediaCacheFile } from './cache-name'

const validId = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/
const getSession = async () => (await backend().auth.getSession()).data.session
export async function mediaSession() {
  const current = await getSession()
  if (!current) throw new Failure('SESSION_EXPIRED')
  return current
}

async function transfer(
  mediaId: string, mime: string, current: MediaSession, signal: AbortSignal,
  payload?: Uint8Array<ArrayBuffer>,
) {
  if (!validId.test(mediaId)) throw new Failure('UNAVAILABLE')
  const controller = new AbortController()
  const cancel = () => controller.abort()
  signal.addEventListener('abort',cancel)
  const timer = setTimeout(cancel,45_000)
  try {
    return await inSession(current,getSession,signal,async () => {
      const send = () => fetch(build.url + '/functions/v1/media',{
        method: 'POST',
        headers: {
          Authorization: 'Bearer ' + current.access_token,
          apikey: build.publishableKey,
          'Cache-Control': 'no-store',
          'x-media-id': mediaId,
          'x-media-op': payload ? 'upload' : 'download',
          ...(payload ? { 'Content-Type': mime } : {}),
        },
        body: payload,
        signal: controller.signal,
        redirect: 'error',
      })
      if (payload) {
        const result = await uploadReceipt(mediaId,send)
        if (result !== 'READY') throw new Failure(result,result === 'NETWORK')
        return new Uint8Array(0)
      }
      const response = await send()
      if (!response.ok) throw new Failure(response.status === 401 ? 'SESSION_EXPIRED' :
        response.status >= 500 ? 'NETWORK' : 'UNAVAILABLE')
      if (response.headers.get('content-type')?.split(';')[0] !== mime) throw new Failure('UNAVAILABLE')
      const data = new Uint8Array(await response.arrayBuffer())
      if (!data.length || data.length > (mime === 'image/jpeg' ? photoLimit : voiceLimit)) {
        throw new Failure('UNAVAILABLE')
      }
      return data
    })
  } finally {
    clearTimeout(timer)
    signal.removeEventListener('abort',cancel)
  }
}

export async function discardMedia(mediaId: string) {
  await commit('media.discard',{ mediaId })
}

async function upload(
  kind: MediaKind, data: Uint8Array<ArrayBuffer>, current: MediaSession, signal: AbortSignal,
) {
  const mime = kind === 'MESSAGE_VOICE' ? 'audio/mp4' : 'image/jpeg'
  const hash = await digest(CryptoDigestAlgorithm.SHA256,data)
  const sha256 = Array.from(new Uint8Array(hash),n => n.toString(16).padStart(2,'0')).join('')
  const scope = {
    current, session: getSession, signal, active: () => AppState.currentState === 'active',
    transient: (error: unknown) => error instanceof Failure && error.code === 'NETWORK' && error.uncertain,
  }
  const fields = { kind, mime, bytes: data.byteLength, sha256 }
  const { id } = await prepareUpload(scope,randomUUID(),key => commit('media.prepare',fields,key))
  try {
    await uploadPrepared(scope,{ ...fields,id },() => transfer(id,mime,current,signal,data),
      () => read('media.get',{ mediaId:id },signal))
    return id
  } catch (error) {
    // TTL cleanup covers uncertain outcomes, offline clients and logout.
    const latest = await getSession().catch(() => null)
    if (latest?.user.id === current.user.id && latest.access_token === current.access_token) {
      void discardMedia(id).catch(() => {})
    }
    throw error
  }
}

export function clearLocal(uri?: string | null) {
  if (!uri) return
  try {
    const file = new File(uri)
    // Never delete a library original, an arbitrary URI or a different app file.
    const prefix = Paths.cache.uri.replace(/\/?$/,'/')
    if (!file.uri.startsWith(prefix)) return
    const local = file.uri.slice(prefix.length)
    if (isPrivateMediaCacheFile(local) && file.exists) file.delete()
  } catch { /* Temporary files may already have been collected by Android. */ }
}

function clearGenerated(uri: string) {
  try {
    const file = new File(uri)
    if (file.uri.startsWith(Paths.cache.uri.replace(/\/?$/,'/')) && file.exists) file.delete()
  } catch { /* The picker or Android may have released its private copy. */ }
}

function clearPickerCopy(uri:string) {
  // Only a file handed to us directly inside Expo's private picker cache.
  const root = Paths.cache.uri.replace(/\/?$/,'/') + 'ImagePicker/'
  if (!uri.startsWith(root)) return
  const name = uri.slice(root.length)
  if (name && name !== '.' && name !== '..' && !/[/\\?#]|%2e|%2f|%5c/i.test(name)) clearGenerated(uri)
}

export class PhotoBytesExceeded extends Error {}

// Downsample before decoding. Only use the file generated from this bitmap.
async function encodePhoto(kind: PhotoKind, uri: string, signal: AbortSignal, remaining: number) {
  const avatar = kind === 'AVATAR'
  const max = avatar ? 768 : 1920
  let ctx: ReturnType<typeof ImageManipulator.manipulate> | undefined
  let image: ImageRef | undefined
  let generated: string | undefined
  let bytes: Uint8Array<ArrayBuffer>
  try {
    ctx = ImageManipulator.manipulate(uri,{ maxWidth: max, maxHeight: max })
    image = await ctx.renderAsync()
    if (signal.aborted) throw new Failure('UNAVAILABLE')
    generated = (await image.saveAsync({ format: SaveFormat.JPEG, compress: 0.82 })).uri
    const file = new File(generated)
    if (signal.aborted || !file.exists || file.size > photoLimit) throw new Failure('INVALID_INPUT')
    const jpeg = await file.bytes()
    bytes = cleanPhoto(Platform.OS === 'android' ? androidBaseImage(jpeg) : jpeg,avatar)
  } catch {
    throw new Failure('PHOTO_ENCODING')
  } finally {
    if (generated) clearGenerated(generated)
    try { image?.release() } catch { /* Already released by the native runtime. */ }
    try { ctx?.release() } catch { /* Release independently of the bitmap. */ }
  }
  if (bytes.byteLength > remaining) throw new PhotoBytesExceeded()
  return bytes
}

// Only a task draft may pick a batch. Encode and release each image before
// opening the next one, even when the library returns six full-size photos.
export async function pickPhotos(kind: PhotoKind, signal: AbortSignal, limit = 1, remaining = Infinity) {
  const sizes: Record<string,number> = {}
  if (!Number.isInteger(limit) || limit < 1 || limit > (kind === 'TASK_PHOTO' ? 6 : 1))
    throw new Failure('INVALID_INPUT')
  const current = await mediaSession()
  if (signal.aborted) return { ids:[],sizes }
  const selected = await launchImageLibraryAsync({
    mediaTypes: ['images'], allowsMultipleSelection: limit > 1, legacy: false,
    ...(limit > 1 ? { selectionLimit: limit, orderedSelection: true } : {}),
    exif: false, base64: false, allowsEditing: false, quality: 1,
  }).catch(() => { throw new Failure('PHOTO_PICKER') })
  if (selected.canceled) return { ids:[],sizes }
  const ids: string[] = []
  // Drop each private original after its last decode, before waiting on the network.
  const pending = new Map<string,number>()
  for (const {uri} of selected.assets) pending.set(uri,(pending.get(uri) ?? 0)+1)
  try {
    if (selected.assets.length > limit) throw new Failure('INVALID_INPUT')
    const ordered = await prepareBatch(selected.assets,remaining,
      async (source,room) => {
        if (signal.aborted) throw new Failure('UNAVAILABLE')
        try { return await encodePhoto(kind,source.uri,signal,room) }
        finally {
          const left = pending.get(source.uri)! - 1
          if (left) pending.set(source.uri,left)
          else {
            pending.delete(source.uri)
            clearPickerCopy(source.uri)
          }
        }
      },
      async data => {
        if (signal.aborted) throw new Failure('UNAVAILABLE')
        // A system picker may cover the app until the token has rotated.
        // Bind the transfer to the current token of the original sign-in.
        const latest = await mediaSession()
        if (!samePhotoSession(current,latest)) throw new Failure('SESSION_EXPIRED')
        const id = await upload(kind,data,latest,signal)
        ids.push(id) // Cleanup journal includes late successes after a sibling failed.
        sizes[id] = data.byteLength
        return id
      })
    if (signal.aborted) throw new Failure('UNAVAILABLE')
    return { ids:ordered,sizes }
  } catch (error) {
    // No partial batch is attached. A session change leaves expiry cleanup
    // to the server instead of issuing a discard from a different account.
    if (ids.length && (await getSession().catch(() => null))?.user.id === current.user.id) {
      for (const id of ids) void discardMedia(id).catch(() => {})
    }
    throw error
  } finally {
    for (const uri of pending.keys()) clearPickerCopy(uri)
  }
}

export async function uploadVoice(uri: string,current: MediaSession,signal: AbortSignal) {
  const file = new File(uri)
  if (!file.exists || file.size > voiceLimit) throw new Failure('INVALID_INPUT')
  // Use the same encoded duration as the media service, not recorder wall time.
  const { bytes,durationMs } = cleanVoice(await file.bytes())
  const id = await upload('MESSAGE_VOICE',bytes,current,signal)
  return {id,durationMs}
}

export async function loadPrivateFile(mediaId: string, voice: boolean, signal: AbortSignal): Promise<string> {
  const session = await mediaSession()
  const bytes = await transfer(mediaId,voice ? 'audio/mp4' : 'image/jpeg',session,signal)
  const file = new File(Paths.cache,'uskoci-media-' + randomUUID() + (voice ? '.m4a' : '.jpg'))
  file.create()
  try {
    await inSession(session,getSession,signal,() => file.write(bytes))
    return file.uri
  } catch (error) {
    clearLocal(file.uri)
    throw error
  }
}
