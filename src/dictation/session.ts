import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { cleanTranscript, maxBytes, maxSeconds, validLength, validRate, type Rate } from '../../supabase/functions/dictation/pcm.ts'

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
type Remote = {
  available(signal: AbortSignal): Promise<boolean>
  transcribe(id: string, lang: Language, bytes: Uint8Array<ArrayBuffer>, hz: Rate, signal: AbortSignal): Promise<string>
}
export type Frame = { data: ArrayBuffer; channels: number; sampleRate: number }
export type Phase = 'checking'|'speechPermission'|'permission'|'device'|'confirmed'|'waiting'|'consent'|'starting'|'capture'|
  'recorded'|'sending'|'speechDenied'|'denied'|'unavailable'|'incomplete'
type Ports = {
  id: string
  language: Language
  local?: LocalSpeech
  remote?: Remote
  permission(): Promise<boolean>
  foreground?(signal: AbortSignal): Promise<boolean>
  start(): Promise<void>
  stop(): void
  render(phase: Phase): void
  // Native recognition can finish on a pause before the finger is lifted.
  // Without this preview hook, the caller only receives an editable draft.
  confirmed?(text: string): void
  close(transcript?: string, sendNow?: boolean): void
}

/** One microphone owner. A session may be cancelled before any awaited
 * boundary, including the native permission dialog and the final reply. */
export function dictationSession(ports: Ports) {
  const { id, local, remote, language } = ports
  const controller = new AbortController()
  const { signal } = controller
  let phase: Phase = 'checking'
  let pcm: Uint8Array<ArrayBuffer> | undefined
  let hz: Rate | undefined
  let size = 0
  let listening = false
  let stream = false
  let started = false
  let finalText: string | undefined
  let submit = false
  let timer: ReturnType<typeof setTimeout> | undefined

  function render(next: Phase) {
    phase = next
    if (!signal.aborted) ports.render(next)
  }
  function stopStream() {
    clearTimeout(timer)
    if (!stream) return
    stream = false
    try { ports.stop() } catch { /* interrupted native stream */ }
  }
  function erase() {
    pcm?.fill(0)
    pcm = undefined
    size = 0
  }
  function close(transcript?: string) {
    if (signal.aborted) return
    controller.abort()
    stopStream()
    erase()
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
    if (!granted) render('denied')
    return granted && await foreground()
  }
  async function fallback() {
    if (signal.aborted) return
    render('checking')
    const offered = remote && await remote.available(signal).catch(() => false)
    render(offered ? 'consent' : 'unavailable')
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
    if (availability?.state !== 'AVAILABLE' || !local) return fallback()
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
    timer = setTimeout(stop,maxSeconds * 1000)
    const result = await local.listen(id,tag).catch(() => undefined)
    clearTimeout(timer)
    listening = false
    if (interrupted(result)) return
    if (result?.state === 'UNAVAILABLE') return fallback()
    const text = result?.state === 'OK' && cleanTranscript(result.text)
    if (!text) return render('incomplete')
    if (ports.confirmed && phase === 'device') {
      finalText = text
      render('confirmed')
      ports.confirmed(text)
    } else close(text)
  }
  async function record() {
    if (phase !== 'consent' || !remote || signal.aborted) return
    if (!await permission() || signal.aborted) return
    render('starting')
    try {
      await ports.start()
      stream = true
      if (signal.aborted || (phase as Phase) !== 'starting') return stopStream()
      timer = setTimeout(stop,maxSeconds * 1000)
      render('capture')
    } catch {
      stream = true
      stopStream()
      erase()
      render('incomplete')
    }
  }
  function buffer(frame: Frame) {
    if (signal.aborted || (phase !== 'capture' && phase !== 'starting')) return
    if (!validRate(frame.sampleRate) || frame.channels !== 1 || frame.data.byteLength % 2 || (hz && hz !== frame.sampleRate)) {
      stopStream()
      erase()
      render('incomplete')
      return
    }
    hz = frame.sampleRate
    pcm ??= new Uint8Array(maxBytes(hz))
    const length = Math.min(frame.data.byteLength,pcm.length-size)
    pcm.set(new Uint8Array(frame.data,0,length),size)
    size += length
    if (size === pcm.length && phase === 'capture') stop()
  }
  // The time limit only stops capture. Only a deliberate release/second tap
  // may submit a local result. A remote clip always needs its own confirmation.
  function stop(sendNow = false) {
    if (signal.aborted) return
    if (phase === 'confirmed') {
      submit = sendNow
      close(finalText)
    } else if (phase === 'device') {
      submit = sendNow
      clearTimeout(timer)
      render('waiting')
      void local?.stop(id).catch(() => close())
    } else if (phase === 'capture') {
      stopStream()
      if (!hz || !pcm || !validLength(size,hz) || !pcm.subarray(0,size).some(b => b !== 0)) {
        erase()
        render('incomplete')
      } else render('recorded')
    }
  }
  async function send(sendNow = false) {
    if (signal.aborted || phase !== 'recorded' || !pcm || !hz || !remote) return
    submit = sendNow
    render('sending')
    let text: string | undefined
    try {
      // Send a view of exactly the captured bytes. Some native fetch bridges
      // treat a typed view as its entire backing buffer, so copy to exact size.
      const clip = pcm.slice(0,size)
      erase()
      const wipe = () => clip.fill(0)
      signal.addEventListener('abort',wipe,{ once: true })
      try { text = cleanTranscript(await remote.transcribe(id,language,clip,hz,signal)) }
      finally { signal.removeEventListener('abort',wipe); wipe() }
    } catch { /* Retain the typed draft. No automatic retry. */ }
    finally { erase() }
    if (signal.aborted) return
    if (text) close(text)
    else render('incomplete')
  }

  return { begin, record, buffer, stop, send, cancel: () => close(), phase: () => phase }
}
