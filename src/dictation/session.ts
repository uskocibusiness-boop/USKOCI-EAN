import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { cleanTranscript, maxSeconds } from '../../supabase/functions/dictation/pcm.ts'

const locales: Record<Language,string> = {
  'sr-Latn': 'sr-RS', 'sr-Cyrl': 'sr-RS', bs: 'bs-BA', hr: 'hr-HR', sl: 'sl-SI',
  mk: 'mk-MK', sq: 'sq-AL', en: 'en-US',
}

type NativeResult = { state: 'AVAILABLE'|'UNAVAILABLE'|'DENIED'|'SPEECH_DENIED'|'NO_SPEECH'|'CANCELLED'|'OK'; text?: string }
type SpeechEvents = { onReady: { id: string }; onPreview: { id: string; text: string }; onLevel: { id: string; level: number } }
export interface LocalSpeech {
  addListener?<K extends keyof SpeechEvents>(event: K, listener: (data: SpeechEvents[K]) => void): { remove(): void }
  available(id: string, tag: string): Promise<NativeResult>
  authorizeSpeech?(id: string, tag: string): Promise<NativeResult>
  listen(id: string, tag: string): Promise<NativeResult>
  stop(id: string): Promise<void>
  cancel(id: string): Promise<void>
}
export type Phase = 'checking'|'speechPermission'|'permission'|'device'|'confirmed'|'waiting'|'starting'|'capture'|
  'speechDenied'|'denied'|'unavailable'|'incomplete'|'partial'|'connection'
export type Session = {
  begin(): Promise<void>
  stop(sendNow?:boolean): void
  cancel(): void
  interrupt?(): void
  phase(): Phase
}
// A prompt completed successfully. Recording still needs a fresh gesture.
export type MicrophoneGrant = boolean | 'prompted'
type Ports = {
  id: string
  language: Language
  local?: LocalSpeech
  permission(): Promise<MicrophoneGrant>
  foreground?(signal: AbortSignal): Promise<boolean>
  render(phase: Phase): void
  // Native recognition can finish on a pause before the finger is lifted.
  // Without this preview hook, the caller only receives an editable draft.
  confirmed?(text: string): void
  close(transcript?: string, sendNow?: boolean): void
}

/** One microphone owner. A session may be cancelled before any awaited
 * boundary, including the native permission dialog and the final reply. */
export function dictationSession(ports: Ports) {
  const { id, local, language } = ports
  const controller = new AbortController()
  const { signal } = controller
  let phase: Phase = 'checking'
  let listening = false
  let started = false
  let finalText: string | undefined
  let submit = false
  let expires = 0
  let timer: ReturnType<typeof setTimeout> | undefined

  function render(next: Phase) {
    phase = next
    if (!signal.aborted) ports.render(next)
  }
  function close(transcript?: string) {
    if (signal.aborted) return
    controller.abort()
    clearTimeout(timer)
    if (listening || phase === 'checking' || phase === 'speechPermission') void local?.cancel(id).catch(() => {})
    finalText = undefined
    ports.close(transcript, !!transcript && submit)
  }
  async function foreground() {
    if (signal.aborted) return false
    if (ports.foreground && !await ports.foreground(signal).catch(() => false)) close()
    return !signal.aborted
  }
  async function permission() {
    render('permission')
    const granted = await ports.permission().catch(() => false)
    if (granted === 'prompted') { close(); return false }
    if (!granted) render('denied')
    return granted && await foreground()
  }
  function interrupted(result?: NativeResult) {
    if (signal.aborted) return true
    if (result?.state === 'CANCELLED') close()
    else if (result?.state === 'DENIED') render('denied')
    else if (result?.state === 'SPEECH_DENIED') render('speechDenied')
    else return false
    return true
  }
  async function begin() {
    if (started || signal.aborted) return
    started = true
    render('checking')
    const tag = locales[language]
    const availability = await local?.available(id,tag).catch(() => undefined)
    if (interrupted(availability)) return
    if (availability?.state !== 'AVAILABLE' || !local) return render('unavailable')
    if (local.authorizeSpeech) {
      render('speechPermission')
      const speech = await local.authorizeSpeech(id,tag).catch(() => undefined)
      if (interrupted(speech)) return
      if (speech?.state !== 'AVAILABLE') return render('unavailable')
      if (!await foreground() || signal.aborted) return
    }
    if (!await permission() || signal.aborted) return
    listening = true
    render('device')
    expires = performance.now() + maxSeconds * 1000
    timer = setTimeout(() => stop(false),maxSeconds * 1000)
    const result = await local.listen(id,tag).catch(() => undefined)
    clearTimeout(timer)
    listening = false
    if (interrupted(result)) return
    if (result?.state === 'UNAVAILABLE') return render('unavailable')
    const text = result?.state === 'OK' && cleanTranscript(result.text)
    if (!text) return render('incomplete')
    if (ports.confirmed && phase === 'device') {
      finalText = text
      render('confirmed')
      ports.confirmed(text)
    } else close(text)
  }
  function stop(sendNow = false) {
    if (signal.aborted) return
    if (phase === 'confirmed') {
      submit = sendNow && performance.now() < expires
      close(finalText)
    } else if (phase === 'device') {
      submit = sendNow && performance.now() < expires
      clearTimeout(timer)
      render('waiting')
      void local?.stop(id).catch(() => close())
    }
  }

  return { begin, stop, cancel: () => close(), phase: () => phase }
}
