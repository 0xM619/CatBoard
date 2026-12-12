import Carbon

final class HotKeys {
  enum Action: UInt32 {
    case toggle = 1
    case unlock, emergency, extend
  }
  private var registrations: [EventHotKeyRef] = []
  private var handler: EventHandlerRef?
  var onChange: ((Action, Bool) -> Void)?

  init() {
    var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
    }
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        var id = EventHotKeyID()
        guard let event, let ptr,
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            == noErr,
          id.signature == 0x4341_5442, let action = Action(rawValue: id.id)
        else {
          return OSStatus(eventNotHandledErr)
        }
        let owner = Unmanaged<HotKeys>.fromOpaque(ptr).takeUnretainedValue()
        owner.onChange?(action, GetEventKind(event) == kEventHotKeyPressed)
        return noErr
      }, 2, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
  }

  func clear() {
    registrations.forEach { UnregisterEventHotKey($0) }
    registrations.removeAll()
  }

  func register(_ chords: Chords) -> Bool {
    clear()
    guard chords.valid, handler != nil else { return false }
    var entries: [(Shortcut, Action)] = [
      (chords.extend, .extend), (chords.lock, .toggle), (.emergency, .emergency),
    ]
    if let separate = chords.separate { entries.append((separate, .unlock)) }
    for (shortcut, action) in entries {
      var ref: EventHotKeyRef?
      let id = EventHotKeyID(signature: 0x4341_5442, id: action.rawValue)
      guard
        RegisterEventHotKey(
          shortcut.code, UInt32(shortcut.modifiers), id,
          GetApplicationEventTarget(), 0, &ref) == noErr, let ref
      else {
        clear()
        return false
      }
      registrations.append(ref)
    }
    return true
  }
  deinit {
    clear()
    if let handler { RemoveEventHandler(handler) }
  }
}
