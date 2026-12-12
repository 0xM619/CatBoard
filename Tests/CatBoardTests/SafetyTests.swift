import Carbon
import Foundation
import Testing

@testable import CatBoard

@Test func shortcuts() throws {
  #expect(Shortcut.standard.label == "⌃⌥⌘K")
  #expect(Shortcut.standard.code == 40)
  #expect(Shortcut.emergency.code == 53)
  #expect(!Shortcut.emergency.valid)
  #expect(!Shortcut(usage: 14, modifiers: cmdKey).valid)
  #expect(!Shortcut(usage: 14, modifiers: cmdKey | optionKey | 1).valid)
  #expect(!Chords(separate: .standard).valid)
  #expect(Set(Shortcut.keys.map(\.1)).count == 36)
  for key in Shortcut.keys {
    let chord = Shortcut(usage: key.0, modifiers: controlKey | shiftKey)
    #expect(chord.valid)
    let request = Request(mode: .internalOnly, unlock: chord, seconds: 10)
    let copy = try JSONDecoder().decode(Request.self, from: JSONEncoder().encode(request))
    #expect(copy.unlock == chord)
  }
}

@Test func emergencyRequiresContinuousHold() {
  var keys = Keys()
  for code in [41, 224, 226, 227] { _ = keys.update(code, down: true, now: 1, unlock: .standard) }
  #expect(!keys.emergency(5.99))
  _ = keys.update(226, down: false, now: 5.999, unlock: .standard)
  #expect(!keys.emergency(7))
  _ = keys.update(230, down: true, now: 8, unlock: .standard)
  _ = keys.update(41, down: true, now: 10, unlock: .standard)
  #expect(keys.emergency(13))
  _ = keys.update(41, down: false, now: 14, unlock: .standard)
  #expect(!keys.emergency(20))
}

@Test func repeatedChords() {
  var keys = Keys()
  for i in 0..<100 {
    let mods = i % 2 == 0 ? [224, 226, 227] : [228, 230, 231]
    for usage in mods + [225, 14] {
      let early = keys.update(usage, down: true, now: 0, unlock: .standard)
      #expect(!early)
    }
    _ = keys.update(225, down: false, now: 1, unlock: .standard)
    let repeated = keys.update(14, down: true, now: 1, unlock: .standard)
    #expect(!repeated)
    _ = keys.update(14, down: false, now: 1, unlock: .standard)
    let unlock = keys.update(14, down: true, now: 2, unlock: .standard)
    #expect(unlock)
    for usage in mods + [14] { _ = keys.update(usage, down: false, now: 3, unlock: .standard) }
  }
}

@Test func helperLease() throws {
  let request = Request(mode: .internalOnly, unlock: .standard, seconds: 10)
  var lease = try #require(Lease(request, now: 1))
  for i in 2...10 {
    let ok = lease.renew(Double(i))
    #expect(ok)
  }
  let late = lease.renew(11)
  #expect(!late)
  var expired = try #require(Lease(request, now: 1))
  let stalled = expired.renew(3)
  #expect(!stalled)
  #expect(Lease(Request(mode: .allPointers, unlock: .standard, seconds: 86401), now: 0) == nil)
  #expect(Lease(Request(mode: .internalOnly, unlock: .emergency, seconds: 10), now: 0) == nil)
}

@Test func signedXPCRejectsMalformedRequest() async throws {
  let requirement = try #require(localRequirement())
  let listener = NSXPCListener.anonymous()
  let delegate = DeviceListener()
  listener.delegate = delegate
  listener.resume()
  let connection = NSXPCConnection(listenerEndpoint: listener.endpoint)
  defer {
    connection.invalidate()
    listener.invalidate()
    withExtendedLifetime(delegate) {}
  }
  connection.setCodeSigningRequirement(requirement)
  connection.remoteObjectInterface = NSXPCInterface(with: DevicePort.self)
  connection.resume()
  let reachable: Bool = await withCheckedContinuation { reply in
    let remote =
      connection.remoteObjectProxyWithErrorHandler { _ in reply.resume(returning: false) }
      as! DevicePort
    remote.check { active, revision, build, path in
      reply.resume(
        returning: Setup.Connection.result(
          foreground: active, revision: revision, build: build, location: path) == .connected)
    }
  }
  #expect(reachable)
  let result: Int32 = await withCheckedContinuation { reply in
    let remote =
      connection.remoteObjectProxyWithErrorHandler { _ in reply.resume(returning: -2) }
      as! DevicePort
    remote.begin(Data()) { value, _, _ in reply.resume(returning: value) }
  }
  #expect(result == Outcome.invalid.rawValue)
}
