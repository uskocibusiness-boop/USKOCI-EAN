import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const source = (path: string) => readFileSync(new URL('../../' + path, import.meta.url),'utf8')
const ios = source('modules/uskoci-dictation/ios/UskociDictationModule.swift')
const decision = source('modules/uskoci-dictation/ios/DictationUpdate.swift')
const android = source('modules/uskoci-dictation/android/src/main/java/expo/modules/uskocidictation/DictationModule.kt')

test('both native modules scope text and scalar levels to the current dictation', () => {
  const client = source('src/dictation/index.tsx')
  const contract = source('src/dictation/session.ts')
  for (const code of [ios,android]) assert.match(code,/Events\("onPreview", "onLevel", "onReady"\)/)
  assert.match(android,/onReadyForSpeech[\s\S]*current === this && !probe && !stopping\) sendEvent\("onReady", mapOf\("id" to id\)\)/)
  assert.match(ios,/try engine\.start\(\)[\s\S]*emit\(\.ready\)/)
  assert.match(ios,/case \.ready: module\?\.sendEvent\("onReady", \["id": id\]\)/)
  assert.match(android,/sendEvent\("onPreview", mapOf\("id" to id, "text" to text\)\)/)
  assert.match(ios,/sendEvent\("onPreview", \["id": id, "text": text\]\)/)
  assert.match(android,/sendEvent\("onLevel", mapOf\("id" to id, "level" to level\)\)/)
  assert.match(ios,/sendEvent\("onLevel", \["id": id, "level": level\]\)/)
  assert.match(ios,/@MainActor func send\(_ event: DictationEvent\)/)
  assert.equal(ios.match(/\bsendEvent\(/g)?.length,3)
  assert.match(ios,/current\.id == id, current\.capture === capture/)
  assert.match(contract,/onLevel:\s*\{\s*id:\s*string;\s*level:\s*number\s*\}/)
  assert.match(client,/event\.id\s*===\s*sessionId\.current/)
  assert.match(client,/phase\(\)\s*===\s*'device'/)
  assert.match(client,/AppState\.currentState\s*===\s*'active'/)
  assert.match(client,/preview\(event\.text\.slice\(0,\s*1200\)\)/)
})

test('local speech keeps intermediate text out of the final promise, files, logs and network', () => {
  assert.match(ios,/request\.requiresOnDeviceRecognition = true/)
  assert.match(ios,/recognizer\.supportsOnDeviceRecognition/)
  assert.match(ios,/request\.shouldReportPartialResults = true/)
  assert.match(ios,/case \.preview\(let part\): self\.emit\?\(\.preview\(part\)\)/)
  assert.match(ios,/case \.complete\(let answer\): resolve\(\["state": "OK", "text": answer\]\)/)
  assert.doesNotMatch(ios + decision,/\b(?:print|debugPrint|NSLog|os_log|Logger|URLSession|AVAudioFile|FileManager|UserDefaults)\b/)
})

test('only the active tap supplies an in-place level at most 20 times per second', () => {
  assert.equal(ios.match(/\.installTap\(/g)?.length,1)
  const tap = ios.slice(ios.indexOf('private func meanSquare('),ios.indexOf('private func recognize('))
  assert.match(tap,/request\.append\(buffer\)/)
  assert.match(tap,/first\[\$0 \* stride\]/)
  assert.match(tap,/energy\.withLockIfAvailable/)
  assert.doesNotMatch(tap,/\b(?:DispatchQueue|Task|Data|Array|sendEvent|copy|write)\b/)
  const meter = ios.slice(ios.indexOf('private func startLevels()'),ios.indexOf('private func watch('))
  assert.match(meter,/levels = Task \{ @MainActor \[weak self\]/)
  assert.match(meter,/Task\.sleep\(for: \.milliseconds\(50\)\)/)
  assert.match(meter,/guard !Task\.isCancelled, let self, self\.tapping, self\.resolve != nil/)
  assert.match(meter,/UIApplication\.shared\.applicationState == \.active/)
  assert.match(meter,/!self\.interruption\.withLock/)
  assert.match(meter,/pending = nil/)
  assert.match(meter,/if let power \{ self\.emit\?\(\.level\(DictationEnergy\.level\(power\)\)\) \}/)
})

test('native cancellation and stop guard queued recognition even while awaiting a final answer', () => {
  assert.match(ios,/active: UIApplication\.shared\.applicationState == \.active/)
  assert.match(ios,/interruption\.withLock \{ \$0 = true \}/)
  assert.match(ios,/watch\(UIApplication\.willResignActiveNotification\)/)
  assert.match(ios,/watch\(AVAudioSession\.interruptionNotification\)/)
  const stop = ios.slice(ios.indexOf('private func endAudio()'),ios.indexOf('func invalidate()'))
  assert.match(stop,/levels\?\.cancel\(\)/)
  assert.match(stop,/emit = nil/)
  assert.match(stop,/energy\.withLock \{ \$0 = nil \}/)
  assert.match(stop,/tapping = false/)
  assert.doesNotMatch(stop,/observers\.removeAll/)
  assert.match(ios,/func invalidate\(\)[\s\S]*resolve = nil[\s\S]*observers\.removeAll\(\)[\s\S]*task\?\.cancel\(\)/)
})

// On a Mac, parse the entire module and execute its policies with synthetic
// data. This opens no microphone and cannot replace an iOS build or device test.
if (process.platform === 'darwin') {
  const verifySwift = (checks: string) => execFileSync('swift',[
    '-swift-version', '6', '-strict-concurrency=complete', '-'
  ],{input:decision + '\n' + checks,timeout:60_000})

  test('Swift 6 parses the Expo module without linking device frameworks', () => {
    execFileSync('swiftc',['-frontend', '-parse', '-swift-version', '6', '-'],{input:ios,timeout:60_000})
  })

  test('Swift 6 samples channel zero correctly in both planar and interleaved PCM', () => {
    // Exercise the same code that reads the native audio tap without a live audio engine.
    const pcm = ios.slice(ios.indexOf('private func meanSquare('),ios.indexOf('private func appendAudio('))
    verifySwift('import AVFAudio\n' + pcm + String.raw`
      func buffer(_ type: AVAudioCommonFormat, _ interleaved: Bool) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(commonFormat: type, sampleRate: 48_000, channels: 2,
                                   interleaved: interleaved)!
        return AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2)!
      }
      let floats = buffer(.pcmFormatFloat32, false)
      precondition(meanSquare(floats) == 0)
      floats.frameLength = 2
      floats.floatChannelData![0][0] = -0.5
      floats.floatChannelData![0][1] = 0.5
      precondition(meanSquare(floats) == 0.25)
      let shorts = buffer(.pcmFormatInt16, true)
      shorts.frameLength = 2
      shorts.int16ChannelData![0][0] = -16_384
      shorts.int16ChannelData![0][1] = 0
      shorts.int16ChannelData![0][2] = 16_384
      shorts.int16ChannelData![0][3] = 0
      precondition(meanSquare(shorts) == 0.25)
      let ints = buffer(.pcmFormatInt32, false)
      ints.frameLength = 2
      ints.int32ChannelData![0][0] = -1_073_741_824
      ints.int32ChannelData![0][1] = 1_073_741_824
      precondition(meanSquare(ints) == 0.25)
    `)
  })

  test('Swift 6 handles silent, clipped, invalid and mid-range samples locally', () => {
    const checks = String.raw`
      let power = DictationEnergy.meanSquare(frames: 4) { frame in frame.isMultiple(of: 2) ? 0.5 : -0.5 }
      precondition(power == 0.25)
      precondition(DictationEnergy.meanSquare(frames: 0) { _ in 1 } == 0)
      precondition(DictationEnergy.level(0) == 0)
      precondition(DictationEnergy.level(1e-10) == 0)
      precondition(abs(DictationEnergy.level(0.001) - 0.5) < 0.000001)
      precondition(DictationEnergy.level(1) == 1)
      precondition(DictationEnergy.level(10) == 1)
      for invalid in [Double.nan, Double.infinity, -Double.infinity] {
        precondition(DictationEnergy.meanSquare(frames: 1) { _ in invalid } == 0)
        precondition(DictationEnergy.level(invalid) == 0)
      }
    `
    verifySwift(checks)
  })

  test('Swift delivery preserves complete graphemes and never finalizes a partial hypothesis', () => {
    const checks = String.raw`
      func deliver(_ text: String, isFinal: Bool = false, failed: Bool = false, recording: Bool = true,
                   active: Bool = true, interrupted: Bool = false) -> DictationUpdate {
        DictationUpdate.delivery(text, isFinal: isFinal, failed: failed, capturing: recording,
                                 active: active, interrupted: interrupted)
      }
      precondition(deliver("  Проба\n") == .preview("Проба"))
      precondition(deliver("\t") == .ignore)
      precondition(deliver(" ") == .ignore)
      precondition(deliver("", isFinal: true) == .noSpeech)
      precondition(deliver("Proba", recording: false) == .ignore)
      precondition(deliver("Gotovo", isFinal: true, recording: false) == .complete("Gotovo"))
      for done in [false,true] {
        precondition(deliver("Proba", isFinal: done, failed: true) == .noSpeech)
        precondition(deliver("Proba", isFinal: done, active: false) == .cancelled)
        precondition(deliver("Proba", isFinal: done, interrupted: true) == .cancelled)
      }
      let prefix = String(repeating: "a", count: 1199)
      for cluster in ["🙂", "c\u{030C}", "👩‍🔧"] {
        let long = prefix + cluster + "b"
        precondition(deliver(long) == .preview(prefix))
        precondition(deliver(long, isFinal: true) == .complete(long))
      }
    `
    verifySwift(checks)
  })
}
