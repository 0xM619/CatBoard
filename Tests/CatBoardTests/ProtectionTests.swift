import Foundation
import Testing

@testable import CatBoard

@Test func presetDefaults() {
  #expect(Preset.cat.minutes == 120 && Preset.cat.mode == .internalOnly)
  #expect(Preset.cleaning.minutes == 5)
  #expect(Preset.movie.minutes == 180 && Preset.movie.delayed)
  #expect(Preset.reading.mode == .keyboardOnly && !Preset.reading.delayed)
  let setup = Setup(
    mode: .keyboardOnly, helper: .enabled, monitoring: true, accessibility: false, registered: true,
    review: false, tested: false, connection: .connected)
  #expect(setup.step == .test)
}

@Test func extensionIsBoundedAndCannotReviveCapture() throws {
  let request = Request(
    mode: .keyboardOnly, unlock: .standard, seconds: 300, extend: Chords().extend)
  var lease = try #require(Lease(request, now: 100))
  lease.extend(at: 101)
  #expect(lease.expiry == 2200)
  lease.extend(at: 102)
  #expect(lease.expiry == 2200)
  for _ in 0..<100 { lease.extend(at: 101) }
  #expect(lease.expiry == 86500)
  var trial = try #require(
    Lease(Request(mode: .internalOnly, unlock: .standard, seconds: 10), now: 1))
  trial.extend(at: 1.2)
  #expect(trial.expiry == 11)
  #expect(
    Lease(
      Request(mode: .internalOnly, unlock: .standard, seconds: 10, extend: Chords().extend), now: 0)
      == nil)
}

@Test func extensionOnlyOnDistinctPress() throws {
  let old = try JSONEncoder().encode(Chords())
  var chords = try JSONDecoder().decode(Chords.self, from: old)
  #expect(chords.extend.label == "⌃⌥⌘E")
  var keys = Keys()
  var count = 0
  for usage in [224, 226, 227, 7, 8, 8, 8, 9] {
    _ = keys.update(usage, down: true, now: 1, unlock: chords.unlock, extend: chords.extend)
    if keys.requestedExtension { count += 1 }
  }
  #expect(count == 1)
  chords.extend = chords.unlock
  #expect(!chords.valid)
}

@Test func warningOncePerDeadline() {
  var warning = ExpiryNotice()
  let flags = [39.0, 40, 41, 99, 100].map { warning.due(deadline: 100, now: $0) }
  #expect(flags == [false, true, false, false, false])
  let extended = warning.due(deadline: 1900, now: 1840)
  #expect(extended)
}

@Test func partialAndCombinedDeadlineMessages() {
  var stream = DeadlineStream()
  let data = [120.5, 1920.5, 3720.5].reduce(into: Data()) { bytes, time in
    var value = time.bitPattern.littleEndian
    bytes.append(withUnsafeBytes(of: &value) { Data($0) })
  }
  let partial = stream.read(data.prefix(3))
  let first = stream.read(data[3..<10])
  let last = stream.read(data.dropFirst(10))
  #expect(partial == nil && first == 120.5 && last == 3720.5)
}
