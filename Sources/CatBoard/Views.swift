import Carbon
import IOKit.hid
import SwiftUI

struct DurationMenu: View {
  @ObservedObject var app: Coordinator
  @State private var custom = false
  static let presets = [15, 30, 60, 120, 240]
  var body: some View {
    Picker(
      "Auto-unlock",
      selection: Binding(
        get: { custom || !Self.presets.contains(app.minutes) ? 0 : app.minutes },
        set: {
          custom = $0 == 0
          if !custom { app.minutes = $0 }
        })
    ) {
      ForEach(Self.presets, id: \.self) { n in
        Text(n < 60 ? "\(n) min" : n == 60 ? "1 hour" : "\(n/60) hours").tag(n)
      }
      Text("Custom").tag(0)
    }
    if custom || !Self.presets.contains(app.minutes) {
      Stepper("\(app.duration) minutes", value: $app.minutes, in: 1...1440)
    }
  }
}

struct Summary: View {
  @ObservedObject var app: Coordinator
  let settings: () -> Void
  let close: () -> Void
  var title: String {
    switch app.phase {
    case .idle: return app.tested && app.ready ? "Your Mac is unlocked" : "Set up protection"
    case .waiting: return "Release shortcut keys"
    case .starting: return "Checking devices…"
    case .locked: return app.trial ? "Testing input lock" : "Cat protection active"
    case .stopping: return "Releasing devices…"
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Cat().stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
          .frame(width: 32, height: 32).foregroundStyle(.teal)
        VStack(alignment: .leading) {
          Text("CatBoard").font(.title2.bold())
          Text(title).foregroundStyle(.secondary)
        }
        Spacer()
        Image(systemName: app.phase == .locked ? "lock.fill" : "lock.open")
      }
      Divider()
      LabeledContent {
        Text(app.phase == .locked ? "Captured" : "Built-in")
      } label: {
        Label("Keyboard", systemImage: "keyboard")
      }
      LabeledContent {
        Text(
          app.phase == .locked
            ? (app.mode == .internalOnly ? "Captured" : "Filtered")
            : (app.mode == .internalOnly ? "Built-in" : "All pointers"))
      } label: {
        Label(
          app.mode == .internalOnly ? "Trackpad" : "Pointer input", systemImage: "computermouse")
      }
      if app.active {
        LabeledContent(
          "Auto-unlock in",
          value: String(
            format: "%d:%02d:%02d", app.remaining / 3600, app.remaining / 60 % 60,
            app.remaining % 60)
        ).monospacedDigit()
      } else {
        DurationMenu(app: app)
        if let message = app.message {
          Text(message).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
      }
      Button {
        if app.active {
          app.stop()
        } else if !app.tested || !app.ready {
          settings()
        } else {
          close()
          app.start()
        }
      } label: {
        Text(
          app.active
            ? "Unlock   \(app.chords.unlock.label)"
            : !app.tested || !app.ready ? "Open setup" : "Lock CatBoard   \(app.chords.lock.label)"
        ).frame(maxWidth: .infinity)
      }.buttonStyle(.borderedProminent).controlSize(.large).tint(.teal)
      if app.active {
        Text("Emergency unlock · Hold ⌃⌥⌘ Esc for 5 seconds").font(.caption)
      }
      Divider()
      HStack {
        Button("Settings…", action: settings).disabled(app.active)
        Spacer()
        Button("Quit CatBoard") { NSApp.terminate(nil) }
      }.buttonStyle(.link)
    }.padding(18).frame(width: 320).onAppear { app.refresh() }
  }
}

struct ChordEditor: View {
  @Binding var chord: Shortcut
  var body: some View {
    HStack(spacing: 6) {
      ForEach(Shortcut.flags, id: \.0) { flag in
        Toggle(
          flag.1,
          isOn: Binding(
            get: { chord.modifiers & flag.0 != 0 },
            set: { if $0 { chord.modifiers |= flag.0 } else { chord.modifiers &= ~flag.0 } })
        )
        .toggleStyle(.button).accessibilityLabel(Text(flag.1))
      }
      Picker("Key", selection: $chord.usage) {
        ForEach(Shortcut.keys, id: \.0) { key in Text(key.2).tag(key.0) }
      }.labelsHidden().frame(width: 60)
    }
  }
}

struct Preferences: View {
  @ObservedObject var app: Coordinator
  @State private var draft = Chords()
  var close: () -> Void
  func permission(_ name: String, allowed: Bool, pane: String) -> some View {
    HStack {
      Image(systemName: allowed ? "checkmark.circle.fill" : "circle").foregroundStyle(
        allowed ? Color.green : .secondary)
      Text(name)
      Spacer()
      if !allowed {
        Button("Allow…") {
          if pane == "ListenEvent" { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
          NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)")!)
        }
      }
    }
  }
  var body: some View {
    Form {
      Section("Input protection") {
        Picker("Block", selection: $app.mode) {
          Text("Built-in keyboard and trackpad").tag(Mode.internalOnly)
          Text("Built-in keyboard and all pointing devices").tag(Mode.allPointers)
        }
        Text(
          app.mode == .internalOnly
            ? "External keyboards and mice stay available. If gestures still work, try the all-pointer filter."
            : "This also blocks external mice and trackpads. External keyboards remain usable. Some system gestures may pass through."
        ).foregroundStyle(.secondary)
        HStack {
          Image(systemName: app.helperStatus == .enabled ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(app.helperStatus == .enabled ? Color.green : .secondary)
          Text("Device helper")
          Spacer()
          if app.helperStatus == .enabled || app.helperStatus == .requiresApproval {
            Button("Remove") { app.configureHelper(remove: true) }
          }
          if app.helperStatus != .enabled {
            Button(app.helperStatus == .requiresApproval ? "Open Login Items…" : "Enable helper…") {
              app.configureHelper()
            }
          }
        }
        if app.helperStatus != .enabled {
          Text(
            "macOS requires administrator approval to capture only the built-in keyboard. Enable CatBoard under General → Login Items & Extensions."
          ).font(.callout)
        }
        permission("Input Monitoring", allowed: app.monitoring, pane: "ListenEvent")
        if app.mode == .allPointers {
          permission("Accessibility", allowed: app.accessibility, pane: "Accessibility")
        }
        if !app.ready {
          Text(
            "After changing privacy permissions, quit and reopen CatBoard. Input stays local and is never saved."
          ).font(.callout)
          Button("Recheck permissions") { app.refresh() }
        }
        if !app.registered {
          Text("Shortcut unavailable. Choose a different combination below.").foregroundStyle(
            .orange)
        }
        if let message = app.message {
          Text(message).foregroundStyle(.orange).textSelection(.enabled)
        }
      }
      Section(app.tested ? "Verified on this Mac" : "10-second safety test") {
        Text(
          "Try typing and scrolling in a safe window. Check any external devices, then press \(app.chords.unlock.label) on the built-in keyboard before time runs out."
        )
        if app.needsConfirmation {
          Text(
            "Did the selected inputs stop and your external keyboard keep working? Only confirm if the test passed."
          )
          Button("Yes, enable longer locks") { app.confirm() }.buttonStyle(.borderedProminent)
        }
        Button("Run 10-second test") {
          close()
          app.start(test: true)
        }.disabled(!app.ready)
      }
      Section("Shortcuts") {
        LabeledContent(draft.separate == nil ? "Toggle" : "Lock") {
          ChordEditor(chord: $draft.lock)
        }
        Toggle(
          "Separate unlock shortcut",
          isOn: Binding(
            get: { draft.separate != nil },
            set: {
              draft.separate =
                $0 ? Shortcut(usage: 24, modifiers: Shortcut.standard.modifiers) : nil
            }))
        if draft.separate != nil {
          LabeledContent("Unlock") {
            ChordEditor(chord: Binding(get: { draft.unlock }, set: { draft.separate = $0 }))
          }
        }
        Text(
          "Choose at least two modifiers. Letters use US key positions. Emergency unlock is always ⌃⌥⌘ Esc held for 5 seconds."
        ).foregroundStyle(.secondary)
        Button("Save shortcuts") { app.save(draft) }.disabled(!draft.valid)
      }
      Section("General") {
        DurationMenu(app: app)
        Toggle("Launch at login", isOn: Binding(get: { app.login }, set: app.loginChanged))
        Toggle("Show confirmation", isOn: $app.showOverlay)
        Toggle("Play confirmation sound", isOn: $app.sound)
      }
    }.formStyle(.grouped).disabled(app.active).frame(width: 510, height: 620)
      .onAppear {
        draft = app.chords
        app.refresh()
      }
  }
}
