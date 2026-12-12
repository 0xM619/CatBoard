import Carbon
import IOKit.hid
import SwiftUI

struct DurationMenu: View {
  @ObservedObject var app: Coordinator
  @State private var custom = false
  static let presets = [5, 15, 30, 60, 120, 180, 240]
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
    .onChange(of: app.preset) { _, value in if value != .custom { custom = false } }
    if custom || !Self.presets.contains(app.minutes) {
      Stepper("\(app.duration) minutes", value: $app.minutes, in: 1...1440)
    }
  }
}

struct PresetPicker: View {
  @ObservedObject var app: Coordinator
  var body: some View {
    Picker("Preset", selection: Binding(get: { app.preset }, set: app.select)) {
      ForEach(Preset.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
    }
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
  var body: some View {
    Form {
      if let message = app.message {
        Text(message).foregroundStyle(.orange).textSelection(.enabled)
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
        LabeledContent("Add 30 minutes") { ChordEditor(chord: $draft.extend) }
        if !draft.valid { Text("Choose distinct shortcuts.").foregroundStyle(.orange) }
        Text(
          "Choose at least two modifiers. Letters use US key positions. Emergency unlock is always ⌃⌥⌘ Esc held for 5 seconds."
        ).foregroundStyle(.secondary)
        Button("Save shortcuts") { app.save(draft) }.disabled(!draft.valid)
      }
      Section("Protection") {
        PresetPicker(app: app)
        DurationMenu(app: app)
        Toggle("Delay lock by 5 seconds", isOn: $app.delayed)
        Toggle("Warn silently one minute before unlock", isOn: $app.warn)
        Text(
          "Changing the duration, delay or devices saves a Custom preset. Extensions stop at 24 hours total."
        ).foregroundStyle(.secondary)
      }
      Section("General") {
        Toggle("Launch at login", isOn: Binding(get: { app.login }, set: app.loginChanged))
        Toggle("Show confirmation", isOn: $app.showOverlay)
        Toggle("Play confirmation sound", isOn: $app.sound)
      }
      Section("Device helper") {
        Text(
          "Switching local builds? Remove the helper and quit before replacing CatBoard. The new build may need approval."
        )
        Button("Remove helper and quit") {
          app.configureHelper(remove: true, quitAfterRemoval: true)
        }
        .disabled(app.helperStatus != .enabled && app.helperStatus != .requiresApproval)
        Button("Remove helper", role: .destructive) { app.configureHelper(remove: true) }
          .disabled(app.helperStatus != .enabled && app.helperStatus != .requiresApproval)
      }
    }.formStyle(.grouped).disabled(app.active)
      .onAppear {
        draft = app.chords
        app.refresh()
      }
  }
}
