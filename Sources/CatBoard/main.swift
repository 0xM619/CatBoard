import Combine
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  func windowWillClose(_ notification: Notification) {
    if model.testing { model.stop() }
  }
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let popover = NSPopover()
  let model = Coordinator()
  var settings: NSWindow?
  var panel: NSPanel?
  var subscription: AnyCancellable?

  func applicationDidFinishLaunching(_ notification: Notification) {
    item.button?.target = self
    item.button?.action = #selector(toggle)
    item.button?.setAccessibilityLabel("CatBoard")
    popover.behavior = .transient
    popover.contentViewController = NSHostingController(
      rootView: Summary(
        app: model,
        settings: { [weak self] in self?.preferences() },
        close: { [weak self] in self?.popover.close() }))
    model.feedback = { [weak self] in self?.show($0) }
    subscription = model.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in
      self?.update()
    }
    update()
    if !model.tested || model.helperStatus != .enabled || !model.monitoring || !model.registered
      || (model.mode == .allPointers && !model.accessibility)
    {
      preferences()
    } else {
      model.checkAccess()
    }
  }

  func update() {
    let locked = model.phase == .locked
    let issue = !model.ready || model.message != nil
    let symbol = locked ? "lock.fill" : issue ? "exclamationmark.triangle.fill" : nil
    let icon = NSImage(size: NSSize(width: symbol == nil ? 18 : 31, height: 18), flipped: true) {
      _ in
      NSColor.black.setStroke()
      let path = NSBezierPath(
        cgPath: Cat(asleep: locked).path(in: CGRect(x: 0, y: 0, width: 18, height: 18)).cgPath)
      path.lineWidth = 1.55
      path.lineCapStyle = .round
      path.lineJoinStyle = .round
      path.stroke()
      if let symbol {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.draw(
          in: NSRect(x: 19, y: 4, width: 12, height: 11), from: .zero, operation: .sourceOver,
          fraction: 1, respectFlipped: true, hints: nil)
      }
      return true
    }
    icon.isTemplate = true
    item.button?.image = icon
    let status =
      locked
      ? "CatBoard locked" : model.message ?? (issue ? "Check CatBoard setup" : "CatBoard unlocked")
    item.button?.toolTip = status
    item.button?.setAccessibilityLabel(status)
  }

  @objc func toggle() {
    if popover.isShown {
      popover.close()
    } else if let button = item.button {
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
  }

  func preferences() {
    popover.close()
    if settings == nil {
      let content = SetupWindow(app: model)
      let window = NSWindow(contentViewController: NSHostingController(rootView: content))
      window.styleMask = [.titled, .closable]
      window.title = "CatBoard"
      window.acceptsMouseMovedEvents = true
      window.delegate = self
      window.isReleasedWhenClosed = false
      window.center()
      settings = window
    }
    if !model.needsConfirmation { model.checkAccess() }
    NSApp.activate(ignoringOtherApps: true)
    settings?.makeKeyAndOrderFront(nil)
  }

  func show(_ text: String) {
    guard
      let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    else { return }
    panel?.orderOut(nil)
    let toast = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    toast.isOpaque = false
    toast.backgroundColor = .clear
    toast.level = .statusBar
    toast.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
    toast.ignoresMouseEvents = true
    toast.hidesOnDeactivate = false
    let view = NSHostingView(
      rootView: HStack(spacing: 10) {
        Cat(asleep: model.phase == .locked).stroke(
          style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        ).foregroundStyle(.teal).frame(width: 22, height: 22)
        Text(text).font(.system(size: 14, weight: .semibold, design: .rounded))
      }.padding(.vertical, 12).padding(.horizontal, 18).background(.regularMaterial, in: Capsule())
        .fixedSize())
    toast.contentView = view
    toast.setContentSize(view.fittingSize)
    toast.setFrameOrigin(
      NSPoint(x: screen.frame.midX - toast.frame.width / 2, y: screen.visibleFrame.minY + 64))
    toast.orderFrontRegardless()
    panel = toast
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak toast] in toast?.orderOut(nil) }
  }

  func applicationWillTerminate(_ notification: Notification) { model.stop() }
}

signal(SIGPIPE, SIG_IGN)
if CommandLine.arguments.dropFirst().first == "--device-service" { DeviceListener.serve() }
guard geteuid() != 0 else { exit(1) }
if CommandLine.arguments.dropFirst().first == "--capture" {
  guard CommandLine.arguments.count == 3, let data = Data(base64Encoded: CommandLine.arguments[2]),
    let request = try? JSONDecoder().decode(Request.self, from: data)
  else { exit(Outcome.invalid.rawValue) }
  Capture(request).run()
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
