import Foundation
import IOKit.hid
import Security
import SystemConfiguration

let serviceName = "local.catboard.Capture"

// Both roles use the very same hardened executable. Pin its actual running
// CodeDirectory hash, including for locally signed builds without a Team ID.
func localRequirement() -> String? {
  var code: SecCode?
  var info: CFDictionary?
  var executable: SecStaticCode?
  guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
    SecCodeCopyStaticCode(code, [], &executable) == errSecSuccess, let executable,
    SecCodeCopySigningInformation(executable, [], &info) == errSecSuccess,
    let hash = (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data,
    hash.count == 20
  else { return nil }
  return "cdhash H\"" + hash.map { String(format: "%02x", $0) }.joined() + "\""
}

@objc protocol DevicePort {
  func begin(_ data: Data, reply: @escaping (Int32, String) -> Void)
  func pulse(_ reply: @escaping (Int32, String) -> Void)
}

struct Lease {
  private(set) var expiry: Double
  private(set) var last: Double
  init?(_ request: Request, now: Double) {
    guard request.unlock.valid, (1...86400).contains(request.seconds) else { return nil }
    last = now
    expiry = now + Double(request.seconds)
  }
  func live(_ now: Double) -> Bool { now < expiry && now - last < 2 }
  mutating func renew(_ now: Double) -> Bool {
    guard live(now) else { return false }
    last = now
    return true
  }
}

// Exactly one owner. All HID operations and lease transitions run on the main run loop.
final class DeviceSession: NSObject, DevicePort {
  static var current: DeviceSession?
  let uid: uid_t
  var devices = [IOHIDDevice]()
  var keys = Keys()
  var lease: Lease?
  var unlock = Shortcut.standard
  var outcome: Outcome?
  var detail = ""
  var timer: Timer?
  var now: Double { ProcessInfo.processInfo.systemUptime }
  var foreground: Bool {
    var user: uid_t = 0
    return SCDynamicStoreCopyConsoleUser(nil, &user, nil) != nil && user != 0 && user == uid
  }
  init(uid: uid_t) { self.uid = uid }

  func begin(_ data: Data, reply: @escaping (Int32, String) -> Void) {
    DispatchQueue.main.async { [self] in
      guard outcome == nil, Self.current == nil, foreground, data.count <= 512,
        let request = try? JSONDecoder().decode(Request.self, from: data),
        let interval = Lease(request, now: now)
      else {
        reply(Outcome.invalid.rawValue, "")
        return
      }
      Self.current = self
      alarm(3)
      lease = interval
      unlock = request.unlock
      seize(6)
      if outcome == nil && request.mode == .internalOnly { seize(2) }
      if outcome == nil {
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
          guard let self else { return }
          if self.lease?.live(self.now) != true {
            self.finish(.expired)
          } else if self.keys.emergency(self.now) {
            self.finish(.emergency)
          }
        }
      }
      reply(outcome?.rawValue ?? -1, detail)
    }
  }

  func pulse(_ reply: @escaping (Int32, String) -> Void) {
    DispatchQueue.main.async { [self] in
      if Self.current === self {
        let time = now
        if !foreground || lease?.renew(time) != true { finish(.expired) } else { alarm(3) }
      }
      reply(outcome?.rawValue ?? (Self.current === self ? -1 : Outcome.invalid.rawValue), detail)
    }
  }

  func finish(_ result: Outcome, error: String? = nil) {
    guard outcome == nil else { return }
    outcome = result
    detail = error ?? ""
    guard Self.current === self else { return }
    timer?.invalidate()
    for device in devices.reversed() {
      IOHIDDeviceUnscheduleFromRunLoop(
        device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDDeviceClose(device, Hardware.exclusive)
    }
    devices.removeAll()
    keys = Keys()
    alarm(0)
    Self.current = nil
  }
  func seize(_ usage: Int) {
    let matches = Hardware.candidates(usage)
    guard matches.count == 1, let device = matches.first else {
      finish(usage == 6 ? .keyboard : .trackpad)
      return
    }
    let status = IOHIDDeviceOpen(device, Hardware.exclusive)
    guard status == 0 else {
      let advice =
        usage == 6
        ? "Check Input Monitoring for CatBoard and the status of the device helper."
        : "Try All pointing devices in Settings."
      finish(
        usage == 6 ? .keyboard : .trackpad,
        error:
          String(
            format: "%@ capture failed (0x%08x). %@", usage == 6 ? "Keyboard" : "Trackpad", status,
            advice))
      return
    }
    devices.append(device)
    let context = Unmanaged.passUnretained(self).toOpaque()
    IOHIDDeviceRegisterRemovalCallback(
      device,
      { ptr, _, _ in
        Unmanaged<DeviceSession>.fromOpaque(ptr!).takeUnretainedValue().finish(.disconnected)
      }, context)
    if usage == 6 {
      IOHIDDeviceRegisterInputValueCallback(
        device,
        { ptr, result, _, value in
          let owner = Unmanaged<DeviceSession>.fromOpaque(ptr!).takeUnretainedValue()
          guard result == 0 else { return owner.finish(.disconnected) }
          let element = IOHIDValueGetElement(value)
          guard IOHIDElementGetUsagePage(element) == 7 else { return }
          let usage = Int(IOHIDElementGetUsage(element))
          if owner.keys.update(
            usage, down: IOHIDValueGetIntegerValue(value) != 0,
            now: owner.now, unlock: owner.unlock)
          {
            owner.finish(.shortcut)
          }
        }, context)
    }
    IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
  }

}

final class DeviceListener: NSObject, NSXPCListenerDelegate {
  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    let session = DeviceSession(uid: connection.effectiveUserIdentifier)
    guard session.foreground, let requirement = localRequirement() else { return false }
    connection.setCodeSigningRequirement(requirement)
    connection.exportedInterface = NSXPCInterface(with: DevicePort.self)
    connection.exportedObject = session
    connection.invalidationHandler = { DispatchQueue.main.async { session.finish(.expired) } }
    connection.interruptionHandler = { DispatchQueue.main.async { session.finish(.expired) } }
    connection.resume()
    return true
  }

  static func serve() -> Never {
    guard geteuid() == 0, getppid() == 1 else { exit(1) }
    signal(SIGALRM, SIG_DFL)
    let listener = NSXPCListener(machServiceName: serviceName)
    let delegate = DeviceListener()
    listener.delegate = delegate
    listener.resume()
    withExtendedLifetime((delegate, listener)) { RunLoop.main.run() }
    exit(0)
  }
}
