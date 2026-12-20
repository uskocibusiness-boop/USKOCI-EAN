import Foundation

// No partial hypothesis is promoted to a final answer, including on timeout.
// The bridge and the text field count UTF-16 units. Keep graphemes intact.
enum DictationUpdate: Equatable, Sendable {
  case ignore, cancelled, noSpeech
  case preview(String)
  case complete(String)

  static func delivery(
    _ raw: String, isFinal: Bool, failed: Bool, capturing: Bool, active: Bool, interrupted: Bool
  ) -> Self {
    guard active, !interrupted else { return .cancelled }
    guard !failed else { return .noSpeech }
    guard isFinal || capturing else { return .ignore }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if isFinal { return text.isEmpty ? .noSpeech : .complete(text) }
    if text.isEmpty { return .ignore }
    if text.utf16.count <= 1_200 { return .preview(text) }
    var remaining = 1_200
    let part = text.prefix { character in
      remaining -= String(character).utf16.count
      return remaining >= 0
    }
    return part.isEmpty ? .ignore : .preview(String(part))
  }
}

// The audio thread reads samples in place and discards them immediately.
// The main actor converts only the accumulated mean square to a UI number.
enum DictationEnergy {
  static func meanSquare(frames: Int, sample: (Int) -> Double) -> Double {
    guard frames > 0 else { return 0 }
    var total = 0.0
    for frame in 0..<frames {
      let value = sample(frame)
      guard value.isFinite else { return 0 }
      total += value * value
    }
    return total.isFinite ? total / Double(frames) : 0
  }

  static func level(_ power: Double) -> Double {
    guard power.isFinite, power > 0 else { return 0 }
    // 10 log10(mean square) equals 20 log10(RMS). Map -60…0 dBFS to 0…1.
    return min(1, max(0, (10 * log10(power) + 60) / 60))
  }
}
