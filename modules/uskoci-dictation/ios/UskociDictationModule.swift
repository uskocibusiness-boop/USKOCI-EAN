import AVFoundation
import ExpoModulesCore
import Speech
import UIKit
import os

public final class UskociDictationModule: Module {
  private let speech = DeviceSpeech()

  public func definition() -> ModuleDefinition {
    Name("UskociDictation")
    Events("onPreview", "onLevel", "onReady")

    AsyncFunction("available") { [speech] (_: String, tag: String) -> [String: String] in
      MainActor.assumeIsolated { speech.available(tag) }
    }.runOnQueue(.main)

    AsyncFunction("authorizeSpeech") { [speech] (id: String, tag: String, promise: Promise) in
      MainActor.assumeIsolated { speech.authorize(id, tag, promise) }
    }.runOnQueue(.main)

    AsyncFunction("listen") { [weak self, speech] (id: String, tag: String, promise: Promise) in
      guard let self else { return promise.resolve(["state": "CANCELLED"]) }
      let events = DictationEvents(self, id: id)
      MainActor.assumeIsolated { speech.listen(id, tag, promise, emit: events.send) }
    }.runOnQueue(.main)

    AsyncFunction("stop") { [speech] (id: String) in
      MainActor.assumeIsolated { speech.stop(id) }
    }.runOnQueue(.main)

    AsyncFunction("cancel") { [speech] (id: String) in
      MainActor.assumeIsolated { speech.cancel(id) }
    }.runOnQueue(.main)

    OnAppEntersBackground { [speech] in
      DispatchQueue.main.async { speech.cancel() }
    }
    OnDestroy { [speech] in
      DispatchQueue.main.async { speech.cancel() }
    }
  }
}

private typealias Reply = [String: String]

private enum DictationEvent: Sendable {
  case ready
  case preview(String)
  case level(Double)
}

// Expo's BaseModule is not Sendable. Only this read-only reference crosses
// the isolation boundary, and only the main actor can dereference it.
private final class DictationEvents: @unchecked Sendable {
  private weak var module: UskociDictationModule?
  private let id: String

  init(_ module: UskociDictationModule, id: String) {
    self.module = module
    self.id = id
  }

  @MainActor func send(_ event: DictationEvent) {
    switch event {
    case .ready: module?.sendEvent("onReady", ["id": id])
    case .preview(let text): module?.sendEvent("onPreview", ["id": id, "text": text])
    case .level(let level): module?.sendEvent("onLevel", ["id": id, "level": level])
    }
  }
}

@MainActor
private final class DeviceSpeech {
  private var prompt: (id: String, promise: Promise)?
  private var active: (id: String, promise: Promise, capture: SpeechCapture)?

  nonisolated init() {}

  private func microphoneAllowed(allowPrompt: Bool) -> Bool {
    if #available(iOS 17.0, *) {
      let status = AVAudioApplication.shared.recordPermission
      return status == .granted || (allowPrompt && status == .undetermined)
    }
    let status = AVAudioSession.sharedInstance().recordPermission
    return status == .granted || (allowPrompt && status == .undetermined)
  }

  private var blocked: Reply? {
    guard UIApplication.shared.applicationState == .active, prompt == nil, active == nil else {
      return ["state": "CANCELLED"]
    }
    for key in ["NSSpeechRecognitionUsageDescription", "NSMicrophoneUsageDescription"] {
      guard let description = Bundle.main.object(forInfoDictionaryKey: key) as? String,
            !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return ["state": "UNAVAILABLE"]
      }
    }
    switch SFSpeechRecognizer.authorizationStatus() {
    case .denied, .restricted: return ["state": "SPEECH_DENIED"]
    case .notDetermined, .authorized: break
    @unknown default: return ["state": "UNAVAILABLE"]
    }
    if !microphoneAllowed(allowPrompt: true) {
      return ["state": "DENIED"]
    }
    return nil
  }

  // init(locale:) can silently choose the keyboard language. Accept only
  // the requested language and region, with no network-only recognizer.
  private func recognizer(_ tag: String) -> SFSpeechRecognizer? {
    let target = Locale(identifier: tag)
    guard let recognizer = SFSpeechRecognizer(locale: target),
          let language = target.language.languageCode,
          let region = target.region,
          recognizer.locale.language.languageCode == language,
          recognizer.locale.region == region,
          recognizer.supportsOnDeviceRecognition,
          recognizer.isAvailable else { return nil }
    return recognizer
  }

  func available(_ tag: String) -> Reply {
    if let blocked { return blocked }
    return ["state": recognizer(tag) == nil ? "UNAVAILABLE" : "AVAILABLE"]
  }

  func authorize(_ id: String, _ tag: String, _ promise: Promise) {
    let status = available(tag)
    guard status["state"] == "AVAILABLE" else { return promise.resolve(status) }
    guard SFSpeechRecognizer.authorizationStatus() == .notDetermined else {
      return promise.resolve(status)
    }
    prompt = (id, promise)
    askForSpeech { [weak self] granted in
      guard let self, let pending = self.prompt, pending.id == id else { return }
      self.prompt = nil
      pending.promise.resolve(["state": granted ? "AVAILABLE" : "SPEECH_DENIED"])
    }
  }

  func listen(_ id: String, _ tag: String, _ promise: Promise,
              emit: @escaping @MainActor (DictationEvent) -> Void) {
    if let blocked { return promise.resolve(blocked) }
    guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return promise.resolve(["state": "CANCELLED"])
    }
    guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
      return promise.resolve(["state": "SPEECH_DENIED"])
    }
    guard microphoneAllowed(allowPrompt: false) else {
      return promise.resolve(["state": "DENIED"])
    }
    guard let recognizer = recognizer(tag) else {
      return promise.resolve(["state": "UNAVAILABLE"])
    }
    let capture = SpeechCapture(recognizer)
    active = (id, promise, capture)
    capture.start(emit: { [weak self, weak capture] event in
      guard let current = self?.active, current.id == id, current.capture === capture else { return }
      emit(event)
    }) { [weak self] result in self?.finish(id, result) }
  }

  func stop(_ id: String) {
    guard let active, active.id == id else { return }
    active.capture.stop()
  }

  func cancel(_ id: String? = nil) {
    if let prompt, id == nil || prompt.id == id {
      self.prompt = nil
      prompt.promise.resolve(["state": "CANCELLED"])
    }
    if let active, id == nil || active.id == id {
      finish(active.id, ["state": "CANCELLED"])
    }
  }

  private func finish(_ id: String, _ reply: Reply) {
    guard let active, active.id == id else { return }
    self.active = nil
    active.capture.invalidate()
    active.promise.resolve(reply)
  }
}

// Speech authorization and audio taps may run on private system queues.
// Keep system objects, audio buffers and error details off the JS bridge.
private func askForSpeech(_ resolve: @escaping @MainActor @Sendable (Bool) -> Void) {
  SFSpeechRecognizer.requestAuthorization { status in
    let granted = status == .authorized
    DispatchQueue.main.async { resolve(granted) }
  }
}

private typealias EnergySlot = OSAllocatedUnfairLock<Double?>

private func meanSquare(_ buffer: AVAudioPCMBuffer) -> Double {
  let frames = Int(buffer.frameLength)
  let stride = buffer.stride
  guard frames > 0, stride > 0, buffer.format.channelCount > 0 else { return 0 }
  // Channel 0 only. stride accounts for both interleaved and planar buffers.
  if let first = buffer.floatChannelData?[0] {
    return DictationEnergy.meanSquare(frames: frames) { Double(first[$0 * stride]) }
  }
  if let first = buffer.int16ChannelData?[0] {
    return DictationEnergy.meanSquare(frames: frames) { Double(first[$0 * stride]) / 32_768 }
  }
  if let first = buffer.int32ChannelData?[0] {
    return DictationEnergy.meanSquare(frames: frames) { Double(first[$0 * stride]) / 2_147_483_648 }
  }
  return 0
}

private func appendAudio(_ request: SFSpeechAudioBufferRecognitionRequest, energy: EnergySlot) -> AVAudioNodeTapBlock {
  { [weak request] buffer, _ in
    guard let request else { return }
    request.append(buffer)
    let power = meanSquare(buffer)
    // Never wait for the display or enqueue a buffer on another queue.
    _ = energy.withLockIfAvailable { $0 = max($0 ?? 0, power) }
  }
}

private func recognize(
  _ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
  receive: @escaping @MainActor @Sendable (String, Bool, Bool) -> Void
) -> SFSpeechRecognitionTask {
  recognizer.recognitionTask(with: request) { result, error in
    guard result != nil || error != nil else { return }
    let failed = error != nil
    let isFinal = result?.isFinal == true
    let text = failed ? "" : (result?.bestTranscription.formattedString ?? "")
    DispatchQueue.main.async { receive(text, isFinal, failed) }
  }
}

@MainActor
private final class SpeechCapture {
  private let recognizer: SFSpeechRecognizer
  private let request = SFSpeechAudioBufferRecognitionRequest()
  private let engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  private var observers: [NSObjectProtocol] = []
  private var configuration: NSObjectProtocol?
  private let interruption = OSAllocatedUnfairLock(initialState: false)
  private let energy = EnergySlot(initialState: nil)
  private var levels: Task<Void, Never>?
  private var emit: (@MainActor (DictationEvent) -> Void)?
  private var timeout: Task<Void, Never>?
  private var restoreSession: (() -> Void)?
  private var resolve: ((Reply) -> Void)?
  private var tapping = false

  init(_ recognizer: SFSpeechRecognizer) {
    self.recognizer = recognizer
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    request.taskHint = .dictation
  }

  func start(emit: @escaping @MainActor (DictationEvent) -> Void, completion: @escaping (Reply) -> Void) {
    self.emit = emit
    resolve = completion
    observers = [
      watch(UIApplication.willResignActiveNotification),
      watch(AVAudioSession.interruptionNotification),
      watch(AVAudioSession.mediaServicesWereLostNotification),
      watch(AVAudioSession.mediaServicesWereResetNotification)
    ]
    let audio = AVAudioSession.sharedInstance()
    let category = audio.category
    let mode = audio.mode
    let options = audio.categoryOptions
    do {
      try audio.setCategory(.record, mode: .measurement)
      restoreSession = { try? audio.setCategory(category, mode: mode, options: options) }
      try audio.setActive(true)
      restoreSession = {
        try? audio.setActive(false, options: .notifyOthersOnDeactivation)
        try? audio.setCategory(category, mode: mode, options: options)
      }

      guard audio.isInputAvailable else { return completion(["state": "NO_SPEECH"]) }
      let input = engine.inputNode
      let hardware = input.inputFormat(forBus: 0)
      guard hardware.sampleRate > 0, hardware.channelCount > 0, request.requiresOnDeviceRecognition,
            recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
        return completion(["state": "NO_SPEECH"])
      }
      task = recognize(recognizer, request) { [weak self] text, isFinal, failed in
        guard let self, let resolve = self.resolve else { return }
        switch DictationUpdate.delivery(
          text, isFinal: isFinal, failed: failed, capturing: self.tapping,
          active: UIApplication.shared.applicationState == .active,
          interrupted: self.interruption.withLock({ $0 })
        ) {
        case .ignore: return
        case .cancelled: resolve(["state": "CANCELLED"])
        case .noSpeech: resolve(["state": "NO_SPEECH"])
        case .preview(let part): self.emit?(.preview(part))
        case .complete(let answer): resolve(["state": "OK", "text": answer])
        }
      }
      input.installTap(onBus: 0, bufferSize: 1024, format: nil, block: appendAudio(request, energy: energy))
      tapping = true
      engine.prepare()
      try engine.start()
      configuration = watch(.AVAudioEngineConfigurationChange, object: engine)
      emit(.ready)
      startLevels()
      timeout = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(30)) } catch { return }
        self?.stop()
      }
    } catch {
      completion(["state": "NO_SPEECH"])
    }
  }

  private func startLevels() {
    levels = Task { @MainActor [weak self] in
      while !Task.isCancelled {
        // Relative sleep after each delivery prevents bursts after a UI stall.
        do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
        guard !Task.isCancelled, let self, self.tapping, self.resolve != nil else { return }
        guard UIApplication.shared.applicationState == .active,
              !self.interruption.withLock({ $0 }) else {
          self.resolve?(["state": "CANCELLED"])
          return
        }
        let power = self.energy.withLock { pending -> Double? in
          defer { pending = nil }
          return pending
        }
        if let power { self.emit?(.level(DictationEnergy.level(power))) }
      }
    }
  }

  private func watch(_ name: Notification.Name, object: Any? = nil) -> NSObjectProtocol {
    NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self, interruption] _ in
      // Revoke queued results immediately, but never tear down the engine
      // synchronously from an AVAudioEngine notification's private queue.
      interruption.withLock { $0 = true }
      DispatchQueue.main.async { [weak self] in self?.resolve?(["state": "CANCELLED"]) }
    }
  }

  func stop() {
    guard tapping else { return }
    endAudio()
    timeout = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(5)) } catch { return }
      self?.resolve?(["state": "NO_SPEECH"])
    }
  }

  private func endAudio() {
    timeout?.cancel()
    timeout = nil
    levels?.cancel()
    levels = nil
    // No preview or level after Stop. Application and interruption observers remain
    // active until the final reply, even after releasing the microphone.
    emit = nil
    if let configuration {
      NotificationCenter.default.removeObserver(configuration)
      self.configuration = nil
    }
    if tapping {
      tapping = false
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      request.endAudio()
    }
    energy.withLock { $0 = nil }
    restoreSession?()
    restoreSession = nil
  }

  func invalidate() {
    resolve = nil
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers.removeAll()
    endAudio()
    task?.cancel()
    task = nil
  }
}
