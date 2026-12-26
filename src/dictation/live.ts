import { liveEvent, type VoiceSocket } from './network.ts'
import { livePCM, liveRate, liveSeconds, type Frame } from './pcm.ts'
import { liveScript } from './script.ts'
import type { MicrophoneGrant, Phase, Session } from './session.ts'
import type { Language } from '../../supabase/functions/_shared/region/markets.ts'

type Mic = {start(): Promise<void>; stop(): void}
type Ports = {
  language: Language
  active(): boolean
  permission(): Promise<MicrophoneGrant>
  foreground(signal: AbortSignal): Promise<boolean>
  microphone(buffer: (frame: Frame) => void, interrupted: () => void): Mic
  connect(signal: AbortSignal): Promise<VoiceSocket>
  render(phase: Phase): void
  preview(text: string): void
  close(text?: string, send?: boolean, notice?: 'empty'): void
}
const setupMs = 15_000
const finalMs = 15_000
const maxBuffer = setupMs / 1000 * liveRate * 2
const usable = (text:string) => /[\p{L}\p{N}]/u.test(text)

function disconnect(socket: VoiceSocket, cancel: boolean) {
  socket.onmessage = socket.onclose = socket.onerror = null
  // Android's native socket registry may not know this socket before open.
  // Close it immediately and again if an already cancelled handshake wins.
  socket.onopen = socket.readyState===0 ? () => disconnect(socket,cancel) : null
  try { if (cancel && socket.readyState === 1) socket.send('cancel') } catch { /* already gone */ }
  try { socket.close() } catch { /* already gone */ }
}

// One gesture, one native microphone owner and one socket. Only a final
// response after an explicit release is eligible to enter the send path.
export function liveDictation(ports: Ports): Session {
  const controller = new AbortController()
  const {signal} = controller
  let phase: Phase = 'permission'
  let started = false, closed = false, ready = false, released = false, submit = false
  let lastText = ''
  let socket: VoiceSocket | undefined
  let mic: Mic | undefined
  let deadline: ReturnType<typeof setTimeout> | undefined
  let cap: ReturnType<typeof setTimeout> | undefined
  let watchdog: ReturnType<typeof setInterval> | undefined
  let drain: ReturnType<typeof setTimeout> | undefined
  let began = 0, lastFrame = 0, blocked = 0, expires = 0
  const queue: ArrayBuffer[] = []
  let queued = 0, sent = 0
  const encoder = livePCM(bytes => {
    if (signal.aborted || queued + bytes.byteLength > maxBuffer) {
      new Uint8Array(bytes).fill(0)
      throw Error('AUDIO_LIMIT')
    }
    queue.push(bytes)
    queued += bytes.byteLength
    pump()
  })

  function render(next: Phase) {
    phase = next
    if (!closed) ports.render(next)
  }
  function halt() {
    clearTimeout(cap)
    clearInterval(watchdog)
    const current = mic
    mic = undefined
    current?.stop()
  }
  function dispose(cancel: boolean) {
    if (signal.aborted) return
    controller.abort()
    clearTimeout(deadline)
    clearTimeout(drain)
    try { halt() } catch { /* interrupted capture */ }
    encoder.clear()
    for (const bytes of queue.splice(0)) new Uint8Array(bytes).fill(0)
    queued = 0
    if (socket) disconnect(socket,cancel && !released)
    socket = undefined
  }
  function close(text?: string, sendNow = false, notice?: 'empty') {
    if (closed) return
    closed = true
    dispose(!text)
    lastText = ''
    ports.close(text,!!text && sendNow,notice)
  }
  function fail(reason: 'connection' | 'incomplete') {
    if (signal.aborted) return
    submit = false
    dispose(true)
    render(usable(lastText) ? 'partial' : reason)
  }
  function empty() {
    if (signal.aborted) return
    // A usable preview still belongs to the user, even without a final.
    if (usable(lastText)) return fail('incomplete')
    close(undefined,false,'empty')
  }
  function expect(ms: number) {
    expires = performance.now() + ms
    deadline = setTimeout(()=>fail('connection'),ms)
  }
  function interrupt() {
    if (closed || phase==='partial') return
    if (usable(lastText)) fail('incomplete')
    else close()
  }
  // Native frames and socket events can be dispatched before timer callbacks
  // when the application regains focus. Never bridge a gap with fresh audio.
  function stalled() {
    return phase==='capture' && performance.now()-lastFrame>2500
  }

  function pump() {
    if (!ready || released || signal.aborted || drain || !socket) return
    if (!ports.active()) return interrupt()
    if (stalled()) return fail('incomplete')
    try {
      if (socket.readyState !== 1) return fail('connection')
      // A slow handshake can leave several seconds of audio. Yield between
      // small batches so cancellation and the JS event loop stay responsive.
      for (let i=0; i<8 && queue.length; ++i) {
        if ((socket.bufferedAmount ?? 0)>65_536) {
          blocked ||= performance.now()
          if (performance.now()-blocked>2500) return fail('connection')
          break
        }
        blocked = 0
        const bytes = queue.shift()!
        queued -= bytes.byteLength
        try { socket.send(bytes); sent++ }
        finally { new Uint8Array(bytes).fill(0) }
      }
      if (queue.length) {
        drain = setTimeout(()=>{drain=undefined;pump()},12)
      } else if (phase==='waiting') {
        released = true
        expect(finalMs)
        socket.send('release')
      }
    } catch { fail('connection') }
  }
  function receive(raw: unknown) {
    if (signal.aborted) return
    if (!ports.active()) return interrupt()
    if (expires && performance.now() >= expires) return fail('connection')
    const event = liveEvent(raw)
    if (event?.kind==='empty' && released) return empty()
    if (!event || event.kind==='error') return fail(ready ? 'incomplete' : 'connection')
    if (event.kind==='revoked') return close()
    if (event.kind==='ready') {
      if (ready) return fail('connection')
      ready = true
      expires = 0
      clearTimeout(deadline)
      return pump()
    }
    if (!ready || !sent || !('text' in event)) return fail('connection')
    const text = liveScript(event.text,ports.language)
    if (event.kind==='preview') {
      if (text!==lastText) ports.preview(lastText=text)
      return
    }
    if (!released || !usable(text)) return fail('incomplete')
    close(text,submit)
  }
  function buffer(frame: Frame) {
    if (signal.aborted || !mic || phase==='waiting') return
    if (!ports.active()) return interrupt()
    if (stalled()) return fail('incomplete')
    if (!frame.data.byteLength) return
    lastFrame = performance.now()
    try { if (encoder.push(frame) && !signal.aborted) stop(false) }
    catch { fail('incomplete') }
  }
  async function begin() {
    if (started || signal.aborted) return
    if (!ports.active()) return close()
    started = true
    render('permission')
    const granted = await ports.permission().catch(()=>false)
    if (signal.aborted) return
    if (granted === 'prompted') return close()
    if (!granted) return render('denied')
    if (!await ports.foreground(signal).catch(()=>false) || signal.aborted || !ports.active()) return close()
    render('starting')
    expect(setupMs)
    try {
      mic = ports.microphone(buffer,()=>fail('incomplete'))
      await mic.start()
      if (signal.aborted) return
      if (!ports.active()) return interrupt()
      began = lastFrame = performance.now()
      cap = setTimeout(()=>stop(false),liveSeconds*1000)
      watchdog = setInterval(()=>{
        if (!ports.active()) interrupt()
        else if (stalled()) fail('incomplete')
      },500)
      render('capture')
      // Do not wait for the socket before starting the microphone.
      const opened = await ports.connect(signal)
      if (signal.aborted) return disconnect(opened,true)
      socket = opened
      if (!ports.active()) return interrupt()
      socket.onmessage = event=>receive(event.data)
      socket.onerror = socket.onclose = ()=>fail('connection')
    } catch { fail(mic && phase==='starting' ? 'incomplete' : 'connection') }
  }
  function stop(sendNow = false) {
    if (closed || !ports.active()) return interrupt()
    if (phase==='partial') return close(lastText,false)
    if (signal.aborted || phase!=='capture') return
    if (stalled()) return fail('incomplete')
    submit = sendNow && performance.now()-began < liveSeconds*1000
    try {
      halt()
      if (!encoder.finish(liveRate/10)) return empty()
      if (signal.aborted) return
      render('waiting')
      pump()
    } catch { fail('incomplete') }
  }

  return {begin,stop,interrupt,cancel:()=>close(),phase:()=>phase}
}
