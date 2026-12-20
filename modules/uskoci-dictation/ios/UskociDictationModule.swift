import AVFoundation
import ExpoModulesCore
import Speech
import UIKit

public final class UskociDictationModule: Module {
  private let speech = DeviceSpeech()

  public func definition() -> ModuleDefinition {
    Name("UskociDictation")

    AsyncFunction("available") { [speech] (_: String, tag: String) -> [String: String] in
      MainActor.assumeIsolated { speech.available(tag) }
    }.runOnQueue(.main)

    AsyncFunction("authorizeSpeech") { [speech] (id: String, tag: String, promise: Promise) in
      MainActor.assumeIsolated { speech.authorize(id, tag, promise) }
    }.runOnQueue(.main)

    AsyncFunction("listen") { [speech] (id: String, tag: String, promise: Promise) in
      MainActor.assumeIsolated { speech.listen(id, tag, promise) }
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

  func listen(_ id: String, _ tag: String, _ promise: Promise) {
    if let blocked { return promise.resolve(blocked) }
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
    capture.start { [weak self] result in self?.finish(id, result) }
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
// Only a plain decision or a final string crosses into the main actor.
private func askForSpeech(_ resolve: @escaping @MainActor @Sendable (Bool) -> Void) {
  SFSpeechRecognizer.requestAuthorization { status in
    let granted = status == .authorized
    DispatchQueue.main.async { resolve(granted) }
  }
}

private func appendAudio(_ request: SFSpeechAudioBufferRecognitionRequest) -> AVAudioNodeTapBlock {
  { [weak request] buffer, _ in request?.append(buffer) }
}

@MainActor
private final class SpeechCapture {
  private let recognizer: SFSpeechRecognizer
  private let request = SFSpeechAudioBufferRecognitionRequest()
  private let engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  private var observers: [NSObjectProtocol] = []
  private var timeout: Task<Void, Never>?
  private var restoreSession: (() -> Void)?
  private var resolve: ((Reply) -> Void)?
  private var tapping = false

  init(_ recognizer: SFSpeechRecognizer) {
    self.recognizer = recognizer
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = false
    request.taskHint = .dictation
  }

  func start(_ completion: @escaping (Reply) -> Void) {
    resolve = completion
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
      task = recognizer.recognitionTask(with: request) { [weak self] result, error in
        guard result?.isFinal == true || error != nil else { return }
        let text = result?.isFinal == true ? result?.bestTranscription.formattedString : nil
        DispatchQueue.main.async {
          guard let self else { return }
          if let text, !text.isEmpty, UIApplication.shared.applicationState == .active {
            self.resolve?(["state": "OK", "text": text])
          } else {
            self.resolve?(["state": "NO_SPEECH"])
          }
        }
      }
      input.installTap(onBus: 0, bufferSize: 1024, format: nil, block: appendAudio(request))
      tapping = true
      engine.prepare()
      try engine.start()
      watch(UIApplication.willResignActiveNotification)
      watch(AVAudioSession.interruptionNotification)
      watch(AVAudioSession.mediaServicesWereResetNotification)
      watch(.AVAudioEngineConfigurationChange, object: engine)
      timeout = Task { [weak self] in
        do { try await Task.sleep(for: .seconds(30)) } catch { return }
        self?.stop()
      }
    } catch {
      completion(["state": "NO_SPEECH"])
    }
  }

  private func watch(_ name: Notification.Name, object: Any? = nil) {
    let observer = NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
      // Never tear down an AVAudioEngine inside its notification callback.
      DispatchQueue.main.async { self?.resolve?(["state": "CANCELLED"]) }
    }
    observers.append(observer)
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
    for observer in observers { NotificationCenter.default.removeObserver(observer) }
    observers.removeAll()
    if tapping {
      tapping = false
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      request.endAudio()
    }
    restoreSession?()
    restoreSession = nil
  }

  func invalidate() {
    resolve = nil
    endAudio()
    task?.cancel()
    task = nil
  }
}
