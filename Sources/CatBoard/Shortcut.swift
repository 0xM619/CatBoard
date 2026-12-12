import Carbon
import Foundation

struct Shortcut: Codable, Equatable {
  // USB HID usage, Carbon virtual key, physical US label.
  static let keys: [(Int, UInt32, String)] = {
    let codes: [UInt32] = [
      0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6,
      18, 19, 20, 21, 23, 22, 26, 28, 25, 29,
    ]
    return zip(codes, "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890").enumerated().map {
      ($0.offset + 4, $0.element.0, String($0.element.1))
    }
  }()
  static let standard = Shortcut(usage: 14, modifiers: controlKey | optionKey | cmdKey)
  static let emergency = Shortcut(usage: 41, modifiers: standard.modifiers)
  static let flags = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
  var usage: Int
  var modifiers: Int
  var valid: Bool {
    Self.keys.contains { $0.0 == usage } && modifiers.nonzeroBitCount >= 2
      && modifiers & ~Self.flags.reduce(0) { $0 | $1.0 } == 0
  }
  var code: UInt32 { Self.keys.first { $0.0 == usage }?.1 ?? 53 }
  var label: String {
    Self.flags.filter { modifiers & $0.0 != 0 }.map(\.1).joined()
      + (Self.keys.first { $0.0 == usage }?.2 ?? "Esc")
  }
}

struct Chords: Codable, Equatable {
  var lock = Shortcut.standard
  var separate: Shortcut?
  var extensionKey: Shortcut?
  var extend: Shortcut {
    get {
      extensionKey ?? [8, 27, 23].map {
        Shortcut(usage: $0, modifiers: Shortcut.standard.modifiers)
      }.first { $0 != lock && $0 != unlock }!
    }
    set { extensionKey = newValue }
  }
  var unlock: Shortcut { separate ?? lock }
  var valid: Bool {
    lock.valid && unlock.valid && separate != lock && extend.valid && extend != unlock
      && extend != lock
  }
}

struct Keys {
  private(set) var requestedExtension = false
  private var held = Set<Int>()
  private var emergencyStart: TimeInterval?
  private var flags: Int {
    held.reduce(0) { result, usage in
      guard (224...231).contains(usage) else { return result }
      return result | [controlKey, shiftKey, optionKey, cmdKey][usage % 4]
    }
  }

  mutating func update(
    _ usage: Int, down: Bool, now: TimeInterval, unlock: Shortcut, extend: Shortcut? = nil
  ) -> Bool {
    requestedExtension = false
    if down {
      guard held.insert(usage).inserted else { return false }
    } else {
      held.remove(usage)
    }
    if held.contains(41) && flags & Shortcut.emergency.modifiers == Shortcut.emergency.modifiers {
      if emergencyStart == nil { emergencyStart = now }
    } else {
      emergencyStart = nil
    }
    requestedExtension = down && usage == extend?.usage && flags == extend?.modifiers
    return down && usage == unlock.usage && flags == unlock.modifiers
  }

  func emergency(_ now: TimeInterval) -> Bool {
    guard let start = emergencyStart else { return false }
    return now - start >= 5
  }
}

enum Mode: String, Codable { case internalOnly, allPointers, keyboardOnly }
struct Request: Codable {
  let mode: Mode
  let unlock: Shortcut
  let seconds: Int
  var extend: Shortcut? = nil
}
