import IOKit.hid
import SwiftUI

struct SetupWindow: View {
  @ObservedObject var app: Coordinator
  @State private var options = false
  @State private var help = false
  @State private var visible = false
  private var setup: Setup { app.setup }
  private var stage: Int {
    switch setup.step {
    case .helper: return 1
    case .monitoring, .accessibility, .shortcuts: return 2
    default: return 3
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      if app.testing {
        TestWindow(app: app)
      } else {
        HStack {
          Brand()
          Text(
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
          )
          .font(.caption).foregroundStyle(.secondary)
          Spacer()
          Picker("Section", selection: $options) {
            Text("Setup").tag(false)
            Text("Settings").tag(true)
          }.pickerStyle(.segmented).labelsHidden().frame(width: 188)
        }.padding(.horizontal, 24).padding(.vertical, 14)
        Divider()
        if options {
          Preferences(app: app)
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
              if setup.step == .review {
                Review(app: app)
              } else {
                heading
                if let error = app.message {
                  Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).textSelection(.enabled).fixedSize(
                      horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 8) {
                  PresetPicker(app: app)
                  Picker("Block", selection: $app.mode) {
                    Text("Built-in keyboard only").tag(Mode.keyboardOnly)
                    Text("Built-in keyboard and trackpad").tag(Mode.internalOnly)
                    Text("Built-in keyboard and all pointing devices").tag(Mode.allPointers)
                  }.frame(maxWidth: .infinity)
                  Text(
                    app.mode == .keyboardOnly
                      ? "The trackpad and all external devices stay available."
                      : app.mode == .internalOnly
                        ? "External keyboards, mice and trackpads stay available."
                        : "External keyboards work. All mice and trackpads lose ordinary clicks, movement and scrolling. System gestures may still work."
                  ).font(.callout).foregroundStyle(.secondary)
                }
                VStack(spacing: 12) {
                  row("Device helper", app.connection == .connected, setup.helperHint) {
                    if app.repairing {
                      ProgressView().controlSize(.small)
                    } else if setup.canRepair {
                      Button("Repair helper") { app.repairHelper() }
                    } else if app.helperStatus == .enabled {
                      if app.connection == .checking {
                        ProgressView().controlSize(.small)
                      } else {
                        Button("Retry") { app.checkAccess() }
                      }
                    } else {
                      Button(
                        app.helperStatus == .requiresApproval
                          ? "Open Login Items…" : "Enable helper…"
                      ) { app.configureHelper() }
                    }
                  }
                  Divider()
                  permission(
                    "Input Monitoring", "ListenEvent", app.monitoring,
                    "Recognize the unlock shortcut locally. CatBoard never saves what you type.")
                  if app.mode == .allPointers {
                    Divider()
                    permission(
                      "Accessibility", "Accessibility", app.accessibility,
                      "Filter pointer input from all devices.")
                  }
                  if !app.registered {
                    Divider()
                    row("Shortcut unavailable", false, "Save a different combination in Settings.")
                    {
                      Button("Edit shortcuts") { options = true }
                    }
                  }
                }.padding(16).background(.background, in: RoundedRectangle(cornerRadius: 14))
                if app.ready && !app.tested {
                  Text(
                    "Try a letter, a click and a scroll in the test window. Check external devices and gestures, then unlock with **\(app.chords.unlock.label)** on the built-in keyboard. The test ends automatically after 10 seconds."
                  ).fixedSize(horizontal: false, vertical: true)
                }
                DisclosureGroup("Access details and recovery", isExpanded: $help) {
                  VStack(alignment: .leading, spacing: 10) {
                    LabeledContent("Helper", value: setup.helperHint)
                    LabeledContent(
                      "Input Monitoring", value: app.monitoring ? "Allowed" : "Needs access")
                    LabeledContent(
                      "Accessibility",
                      value: app.mode != .allPointers
                        ? "Not needed" : app.accessibility ? "Allowed" : "Needs access")
                    Text("Running copy").font(.headline)
                    Text(HelperIdentity.location).textSelection(.enabled).font(
                      .system(.caption, design: .monospaced))
                    if !app.monitoring || (app.mode == .allPointers && !app.accessibility) {
                      Text(
                        "Allow this copy in Privacy & Security. If another CatBoard is listed, use + to add the running copy shown here. Quit and reopen if macOS requests it."
                      )
                    }
                    if setup.canRepair {
                      Text(
                        "Repair only replaces this helper registration. It leaves privacy settings alone. If repair fails, check the running copy before changing permissions."
                      )
                    }
                    Button("Show this copy in Finder") {
                      NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }
                  }.font(.callout).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
                }
              }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
          }.disabled(app.active)
          Divider()
          HStack {
            if setup.step == .review {
              Button("Run again") { app.start(test: true) }
              Spacer()
              Button("Enable longer locks") { app.confirm() }
                .buttonStyle(.borderedProminent).disabled(!app.report.canConfirm)
            } else {
              Button("Recheck access") { app.checkAccess() }
              Spacer()
              if app.tested && app.ready {
                Button("Retest") { app.start(test: true) }
                Button("Done") { NSApp.keyWindow?.performClose(nil) }.buttonStyle(
                  .borderedProminent)
              } else {
                Button("Run 10-second test") { app.start(test: true) }
                  .buttonStyle(.borderedProminent).disabled(
                    !app.ready || app.connection != .connected)
              }
            }
          }.controlSize(.large).padding(.horizontal, 24).padding(.vertical, 14).disabled(app.active)
        }
      }
    }
    .disabled(app.repairing)
    .frame(width: 550, height: 620)
    .background(Color(nsColor: .windowBackgroundColor))
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
      note in
      if (note.object as? NSWindow)?.title == "CatBoard" {
        visible = true
        app.refresh()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
      if (note.object as? NSWindow)?.title == "CatBoard" { visible = false }
    }
    .onChange(of: app.helperStatus) { _, status in
      if visible && status == .enabled { app.checkAccess() }
    }
    .task(id: visible) {
      guard visible else { return }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        if !app.active { app.refresh() }
      }
    }
  }

  var heading: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        VStack(alignment: .leading, spacing: 6) {
          Label(
            setup.step == .complete ? "Verified on this Mac" : "Step \(stage) of 3",
            systemImage: setup.step == .complete
              ? "checkmark.seal.fill" : ["shield", "hand.raised", "timer"][stage - 1]
          )
          .font(.callout.weight(.semibold)).foregroundStyle(.secondary)
          Text(
            setup.step == .complete
              ? "Ready to lock"
              : ["Approve the helper", "Check access", "Try a short lock"][stage - 1]
          )
          .font(.system(size: 24, weight: .bold, design: .rounded))
        }
        Spacer()
        Companion(asleep: false).disabled(!visible).frame(width: 103)
      }
      if setup.step == .complete {
        Text(
          "Press **\(app.chords.lock.label)** to lock and **\(app.chords.unlock.label)** to unlock. For emergency release, hold **⌃⌥⌘ Esc** for five seconds."
        )
      } else {
        HStack(spacing: 6) {
          ForEach(1...3, id: \.self) { n in
            Capsule().fill(n <= stage ? Color.teal : Color.secondary.opacity(0.18)).frame(height: 5)
          }
        }.accessibilityHidden(true)
      }
    }
  }

  func row<Action: View>(
    _ name: String, _ done: Bool, _ detail: String, @ViewBuilder action: () -> Action
  ) -> some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: done ? "checkmark.circle.fill" : "circle")
        .foregroundStyle(done ? Color.teal : .secondary).accessibilityLabel(
          done ? "Enabled" : "Needs access")
      VStack(alignment: .leading, spacing: 4) {
        Text(name).font(.headline)
        if !done {
          Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer()
      if !done { action() }
    }
  }

  func permission(_ name: String, _ pane: String, _ granted: Bool, _ description: String)
    -> some View
  {
    row(name, granted, description) {
      Button("Allow…") {
        if pane == "ListenEvent" { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
        if let url = URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")
        {
          NSWorkspace.shared.open(url)
        }
      }
    }
  }
}

private struct Activity: View {
  let report: TestReport
  var body: some View {
    VStack(spacing: 12) {
      LabeledContent("Keyboard", value: report.keyboard ? "Key received" : "No keys received")
      Divider()
      LabeledContent(
        "Pointer", value: report.pointer ? "Activity received" : "No activity received")
    }.padding().background(.background, in: RoundedRectangle(cornerRadius: 14))
  }
}

private struct TestWindow: View {
  @ObservedObject var app: Coordinator
  var body: some View {
    VStack(spacing: 20) {
      if app.phase == .locked {
        Text("Safety test").font(.title2.bold())
        ZStack {
          Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 9)
          Circle().trim(from: 0, to: Double(app.remaining) / 10)
            .stroke(.teal, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(
              .degrees(-90))
          Text("\(app.remaining)s").font(.system(size: 48, weight: .semibold, design: .rounded))
            .monospacedDigit()
        }.frame(width: 144, height: 144)
        Text("Try typing, clicking and scrolling in this window.").font(.headline)
        Activity(report: app.report)
        Text("Use the built-in keyboard to unlock").foregroundStyle(.secondary)
        Text(app.chords.unlock.label).font(.largeTitle.bold())
        Text("Hold ⌃⌥⌘ Esc for 5 seconds for emergency release.").font(.callout)
      } else {
        ProgressView()
        Text(
          app.phase == .waiting
            ? "Release all shortcut keys and mouse buttons"
            : app.phase == .starting ? "Connecting to the device helper…" : "Releasing input…")
      }
    }.multilineTextAlignment(.center).padding(36).frame(maxWidth: .infinity, maxHeight: .infinity)
      .overlay { TestSurface(app: app) }
  }
}

// A local responder keeps trial input inside this window. No global event monitor.
private struct TestSurface: NSViewRepresentable {
  let app: Coordinator
  final class Surface: NSView {
    weak var app: Coordinator?
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      window?.makeFirstResponder(self)
    }
    override func keyDown(with event: NSEvent) { app?.observeTestEvent(event.type) }
    override func scrollWheel(with event: NSEvent) { app?.observeTestEvent(event.type) }
    override func mouseDown(with event: NSEvent) { app?.observeTestEvent(event.type) }
    override func rightMouseDown(with event: NSEvent) { app?.observeTestEvent(event.type) }
    override func otherMouseDown(with event: NSEvent) { app?.observeTestEvent(event.type) }
    override func mouseMoved(with event: NSEvent) { app?.observeTestEvent(event.type) }
  }
  func makeNSView(context: Context) -> Surface {
    let view = Surface()
    view.app = app
    return view
  }
  func updateNSView(_ view: Surface, context: Context) {}
}

private struct Review: View {
  @ObservedObject var app: Coordinator
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Label("Built-in unlock worked", systemImage: "checkmark.circle.fill").font(.title2.bold())
        .foregroundStyle(.teal)
      Activity(report: app.report)
      Text(
        "These results include external devices. CatBoard can tell which events reached this window, but it cannot identify their source."
      ).foregroundStyle(.secondary)
      Toggle(
        app.mode == .keyboardOnly
          ? "Built-in typing was blocked and the trackpad stayed usable."
          : "The built-in keyboard and trackpad blocked typing, clicks and scrolling.",
        isOn: $app.report.builtIn)
      Picker("External devices", selection: $app.report.external) {
        ForEach(TestReport.Answer.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }
      Text(
        app.mode != .allPointers
          ? "External keyboards and mice should work. Choose Not applicable if none are connected."
          : "External keyboards should work. External mice and trackpads should be blocked."
      ).font(.callout).foregroundStyle(.secondary)
      Picker("Trackpad gestures", selection: $app.report.gestures) {
        ForEach(TestReport.Answer.allCases.filter { $0 != .skipped }, id: \.self) {
          Text($0.rawValue).tag($0)
        }
      }
      Text(
        app.mode == .keyboardOnly
          ? "Choose Passed if gestures remained usable."
          : "Choose Passed if swipes and other gestures stayed blocked during the test."
      ).font(
        .callout
      ).foregroundStyle(.secondary)
      if app.report.external == .failed || app.report.gestures == .failed {
        Text("Longer locks are off. Run again, or change protection mode in setup.")
          .foregroundStyle(.orange)
      }
      Button("Back to setup") { app.needsConfirmation = false }
    }
  }
}
