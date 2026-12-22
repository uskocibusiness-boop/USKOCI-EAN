import type { Language } from '../_shared/region/markets.ts'

// Only these choices cross the provider boundary. One socket owns one utterance.
// User voice never goes through a public bucket or the conversation database.
export const speechModel = 'gemini-3.5-transcribe-live'
export const captureSeconds = 120
const samplesPerSecond = 16_000
const maxBytes = samplesPerSecond * 2 * captureSeconds
const maxChars = 4_000
const locales: Record<Language,string> = {
  'sr-Latn':'sr-RS', 'sr-Cyrl':'sr-RS', en:'en-US', bs:'bs-BA', hr:'hr-HR', mk:'mk-MK', sl:'sl-SI', sq:'sq-AL',
}
// Public terms only. No user history, location or account data. Recognition
// stays with Gemini, including words that sound like the terms below.
const serbianVocabulary = [
  'moler', 'molerski radovi', 'gletovanje', 'krečenje', 'krečim',
  'keramičar', 'vodoinstalater', 'električar', 'tapetar', 'bravar', 'automehaničar',
  'stolar', 'majstor', 'parketar', 'klima uređaj', 'gipsarski radovi', 'zidar',
  'utovar', 'istovar', 'selidba', 'montaža', 'prevoz', 'dostava', 'računovođa',
  'čuvanje dece', 'šetanje pasa', 'održavanje', 'časovi', 'prevod', 'podučavanje',
  'kozmetičar', 'maser', 'negovateljica', 'krojačica',
  'Detelinara', 'Detelinari', 'Grbavica', 'Grbavici', 'Liman', 'Telep', 'Podbara', 'SPENS',
  'Veternik', 'Veterniku', 'Petrovaradin', 'Dorćol', 'Voždovac', 'Zvezdara', 'Čukarica',
  'Karaburma', 'Vračar', 'Mirijevo', 'Banjica', 'Pantelej', 'Palilula', 'Medijana',
  'Bubanj', 'Aerodrom', 'Bresnica', 'Palić', 'Prozivka', 'Aleksinac', 'Višnjica',
]
// A stream of zeroes or only converter dither has no words. Do not let a
// predictive interim candidate for that interval reach the input field.
// This is a low signal floor, not a language or keyword filter. All PCM
// is forwarded as it arrives, including the beginning of quiet speech.
function signalFloor() {
  let count=0, sum=0, squares=0, windows=0
  return (bytes:Uint8Array)=>{
    const pcm=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength)
    for (let i=0;i<bytes.length;i+=2) {
      const v=pcm.getInt16(i,true)
      sum+=v
      squares+=v*v
      if (++count<160) continue
      // Two 10 ms windows above roughly -72 dBFS, ignoring DC bias.
      if (squares*count-sum*sum > (8*count)**2 && ++windows>=2) return true
      count=sum=squares=0
    }
    return false
  }
}
export type Meter = {
  promptTokenCount: number; candidatesTokenCount: number; thoughtsTokenCount: number; totalTokenCount: number
}
type Endpoint = Pick<WebSocket,'readyState'|'bufferedAmount'|'onopen'|'onmessage'|'onerror'|'onclose'|'close'|'send'|'binaryType'>
type Packet = Record<string,unknown>
const record = (x: unknown): x is Packet => !!x && typeof x === 'object' && !Array.isArray(x)
const plainText = (s: unknown): s is string =>
  typeof s === 'string' && s.length <= maxChars && !/[\p{Cs}\p{Cf}\p{Cc}]/u.test(s.replace(/[\n\r\t]/g,''))
const ready = (peer: Endpoint) => peer.readyState === 1
const close = (peer: Endpoint) => { try { peer.close(1000,'end') } catch { /* disconnected */ } }
function send(peer: Endpoint, packet: Packet) {
  if (!ready(peer) || peer.bufferedAmount > 512 * 1024) return false
  try { peer.send(JSON.stringify(packet)); return true } catch { return false }
}

function usageOf(raw: unknown): Meter | undefined {
  if (!record(raw)) return
  const input=raw.promptTokenCount
  const out=raw.candidatesTokenCount ?? raw.responseTokenCount ?? 0
  const thought=raw.thoughtsTokenCount ?? 0
  const total=raw.totalTokenCount
  const count = (n: unknown): n is number => typeof n==='number' && Number.isSafeInteger(n) && n>=0 && n<10_000_000
  if (!count(input) || input===0 || !count(out) || !count(thought) ||
      !count(total) || total<input+out+thought) return
  return {promptTokenCount:input,candidatesTokenCount:out,thoughtsTokenCount:thought,totalTokenCount:total}
}

export function liveBridge(client: Endpoint, provider: Endpoint, language: Language,
  finish: (usage?: Meter) => Promise<boolean>,
  keepAlive: (task: Promise<void>) => void,
) {
  // Both Deno sockets speak ordered frames. Avoid asynchronous Blob decoding
  // that could reorder the last PCM frame and the release signal.
  client.binaryType = 'arraybuffer'
  provider.binaryType = 'arraybuffer'
  let setup = false, listening = false, released = false, completed = false, ended = false
  let received = 0, audio = 0, frames = 0, audible = false
  const hasSignal=signalFloor()
  let finalText = '', interim = '', preview = '', initialGuess = ''
  let metering: Meter | undefined
  let timer: ReturnType<typeof setTimeout>
  function end(code?: string, transcript?: string) {
    if (ended) return
    ended = true
    clearTimeout(timer)
    finalText = interim = preview = initialGuess = ''
    close(provider)
    if (code) send(client,{kind:'error',code})
    if (!transcript) close(client)
    // A partial transcript can be offered as editable input on the phone.
    // Only a final transcript for the same, still valid session can be sent.
    const task = (async () => {
      let ok = false
      try { ok = await finish(metering) } catch { /* unknown charge, don't retry the model */ }
      if (!ok || (code && code !== 'EMPTY')) {
        console.warn(JSON.stringify({event:'speech_finished',code:!ok ? 'RECEIPT' : code,metered:!!metering}))
      }
      if (transcript) {
        send(client,ok ? {kind:'final',text:transcript} : {kind:'error',code:'SESSION'})
        close(client)
      }
    })()
    keepAlive(task)
  }
  function deadline(ms: number) {
    clearTimeout(timer)
    timer = setTimeout(()=>end('TIMEOUT'),ms)
  }
  function start() {
    if (ended || listening || !setup || !ready(client)) return
    if (!send(provider,{realtimeInput:{activityStart:{}}})) return end('SERVICE')
    listening = true
    if (!send(client,{kind:'ready'})) return end()
    deadline((captureSeconds+4)*1000)
  }
  function complete() {
    if (!completed || !released || interim || !finalText.trim()) return
    const text = finalText.trim().replace(/\s+/gu,' ')
    if (!/[\p{L}\p{N}]/u.test(text)) return end('EMPTY')
    end(undefined,text)
  }
  function show() {
    const text=finalText+interim
    if (!text.trim() || text===preview) return
    // With hints the first uncommitted hypothesis may be a prompt echo,
    // even in a room with ambient sound. Wait for a revision or committed
    // audio segment. Never alter, replace or delay committed speech.
    if (!finalText && !preview && language.startsWith('sr-')) {
      initialGuess ||= text
      if (initialGuess===text) return
    }
    initialGuess=''
    preview = text
    if (!send(client,{kind:'preview',text})) end()
  }
  function process(raw: unknown) {
    if (ended) return
    if (!(typeof raw==='string' || raw instanceof ArrayBuffer)) return end('FORMAT')
    const length=typeof raw==='string' ? raw.length : raw.byteLength
    received+=length
    if (length>65_536 || received>2_097_152) return end('SIZE')
    let message: unknown
    try { message = JSON.parse(typeof raw==='string'?raw:new TextDecoder('utf-8',{fatal:true}).decode(raw)) }
    catch { return end('FORMAT') }
    if (!record(message)) return end('FORMAT')
    if (message.error || message.goAway || message.toolCall) return end('SERVICE')
    if (message.usageMetadata) metering = usageOf(message.usageMetadata) ?? metering
    if (message.setupComplete) {
      if (setup) return end('FORMAT')
      setup=true
      start()
    }
    const sc=message.serverContent
    if (sc===undefined) return
    if (!record(sc) || !listening || sc.interrupted) return end('INCOMPLETE')
    if (!audible) return
    const part=sc.interimInputTranscription, final=sc.inputTranscription
    if (part!==undefined) {
      if (!record(part) || !plainText(part.text) || finalText.length+part.text.length>maxChars) return end('FORMAT')
      interim = part.text
    }
    if (final!==undefined) {
      if (!record(final) || !plainText(final.text) || finalText.length+final.text.length>maxChars) return end('FORMAT')
      finalText += final.text
      interim = ''
    }
    // In VERBATIM mode generationComplete may be the only completion event.
    // Neither marker is permission to submit a still-held microphone.
    if (released && (sc.generationComplete===true || sc.turnComplete===true)) completed = true
    if (!ended && (part!==undefined || final!==undefined)) show()
    complete()
  }
  provider.onopen=()=>{
    if (ended) return close(provider)
    const setup = {
      model:'models/'+speechModel,
      generationConfig:{responseModalities:['TEXT'],candidateCount:1,maxOutputTokens:4096},
      realtimeInputConfig:{automaticActivityDetection:{disabled:true},activityHandling:'NO_INTERRUPTION'},
      inputAudioTranscription:{languageCodes:[locales[language]],mode:'VERBATIM',
        ...(language==='sr-Latn' || language==='sr-Cyrl' ? {customVocabulary:serbianVocabulary} : {})},
    }
    if (!send(provider,{setup})) end('SERVICE')
  }
  provider.onmessage=e=>process(e.data)
  provider.onerror=()=>end('SERVICE')
  provider.onclose=()=>end('INCOMPLETE')
  client.onopen=start
  client.onerror=client.onclose=()=>end()
  client.onmessage=e=>{
    if (ended) return
    if (e.data==='cancel') return end()
    if (!listening || released || !ready(provider)) return end('FORMAT')
    if (e.data==='release') {
      released=true
      if (audio<3200 || !audible) return end('EMPTY')
      if (!send(provider,{realtimeInput:{activityEnd:{}}})) return end('SERVICE')
      deadline(10_000)
      return
    }
    if (!(e.data instanceof ArrayBuffer)) return end('FORMAT')
    const bytes=new Uint8Array(e.data)
    if (!bytes.length || bytes.length%2 || bytes.length>8192 ||
        audio+bytes.length>maxBytes || ++frames>6000) return end('SIZE')
    audio+=bytes.length
    audible ||= hasSignal(bytes)
    const data=btoa(String.fromCharCode(...bytes))
    bytes.fill(0)
    if (!send(provider,{realtimeInput:{audio:{data,mimeType:'audio/pcm;rate=16000'}}})) end('SERVICE')
  }
  deadline(10_000)
  return () => end()
}
