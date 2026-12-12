import ApplicationServices
import Foundation
import IOKit.hid

enum Outcome: Int32 {
  case expired = 0
  case shortcut, emergency, disconnected, permission, keyboard, trackpad, pointer, disabled,
    invalid, helper
  var message: String? {
    switch self {
    case .expired, .shortcut, .emergency: return nil
    case .permission:
      return
        "Check Input Monitoring and, for all pointers, Accessibility. Relaunch after changing permissions."
    case .keyboard: return "Cannot uniquely identify the built-in keyboard."
    case .trackpad: return "Cannot isolate the trackpad. Try All pointing devices in Settings."
    case .pointer: return "Cannot start the pointer filter. Check Accessibility."
    case .disabled: return "macOS disabled the pointer filter."
    case .disconnected: return "A captured device disconnected."
    case .helper:
      return
        "Device helper unavailable. In Setup, recheck access and choose Repair helper if it still cannot connect."
    case .invalid: return "Invalid lock request."
    }
  }
}

// A short-lived child owns the pointer filter and renews the HID lease. A main-loop heartbeat from
// the UI renews a kernel alarm. A stall in either process ends the capture.
final class Capture {
  let request: Request
  var connection: NSXPCConnection?
  var awaiting = false
  var pendingExtension = false
  var started = false
  var lastReply = 0.0
  var tap: CFMachPort?
  var deadline = 0.0
  var now: Double { SessionClock.now }

  init(_ request: Request) { self.request = request }

  func finish(_ result: Outcome, error: String? = nil) -> Never {
    if let tap { CFMachPortInvalidate(tap) }
    connection?.invalidate()
    if let error { FileHandle.standardError.write(Data(error.utf8)) }
    _exit(result.rawValue)
  }

  func filterPointers() {
    let types: [CGEventType] = [
      .mouseMoved, .scrollWheel, .leftMouseDown, .leftMouseUp,
      .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
      .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
    ]
    let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
    tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap, place: .headInsertEventTap,
      options: .defaultTap, eventsOfInterest: mask,
      callback: { _, type, _, ptr in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
          Unmanaged<Capture>.fromOpaque(ptr!).takeUnretainedValue().finish(.disabled)
        }
        return nil
      }, userInfo: Unmanaged.passUnretained(self).toOpaque())
    guard let tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { finish(.pointer) }
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    guard CGEvent.tapIsEnabled(tap: tap) else { finish(.pointer) }
  }

  func permitted() -> Bool {
    IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
      && (request.mode != .allPointers || AXIsProcessTrusted())
  }

  func run() -> Never {
    signal(SIGALRM, SIG_DFL)
    alarm(3)
    guard request.unlock.valid, (1...86400).contains(request.seconds),
      isatty(STDIN_FILENO) == 0,
      fcntl(STDIN_FILENO, F_SETFL, O_NONBLOCK) == 0
    else { finish(.invalid) }
    heartbeat(initial: true)
    #if !SIMULATED_CAPTURE
      guard permitted() else { finish(.permission) }
      connect()
    #else
      guard var simulated = Lease(request, now: now) else { finish(.invalid) }
      publish(simulated.expiry)
    #endif

    var lastTick = now
    var nextCheck = now + 1
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [self] _ in
      guard SessionClock.timely(last: lastTick, now: now) else { finish(.expired) }
      lastTick = now
      heartbeat()
      if started && now >= deadline { finish(.expired) }
      #if !SIMULATED_CAPTURE
        if now - lastReply > 2 { finish(.helper) }
        if started && !awaiting && now - lastReply >= 0.15 { send(begin: false) }
      #else
        if pendingExtension {
          pendingExtension = false
          simulated.extend(at: now)
          publish(simulated.expiry)
        }
      #endif
      if now >= nextCheck {
        #if !SIMULATED_CAPTURE
          guard permitted() else { finish(.permission) }
          if let tap, !CGEvent.tapIsEnabled(tap: tap) { finish(.disabled) }
        #endif
        nextCheck = now + 1
      }
    }
    CFRunLoopRun()
    finish(.disabled)
  }

  private func heartbeat(initial: Bool = false) {
    var buffer = [UInt8](repeating: 0, count: 64)
    let count = read(STDIN_FILENO, &buffer, 64)
    if count > 0 {
      if started && request.extend != nil && buffer.prefix(count).contains(2) {
        pendingExtension = true
      }
      alarm(3)
    } else if initial || count == 0 || errno != EAGAIN {
      finish(.expired)
    }
  }
}

extension Capture {
  // The helper owns expiry. Forward only acknowledged monotonic deadlines.
  func publish(_ expiry: Double) {
    guard expiry.isFinite, expiry > now else { finish(.expired) }
    guard expiry != deadline else { return }
    started = true
    deadline = expiry
    var bits = expiry.bitPattern.littleEndian
    FileHandle.standardOutput.write(withUnsafeBytes(of: &bits) { Data($0) })
  }

  func connect() {
    guard let requirement = localRequirement() else { finish(.helper) }
    let link = NSXPCConnection(machServiceName: serviceName, options: .privileged)
    link.setCodeSigningRequirement(requirement)
    link.remoteObjectInterface = NSXPCInterface(with: DevicePort.self)
    link.interruptionHandler = { [weak self] in DispatchQueue.main.async { self?.finish(.helper) } }
    link.invalidationHandler = { [weak self] in DispatchQueue.main.async { self?.finish(.helper) } }
    connection = link
    link.resume()
    lastReply = now
    send(begin: true)
  }

  func send(begin: Bool) {
    guard
      let port = connection?.remoteObjectProxyWithErrorHandler({ [weak self] _ in
        DispatchQueue.main.async { self?.finish(.helper) }
      }) as? DevicePort
    else { finish(.helper) }
    awaiting = true
    let receive: (Int32, String, Double) -> Void = { [self] code, detail, expiry in
      DispatchQueue.main.async { [self] in
        guard code == -1 else { finish(Outcome(rawValue: code) ?? .helper, error: detail) }
        lastReply = now
        awaiting = false
        if begin {
          if request.mode == .allPointers { filterPointers() }
        }
        publish(expiry)
      }
    }
    if begin {
      guard let data = try? JSONEncoder().encode(request) else { finish(.invalid) }
      port.begin(data, reply: receive)
    } else {
      let extend = pendingExtension
      pendingExtension = false
      port.pulse(extend, reply: receive)
    }
  }
}
