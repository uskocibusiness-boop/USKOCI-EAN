import { AudioModule, setAudioModeAsync, type AudioStream } from 'expo-audio'
import type { Frame } from './pcm'

let inUse = false
let restoring: Promise<void> | undefined

// Allocate a separate native stream for every take. Already queued native
// callbacks can never become audio for the next conversation.
export function microphone(buffer: (frame: Frame) => void, interrupted: () => void) {
  let stream: AudioStream | undefined
  let opening = false, closed = false, owned = false
  const subscriptions: {remove():void}[] = []
  function release() {
    if (!owned) return
    owned = false
    try { stream?.release() } catch { /* native owner already gone */ }
    stream = undefined
    restoring = setAudioModeAsync({allowsRecording:false,playsInSilentMode:true,interruptionMode:'doNotMix',
      shouldPlayInBackground:false,allowsBackgroundRecording:false}).catch(()=>{}).finally(()=>{
        inUse=false
        restoring=undefined
      })
  }
  function stop() {
    closed = true
    for (const sub of subscriptions.splice(0)) sub.remove()
    try { stream?.stop() } finally { if (!opening) release() }
  }
  async function start() {
    // A quick second press can arrive during native audio mode restoration.
    // Never queue behind an active recording or reopen a cancelled take.
    if (restoring) await restoring
    if (inUse || closed) throw Error('MIC_BUSY')
    inUse = owned = opening = true
    try {
      await setAudioModeAsync({allowsRecording:true,playsInSilentMode:true,interruptionMode:'doNotMix',
        shouldPlayInBackground:false,allowsBackgroundRecording:false})
      if (closed) return
      stream = new AudioModule.AudioStream({sampleRate:16000,channels:1,encoding:'int16'})
      subscriptions.push(stream.addListener('audioStreamBuffer', frame => {
        try { if (!closed) buffer(frame) }
        finally { new Uint8Array(frame.data).fill(0) }
      }))
      subscriptions.push(stream.addListener('audioStreamStatus', status => {
        if (!closed && !status.isStreaming) interrupted()
      }))
      await stream.start()
      if (!closed && !stream.isStreaming) throw Error('MIC_INTERRUPTED')
    } finally {
      opening = false
      // A release or blur may race an asynchronous native start.
      if (closed) stop()
    }
  }
  return {start,stop}
}
