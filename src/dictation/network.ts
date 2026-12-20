import { fetch } from 'expo/fetch'
import { backend, build } from '@/data/client'
import { inSession, type MediaSession } from '../media/session'
import type { Language } from '../../supabase/functions/_shared/region/markets'
import type { Rate } from '../../supabase/functions/dictation/pcm'

const current = async () => (await backend().auth.getSession()).data.session

// The local build never probes a remote provider. There is no media row,
// bucket, file, offline queue or background retry for a dictated sentence.
export function networkSpeech() {
  if (build.target === 'local' || !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(build.url)) return
  let session: MediaSession | undefined
  async function call(
    owner: MediaSession, signal: AbortSignal, clip?: { id: string; lang: Language; pcm: Uint8Array<ArrayBuffer>; hz: Rate },
  ) {
    const abort = new AbortController()
    const cancel = () => abort.abort()
    const timer = setTimeout(cancel, clip ? 38_000 : 6_000)
    signal.addEventListener('abort',cancel)
    try {
      return await inSession(owner,current,signal,async () => {
        const response = await fetch(build.url + '/functions/v1/dictation', {
          method: 'POST', redirect: 'error', signal: abort.signal,
          headers: {
            Authorization: 'Bearer ' + owner.access_token, apikey: build.publishableKey,
            'Cache-Control': 'no-store',
            ...(clip ? {
              'Content-Type': 'application/octet-stream', 'x-dictation-request': clip.id,
              'x-dictation-language': clip.lang, 'x-dictation-hz': String(clip.hz),
            } : { 'Content-Type': 'application/json' }),
          },
          body: clip ? clip.pcm : '{}',
        })
        if (!response.ok) throw Error('DICTATION_UNAVAILABLE')
        return await response.json() as { text?: string; available?: boolean }
      })
    } finally {
      clearTimeout(timer)
      signal.removeEventListener('abort',cancel)
    }
  }
  return {
    async available(signal: AbortSignal) {
      session = (await current()) ?? undefined
      return !!session && (await call(session,signal)).available === true
    },
    async transcribe(id: string, lang: Language, pcm: Uint8Array<ArrayBuffer>, hz: Rate, signal: AbortSignal) {
      if (!session) throw Error('SESSION_EXPIRED')
      return (await call(session,signal,{ id, lang, pcm, hz })).text ?? ''
    },
  }
}
