import type { Language } from '../../supabase/functions/_shared/region/markets.ts'

type Build = { target: string; url: string; publishableKey: string }
type Owner = { user: {id: string}; access_token: string }
export type VoiceSocket = {
  readonly readyState: number
  readonly bufferedAmount?: number
  onopen: (() => void) | null
  onmessage: ((event: { data: unknown }) => void) | null
  onclose: (() => void) | null
  onerror: (() => void) | null
  send(message: ArrayBuffer | string): void
  close(): void
}

export function liveEndpoint(build: Build) {
  if (!['staging','play','appstore'].includes(build.target) ||
      !/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(build.url) ||
      !build.publishableKey || /\s/.test(build.publishableKey)) return
  return 'wss://' + build.url.slice(8) + '/functions/v1/dictation'
}

// React Native accepts extra handshake headers. Never put a credential,
// user ID, draft ID, language or request ID in the URL.
export async function openLiveSocket(
  build: Build, userId: string, id: string, language: Language, signal: AbortSignal,
  current: () => Promise<Owner | null>,
  connect: (url: string, headers: Record<string,string>) => VoiceSocket,
) {
  const url = liveEndpoint(build)
  if (!url || signal.aborted) throw Error('DICTATION_UNAVAILABLE')
  const session = await current()
  if (signal.aborted || !session?.access_token || session.user.id !== userId ||
      /\s/.test(session.access_token)) throw Error('SESSION_EXPIRED')
  return connect(url,{
    Authorization: 'Bearer ' + session.access_token,
    apikey: build.publishableKey,
    'x-dictation-request': id,
    'x-dictation-language': language,
  })
}

type Event = {kind:'ready'|'error'|'revoked'|'empty'} | {kind:'preview'|'final';text:string}

export function liveEvent(raw: unknown): Event | undefined {
  if (typeof raw !== 'string' || raw.length > 24_100) return
  let packet
  try { packet = JSON.parse(raw) } catch { return }
  if (!packet || typeof packet !== 'object' || Array.isArray(packet)) return
  const fields = Object.keys(packet).length
  const {kind,text} = packet
  if (kind === 'ready' && fields === 1) return {kind}
  if (kind === 'error' && fields === 2 && typeof packet.code === 'string') {
    if (packet.code==='EMPTY') return {kind:'empty'}
    return {kind:packet.code==='SESSION' ? 'revoked' : 'error'}
  }
  if (fields !== 2 || (kind !== 'preview' && kind !== 'final') || typeof text !== 'string' ||
      text.length > 4000 || /[\p{Cs}\p{Cf}\p{Cc}]/u.test(text.replace(/[\n\r\t]/g,''))) return
  return {kind,text:text.trim().replace(/\s+/gu,' ')}
}
