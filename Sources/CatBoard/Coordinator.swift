import AppKit
import Carbon
import IOKit.hid
import ServiceManagement

final class Coordinator: NSObject, ObservableObject {
  enum Phase { case idle, waiting, starting, locked, stopping }
  @Published private(set) var phase = Phase.idle
  @Published var message: String?
  @Published var remaining = 0
  @Published var trial = false
  @Published var needsConfirmation = false
  @Published var chords: Chords
  @Published var mode: Mode {
    didSet {
      defaults.set(mode.rawValue, forKey: "mode")
      resetTest()
    }
  }
  @Published var minutes: Int { didSet { defaults.set(minutes, forKey: "minutes") } }
  @Published var sound: Bool { didSet { defaults.set(sound, forKey: "sound") } }
  @Published var showOverlay: Bool { didSet { defaults.set(showOverlay, forKey: "overlay") } }
  @Published var login = SMAppService.mainApp.status == .enabled
  private let helper = SMAppService.daemon(plistName: serviceName + ".plist")
  @Published var helperStatus = SMAppService.Status.notRegistered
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
  private var now: Double { ProcessInfo.processInfo.systemUptime }
  var showTestResult: (() -> Void)?
  var feedback: ((String) -> Void)?
  var active: Bool { phase != .idle }
  var ready: Bool {
    helperStatus == .enabled && monitoring && (mode == .internalOnly || accessibility) && registered
  }
  var duration: Int { min(1440, max(1, minutes)) }
  private var verification: String {
    "helper-v1-\(ProcessInfo.processInfo.operatingSystemVersionString)-\(mode.rawValue)-\(chords.unlock.label)"
  }

  override init() {
    let d = UserDefaults.standard
    mode = Mode(rawValue: d.string(forKey: "mode") ?? "") ?? .internalOnly
    minutes = d.object(forKey: "minutes") as? Int ?? 120
    sound = d.bool(forKey: "sound")
    showOverlay = d.object(forKey: "overlay") as? Bool ?? true
    chords =
      (try? JSONDecoder().decode(Chords.self, from: d.data(forKey: "shortcuts") ?? Data()))
      ?? Chords()
    super.init()
    tested = d.string(forKey: "verified") == verification
    hot.onChange = { [weak self] in self?.handle($0, down: $1) }
    registered = hot.register(chords)
    refresh()
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
      NSWorkspace.screensDidSleepNotification, NSWorkspace.willPowerOffNotification,
    ] {
      workspace.addObserver(self, selector: #selector(stop), name: name, object: nil)
    }
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(stop),
      name: Notification.Name("com.apple.screenIsLocked"), object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh),
      name: NSApplication.didBecomeActiveNotification, object: nil)
  }

  func configureHelper(remove: Bool = false) {
    guard !active else { return }
    message = nil
    do {
      if remove {
        try helper.unregister()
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
    helperStatus = helper.status
    monitoring = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    accessibility = AXIsProcessTrusted()
    login = SMAppService.mainApp.status == .enabled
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
    tested = defaults.string(forKey: "verified") == verification
    needsConfirmation = false
    message = nil
  }

  func confirm() {
    guard needsConfirmation && !active else { return }
    defaults.set(verification, forKey: "verified")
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
    case .toggle:
      if !active { start() } else if chords.separate == nil && phase == .locked { stop() }
    case .unlock: if active { stop() }
    case .emergency: if active { emergency = now }
    }
  }

  func start(test: Bool = false) {
    guard !active else { return }
    refresh()
    guard ready else {
      feedback?("Check CatBoard settings")
      return
    }
    guard tested || test else {
      feedback?("Run the 10-second test first")
      return
    }
    if test {
      defaults.removeObject(forKey: "verified")
      tested = false
    }
    trial = test
    needsConfirmation = false
    message = nil
    phase = .waiting
    deadline = now + 6
    let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    ticker = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func tick() {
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
      launch()
    } else if phase == .locked || phase == .starting {
      if now >= deadline {
        stop()
        return
      }
      if now - lastPulse >= 0.5 {
        lastPulse = now
        do { try input?.write(contentsOf: Data([1])) } catch { stop() }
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
    let request = Request(mode: mode, unlock: chords.unlock, seconds: seconds)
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
      handle.readabilityHandler = nil
      guard data.first == 1 else { return }
      DispatchQueue.main.async {
        guard let self, let worker, self.process === worker, self.phase == .starting,
          worker.isRunning
        else { return }
        self.remaining = seconds
        self.deadline = self.now + Double(seconds)
        self.phase = .locked
        self.notify(
          self.trial ? "10s test · \(self.chords.unlock.label) to unlock" : "CatBoard locked")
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
    if trial && wasLocked {
      if outcome == .shortcut {
        needsConfirmation = true
      } else if message == nil {
        message =
          "Test ended. Unlock with \(chords.unlock.label) on the built-in keyboard during the test to continue."
      }
    }
    if trial { showTestResult?() }
    if message != nil && !trial {
      feedback?("Check CatBoard settings")
    } else if wasLocked && !trial {
      notify(needsConfirmation ? "Confirm the test in CatBoard" : "CatBoard unlocked")
    }
  }

  @objc func stop() {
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
    if showOverlay || trial { feedback?(text) }
    if sound { NSSound(named: "Pop")?.play() }
  }
}
