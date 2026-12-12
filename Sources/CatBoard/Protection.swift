import Foundation

enum Preset: String, CaseIterable {
  case cat = "Cat Mode"
  case movie = "Movie Night"
  case cleaning = "Cleaning"
  case reading = "Reading"
  case custom = "Custom"
  var minutes: Int {
    switch self {
    case .cat, .custom: return 120
    case .movie: return 180
    case .cleaning: return 5
    case .reading: return 60
    }
  }
  var mode: Mode { self == .reading ? .keyboardOnly : .internalOnly }
  var delayed: Bool { self == .movie }
}

struct ExpiryNotice {
  private var last: Double?
  mutating func due(deadline: Double, now: Double) -> Bool {
    guard deadline != last, deadline > now, deadline - now <= 60 else { return false }
    last = deadline
    return true
  }
}

struct DeadlineStream {
  private var buffer = Data()
  mutating func read(_ data: Data) -> Double? {
    buffer.append(data)
    var latest: Double?
    while buffer.count >= 8 {
      let bits = buffer.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
      latest = Double(bitPattern: UInt64(littleEndian: bits))
      buffer.removeFirst(8)
    }
    return latest
  }
}
