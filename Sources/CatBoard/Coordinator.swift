import AppKit
import Carbon
import IOKit.hid
import ServiceManagement

final class Coordinator: NSObject, ObservableObject {
  enum Phase { case idle, delaying, waiting, starting, locked, stopping }
  @Published private(set) var phase = Phase.idle
  @Published var message: String?
  @Published var remaining = 0
  @Published var trial = false
  @Published var report = TestReport()
  @Published var needsConfirmation = false
  @Published var chords: Chords
  @Published var mode: Mode {
    didSet {
      defaults.set(mode.rawValue, forKey: "mode")
      saveCustom()
      resetTest()
    }
  }
  @Published var delayed: Bool {
    didSet {
      defaults.set(delayed, forKey: "delayed")
      saveCustom()
    }
  }
  @Published var warn: Bool { didSet { defaults.set(warn, forKey: "warn") } }
  @Published private(set) var preset: Preset
  private var applying = false
  private var notice = ExpiryNotice()
  private var deadlines = DeadlineStream()
  @Published private(set) var canExtend = false
  private var limit = 0.0

  func select(_ value: Preset) {
    guard !active else { return }
    applying = true
    preset = value
    defaults.set(value.rawValue, forKey: "preset")
    if value == .custom {
      mode = Mode(rawValue: defaults.string(forKey: "customMode") ?? "") ?? .internalOnly
      minutes = defaults.object(forKey: "customMinutes") as? Int ?? 120
      delayed = defaults.bool(forKey: "customDelay")
    } else {
      mode = value.mode
      minutes = value.minutes
      delayed = value.delayed
    }
    applying = false
  }

  private func saveCustom() {
    guard !applying else { return }
    preset = .custom
    defaults.set(preset.rawValue, forKey: "preset")
    defaults.set(mode.rawValue, forKey: "customMode")
    defaults.set(minutes, forKey: "customMinutes")
    defaults.set(delayed, forKey: "customDelay")
  }

  @Published var minutes: Int {
    didSet {
      defaults.set(minutes, forKey: "minutes")
      saveCustom()
    }
  }
  @Published var sound: Bool { didSet { defaults.set(sound, forKey: "sound") } }
  @Published var showOverlay: Bool { didSet { defaults.set(showOverlay, forKey: "overlay") } }
  @Published var login = SMAppService.mainApp.status == .enabled
  private let helper = SMAppService.daemon(plistName: serviceName + ".plist")
  @Published private(set) var repairing = false
  @Published var helperStatus = SMAppService.Status.notRegistered
  @Published private(set) var connection = Setup.Connection.unchecked
  private var suspended = false
  private var lastTick = 0.0
  private var probe: NSXPCConnection?
  @Published var monitoring = false
  @Published var accessibility = false
  @Published var tested = false
  @Published var registered = false
  private let defaults = UserDefaults.standard
  private let hot = HotKeys()
  private var process: Process?
  private var input: FileHandle?
  private var ticker: Timer?
  private var deadline = 0.0
  private var emergency: Double?
  private var pressed = Set<HotKeys.Action>()
  private var lastPulse = 0.0
  private var now: Double { SessionClock.now }
  var feedback: ((String) -> Void)?
  var active: Bool { phase != .idle }
  var setup: Setup {
    Setup(
      mode: mode, helper: helperStatus, monitoring: monitoring, accessibility: accessibility,
      registered: registered, review: needsConfirmation, tested: tested, connection: connection)
  }
  var ready: Bool { !suspended && !repairing && setup.missing == nil }
  var testing: Bool { trial && active }
  func observeTestEvent(_ event: NSEvent.EventType) {
    guard trial && phase == .locked else { return }
    var updated = report
    updated.observe(event)
    if updated.keyboard != report.keyboard || updated.pointer != report.pointer { report = updated }
  }
  var duration: Int { min(1440, max(1, minutes)) }
  private var verificationKey: String { "verified." + mode.rawValue }
  private var verification: String {
    "helper-v1-\(ProcessInfo.processInfo.operatingSystemVersionString)-\(mode.rawValue)-\(chords.unlock.label)"
  }

  override init() {
    let d = UserDefaults.standard
    mode = Mode(rawValue: d.string(forKey: "mode") ?? "") ?? .internalOnly
    minutes = d.object(forKey: "minutes") as? Int ?? 120
    delayed = d.bool(forKey: "delayed")
    warn = d.bool(forKey: "warn")
    preset =
      Preset(rawValue: d.string(forKey: "preset") ?? "")
      ?? (d.object(forKey: "minutes") == nil && d.object(forKey: "mode") == nil ? .cat : .custom)
    sound = d.bool(forKey: "sound")
    showOverlay = d.object(forKey: "overlay") as? Bool ?? true
    chords =
      (try? JSONDecoder().decode(Chords.self, from: d.data(forKey: "shortcuts") ?? Data()))
      ?? Chords()
    super.init()
    if preset == .custom { saveCustom() }
    tested = d.string(forKey: verificationKey) == verification
    hot.onChange = { [weak self] in self?.handle($0, down: $1) }
    registered = hot.register(chords)
    refresh()
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
      NSWorkspace.screensDidSleepNotification, NSWorkspace.willPowerOffNotification,
    ] {
      workspace.addObserver(self, selector: #selector(suspendSession), name: name, object: nil)
    }
    for name in [
      NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
      NSWorkspace.sessionDidBecomeActiveNotification,
    ] {
      workspace.addObserver(self, selector: #selector(resumeSession), name: name, object: nil)
    }
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(resumeSession),
      name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(suspendSession),
      name: Notification.Name("com.apple.screenIsLocked"), object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh),
      name: NSApplication.didBecomeActiveNotification, object: nil)
  }

  @objc private func suspendSession() {
    suspended = true
    pressed.removeAll()
    needsConfirmation = false
    probe?.invalidate()
    probe = nil
    connection = .unchecked
    if active { stop() }
  }

  @objc private func resumeSession() {
    suspendSession()
    suspended = false
    if !active { checkAccess() }
  }

  func repairHelper() {
    refresh()
    guard !active, !repairing, setup.canRepair else { return }
    repairing = true
    message = nil
    // The async API completes after launchd has finished removing the old service.
    Task { @MainActor in
      do {
        try await helper.unregister()
        try helper.register()
        if helper.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
      } catch {
        let reason = error as NSError
        message =
          "Helper repair failed. " + reason.localizedDescription + " (" + reason.domain + " "
          + String(reason.code) + ")"
      }
      repairing = false
      checkAccess()
    }
  }

  func configureHelper(remove: Bool = false, quitAfterRemoval: Bool = false) {
    guard !active, !repairing else { return }
    message = nil
    do {
      if remove {
        repairing = true
        Task { @MainActor in
          do {
            try await helper.unregister()
            if quitAfterRemoval {
              NSApp.terminate(nil)
              return
            }
          } catch {
            message = "Could not remove the helper. " + error.localizedDescription
          }
          repairing = false
          refresh()
        }
        return
      } else {
        if helper.status != .requiresApproval && helper.status != .enabled { try helper.register() }
        if helper.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
      }
    } catch {
      let error = error as NSError
      message =
        "Device helper: " + error.localizedDescription + " (" + error.domain + " "
        + String(error.code) + ")"
    }
    refresh()
  }

  @objc func refresh() {
    let status = helper.status
    if status != helperStatus {
      probe?.invalidate()
      probe = nil
      connection = .unchecked
      helperStatus = status
    }
    let inputAllowed = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    let trusted = AXIsProcessTrusted()
    let launch = SMAppService.mainApp.status == .enabled
    if monitoring != inputAllowed { monitoring = inputAllowed }
    if accessibility != trusted { accessibility = trusted }
    if login != launch { login = launch }
    if ready && message == Outcome.permission.message { message = nil }
    if !ready && connection != .checking && needsConfirmation { needsConfirmation = false }
  }

  func checkAccess() {
    refresh()
    guard !active, !suspended, !repairing, helperStatus == .enabled, probe == nil else { return }
    probeHelper(retry: true)
  }

  private func probeHelper(retry: Bool) {
    guard let requirement = localRequirement() else {
      connection = .unsigned
      return
    }
    let link = NSXPCConnection(machServiceName: serviceName, options: .privileged)
    link.setCodeSigningRequirement(requirement)
    link.remoteObjectInterface = NSXPCInterface(with: DevicePort.self)
    probe = link
    connection = .checking
    let finish: (Setup.Connection) -> Void = { [weak self, weak link] result in
      DispatchQueue.main.async {
        guard let self, let link, self.probe === link else { return }
        self.probe = nil
        link.invalidate()
        self.refresh()
        guard !self.suspended, self.helperStatus == .enabled else { return }
        let failed = result == .unreachable || result == .timedOut
        if retry && failed {
          self.probeHelper(retry: false)
          return
        }
        let prior = self.defaults.string(forKey: "lastVerifiedHelper")
        if result == .connected {
          self.defaults.set(HelperIdentity.registration, forKey: "lastVerifiedHelper")
          if self.message == Outcome.helper.message
            || (self.ready && self.message == Outcome.permission.message)
          {
            self.message = nil
          }
        } else {
          self.needsConfirmation = false
        }
        self.connection =
          failed && prior != nil && prior != HelperIdentity.registration ? .outdated : result
      }
    }
    link.interruptionHandler = { finish(.unreachable) }
    link.invalidationHandler = { finish(.unreachable) }
    link.resume()
    let port = link.remoteObjectProxyWithErrorHandler { _ in finish(.unreachable) } as? DevicePort
    port?.check { active, revision, build, location in
      finish(.result(foreground: active, revision: revision, build: build, location: location))
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { finish(.timedOut) }
  }

  func loginChanged(_ value: Bool) {
    do {
      if value {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { message = error.localizedDescription }
    refresh()
  }

  private func resetTest() {
    tested = defaults.string(forKey: verificationKey) == verification
    needsConfirmation = false
    message = nil
  }

  func confirm() {
    refresh()
    guard needsConfirmation && report.canConfirm && ready && !active else { return }
    defaults.set(verification, forKey: verificationKey)
    resetTest()
  }

  func save(_ draft: Chords) {
    guard !active else { return }
    guard hot.register(draft) else {
      registered = hot.register(chords)
      message = "Choose distinct shortcuts with at least two modifiers. One may already be taken."
      return
    }
    registered = true
    chords = draft
    defaults.set(try? JSONEncoder().encode(draft), forKey: "shortcuts")
    resetTest()
  }

  private func handle(_ action: HotKeys.Action, down: Bool) {
    if !down {
      pressed.remove(action)
      if action == .emergency { emergency = nil }
      return
    }
    guard pressed.insert(action).inserted else { return }
    switch action {
    case .extend: extendLock()
    case .toggle:
      if phase == .delaying || phase == .waiting {
        stop()
        return
      }
      if !active { start() } else if chords.separate == nil && phase == .locked { stop() }
    case .unlock: if active { stop() }
    case .emergency: if active { emergency = now }
    }
  }

  func extendLock() {
    guard phase == .locked, !trial, canExtend else { return }
    do { try input?.write(contentsOf: Data([2])) } catch { stop() }
  }

  func start(test: Bool = false) {
    guard !active else { return }
    refresh()
    guard ready else {
      feedback?("Check CatBoard settings")
      return
    }
    guard !test || connection == .connected else {
      checkAccess()
      return
    }
    guard tested || test else {
      feedback?("Run the 10-second test first")
      return
    }
    if test {
      report = TestReport()
      defaults.removeObject(forKey: verificationKey)
      tested = false
    }
    trial = test
    needsConfirmation = false
    message = nil
    deadlines = DeadlineStream()
    notice = ExpiryNotice()
    canExtend = false
    remaining = 0
    if delayed && !test {
      phase = .delaying
      deadline = now + 5
    } else {
      phase = .waiting
      deadline = now + 6
    }
    lastTick = now
    let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    ticker = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func tick() {
    let current = now
    guard SessionClock.timely(last: lastTick, now: current) else {
      message = "Lock canceled after an interruption. Recheck access in Setup."
      stop()
      return
    }
    lastTick = current
    if let start = emergency {
      if !CGEventSource.keyState(.combinedSessionState, key: 53)
        || !NSEvent.modifierFlags.isSuperset(of: [.command, .control, .option])
      {
        emergency = nil
      } else if now - start >= 5 {
        stop()
        return
      }
    }
    if phase == .delaying {
      let seconds = Int(ceil(deadline - now))
      if seconds > 0 {
        if remaining != seconds {
          remaining = seconds
          feedback?("Locking in " + String(seconds) + "s · " + chords.lock.label + " cancels")
        }
        return
      }
      phase = .waiting
      deadline = now + 6
      remaining = 0
    }
    if phase == .waiting {
      if now > deadline {
        stop()
        message = "Release shortcut keys and try again."
        return
      }
      guard pressed.isEmpty,
        NSEvent.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty,
        NSEvent.pressedMouseButtons == 0
      else { return }
      refresh()
      guard ready else {
        stop()
        message = "Access changed while preparing to lock. Check Setup."
        return
      }
      launch()
    } else if phase == .locked || phase == .starting {
      if now >= deadline {
        if phase == .starting { message = "Startup timed out. Check Device helper and try again." }
        stop()
        return
      }
      if now - lastPulse >= 0.5 {
        lastPulse = now
        do { try input?.write(contentsOf: Data([1])) } catch { stop() }
      }
      if phase == .locked && !trial && warn && notice.due(deadline: deadline, now: now) {
        feedback?(
          canExtend
            ? "Unlocking in 1 minute · " + chords.extend.label + " adds time"
            : "Unlocking in 1 minute")
      }
      let seconds = Int(ceil(deadline - now))
      if seconds != remaining { remaining = seconds }
    }
  }

  private func launch() {
    let worker = Process()
    let pulses = Pipe()
    let response = Pipe()
    let errors = Pipe()
    let seconds = trial ? 10 : duration * 60
    let request = Request(
      mode: mode, unlock: chords.unlock, seconds: seconds, extend: trial ? nil : chords.extend)
    worker.executableURL = Bundle.main.executableURL
    let encoded = try! JSONEncoder().encode(request)
    worker.arguments = ["--capture", encoded.base64EncodedString()]
    worker.standardInput = pulses
    worker.standardOutput = response
    worker.standardError = errors
    phase = .starting
    deadline = now + 5
    process = worker
    input = pulses.fileHandleForWriting
    response.fileHandleForReading.readabilityHandler = { [weak self, weak worker] handle in
      let data = handle.availableData
      guard !data.isEmpty else {
        handle.readabilityHandler = nil
        return
      }
      DispatchQueue.main.async {
        guard let self, let worker, self.process === worker,
          self.phase == .starting || self.phase == .locked, worker.isRunning,
          let expiry = self.deadlines.read(data), expiry.isFinite, expiry > self.now
        else { return }
        let first = self.phase == .starting
        if first { self.limit = expiry - Double(seconds) + 86400 }
        guard first || expiry > self.deadline else { return }
        self.deadline = expiry
        self.remaining = Int(ceil(expiry - self.now))
        self.canExtend = !self.trial && expiry < self.limit - 0.01
        self.phase = .locked
        if !self.trial {
          if first {
            self.notify("CatBoard locked")
          } else {
            self.feedback?("Extended · " + String((self.remaining + 59) / 60) + " min remaining")
          }
        }
      }
    }
    worker.terminationHandler = { [weak self] child in
      let detail = String(
        decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      DispatchQueue.main.async { self?.finished(child, detail: detail) }
    }
    do {
      try pulses.fileHandleForWriting.write(contentsOf: Data([1]))
      try worker.run()
    } catch {
      process = nil
      stop()
      message = error.localizedDescription
    }
  }

  private func finished(_ child: Process, detail: String) {
    guard process === child else { return }
    let intentional = phase == .stopping
    let wasLocked = phase == .locked || intentional
    process = nil
    stop()
    let outcome =
      child.terminationReason == .exit ? Outcome(rawValue: child.terminationStatus) : nil
    if !intentional {
      if let result = outcome {
        message = result.message
        if result.message != nil, let failure = detail.components(separatedBy: "\n").last,
          failure.contains("capture failed")
        {
          message = failure
        }
      } else {
        message = "Capture ended unexpectedly. Input released."
      }
    }
    if trial && wasLocked && !suspended {
      if outcome == .shortcut && !intentional {
        needsConfirmation = true
      } else if message == nil {
        message =
          "Test ended. Unlock with \(chords.unlock.label) on the built-in keyboard during the test to continue."
      }
    }
    refresh()
    if outcome == .helper || connection == .unchecked || (outcome == nil && !intentional) {
      checkAccess()
    }
    if suspended { return }
    if message != nil && !trial {
      feedback?("Check CatBoard settings")
    } else if wasLocked && !trial {
      notify("CatBoard unlocked")
    }
  }

  @objc func stop() {
    if !suspended && phase == .delaying { feedback?("Lock canceled") }
    ticker?.invalidate()
    ticker = nil
    emergency = nil
    try? input?.close()
    input = nil
    if let process {
      phase = .stopping
      if process.isRunning { process.terminate() }
    } else {
      phase = .idle
    }
  }

  private func notify(_ text: String) {
    if showOverlay { feedback?(text) }
    if sound { NSSound(named: "Pop")?.play() }
  }
}
