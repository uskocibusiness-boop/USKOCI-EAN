import type { Language } from '../../supabase/functions/_shared/region/markets.ts'
import { cleanTranscript, maxBytes, maxSeconds, validLength, validRate, type Rate } from '../../supabase/functions/dictation/pcm.ts'

const locales: Record<Language,string> = {
  'sr-Latn': 'sr-RS', 'sr-Cyrl': 'sr-RS', bs: 'bs-BA', hr: 'hr-HR', sl: 'sl-SI',
  mk: 'mk-MK', sq: 'sq-AL', en: 'en-US',
}

type NativeResult = { state: 'AVAILABLE'|'UNAVAILABLE'|'DENIED'|'NO_SPEECH'|'CANCELLED'|'OK'; text?: string }
export interface LocalSpeech {
  available(id: string, tag: string): Promise<NativeResult>
  listen(id: string, tag: string): Promise<NativeResult>
  stop(id: string): Promise<void>
  cancel(id: string): Promise<void>
}
type Remote = {
  available(signal: AbortSignal): Promise<boolean>
  transcribe(id: string, lang: Language, bytes: Uint8Array<ArrayBuffer>, hz: Rate, signal: AbortSignal): Promise<string>
}
export type Frame = { data: ArrayBuffer; channels: number; sampleRate: number }
export type Phase = 'checking'|'permission'|'device'|'waiting'|'consent'|'starting'|'capture'|
  'recorded'|'sending'|'denied'|'unavailable'|'incomplete'
type Ports = {
  id: string
  language: Language
  local?: LocalSpeech
  remote?: Remote
  permission(): Promise<boolean>
  start(): Promise<void>
  stop(): void
  render(phase: Phase): void
  close(transcript?: string): void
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
    if (listening || phase === 'checking') void local?.cancel(id).catch(() => {})
    ports.close(transcript)
  }
  async function permission() {
    render('permission')
    const granted = await ports.permission().catch(() => false)
    if (!granted) render('denied')
    return !signal.aborted && granted
  }
  async function fallback() {
    if (signal.aborted) return
    render('checking')
    const offered = remote && await remote.available(signal).catch(() => false)
    render(offered ? 'consent' : 'unavailable')
  }
  async function begin() {
    if (started || signal.aborted) return
    started = true
    render('checking')
    const availability = await local?.available(id,locales[language]).catch(() => undefined)
    if (signal.aborted) return
    if (availability?.state !== 'AVAILABLE' || !local) return fallback()
    if (!await permission()) return
    listening = true
    render('device')
    const result = await local.listen(id,locales[language]).catch(() => undefined)
    listening = false
    if (signal.aborted) return
    if (result?.state === 'CANCELLED') return close()
    if (result?.state === 'DENIED') return render('denied')
    if (result?.state === 'UNAVAILABLE') return fallback()
    const text = result?.state === 'OK' && cleanTranscript(result.text)
    if (text) close(text)
    else render('incomplete')
  }
  async function record() {
    if (phase !== 'consent' || !remote || signal.aborted || !await permission()) return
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
  function stop() {
    if (signal.aborted) return
    if (phase === 'device') {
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
  async function send() {
    if (signal.aborted || phase !== 'recorded' || !pcm || !hz || !remote) return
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
